// SessionHighway — the LEARNER SESSION'S SCROLLING NOTE HIGHWAY + LIVE PITCH
// TRACE (L-619 — the human's "#10: the graded session does not look like
// Smule or Simply Sing — is that the plan?").
//
// THE GEOMETRY IS **REUSED**, NEVER INVENTED HERE:
//   · TIME on x, PITCH on y, both linear — `PianoRollLayout` (the app's ONE
//     pixels-per-second / cents geometry; UX §3.2/§3.3 — the same struct the
//     per-part piano roll draws with), plus the TUNER'S tokens: 90 px/s and
//     the playhead at 30% of the width. ONE geometry in the app.
//   · THE LIVE TRACE'S STATES are `RibbonMapper`'s — the SAME decisions the
//     tuner makes (in tune / flat / sharp / unvoiced + the low-confidence
//     flag), so a singer sees the same colors in the session and in the
//     tuner. One mapping, not two.
//   · THE PER-NOTE VERDICTS are `SessionFeedback.marker` — the same hit /
//     miss / silent classes the markers row and the results heatmap use.
//   · THE SCROLL RULE is the tuner's own: the playhead is FIXED and the
//     notes scroll under it (the history is behind, the look-ahead ahead).
//
// THE AXES (C-20 — ONE map, never a second one):
//   · the reference notes are drawn at their TRANSFORMED times
//     (`environment.transformedSpan`) and their TRANSFORMED pitch
//     (`environment.referenceCents`) — the view axis the transport plays and
//     the pitch the grader grades against;
//   · a live frame is drawn at `environment.referenceTime(forLiveT:)` — the
//     latency-corrected view time. That is EXACTLY the comparison the grader
//     makes (SessionGrader), so what the singer sees on the highway is what
//     is graded: a note the singer missed stays visibly missed, and the
//     singer's line is drawn where the sound actually came from.
//
// THE HONESTY (AGENTS §11):
//   · an unvoiced frame is a GAP in the line, never an interpolated pitch —
//     the trace never invents a pitch the singer did not produce;
//   · a note the singer never touched stays an empty (hollow) bar, and a
//     note sung out of tolerance stays a miss-coloured bar;
//   · the highway is a VIEW over what the grader already produces — no new
//     grading math, no second scorer, no contract change.

import Foundation
import EngineCore

/// The session's scrolling note highway + live pitch trace (L-619).
public enum SessionHighway {

    // MARK: - The tokens (the tuner's, UX §3.2 — ONE pixels-per-second)

    /// Pixels per second — the tuner's token (`TunerRibbonView.pps`).
    public static let pixelsPerSecond: Double = 90

    /// Where the playhead sits across the width — the tuner's anchor
    /// (`TunerRibbonView.playheadFraction`): 30% ⇒ the singer sees what is
    /// coming (the look-ahead) and what they just sang (the trail).
    public static let playheadFraction: Double = 0.3

    /// How much of the sung trail stays on screen behind the playhead.
    public static let traceTrailSeconds: Double = 8.0

    /// The pitch margin above/below the reference's range (so a singer
    /// outside the reference is still visible — never silently clipped).
    public static let centsMargin: Double = 1200

    /// The smallest pitch span the highway ever shows (two octaves).
    public static let minimumCentsSpan: Double = 2400

    // MARK: - The data the view draws

    /// One point of the live pitch trace.
    public struct TracePoint: Identifiable, Equatable, Sendable {
        /// Monotonic identity (the trace is a rolling buffer).
        public let id: Int
        /// The frame's VIEW time (latency-corrected — the axis the reference
        /// bars are drawn on).
        public let t: Double
        /// The sung pitch in absolute cents; nil = UNVOICED (a gap in the
        /// line — never an interpolated pitch).
        public let cents: Double?
        /// The ribbon state (the tuner's states — one mapping).
        public let state: RibbonState
        /// Low confidence (UX §3.7: dim + dashed).
        public let lowConfidence: Bool

        public init(id: Int, t: Double, cents: Double?, state: RibbonState, lowConfidence: Bool) {
            self.id = id
            self.t = t
            self.cents = cents
            self.state = state
            self.lowConfidence = lowConfidence
        }
    }

    /// One reference note as the highway draws it.
    public struct HighwayNote: Identifiable, Equatable, Sendable {
        /// The note's index in the track (the identity the markers use).
        public let id: Int
        /// The note's transformed START (view axis).
        public let start_s: Double
        /// The note's transformed END (view axis).
        public let end_s: Double
        /// The transformed MIDI (the key shift moves the reference, C-20 §1).
        public let midi: Int
        /// The note's own deviation (C-2.3 `cents_ref`).
        public let centsRef: Double
        /// The confidence of the note (C-2.3).
        public let confidence: Double
        /// The reference pitch the grader grades against (C-20 §3 + D-22:
        /// `midi'·100 + cents_ref + tuningCents`).
        public let absoluteCents: Double
        /// The live verdict (nil = the note's window has not closed yet).
        public let marker: SessionFeedback.Marker?

        public init(id: Int, start_s: Double, end_s: Double, midi: Int, centsRef: Double,
                    confidence: Double, absoluteCents: Double,
                    marker: SessionFeedback.Marker?) {
            self.id = id
            self.start_s = start_s
            self.end_s = end_s
            self.midi = midi
            self.centsRef = centsRef
            self.confidence = confidence
            self.absoluteCents = absoluteCents
            self.marker = marker
        }

        /// The reference's cents offset from equal temperament, INCLUDING the
        /// recording's tuning offset — the `RibbonReference` the trace is
        /// decided against (so the singer's deviation is measured against the
        /// same pitch the grader uses).
        public var referenceCentsRef: Double {
            absoluteCents - Double(midi) * 100
        }

        /// The note's pitch label ("C4") — the same spelling PitchMath owns.
        public var pitchLabel: String {
            PitchMath.noteName(forMidi: midi)
        }
    }

    // MARK: - The reference notes (the bars)

    /// The reference notes on the VIEW axis, with their live verdicts.
    ///
    /// The times are the transformed spans (the axis the transport plays and
    /// the axis the grader compares against) and the pitches are the
    /// transformed reference pitches (C-20 §1/§3). The verdicts come from the
    /// session's own markers (`SessionFeedback.marker`) — one scorer.
    public static func notes(reference: NoteTrack,
                             environment: SessionEnvironment,
                             markers: [Int: SessionFeedback.Marker]) -> [HighwayNote] {
        reference.notes.enumerated().map { index, note in
            let span = environment.transformedSpan(start_s: note.start_s, end_s: note.end_s)
            return HighwayNote(
                id: index,
                start_s: span.start,
                end_s: span.end,
                midi: environment.transformedMidi(note.midi),
                centsRef: Double(note.cents_ref),
                confidence: note.confidence,
                absoluteCents: environment.referenceCents(midi: note.midi, cents_ref: note.cents_ref),
                marker: markers[index])
        }
    }

    // MARK: - The trace (the live pitch)

    /// The sung pitch in absolute cents — nil when the frame carries no pitch.
    ///
    /// The trace is drawn in RAW pitch space (what the microphone heard), so
    /// it lines up with the reference bar when the singer reproduces the
    /// recording faithfully (a sharp recording is a sharp singer — the
    /// recording's tuning offset is IN the reference bar, C-20 §3).
    public static func sungCents(for frame: PitchFrame) -> Double? {
        guard frame.hz > 0, let nearest = PitchMath.midiNearest(forHz: frame.hz) else { return nil }
        return Double(nearest) * 100 + PitchMath.centsRef(hz: frame.hz, midi: nearest)
    }

    /// The playhead's position: the frame's VIEW time (the transport's now).
    ///
    /// The playhead is NOT latency-corrected: the reference is playing NOW;
    /// the singer's sound at `t − latency` was sung a moment ago, and the
    /// trace is drawn there (that is the grader's comparison, visualized).
    public static func playheadTime(for frame: PitchFrame) -> Double {
        frame.t
    }

    /// One trace point for a live frame — the tuner's decision (`RibbonMapper`)
    /// on the session's axes.
    ///
    /// - The reference is the note active at the frame's (latency-corrected)
    ///   view time; in a GAP there is no reference and the mapper falls back
    ///   to the nearest semitone (the standalone-tuner semantics — honest:
    ///   nobody is grading a rest).
    /// - A frame below the breath gate (C-19) is NOT sung ⇒ the line breaks.
    /// - An unvoiced frame is a GAP, never an interpolated pitch.
    public static func tracePoint(id: Int,
                                  frame: PitchFrame,
                                  notes: [HighwayNote],
                                  environment: SessionEnvironment,
                                  config: GradingConfig) -> TracePoint {
        let t = environment.referenceTime(forLiveT: frame.t)
        let active = notes.first { $0.start_s - 1e-9 <= t && t < $0.end_s - 1e-9 }
        let reference = active.map {
            RibbonReference(midi: $0.midi, centsRef: $0.referenceCentsRef)
        }
        let reading = RibbonMapper.reading(frame: frame,
                                           reference: reference,
                                           tolerance: Double(config.toleranceCents),
                                           octaveEquivalence: config.octaveEquivalence)
        let sung = frame.hz > 0 && frame.loudness_db >= config.breathGate_db
        guard sung, reading.state != .unvoiced else {
            return TracePoint(id: id, t: t, cents: nil, state: .unvoiced, lowConfidence: false)
        }
        return TracePoint(id: id, t: t, cents: sungCents(for: frame),
                          state: reading.state, lowConfidence: reading.lowConfidence)
    }

    // MARK: - The scroll + the vertical window (the geometry)

    /// The pitch window the highway shows: the reference's range plus a
    /// margin, and never less than two octaves. An empty reference ⇒ a
    /// neutral two-octave window (the canvas is never blank).
    public static func visibleCentsRange(notes: [HighwayNote]) -> ClosedRange<Double> {
        guard !notes.isEmpty else { return 3600...6000 }
        let low = (notes.map(\.absoluteCents).min() ?? 3600) - centsMargin
        let high = (notes.map { $0.absoluteCents + 100 }.max() ?? 6000) + centsMargin
        let span = high - low
        guard span < minimumCentsSpan else { return low...high }
        let mid = (low + high) / 2
        return (mid - minimumCentsSpan / 2)...(mid + minimumCentsSpan / 2)
    }

    /// The highway's layout — the app's ONE geometry struct (`PianoRollLayout`),
    /// built with the tuner's tokens: the playhead is fixed at 30% and the
    /// notes scroll under it.
    public static func layout(playheadT: Double,
                              viewportWidth: Double,
                              viewportHeight: Double,
                              centsRange: ClosedRange<Double>) -> PianoRollLayout {
        let spanCents = max(centsRange.upperBound - centsRange.lowerBound, 1)
        let pixelsPerSemitone = max(viewportHeight / (spanCents / 100), 1)
        let scrollSeconds = playheadT - (viewportWidth * playheadFraction) / pixelsPerSecond
        return PianoRollLayout(pixelsPerSecond: pixelsPerSecond,
                                pixelsPerSemitone: pixelsPerSemitone,
                                scrollSeconds: scrollSeconds,
                                topCents: centsRange.upperBound,
                                viewportWidth: viewportWidth,
                                viewportHeight: viewportHeight)
    }
}
