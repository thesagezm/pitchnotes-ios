import Foundation

// L-620 · The PER-VOICE note tracks — the wiring of P-302's salience and
// P-303's assignment into the import path.
//
// THE HUMAN'S WORDS (2026-12-03): "for the track i import cause everything is
// being taken as vocals and is not being seperated based on the voice e.g T1".
//
// THE GAP THIS FILE CLOSES: the basic-pitch bridge has ALWAYS returned the
// model's MULTI-F0 POSTERIOR (the per-frame pitch bins — "four voices sing
// here, here are their four pitches"), and P-303's voice assignment has
// ALWAYS been able to turn that posterior into per-part note tracks. But the
// import path only ever read the bridge's DECODED note events (one flat list
// of pitches) and wrote ONE track — the mixed vocal track. So every imported
// song was "VOCALS" and no voice (T1, T2, …) ever existed.
//
// WHAT THIS FILE IS: the PURE bridge between the two. It takes the posterior
// and the user's voice-set choice and returns the contract's per-part note
// tracks. No audio, no models, no UI — Foundation only, so the sibling ports
// reuse it unchanged (AGENTS §1's portability rail).
//
// THE HONESTY:
//   · the assignment is HEURISTIC (P-303's beam search over the posterior);
//     its measured part accuracy on the committed SATB fixtures is 0.989–1.000
//     (Docs/BENCHMARKS.md §5.3) — good, and NOT a guarantee on a real song;
//   · a part with no notes is NOT a failure — the singer may simply not sing
//     on that pass; the track is written with its absence, never padded;
//   · the voice SET is the USER's call (a barbershop quartet is four voices,
//     a quintet five, and a mixed chorus is not four voices at all) — the
//     engine never guesses the voicing from the audio.
//
// PORTABILITY: Foundation-only, no ONNX / C++ / AVFoundation.

/// The voice set of an imported song — the user's choice, never a guess.
///
/// WHY A CHOICE AND NOT A DETECTION: the number of voices cannot be read off
/// a mix reliably (a unison looks like one voice, a five-part stack on one
/// pitch looks like one voice), and the WRONG choice produces a wrong
/// reference — a "T1" that is really the bass is worse than no T1 at all. So
/// the human says what the song is, and the assignment fits the voices to it.
public enum VoiceSetPreset: String, CaseIterable, Codable, Equatable, Sendable {

    /// ONE mixed vocal track — the M2/M3 shape (no per-voice split).
    case mixed

    /// A barbershop QUARTET: tenor 1, tenor 2, baritone, bass.
    case barbershopQuartet

    /// A barbershop QUINTET: tenor 1, tenor 2, baritenor, baritone, bass.
    case barbershopQuintet

    /// The parts this voice set assigns, in the CONTRACT's display order
    /// (C-1 `sortOrder`).
    public var parts: [Part] {
        switch self {
        case .mixed:
            return [.vocals]
        case .barbershopQuartet:
            return [.t1, .t2, .baritone, .bass]
        case .barbershopQuintet:
            return [.t1, .t2, .baritenor, .baritone, .bass]
        }
    }

    /// True when this voice set asks for PER-VOICE tracks (the mixed set is
    /// the one-part shape and runs the old path).
    public var isPerVoice: Bool { self != .mixed }

    /// The picker's label — it says what the human gets, not what the engine
    /// does.
    public var displayName: String {
        switch self {
        case .mixed:
            return "Mixed vocals (one track)"
        case .barbershopQuartet:
            return "Barbershop quartet (T1, T2, Baritone, Bass)"
        case .barbershopQuintet:
            return "Barbershop quintet (T1, T2, Baritenor, Baritone, Bass)"
        }
    }

    /// The one-line explanation under the picker.
    public var explanation: String {
        switch self {
        case .mixed:
            return "One vocal track — every voice stays together. Nothing is assigned to T1 or T2."
        case .barbershopQuartet, .barbershopQuintet:
            return "The app reads the four (five) voices apart and gives each its own notes and its own track. The split is a best guess — check it on the piano roll and correct it if it is wrong."
        }
    }
}

/// The PURE rules of the per-voice note tracks.
public enum VoiceTrackAssembly {

    /// The per-part note tracks for a voice set.
    ///
    /// - Parameters:
    ///   - salience: the model's posterior, frame-major (`frameCount` rows of
    ///     88 bins), exactly as the bridge returns it.
    ///   - frameCount: the number of frames in the posterior.
    ///   - parts: the parts to assign (the voice set's parts).
    ///   - duration: the audio's duration — the phrase grid's length.
    /// - Returns: one contract NoteTrack per part. A part with no assigned
    ///   notes is STILL returned (an empty track — the absence is visible,
    ///   never silently dropped).
    public static func tracks(salience: [Double],
                              frameCount: Int,
                              parts: [Part],
                              duration: Double,
                              options: VoiceAssignmentOptions = .default,
                              peakOptions: SaliencePeakOptions = .default,
                              engineVersion: String = VoiceAssignmentEngine.version) -> [Part: NoteTrack] {
        guard frameCount > 0, !parts.isEmpty, !salience.isEmpty else { return [:] }
        let table = PitchSalienceTable(flat: salience, frameCount: frameCount)
        let assignment = VoiceAssignmentEngine.assign(table: table,
                                                      parts: parts,
                                                      options: options,
                                                      peakOptions: peakOptions,
                                                      engineVersion: engineVersion)
        let spans = PhraseSpan.fixedGrid(duration: duration)
        var tracks = VoiceAssignmentEngine.buildTracks(from: assignment,
                                                       spans: spans)
        // EVERY asked-for part gets a track — an empty one when the voice
        // never sang (the absence is data: "this voice is silent here").
        for part in parts where tracks[part] == nil {
            tracks[part] = NoteTrackV11Builder.build(part: part,
                                                     notes: [],
                                                     spans: spans,
                                                     engineVersion: engineVersion)
        }
        return tracks
    }

    /// The mean note confidence of a track — the manifest's `noteConfidence`
    /// for that part (the same rule the mixed path uses).
    public static func meanConfidence(of track: NoteTrack) -> Double {
        guard !track.notes.isEmpty else { return 0 }
        return track.notes.reduce(0.0) { $0 + $1.confidence } / Double(track.notes.count)
    }
}
