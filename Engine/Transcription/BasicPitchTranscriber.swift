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
// THE TIER C RAIL (D-46/D-53) IS NOT OPTIONAL AND NOT HIDDEN: the weights
// (`nmp.onnx`) were trained on MAESTRO + MedleyDB-pitch (CC BY-NC-SA 4.0) ⇒
// STUDY-ONLY for commercial distribution; sideloading/study is allowed; NO
// sign-off promotes them (X-401 is the open file). The weights are NEVER in
// git — they are downloaded once and sha-verified (the app's model cache),
// and the model path never travels through a URLSession in the engine.
//
// TWO HONEST OUTCOMES, never a silent no-op:
//   · NO MODEL ON THIS DEVICE ⇒ no note track, and the app SAYS so (the
//     import still succeeds; the bundle simply carries no `notesFile`).
//   · A REAL FAILURE (a corrupt model, an unreadable stem) ⇒ the import
//     FAILS with the engine's own message. A bundle must never claim a
//     `notesFile` it does not contain (C-2.2).
//
// THREADING: the bridge creates its ORT session per call, so the call runs
// OFF the main actor (the seam is async — see
// `ImportOrchestrator.NoteTrackProduction`). The bridge is re-entrant.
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
        let mono = wav.sampleRate == modelSampleRate
            ? wav.samples
            : AudioResampler.resample(samples: wav.samples,
                                      sourceRate: wav.sampleRate,
                                      targetRate: modelSampleRate)

        let events = try runBridge(samples: mono, modelPath: modelPath)
        let notes = events.map {
            TranscribedNote(start_s: $0.start_s, end_s: $0.end_s,
                            midi: $0.midi, amplitude: $0.amplitude)
        }
        // The engine's strength becomes the note confidence, clamped and
        // NEVER rescaled (NoteTrackBuilder, D-12's honesty rule).
        var track = NoteTrackBuilder.build(part: part, notes: notes)
        track.engineVersion = engineVersion
        return track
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

    // MARK: - The C ABI

    /// The raw bridge call, with the result's memory released on every path.
    private static func runBridge(samples: [Float], modelPath: String) throws -> [BasicPitchEvent] {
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

        guard let notes = result.notes, result.count > 0 else { return [] }
        return (0..<result.count).map { index in
            let note = notes[index]
            return BasicPitchEvent(start_s: note.start_s,
                                   end_s: note.end_s,
                                   midi: Int(note.midi),
                                   amplitude: Double(note.amplitude))
        }
    }

    /// One raw bridge event (the C ABI's plain struct, in Swift terms).
    struct BasicPitchEvent {
        let start_s: Double
        let end_s: Double
        let midi: Int
        let amplitude: Double
    }
}