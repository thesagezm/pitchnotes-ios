import Foundation

// P-301 wiring (L-613) · The per-part NOTE TRACKS enter the bundle.
//
// The note-track step (separate → VOCALS stem → basic-pitch transcription →
// `notes/<PART>.json`) was the missing half of the M3 pipeline: everything it
// needed existed on `main` (the C ABI bridge, `NoteTrackBuilder`) and NOTHING
// called it — the bridge was not in `project.yml`, `noteTrack(_:part:)` threw
// `"noteTrack lands in M3 (P-301/P-303)"`, and `ImportOrchestrator` wrote NO
// notes files at all. So an imported bundle carried stems and no reference
// notes: the learner session had nothing to sing along to and nothing to
// grade against (that is what the human's "#4 — ensure the pipeline for the
// notetracker is working" means).
//
// THIS FILE is the PORTABLE half: the rules, in one place, where the Linux
// `swift test` loop can prove them. The Apple-only half (the ONNX inference
// through the vendored C++ bridge) is the SEAM — `ImportOrchestrator.
// NoteTrackProduction` — so EngineCore keeps no ORT/C++/AVFoundation
// dependency (AGENTS §0: the sibling ports reuse this core unchanged).
//
// THREE RULES, each unit-tested rather than assumed:
//
//   1. V10 NAMING (C-2.3): a part's track is written to `notes/<PART>.json`
//      using the part's STABLE rawValue. Any other name is a V10 violation,
//      which would mean the engine publishes a bundle its own validator
//      rejects — so the name is derived HERE, never spelled at the call site.
//
//   2. C-2.1 MEAN CONFIDENCE: `confidenceSummary.meanNoteConfidence` is the
//      mean over the parts that CARRY a NoteTrack, and 0.0 when none do. The
//      0.0 case is exactly what `ManifestContents.hasNoteTracks` (PitchLogic)
//      keys on: the UI omits the confidence chip instead of rendering a
//      healthy import as "0% — low confidence" (D-12).
//
//   3. PER-PART CONFIDENCE: `PartInfo.noteConfidence` is the MEAN of that
//      track's note confidences. A part with no track keeps 0.0, whose
//      documented meaning is "no NoteTrack" — NOT "a track of zero
//      confidence".
public enum NoteTrackAssembly {

    /// Does this part carry REFERENCE NOTES?
    ///
    /// The accompaniment (`INSTRUMENTAL`) and the vocal percussion (`VP`)
    /// do not: nobody sings them, and a transcription of the accompaniment
    /// is not a part's note track. Everything else does — INCLUDING the
    /// two-stem bundle's `VOCALS` part, which IS the singing (it is the
    /// mixed vocal track the D-9 separation produces).
    ///
    /// NOTE: this is NOT `Part.isSingableVoice` — that helper excludes
    /// `VOCALS` on purpose (it answers "which per-VOICE part is this?").
    /// The note-track step asks a different question ("does this stem carry
    /// notes a singer can follow?"), and for the M2 two-stem bundle the
    /// answer for `VOCALS` is YES.
    public static func carriesReferenceNotes(_ part: Part) -> Bool {
        switch part {
        case .instrumental, .vp: return false
        default: return true
        }
    }

    /// The in-bundle relative path of `part`'s note track (V10).
    public static func relativePath(for part: Part) -> String {
        "notes/\(part.rawValue).json"
    }

    /// The mean of a track's note confidences ([0, 1]); 0.0 for an EMPTY
    /// track (there is nothing to average, and that is stated, not hidden).
    public static func perPartConfidence(_ track: NoteTrack) -> Double {
        guard !track.notes.isEmpty else { return 0.0 }
        let total = track.notes.reduce(0.0) { $0 + $1.confidence }
        return total / Double(track.notes.count)
    }

    /// C-2.1 `meanNoteConfidence`: the mean over the DECLARED parts that
    /// carry a track, 0.0 when none do.
    ///
    /// `declaredParts` is the manifest's `parts[]` AFTER the D-9/V15
    /// instrumental pruning — a part that was dropped from the bundle must
    /// not drag the bundle's confidence down.
    public static func meanConfidence(tracks: [Part: NoteTrack],
                                      over declaredParts: [Part]) -> Double {
        let carriers = declaredParts.filter { tracks[$0] != nil }
        guard !carriers.isEmpty else { return 0.0 }
        let total = carriers.reduce(0.0) { partial, part in
            partial + perPartConfidence(tracks[part]!)
        }
        return total / Double(carriers.count)
    }
}