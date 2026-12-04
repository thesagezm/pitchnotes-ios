import Foundation
import EngineCore

// SessionPartChoice (L-623 — the human's device trip, item 5.1) — WHICH PARTS
// CAN A GRADED SESSION BE SUNG AGAINST?
//
// THE BUG THIS FILE EXISTS TO KILL (the human's words: "learn this song
// (graded session) > start... is greyed out and cant be clicked, no part
// picker, no tolerance no count in could be verified"):
//
// The launcher's part list was `Part.allCases.filter { $0.isSingableVoice &&
// rawTracks[$0] != nil }`. **`Part.vocals` is NOT a singable voice** — it is
// a structural marker (`Part.isSingableVoice` answers "which per-VOICE part
// is this?"). **But a real import writes exactly ONE note track: `notes/
// VOCALS.json`** (the two-stem shape D-9 defines). ⇒ the list was EMPTY ⇒
// the Start button was disabled, no part chip appeared, and the graded
// session could never run at all.
//
// THE CONTRACT ALREADY HAD THE RIGHT RULE: `NoteTrackAssembly
// .carriesReferenceNotes` — "does this stem carry notes a singer can
// follow?" — answers **YES** for the two-stem `VOCALS` part (it IS the
// singing), and NO for the accompaniment (`INSTRUMENTAL`) and the vocal
// percussion (`VP`). The launcher simply never used it.
//
// TWO MORE THINGS THIS FILE FIXES WHILE IT IS HERE:
//
//   1. **THE ORDER.** `Part.allCases` is the enum's DECLARATION order
//      (`bass` first) — NOT the contract's DISPLAY order. C-1's
//      `sortOrder` is the display order (T1 → T2 → Baritenor → Baritone →
//      Bass), and the old code's own comment claimed "the first singable
//      part (C-1 order)" while picking BASS first. The part chips and the
//      session's default part now use `sortOrder`.
//
//   2. **AN EMPTY TRACK IS NOT A SONG TO SING.** A part whose track carries
//      no notes (the voice never sang — the absence IS data, L-620) is not
//      offered: there is nothing to sing against, and offering it would
//      start a session that can only produce silence.
public enum SessionPartChoice {

    /// The parts a graded session can be sung against, in C-1 DISPLAY order
    /// (`sortOrder`).
    ///
    /// A part qualifies when it
    ///   · **carries reference notes** (`NoteTrackAssembly
    ///     .carriesReferenceNotes` — NOT `isSingableVoice`), and
    ///   · **has a track** in the bundle, and
    ///   · **that track has at least one note**.
    public static func offerableParts(tracks: [Part: NoteTrack]) -> [Part] {
        Part.allCases
            .filter { NoteTrackAssembly.carriesReferenceNotes($0) }
            .filter { part in
                guard let track = tracks[part] else { return false }
                return !track.notes.isEmpty
            }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    /// The part the session starts on when the user has not chosen one: the
    /// FIRST offerable part in DISPLAY order. nil when there is nothing to
    /// sing against (the honest "no reference notes" state).
    public static func defaultPart(tracks: [Part: NoteTrack]) -> Part? {
        offerableParts(tracks: tracks).first
    }

    /// Is this part one the session can be sung against?
    public static func isOfferable(_ part: Part, tracks: [Part: NoteTrack]) -> Bool {
        guard NoteTrackAssembly.carriesReferenceNotes(part) else { return false }
        guard let track = tracks[part] else { return false }
        return !track.notes.isEmpty
    }
}
