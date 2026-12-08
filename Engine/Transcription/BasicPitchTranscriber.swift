import Foundation
import EngineCore
import BasicPitchShim

// L-613 · The REAL note-tracker (the app-target half of the M3 pipeline).
//
// WHY THIS FILE EXISTS: the basic-pitch bridge (`Engine/Transcription/
// BasicPitchBridge.{h,cpp}`, Paul, P-301) and `NoteTrackBuilder` (EngineCore)
// were both on `main` and NOTHING called them — the bridge was not in
// `project.yml`, `SongBundleImportEngine.noteTrack(_:part:)` threw
// `"noteTrack lands in M3 (P-301/P-303)"`, and `ImportOrchestrator` wrote NO
// `notes/<PART>.json`. So every imported bundle carried stems and no
// reference notes: the learner session had nothing to sing along to and
// nothing to grade against. THIS file is the missing call path.
//
// THE PIPELINE, END TO END (one stem → one NoteTrack):
//
//   staged stem (PCM WAV, 44.1 kHz, mono)
//     → PCMWaveReader            (portable mono read — EngineCore)
//     → AudioResampler           (44.1 kHz → 22.05 kHz, the model's native
//                                 rate — EngineCore's Kaiser-windowed sinc)
//     → pitchnotes_basicpitch_transcribe   (the vendored C++ under the ONE
//                                 ONNX Runtime, D-39 — the same C ABI the
//                                 basicpitch-spike measures, so the spike's
//                                 50 ms truth result is a statement about
//                                 THIS code path)
//     → [TranscribedNote]        (EngineCore's portable shape)
//     → NoteTrackBuilder.build   (cleanup + the contract mapping, C-2.3)
//     → NoteTrack                (written by the orchestrator as
//                                 `notes/<PART>.json`)
//
// L-620 · THE SECOND THING THE BRIDGE RETURNS. The same call has ALWAYS
// handed back the model's MULTI-F0 POSTERIOR (P-302: `salience`, row-major
// [frame][88]) and it was freed on the floor — `runBridge` read only the
// note events. The per-voice split needs that posterior (every voice's note
// track is assigned from it, P-303), so it is captured HERE, BEFORE
// `pitchnotes_basicpitch_result_free`, and handed to the orchestrator
// through its own seam (`ImportOrchestrator.PosteriorProduction`).
//
// ONE INFERENCE PER IMPORT, IN EVERY PATH (the orchestrator guarantees it):
//   · the mixed set: `noteTrackProduction` transcribes the VOCALS stem —
//     as before L-620;
//   · a per-voice set: `posteriorProduction` reads the SAME stem ONCE, every
//     voice's track is assigned from that one posterior, and the
//     note-track seam is not asked for anything;
//   · a per-voice set that falls back: the posterior is read, the split
//     cannot run, and the VOCALS note track comes from the note-track seam —
//     the import that would have succeeded still succeeds.
//
// THE TIER C RAIL (D-46/D-53) IS NOT OPTIONAL AND NOT HIDDEN: the weights
// (`nmp.onnx`) were trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0) ⇒
// STUDY-ONLY for commercial distribution; sideloading/study is allowed; NO
// sign-off promotes them (X-401 is the open file). The weights are NEVER in
// git — they are downloaded once and sha-verified (the app's model cache),
// and the model path never travels through a URLSession in the engine.
//
// TWO HONEST OUTCOMES, never a silent no-op:
//   · NO MODEL ON THIS DEVICE ⇒ no note track and no posterior, and the app
//     SAYS so (the import still succeeds; the bundle simply carries no
//     `notesFile`, and a per-voice set falls back to the mixed shape).
//   · A REAL FAILURE (a corrupt model, an unreadable stem) ⇒ the note-track
//     seam FAILS the import with the engine's own message (a bundle must
//     never claim a `notesFile` it does not contain, C-2.2); the posterior
//     seam reports the failure to the orchestrator, which falls back to the
//     mixed shape carrying the message (D-63 §4: the split is best-effort).
//
// THREADING: the bridge creates its ORT session per call, so the call runs
// OFF the main actor (both seams are async — see
// `ImportOrchestrator.NoteTrackProduction` / `PosteriorProduction`). The
// bridge is re-entrant.
enum BasicPitchTranscriber {

    /// The bridge's own version string ("basicpitch-vendored-2") — the
    /// `engineVersion` a produced NoteTrack carries.
    static var engineVersion: String {
        String(cString: pitchnotes_basicpitch_version())
    }

    /// The model's native sample rate (22.05 kHz) — the SAME constant the
    /// C++ side uses (`BasicPitchNotes.hpp`'s `kSampleRate`) and the same one
    /// the portable frame clock carries (`BasicPitchFrameClock.sampleRate`).
    static var modelSampleRate: Int { Int(BasicPitchFrameClock.sampleRate) }

    /// Transcribes ONE staged stem into a contract NoteTrack.
    ///
    /// - Throws: `EngineError.importFailed` with the bridge's own message
    ///   when the model cannot be loaded or the stem cannot be read.
    static func transcribe(stemURL: URL, modelPath: String, part: Part) throws -> NoteTrack {
        let mono = try modelRateSamples(stemURL: stemURL)
        let bridge = try runBridge(samples: mono, modelPath: modelPath, capturePosterior: false)
        let notes = bridge.events.map {
            TranscribedNote(start_s: $0.start_s, end_s: $0.end_s,
                            midi: $0.midi, amplitude: $0.amplitude)
        }
        // The engine's strength becomes the note confidence, clamped and
        // NEVER rescaled (NoteTrackBuilder, D-12's honesty rule).
        var track = NoteTrackBuilder.build(part: part, notes: notes)
        track.engineVersion = engineVersion
        return track
    }

    /// L-620 · The model's multi-f0 POSTERIOR over one staged stem — the
    /// per-frame, per-pitch tensor the per-voice split is assigned from
    /// (P-302 → P-303). The model runs ONCE; the note events it also decodes
    /// are not needed here.
    ///
    /// - Throws: `EngineError.importFailed` with the bridge's own message
    ///   when the model cannot be loaded or the stem cannot be read, or when
    ///   the posterior is not the 88-bin tensor the assignment reads.
    static func posterior(stemURL: URL, modelPath: String) throws -> VoicePosterior {
        let mono = try modelRateSamples(stemURL: stemURL)
        guard let captured = try runBridge(samples: mono,
                                           modelPath: modelPath,
                                           capturePosterior: true).posterior else {
            throw EngineError.importFailed("the note model returned no posterior")
        }
        return captured
    }

    /// The note-track seam for the import orchestrator.
    ///
    /// - Parameter modelPath: the verified weights on THIS device, or nil
    ///   when they are not installed. nil ⇒ the seam SKIPS (returns nil for
    ///   every part) — never a fabricated track.
    /// - Returns: a closure that transcribes the singable parts and skips
    ///   the ones that carry no reference notes (the INSTRUMENTAL stem is
    ///   accompaniment, not a singable part).
    static func noteTrackProduction(modelPath: String?) -> ImportOrchestrator.NoteTrackProduction {
        { part, stemURL in
            // The accompaniment is not a part anybody sings: no note track.
            guard part != .instrumental else { return nil }
            guard let modelPath, !modelPath.isEmpty else { return nil }
            // The inference is a multi-minute C++ call on a cold model load:
            // it must not run on the main actor or on a cooperative thread.
            return try await Task.detached(priority: .userInitiated) {
                try transcribe(stemURL: stemURL, modelPath: modelPath, part: part)
            }.value
        }
    }

    /// L-620 · The posterior seam for the import orchestrator.
    ///
    /// - Parameter modelPath: the VERIFIED basic-pitch weights path, or nil
    ///   when they are not on this device. nil ⇒ the seam SKIPS (returns
    ///   nil) — the orchestrator then falls back to the mixed shape and the
    ///   app says so. Never a fabricated posterior.
    /// - Returns: a closure that reads the posterior over the staged VOCALS
    ///   stem.
    static func posteriorProduction(modelPath: String?) -> ImportOrchestrator.PosteriorProduction {
        { stemURL in
            guard let modelPath, !modelPath.isEmpty else { return nil }
            // The same cold-load inference as the note-track seam: off the
            // main actor and off the cooperative thread.
            return try await Task.detached(priority: .userInitiated) {
                try posterior(stemURL: stemURL, modelPath: modelPath)
            }.value
        }
    }

    // MARK: - Reading the stem

    /// The staged stem at the model's native rate, mono.
    ///
    /// - Throws: `EngineError.importFailed` when the stem cannot be read or
    ///   holds no audio.
    private static func modelRateSamples(stemURL: URL) throws -> [Float] {
        let wav: PCMWaveReader.Content
        do {
            wav = try PCMWaveReader.read(url: stemURL)
        } catch {
            throw EngineError.importFailed(
                "the vocal stem could not be read for transcription: \(error.localizedDescription)")
        }
        guard !wav.samples.isEmpty else {
            throw EngineError.importFailed(
                "the vocal stem is empty — there is nothing to transcribe")
        }
        // The model is native at 22.05 kHz; the stems are 44.1 kHz (D-8).
        if wav.sampleRate == modelSampleRate { return wav.samples }
        return AudioResampler.resample(samples: wav.samples,
                                       sourceRate: wav.sampleRate,
                                       targetRate: modelSampleRate)
    }

    // MARK: - The C ABI

    /// What one bridge call returned, copied out of the bridge's memory
    /// before the result is freed.
    private struct BridgeResult {
        var events: [BasicPitchEvent]
        /// L-620: the multi-f0 posterior — present only when the caller asked
        /// for it (the mixed path never pays for the copy).
        var posterior: VoicePosterior?
    }

    /// The raw bridge call, with the result's memory released on every path.
    private static func runBridge(samples: [Float],
                                  modelPath: String,
                                  capturePosterior: Bool) throws -> BridgeResult {
        var result = PitchnotesBasicPitchResult()
        let status: Int32 = samples.withUnsafeBufferPointer { buffer in
            modelPath.withCString { path in
                pitchnotes_basicpitch_transcribe(
                    buffer.baseAddress,
                    Int32(samples.count),
                    path,
                    &result)
            }
        }
        guard status == PITCHNOTES_BASIC_PITCH_OK else {
            let message = String(cString: pitchnotes_basicpitch_last_error())
            pitchnotes_basicpitch_result_free(&result)
            throw EngineError.importFailed(
                "the note transcription failed (\(status)): \(message.isEmpty ? "no detail" : message)")
        }
        defer { pitchnotes_basicpitch_result_free(&result) }

        var events: [BasicPitchEvent] = []
        if let notes = result.notes, result.count > 0 {
            events = (0..<result.count).map { index in
                let note = notes[index]
                return BasicPitchEvent(start_s: note.start_s,
                                       end_s: note.end_s,
                                       midi: Int(note.midi),
                                       amplitude: Double(note.amplitude))
            }
        }
        let posterior = capturePosterior ? try capturedPosterior(result) : nil
        return BridgeResult(events: events, posterior: posterior)
    }

    /// L-620 · Copies the posterior out of the bridge's result — called while
    /// the bridge still owns the buffer (before `result_free`).
    ///
    /// The layout is the one `PitchSalienceTable(flat:frameCount:)` reads:
    /// row-major `[frame][88]`, bin 0 = MIDI 21. A tensor with another bin
    /// count is NOT a posterior this app can read, so it is a failure — never
    /// a silent reshape.
    private static func capturedPosterior(_ result: PitchnotesBasicPitchResult) throws -> VoicePosterior {
        let bins = PitchSalienceTable.binCount
        guard result.bin_count == 0 || result.bin_count == bins else {
            throw EngineError.importFailed(
                "the note model returned \(result.bin_count) pitch bins (expected \(bins))")
        }
        guard let salience = result.salience, result.frame_count > 0 else {
            // A stem the model found no frames in: an EMPTY posterior. The
            // orchestrator reports it as "the model returned no frames".
            return VoicePosterior(salience: [], frameCount: 0)
        }
        let frames = Int(result.frame_count)
        var values = [Double](repeating: 0, count: frames * bins)
        for index in 0..<(frames * bins) {
            values[index] = Double(salience[index])
        }
        return VoicePosterior(salience: values, frameCount: frames)
    }

    /// One raw bridge event (the C ABI's plain struct, in Swift terms).
    struct BasicPitchEvent {
        let start_s: Double
        let end_s: Double
        let midi: Int
        let amplitude: Double
    }
}
