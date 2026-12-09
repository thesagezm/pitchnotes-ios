import Foundation
import EngineCore

// L-620 · What the import SAYS about the per-voice split.
//
// THE HUMAN'S WORDS (2026-12-03): "everything is being taken as vocals and is
// not being seperated based on the voice e.g T1". The split now runs (the
// engine side: `PitchTrackedIsolation` + the orchestrator's stage 3a). This
// file is the WORDS on the other side of it.
//
// THE HONESTY RULE (D-12, and D-63 §4 in particular):
//
//   · the split is a BEST-EFFORT separation — other voices BLEED THROUGH.
//     It is never "an isolated voice", never "clean", never "perfect";
//   · the app says WHICH voices were assigned and HOW MANY notes each got;
//   · a voice set with MORE parts than the song has voices gives the extra
//     part a unison-flagged DOUBLED note (P-303/D-41 §3) — both lanes then
//     carry that voice halved, and the done screen NAMES the doubled lane
//     instead of leaving the human to discover it by ear;
//   · when the split could not run, the bundle is the MIXED shape and the
//     reason is said. A CANCELLED import is never a fallback.
//
// THE DERIVED LABEL (C-2.1 frozen): nothing in `song.json` says how the
// stems were made. A bundle that carries a voice part WAS split by this
// path — EXCEPT the mock engine's bundle, which carries five voice parts as
// a DEMO. So `isSplit` is derived from `parts[]` + the engine's version
// name (D-12 in BOTH directions: a demo never looks like a split, and a
// split never looks like a demo).

/// The copy for the per-voice split: the picker, the done screen's report,
/// and the mixer's lane footer.
public enum ImportVoiceSplitCopy {

    // MARK: - The picker

    /// The picker's label — it says what the human gets, not what the engine
    /// does.
    public static let pickerTitle = "Voice parts"

    /// The one-line explanation under the picker (the voice set's own words:
    /// the engine NEVER guesses a voicing from the mix — D-63 §3).
    public static func explanation(for voiceSet: VoiceSetPreset) -> String {
        voiceSet.explanation
    }

    // MARK: - The done screen's report

    /// The lines the done screen shows for this import.
    ///
    /// The MIXED set says NOTHING (there was no split to report — silence is
    /// the honest answer, not "0 voices split").
    public static func report(for outcome: VoiceSplitOutcome) -> [String] {
        switch outcome {
        case .notRequested:
            return []
        case .split(let summary):
            var lines = [assignedLine(summary), caveatLine]
            let doubled = doubledLanes(summary)
            if !doubled.isEmpty {
                lines.append(doubledLine(doubled))
            }
            return lines
        case .unavailable(let reason):
            return [unavailableLine(reason)]
        }
    }

    /// The assignment line: which voices were assigned, and how many notes
    /// each got.
    ///
    /// "Voices split: assigned T1, T2, BARITONE, BASS — 34/12/51/40 notes."
    ///
    /// The names are the parts' RAW VALUES in the summary's order (the
    /// contract's raw values are stable forever — C-1) and the counts are
    /// the `noteCounts` in the same order. A voice that never sang reads
    /// `0` — its absence is stated, never padded.
    public static func assignedLine(_ summary: VoiceSplitSummary) -> String {
        let names = summary.parts.map(\.rawValue).joined(separator: ", ")
        let counts = summary.parts
            .map { String(summary.noteCounts[$0] ?? 0) }
            .joined(separator: "/")
        return "Voices split: assigned \(names) — \(counts) notes."
    }

    /// The caveat that follows every split — the one sentence that says what
    /// the human is actually listening to.
    public static let caveatLine = "Each voice has its own track and its own notes. The split is a best guess — check it on the piano roll. Other voices may bleed through."

    // MARK: - The doubled lane

    /// The lanes whose EVERY note is a unison — the same pitch as another
    /// voice's note in the same phrase (D-41 §3).
    ///
    /// A voice set with more parts than the song has voices does NOT give
    /// the extra part an empty lane: the assignment lets a unison FILL A
    /// GAP, so the extra part gets a unison-flagged doubled note and BOTH
    /// lanes carry that voice halved. A lane whose notes are ALL unisons is
    /// a doubled lane, and the done screen says so instead of leaving the
    /// human to discover it by ear.
    public static func doubledLanes(_ summary: VoiceSplitSummary) -> [Part] {
        summary.parts.filter { part in
            let count = summary.noteCounts[part] ?? 0
            guard count > 0 else { return false }
            return (summary.unisonNoteCounts[part] ?? 0) == count
        }
    }

    /// The line that names the doubled lane(s).
    ///
    /// "T1 and T2 carry the same notes — a doubled voice. This song may have
    /// fewer voices than the set you chose; pick a smaller set and import
    /// again if that is wrong."
    public static func doubledLine(_ lanes: [Part]) -> String {
        let names = lanes.map(\.rawValue)
        guard let first = names.first else { return "" }
        let subject: String
        let verb: String
        switch names.count {
        case 1:
            subject = first
            verb = "carries"
        case 2:
            subject = "\(first) and \(names[1])"
            verb = "carry"
        default:
            subject = "\(names.dropLast().joined(separator: ", ")) and \(names[names.count - 1])"
            verb = "carry"
        }
        return "\(subject) \(verb) the same notes — a doubled voice. This song may have fewer voices than the set you chose; pick a smaller set and import again if that is wrong."
    }

    // MARK: - The fallback

    /// The line that says the split did NOT run, and why, and what the
    /// bundle therefore holds.
    public static func unavailableLine(_ reason: VoiceSplitUnavailableReason) -> String {
        return "The voices were not split — \(why(reason)). The song has one mixed vocal track."
    }

    /// The reason in words — one clause, never a code.
    private static func why(_ reason: VoiceSplitUnavailableReason) -> String {
        switch reason {
        case .noVocalStem:
            return "there is no vocal track to split"
        case .noPosterior:
            return "the note-reading model (basic-pitch) is not on this device (Settings → Models)"
        case .noNotesFound:
            return "no notes were found in the vocal track"
        case .posteriorFailed(let message):
            return "reading the voices failed (\(message))"
        case .splitFailed(let message):
            return "splitting the audio failed (\(message))"
        }
    }

    // MARK: - The derived label (C-2.1 frozen — no contract field)

    /// True when this bundle WAS split by the per-voice path.
    ///
    /// The bundle carries a voice part (the contract already sanctions voice
    /// parts in `parts[]`) AND it was NOT made by the mock engine — the
    /// mock's five voice parts are a DEMO, not a split (D-12 in BOTH
    /// directions: a demo never looks like a split, and a split never looks
    /// like a demo).
    public static func isSplit(parts: [Part], engineVersion: String) -> Bool {
        guard engineVersion != MockEngine.engineVersion else { return false }
        return parts.contains { $0.isSingableVoice }
    }

    /// The mixer's footer for a split bundle — one line, above the mixer's
    /// standing honesty text. `nil` for a bundle that was not split (the
    /// mixer says nothing about a split it does not have).
    public static func laneFooter(parts: [Part], engineVersion: String) -> String? {
        guard isSplit(parts: parts, engineVersion: engineVersion) else { return nil }
        return laneFooterForSplit
    }

    /// The footer's text.
    public static let laneFooterForSplit = "This song's voices were split by pitch. Each voice lane is a best-effort separation — other voices may bleed through, and where a voice has no notes its lane is near-silent. Check the notes on the piano roll before you trust a lane."
}
