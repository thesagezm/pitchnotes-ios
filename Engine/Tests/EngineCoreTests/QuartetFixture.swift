import Foundation
@testable import EngineCore

// L-620 · The synthetic quartet the split's tests use — A2, C3, E3, G3 (an
// A-minor seventh), shared by the assembly's and the orchestrator's tests.
//
// Every voice sits inside its part's C-6.1 range, and no two voices are an
// octave apart (the higher voice would sit entirely inside the lower one's
// harmonic comb, and no lane could tell them apart).
//
// SYNTHETIC: steady partials with a 1/h spectrum. Nothing measured on this
// fixture is a statement about a real recording, and nothing is
// device-verified (D-51 §5).
enum QuartetFixture {

    static let rate = 44100
    static let seconds = 0.5

    static let voices: [(part: Part, midi: Int, hz: Double)] = [
        (.bass, 45, 110.0),
        (.baritone, 48, 130.8128),
        (.t2, 52, 164.8138),
        (.t1, 55, 195.9977),
    ]

    static var midis: [Int] { voices.map { $0.midi } }
    static var parts: [Part] { voices.map { $0.part } }

    static func hz(of part: Part) -> Double {
        voices.first { $0.part == part }?.hz ?? 0
    }

    /// The posterior's frame count for `seconds` of audio — the basic-pitch
    /// frame clock (22.05 kHz, hop 256): ~11.6 ms a frame, 43 in half a
    /// second.
    static func frameCount(for seconds: Double) -> Int {
        Int((seconds * 22050.0) / 256.0)
    }

    static var frameCount: Int { frameCount(for: seconds) }

    /// A synthetic voice: twelve partials, a 1/h spectrum, peak 0.3.
    static func voice(_ hz: Double, seconds: Double = seconds) -> [Float] {
        let count = Int(Double(rate) * seconds)
        var peak = 0.0
        for h in 1...12 { peak += 1.0 / Double(h) }
        var out = [Float](repeating: 0, count: count)
        let omega = 2.0 * Double.pi * hz
        for i in 0..<count {
            let t = Double(i) / Double(rate)
            var value = 0.0
            for h in 1...12 {
                value += sin(omega * Double(h) * t) / Double(h)
            }
            out[i] = Float(0.3 * value / peak)
        }
        return out
    }

    /// The mixed vocal stem: the four voices summed.
    static func mix(seconds: Double = seconds) -> [Float] {
        var mix = [Float](repeating: 0, count: Int(Double(rate) * seconds))
        for (_, _, hz) in voices {
            let one = voice(hz, seconds: seconds)
            for i in 0..<mix.count { mix[i] += one[i] }
        }
        return mix
    }

    /// A posterior whose every frame carries the quartet's four pitches at
    /// 0.9 — what a model would return over `mix()`.
    static func posterior(frameCount: Int = frameCount) -> VoicePosterior {
        var salience = [Double](repeating: 0, count: frameCount * PitchSalienceTable.binCount)
        for frame in 0..<frameCount {
            for midi in midis {
                salience[frame * PitchSalienceTable.binCount + (midi - PitchSalienceTable.lowestMidi)] = 0.9
            }
        }
        return VoicePosterior(salience: salience, frameCount: frameCount)
    }

    /// A posterior with frames but no pitch in any of them.
    static func silentPosterior(frameCount: Int = frameCount) -> VoicePosterior {
        VoicePosterior(salience: [Double](repeating: 0,
                                          count: frameCount * PitchSalienceTable.binCount),
                       frameCount: frameCount)
    }

    /// The frames as a mono PCM16 WAV file's bytes.
    static func wavData(frames: [Float], sampleRate: Int = rate, channels: Int = 1) -> Data {
        var data = Data()
        func ascii(_ s: String) { data.append(contentsOf: Array(s.utf8)) }
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        var payload = Data()
        for f in frames {
            let v = Int16(max(-32768, min(32767, Int(f * 32767.0)))).littleEndian
            withUnsafeBytes(of: v) { payload.append(contentsOf: $0) }
        }
        ascii("RIFF"); u32(UInt32(36 + payload.count)); ascii("WAVE")
        ascii("fmt "); u32(16); u16(1); u16(UInt16(channels))
        u32(UInt32(sampleRate)); u32(UInt32(sampleRate * channels * 2)); u16(UInt16(channels * 2)); u16(16)
        ascii("data"); u32(UInt32(payload.count))
        data.append(payload)
        return data
    }

    /// A source file for the decoder: a 440 Hz sine at 0.5, `seconds` long.
    static func sourceWav(_ dir: URL, seconds: Double = seconds) throws -> URL {
        let url = dir.appendingPathComponent("source.wav")
        let count = Int(Double(rate) * seconds)
        var frames = [Float](repeating: 0, count: count)
        for i in 0..<count {
            frames[i] = Float(sin(2.0 * Double.pi * 440.0 * Double(i) / Double(rate))) * 0.5
        }
        try wavData(frames: frames).write(to: url)
        return url
    }

    /// The amplitude of the partial at `hz` over a steady stretch of
    /// `signal` (from 0.15 s to 0.35 s) — a Hann-weighted DFT.
    static func amplitude(of hz: Double, in signal: [Float],
                          sampleRate: Double = Double(rate)) -> Double {
        let from = Int(0.15 * sampleRate)
        let to = min(signal.count, Int(0.35 * sampleRate))
        let count = to - from
        var re = 0.0
        var im = 0.0
        var weight = 0.0
        for i in 0..<count {
            let window = 0.5 * (1 - cos(2.0 * Double.pi * Double(i) / Double(count)))
            let phase = 2.0 * Double.pi * hz * Double(from + i) / sampleRate
            let value = window * Double(signal[from + i])
            re += value * cos(phase)
            im -= value * sin(phase)
            weight += window
        }
        return 2.0 * (re * re + im * im).squareRoot() / weight
    }

    /// The energy of a signal's first `seconds` — what a silent lane is
    /// measured by.
    static func energy(_ signal: [Float]) -> Double {
        signal.reduce(0.0) { $0 + Double($1) * Double($1) }
    }

    static func tempDir(_ name: String) -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("l620-\(name)-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// The import scratch directories that exist right now (`pitchnotes-import-*`
    /// under the temporary directory) — a before/after pair proves a run left
    /// nothing behind.
    static func importScratchDirs() -> Set<String> {
        let fm = FileManager.default
        let names = (try? fm.contentsOfDirectory(atPath: fm.temporaryDirectory.path)) ?? []
        return Set(names.filter { $0.hasPrefix("pitchnotes-import-") })
    }
}

// MARK: - The fakes the split's tests share

/// A thread-safe record of what a seam was asked — the closures the
/// orchestrator stores are `@Sendable`, so they may not capture a `var`.
final class SplitCallLog: @unchecked Sendable {
    private let lock = NSLock()
    private var posteriorStemList: [URL] = []
    private var noteAskList: [(part: Part, stem: URL)] = []
    private var encoded: [Part] = []
    private var checkpoints: [(frame: Int, count: Int)] = []

    func recordPosterior(stem: URL) {
        lock.lock(); posteriorStemList.append(stem); lock.unlock()
    }

    func recordNoteAsk(part: Part, stem: URL) {
        lock.lock(); noteAskList.append((part: part, stem: stem)); lock.unlock()
    }

    func recordEncoded(part: Part) {
        lock.lock(); encoded.append(part); lock.unlock()
    }

    func recordProgress(frame: Int, count: Int) {
        lock.lock(); checkpoints.append((frame, count)); lock.unlock()
    }

    var posteriorStemCount: Int {
        lock.lock(); defer { lock.unlock() }; return posteriorStemList.count
    }

    var posteriorStems: [URL] {
        lock.lock(); defer { lock.unlock() }; return posteriorStemList
    }

    var noteAsks: [(part: Part, stem: URL)] {
        lock.lock(); defer { lock.unlock() }; return noteAskList
    }

    var encodedParts: [Part] {
        lock.lock(); defer { lock.unlock() }; return encoded
    }

    var progressFrames: [(frame: Int, count: Int)] {
        lock.lock(); defer { lock.unlock() }; return checkpoints
    }
}

/// A thread-safe progress log.
final class SplitProgressLog: @unchecked Sendable {
    private let lock = NSLock()
    private var entries: [ImportProgress] = []
    func append(_ p: ImportProgress) {
        lock.lock(); entries.append(p); lock.unlock()
    }
    var all: [ImportProgress] {
        lock.lock(); defer { lock.unlock() }; return entries
    }
    /// The lines whose detail starts with `prefix`.
    func lines(startingWith prefix: String) -> [ImportProgress] {
        all.filter { $0.detail?.hasPrefix(prefix) == true }
    }
}

/// Holds the running import so a seam or a progress handler can cancel it.
final class SplitTaskBox: @unchecked Sendable {
    private let lock = NSLock()
    private var task: Task<ImportOutcome, Error>?
    func set(_ task: Task<ImportOutcome, Error>) {
        lock.lock(); self.task = task; lock.unlock()
    }
    func cancel() {
        lock.lock(); task?.cancel(); lock.unlock()
    }
}

/// Copies the staged stem's bytes into the bundle (the Linux test conformer
/// the orchestrator's own tests use) and reports the D-8 channel count.
struct SplitMarkerEncoder: StemEncoding {
    var log: SplitCallLog?
    /// The part whose encode fails (the all-or-nothing proof).
    var failFor: Part?

    func encodeStem(source: URL, destination: URL, part: Part) throws -> Int {
        if failFor == part { throw SplitMarkerEncoder.EncodeBoom() }
        log?.recordEncoded(part: part)
        try Data(contentsOf: source).write(to: destination)
        return part == .instrumental ? 2 : 1
    }

    struct EncodeBoom: Error {}
}

enum SplitTestSupport {

    /// A separator that stages the synthetic quartet as the VOCALS stem (and
    /// a byte-marker INSTRUMENTAL stem unless told not to), reporting the
    /// separating band like the real one.
    ///
    /// - Parameter vocalStem: the VOCALS stem's bytes; nil ⇒ NO vocal stem is
    ///   staged at all.
    static func separator(scratch: URL,
                          vocalStem: Data? = QuartetFixture.wavData(frames: QuartetFixture.mix()),
                          withInstrumental: Bool = true) -> ImportOrchestrator.SeparationRun {
        let vocalStem = vocalStem
        return { _, progress in
            let dir = scratch.appendingPathComponent("sep-\(UUID().uuidString)", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            var stems: [Part: URL] = [:]
            if let vocalStem {
                let vocals = dir.appendingPathComponent("vocals.wav")
                try vocalStem.write(to: vocals)
                stems[.vocals] = vocals
            }
            if withInstrumental {
                let instrumental = dir.appendingPathComponent("instrumental.wav")
                try Data("instrumental".utf8).write(to: instrumental)
                stems[.instrumental] = instrumental
            }
            for f in [0.05, 0.45, 0.90] {
                progress(ImportProgress(stage: .separating, fraction: f, detail: "fake window"))
            }
            return SeparationOutput(stems: stems,
                                    cleanup: { try? FileManager.default.removeItem(at: dir) })
        }
    }

    /// A posterior seam that logs its asks and answers with `answer(url)`.
    static func posterior(log: SplitCallLog,
                          answer: @escaping @Sendable (URL) async throws -> VoicePosterior?)
        -> ImportOrchestrator.PosteriorProduction {
        { url in
            log.recordPosterior(stem: url)
            return try await answer(url)
        }
    }

    /// A note-track seam that logs its asks and answers with `answer(part)`.
    static func noteTracks(log: SplitCallLog,
                           answer: @escaping @Sendable (Part) async throws -> NoteTrack?)
        -> ImportOrchestrator.NoteTrackProduction {
        { part, url in
            log.recordNoteAsk(part: part, stem: url)
            return try await answer(part)
        }
    }

    /// The two parts that share a pitch in `tracks` — the unison pair (D-41
    /// §3), low → high — and the pitch they share. nil unless exactly two
    /// parts carry a flagged unison note.
    static func unisonPair(in tracks: [Part: NoteTrack]) -> (parts: [Part], midi: Int)? {
        let flagged = tracks.filter { $0.value.notes.contains(where: NoteTrackMetadata.isUnison) }
        guard flagged.count == 2, let midi = flagged.values.first?.notes.first?.midi else { return nil }
        return (VoiceAssignmentEngine.orderedParts(Array(flagged.keys)), midi)
    }

    /// A one-note track for `part` (what a per-part transcription hands the
    /// mixed path — the same shape the orchestrator's own tests use).
    static func markerTrack(for part: Part) -> NoteTrack {
        NoteTrack(part: part,
                  notes: [Note(start_s: 0.05, end_s: 0.4, midi: 60, confidence: 0.8)],
                  engineVersion: "basicpitch-vendored-2")
    }

    /// Reads a published stem back (the marker encoder copies the staged WAV
    /// bytes, so the published file is still a readable PCM WAV).
    static func readStem(_ outcome: ImportOutcome, _ part: Part) throws -> [Float] {
        try PCMWaveReader.read(url: outcome.bundleURL.appendingPathComponent("stems/\(part.rawValue).m4a")).samples
    }

    /// Reads a published note track back.
    static func readNotes(_ outcome: ImportOutcome, _ part: Part) throws -> NoteTrack {
        let url = outcome.bundleURL.appendingPathComponent("notes/\(part.rawValue).json")
        return try JSONDecoder().decode(NoteTrack.self, from: Data(contentsOf: url))
    }

    static func libraryIsEmpty(_ library: URL) -> Bool {
        ((try? FileManager.default.contentsOfDirectory(atPath: library.path)) ?? []).isEmpty
    }
}
