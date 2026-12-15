import Foundation
import OnnxRuntimeBindings
import EngineCore

// R-07 (PAUL lane, under D-67's solo deviation) · dettato's transcriber ON
// ONNX RUNTIME (CPU) — the on-device half of the port.
//
// WHAT THIS IS: the exported graph (scripts/models/export_dettato_onnx.py)
// carries dettato's NETWORK only — the HCQT front end is excluded because
// torch.stft has no ONNX equivalent.  The front end, the windowing and the
// peak picker live in EngineCore (Foundation only, portable).  This file
// joins them: window → front end → ONNX Runtime → Hann average → peak picker.
//
// THE CONTRACT (measured, see Tests/Spikes/GroundTruth/r07-onnx-parity.json):
//   in:  "spec" float32 [1, 9, 800, 288] — the front end's output
//   out: "onset" / "frame" / "offset" / "onset2" / "frame2" / "offset2"
//        float32 [1, 400, 88] — LOGITS (the sigmoid is applied here, exactly
//        as upstream applies it to the network's output).
//
// MEASURED PARITY (the real 40 s excerpt, hop 4 s): 230 notes on the ONNX
// side, 230 on the PyTorch side, ALL 230 matched one-to-one by the repo's
// matcher (same MIDI, onset within ±100 ms); the worst per-head relative
// difference between the two paths' tensors was 1.6e-06.
//
// THE SPEED (R-06's measured choices, kept): an 8 s window every 4 s
// (hopFraction 0.5) — the same accuracy as every 2 s for ~47 % less
// transcriber time; and ONE tunable (the onset gate) — the other five gates
// are upstream's own defaults.
//
// LICENSING: upstream github.com/kobimusic/dettato, Apache-2.0 CODE, TIER B
// WEIGHTS (D-45 — see NOTICE).  The weights never enter git; they are fetched
// by URL + SHA256 (scripts/models/download.py).

/// The transcriber's ONNX Runtime wrapper.
public final class OnnxDettatoTranscriber: @unchecked Sendable {

    /// The graph's output names, in upstream's head order.
    public static let headNames = ["onset", "frame", "offset", "onset2", "frame2", "offset2"]

    /// The seconds per output frame (upstream's `hop_out` = 0.01 × stride 2).
    public static let hopSeconds = 0.02

    private let session: ORTSession
    private let frontEnd: DettatoFrontEnd

    /// - Parameters:
    ///   - modelURL: the exported graph on disk (SHA-verified by
    ///     `scripts/models/download.py`; never in git).
    ///   - intraOpThreads: the ORT CPU pool size. AGENTS §8 says 2–4 and not
    ///     to oversubscribe the A14's cores; the spike measured 4 as the
    ///     fastest of {1, 2, 4} on the CI runner.
    public init(modelURL: URL, intraOpThreads: Int = 4) throws {
        let env = try ORTEnv(loggingLevel: .error)
        let options = try ORTSessionOptions()
        try options.setIntraOpNumThreads(Int32(intraOpThreads))
        self.session = try ORTSession(env: env, modelPath: modelURL.path, sessionOptions: options)
        self.frontEnd = DettatoFrontEnd()
    }

    /// Transcribe 16 kHz mono audio into dettato's own note events.
    ///
    /// The notes are PART-AGNOSTIC — dettato has no grouper here (its grouper
    /// weights are NC and were never downloaded), so every note is "a voice
    /// sang this key here"; the app's own voice assignment decides the part.
    ///
    /// - Parameters:
    ///   - audio: the 16 kHz mono audio.
    ///   - hopFraction: the window hop as a fraction of the 8 s window
    ///     (0.25 = every 2 s, upstream's default; 0.50 = every 4 s, R-06's
    ///     measured choice for the CPU port).
    ///   - thresholds: the decoder's gates. R-06 measured the ONSET gate as
    ///     the only axis that moves the score; `bestOnRealAudio` is the
    ///     measured point, `upstreamDefaults` is upstream's own.
    /// - Returns: the notes, sorted by (onset, offset, pitch) — upstream's order.
    @discardableResult
    public func transcribe(audio: [Float],
                           hopFraction: Double = 0.5,
                           thresholds: DettatoThresholds = .bestOnRealAudio) throws -> [DettatoDecodedNote] {
        let layout = DettatoWindowLayout(sampleCount: audio.count, hopFraction: hopFraction)
        let weights = DettatoWindowLayout.hannWeights(frameCount: layout.windowFrames)
        var accumulator = DettatoMapAccumulator(frameCount: layout.songFrames,
                                                 headCount: Self.headNames.count)

        // upstream's padded signal: `pad` zeros before, `pad + W` after.
        var padded = [Float](repeating: 0,
                             count: layout.pad + audio.count + layout.pad + layout.windowSamples)
        for index in 0..<audio.count {
            padded[layout.pad + index] = audio[index]
        }

        for start in layout.starts {
            let window = Array(padded[start..<(start + layout.windowSamples)])
            let spectrogram = frontEnd.spectrogram(window)
            let maps = try runHeadMaps(spectrogram)
            accumulator.add(maps,
                            g0: layout.frameOffset(ofWindowStartingAt: start),
                            windowWeights: weights)
        }

        return decode(accumulator.finish(), thresholds: thresholds)
    }

    /// Run the graph on one window's spectrogram.
    ///
    /// - Returns: one map per head, frame-major (`frames × 88`), already
    ///   squashed through the sigmoid (upstream: `torch.sigmoid(res[k])`).
    private func runHeadMaps(_ spectrogram: DettatoSpectrogram) throws -> [[Float]] {
        guard spectrogram.frames > 0 else { return [] }

        let specData = spectrogram.data.withUnsafeBufferPointer { buffer -> Data in
            Data(buffer: buffer)
        }
        let specValue = try ORTValue(
            tensorData: NSMutableData(data: specData),
            elementType: .float,
            shape: [NSNumber(value: 1),
                    NSNumber(value: spectrogram.channels),
                    NSNumber(value: spectrogram.frames),
                    NSNumber(value: spectrogram.bins)])

        // ONNX Runtime's Swift seam takes the output names as a Set (an array
        // LITERAL would be inferred as one, but a stored [String] is not).
        let outputs = try session.run(withInputs: ["spec": specValue],
                                       outputNames: Set(Self.headNames),
                                       runOptions: nil)

        var maps: [[Float]] = []
        maps.reserveCapacity(Self.headNames.count)
        for name in Self.headNames {
            guard let value = outputs[name] else {
                throw EngineError.modelMissing("dettato ONNX output '\(name)' missing")
            }
            let count = spectrogram.frames * DettatoMapAccumulator.keyCount
            let logits = try value.data(as: Float.self, count: count)
            // upstream applies the sigmoid to the network's output
            maps.append(logits.map { 1.0 / (1.0 + exp(-$0)) })
        }
        return maps
    }

    /// The peak picker — the port of upstream's `decode.py` (EngineCore).
    private func decode(_ maps: [[Float]], thresholds: DettatoThresholds) -> [DettatoDecodedNote] {
        guard maps.count >= 6, !maps[0].isEmpty else { return [] }
        let frameCount = maps[0].count / DettatoMapAccumulator.keyCount
        var notes = DettatoDecoder.decode(onset: maps[0], frame: maps[1], offset: maps[2],
                                          frameCount: frameCount, hop: Self.hopSeconds,
                                          thresholds: thresholds,
                                          onsetGate: thresholds.onset, slot: 1)
        if let secondVoice = thresholds.onsetSecondVoice {
            notes += DettatoDecoder.decode(onset: maps[3], frame: maps[4], offset: maps[5],
                                           frameCount: frameCount, hop: Self.hopSeconds,
                                           thresholds: thresholds,
                                           onsetGate: secondVoice, slot: 2)
        }
        notes.sort { lhs, rhs in
            if lhs.onset != rhs.onset { return lhs.onset < rhs.onset }
            if lhs.offset != rhs.offset { return lhs.offset < rhs.offset }
            return lhs.midi < rhs.midi
        }
        return notes
    }
}

// Module-internal: the same typed read PitchORT uses (X-013: `tensorData()`
// yields NSMutableData, which has no `withUnsafeBytes` — bridge to Data).
extension ORTValue {
    /// Typed read of this tensor's bytes.
    func data<T: BinaryFloatingPoint>(as: T.Type, count: Int) throws -> [T] {
        let raw = try tensorData()
        let expected = count * MemoryLayout<T>.stride
        guard raw.length == expected else {
            throw EngineError.contractViolation(
                "dettato ONNX tensor: \(raw.length) bytes, expected \(expected) (\(count) × \(T.self))")
        }
        return (raw as Data).withUnsafeBytes { rawBuf in
            Array(rawBuf.bindMemory(to: T.self)).map { T($0) }
        }
    }
}
