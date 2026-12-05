import Foundation

// L-620 · The per-voice SPLIT — what the import did with the voices, and how
// it says so.
//
// THE HUMAN'S WORDS (2026-12-03): "… is not being seperated based on the
// voice e.g T1". A per-voice import turns the ONE mixed vocal track into the
// voice set the USER chose (D-63 §3 — a choice, never a detection): each
// voice gets its own note track (P-302 → P-303, the assignment) and its own
// STEM (`PitchTrackedIsolation` — a best-effort separation with audible
// bleed, D-63 §4).
//
// THE SHAPE: when the split runs, the bundle's voice lanes ARE the voice set
// (T1 / T2 / (Baritenor) / Baritone / Bass), each with `stems/<PART>.m4a` and
// `notes/<PART>.json`; the single VOCALS lane is gone and INSTRUMENTAL is
// untouched. Nothing in `song.json` says HOW the stems were made — no
// contract field is added: the contract already sanctions voice parts in
// `parts[]` (C-2.1), V3 wants voice stems mono, V15 ties INSTRUMENTAL to
// `hasInstrumental`, and no rule asks for a VOCALS part. So a bundle that
// carries voice parts WAS split by this path, and the app DERIVES the label
// from `parts[]`.
//
// THE FALLBACK IS A SHAPE, NOT A FAILURE: when the split cannot run (no
// posterior on this device, no notes found) the import publishes today's
// VOCALS shape and REPORTS why — the done screen says so. A cancelled import
// is never a fallback.
//
// THESE TYPES ARE NOT PERSISTED: they live for the import's duration and are
// shown once. What the bundle carries is the contract's.

/// The model's multi-f0 posterior over the mixed vocal stem (P-302): the
/// per-voice note tracks are assigned from it (P-303).
public struct VoicePosterior: Equatable, Sendable {
    /// Frame-major, `frameCount` rows of 88 bins (bin 0 = MIDI 21) — the
    /// layout the basic-pitch bridge returns.
    public var salience: [Double]
    public var frameCount: Int

    public init(salience: [Double], frameCount: Int) {
        self.salience = salience
        self.frameCount = frameCount
    }

    /// True when the posterior can be read: at least one frame, every frame's
    /// bins present, and no value that is not a number.
    ///
    /// A posterior with MORE values than `frameCount × 88` is still readable
    /// (the extra rows are ignored, exactly as `PitchSalienceTable` does);
    /// one with FEWER would be read as frames that fall silent mid-song —
    /// that is not a posterior, it is a truncated one.
    public var isValid: Bool {
        guard frameCount > 0, salience.count >= frameCount * PitchSalienceTable.binCount else {
            return false
        }
        return salience.allSatisfy(\.isFinite)
    }

    /// What is wrong with a posterior that is not valid — one sentence, for
    /// the done screen.
    public var invalidDescription: String {
        if frameCount <= 0 { return "the model returned no frames" }
        if salience.count < frameCount * PitchSalienceTable.binCount {
            return "the model returned \(frameCount) frame(s) but only \(salience.count) value(s)"
        }
        return "the model returned \(frameCount) frame(s) and \(salience.count) value(s), one of them not a number"
    }
}

/// Why a requested per-voice split did not run.
public enum VoiceSplitUnavailableReason: Equatable, Sendable {
    /// The separator staged no vocal stem to split.
    case noVocalStem
    /// No posterior came back: the model's weights are not on this device,
    /// or the model returned nothing it can stand behind.
    case noPosterior
    /// The posterior holds no note for any voice of the chosen set — there is
    /// nothing to split the audio by.
    case noNotesFound
    /// The posterior seam failed. Its own message is carried.
    case posteriorFailed(String)
    /// The isolation itself failed. Its own message is carried.
    case splitFailed(String)
}

/// What a run split produced — the facts the done screen reports.
public struct VoiceSplitSummary: Equatable, Sendable {
    /// The voice set the user chose.
    public var voiceSet: VoiceSetPreset
    /// The set's parts, in the contract's display order.
    public var parts: [Part]
    /// How many notes each voice was given (0 ⇒ the voice never sang —
    /// stated, never padded).
    public var noteCounts: [Part: Int]
    /// How many of each voice's notes are a UNISON — the same pitch as
    /// ANOTHER voice's note in the same phrase (D-41 §3; both voices' notes
    /// carry the flag). The assignment lets a unison FILL A GAP: a voice set
    /// with more parts than the song has voices gives the extra part a
    /// doubled note rather than an empty lane — and both lanes then carry
    /// that voice's audio halved. A lane whose notes are all unisons is a
    /// doubled lane; the done screen says so instead of leaving the human to
    /// discover it by ear.
    public var unisonNoteCounts: [Part: Int]
    /// The mean assignment confidence of each voice's notes (D-41 §1).
    public var meanConfidence: [Part: Double]
    /// The engine that made the stems (`PitchTrackedIsolation.version`).
    public var isolationVersion: String

    public init(voiceSet: VoiceSetPreset,
                parts: [Part],
                noteCounts: [Part: Int],
                unisonNoteCounts: [Part: Int],
                meanConfidence: [Part: Double],
                isolationVersion: String) {
        self.voiceSet = voiceSet
        self.parts = parts
        self.noteCounts = noteCounts
        self.unisonNoteCounts = unisonNoteCounts
        self.meanConfidence = meanConfidence
        self.isolationVersion = isolationVersion
    }
}

/// What the import did with the voices.
public enum VoiceSplitOutcome: Equatable, Sendable {
    /// The user chose the mixed set — the one vocal track, as before L-620.
    case notRequested
    /// The voices were split: the bundle carries one lane per voice.
    case split(VoiceSplitSummary)
    /// A per-voice set was chosen and the split could not run — the bundle is
    /// the mixed shape, and the reason is said.
    case unavailable(VoiceSplitUnavailableReason)

    /// The summary, when the split ran.
    public var summary: VoiceSplitSummary? {
        if case .split(let summary) = self { return summary }
        return nil
    }

    /// The reason, when a requested split did not run.
    public var unavailableReason: VoiceSplitUnavailableReason? {
        if case .unavailable(let reason) = self { return reason }
        return nil
    }
}
