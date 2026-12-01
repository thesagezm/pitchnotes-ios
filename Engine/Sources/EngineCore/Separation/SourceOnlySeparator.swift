import Foundation

// L-611 · The BYPASS separator — "keep the source as-is".
//
// THE HUMAN'S WORDS (2026-11-30): "Some songs have no instruments at all,
// they are pure acapella — that instrument remover should allow an option to
// bypass it — it should be optional."
//
// WHAT THE BYPASS DOES: it runs NO model. The decoded 44.1 kHz mix (the
// staged WAV the import pipeline already produced) becomes the VOCALS stem,
// down-mixed to MONO per D-8's voice-stem policy. The bundle then carries ONE
// part and `hasInstrumental = false` — which is EXACTLY the shape D-9 already
// defines for an a cappella import (V15: an INSTRUMENTAL entry ⇔
// `hasInstrumental`), so no contract key changes.
//
// WHY IT IS PORTABLE: it only reads/writes WAV and folds channels — no
// AVFoundation, no ONNX. So the whole bypass path is Linux-TESTABLE in
// EngineCore (the Linux CI job runs this package), and the sibling apps can
// reuse it unchanged (AGENTS §1's portability rail).
//
// WHY IT IS A SEPARATOR AND NOT A FLAG ON THE ORCHESTRATOR: the separator is
// INJECTED (`ImportOrchestrator.SeparationRun`). The bypass is simply a
// DIFFERENT separator — so the orchestrator's shape, the C-8 stage bands and
// the C-2.2 atomic publish are untouched, and the app chooses which one to
// inject before the import starts.

public enum SourceOnlySeparator {

    /// Copies the decoded mix into a MONO WAV (the vocals stem). NO model
    /// runs; no accompaniment is produced.
    ///
    /// - Parameters:
    ///   - audio: the decoded mix (its `url` is the staged float32 WAV).
    ///   - workDir: a scratch directory the caller owns; the stem is written
    ///     into a sub-directory of it and removed by the returned cleanup.
    public static func run(_ audio: DecodedAudio, workDir: URL) throws -> SeparationOutput {
        let (frames, sampleRate, channels) = try PCMF32Wav.read(url: audio.url)
        guard !frames.isEmpty else {
            throw EngineError.importFailed("the decoded mix is empty — nothing to import")
        }
        guard channels == 1 || channels == 2 else {
            throw EngineError.importFailed("the decoded mix has \(channels) channels; expected 1 or 2")
        }

        // D-8: a VOICE stem is MONO. The channel fold is the plain mean of the
        // interleaved channels (the same mean-downmix the mix policy uses for
        // >2-channel sources).
        let mono: [Float]
        if channels == 1 {
            mono = frames
        } else {
            // Written out rather than as a `map` closure: the compiler's
            // type-checker times out on the closed form over an untyped
            // `[Float]` index expression (caught by the Linux loop).
            let frameCount = frames.count / 2
            var folded = [Float](repeating: 0, count: frameCount)
            for f in 0..<frameCount {
                let left = frames[f * 2]
                let right = frames[f * 2 + 1]
                folded[f] = (left + right) / 2
            }
            mono = folded
        }

        let directory = workDir.appendingPathComponent("bypass-\(UUID().uuidString)", isDirectory: true)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            let vocalsURL = directory.appendingPathComponent("vocals.wav")
            // PCM16 mono — the format the ALAC encoder reads and the D-8 voice
            // policy expects (1 channel).
            try PCMWavWriter.write(url: vocalsURL, samples: mono,
                                   sampleRate: sampleRate, channels: 1)
            return SeparationOutput(
                stems: [.vocals: vocalsURL],
                cleanup: { try? fm.removeItem(at: directory) })
        } catch {
            try? fm.removeItem(at: directory)
            throw error
        }
    }

    /// The import seam's shape: a `SeparationRun` that keeps the source as-is.
    ///
    /// PROGRESS: the separator owns the C-8 `separating` band [0.05, 0.90] —
    /// the driver does the same. It reports the band edges and NEVER 1.0
    /// (the orchestrator emits 1.0 after the atomic publish).
    public static let separationRun: ImportOrchestrator.SeparationRun = { audio, onProgress in
        try Task.checkCancellation()
        onProgress(ImportProgress(stage: .separating, fraction: 0.05,
                                  detail: "keeping the source as-is"))
        let workDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("pitchnotes-bypass-\(UUID().uuidString)", isDirectory: true)
        do {
            let output = try run(audio, workDir: workDir)
            try Task.checkCancellation()
            onProgress(ImportProgress(stage: .separating, fraction: 0.90,
                                      detail: "source kept as the vocal track"))
            // The cleanup removes BOTH the staged stem and the scratch
            // directory that holds it — a bypass import must leave no residue
            // (C-2.2 / C-8).
            let cleanup: @Sendable () -> Void = {
                output.cleanup()
                try? FileManager.default.removeItem(at: workDir)
            }
            return SeparationOutput(stems: output.stems, cleanup: cleanup)
        } catch {
            try? FileManager.default.removeItem(at: workDir)
            throw error
        }
    }
}
