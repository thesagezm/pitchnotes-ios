import Foundation
import EngineCore

// L-613 · What the import actually produced, in WORDS.
//
// THE RULE (D-12 honesty): the app says what happened — it never shows a
// "note tracks ✓" badge for a bundle that carries none, and it never hides
// the absence either. Three honest states, three sentences:
//
//   · notes were written      → the parts that carry `notes/<PART>.json`.
//   · the model was on device,
//     but the song yielded
//     no notes                → stated as "no notes found", NOT as an error
//                                and NOT as a success.
//   · the model was NOT on
//     this device             → stated as the reason, with the way to fix it
//                                (Settings → Models). The import still
//                                succeeded; the bundle simply has no
//                                reference notes.
//
// The model is the TIER C basic-pitch `nmp.onnx` (D-46/D-53): its training
// data is NC-encumbered, so it may ship in a study/sideloaded build and
// NEVER in a commercial one (X-401). The copy NEVER calls it clean.
public enum ImportNoteTracks: Equatable, Sendable {

    /// The parts that carry a note track (the manifest's `notesFile`
    /// declarations, in C-1 display order).
    case produced(parts: [Part])
    /// The weights were on the device and the transcription ran, but this
    /// song produced no notes at all.
    case noNotesFound
    /// The basic-pitch weights are not on this device — no note track was
    /// written and none could be.
    case modelNotInstalled

    /// Builds the outcome from what the import actually produced.
    ///
    /// - Parameters:
    ///   - parts: the parts whose note track was written (the disk truth —
    ///     the manifest's declarations, never an assumption).
    ///   - modelInstalled: whether the basic-pitch weights were on this
    ///     device when the import ran.
    public static func outcome(parts: [Part], modelInstalled: Bool) -> ImportNoteTracks {
        if !parts.isEmpty { return .produced(parts: parts) }
        return modelInstalled ? .noNotesFound : .modelNotInstalled
    }

    /// The one-line result the import screen shows.
    public var resultLine: String {
        switch self {
        case .produced(let parts):
            let names = parts
                .sorted { $0.sortOrder < $1.sortOrder }
                .map(\.rawValue)
                .joined(separator: ", ")
            return "Note tracks: \(names) — the reference notes are in the bundle."
        case .noNotesFound:
            return "Note tracks: none — the transcription ran and found no notes in this song."
        case .modelNotInstalled:
            return "No note tracks: the basic-pitch weights are not on this device (Settings → Models)."
        }
    }
}