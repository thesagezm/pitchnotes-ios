import XCTest
@testable import PitchLogic
import EngineCore

// SessionHighwayTests (L-619) — the PURE rules of the session's scrolling
// note highway + live pitch trace.
//
// WHAT IS PINNED HERE (the rules the UI must not re-derive):
//   · the reference notes are drawn on the TRANSFORMED view axis (the same
//     axis the grader compares and the transport plays);
//   · the live trace is decided by the TUNER'S mapper (`RibbonMapper`) —
//     one mapping, not two;
//   · an unvoiced frame is a GAP (never an interpolated pitch), and a frame
//     below the breath gate (C-19) is not sung;
//   · the playhead is the frame's view time; the trace sits at the
//     latency-corrected time (the grader's comparison, visualized);
//   · the scroll keeps the playhead at the tuner's 30% anchor;
//   · the pitch window never clips the reference and is never empty.

final class SessionHighwayTests: XCTestCase {

    // MARK: - Fixtures

    private func track() -> NoteTrack {
        NoteTrack(part: .bass, notes: [
            Note(start_s: 1.0, end_s: 2.0, midi: 48, cents_ref: 0, confidence: 0.9),
            Note(start_s: 2.5, end_s: 3.5, midi: 50, cents_ref: 10, confidence: 0.9)
        ])
    }

    private func config(tolerance: Int = 50, breathGate: Double = -60) -> GradingConfig {
        var config = GradingConfig()
        config.toleranceCents = tolerance
        config.octaveEquivalence = false
        config.breathGate_db = breathGate
        return config
    }

    private func frame(t: Double, hz: Double, confidence: Double = 0.9,
                       loudness: Double = -20) -> PitchFrame {
        PitchFrame(t: t, hz: hz, confidence: confidence, loudness_db: loudness)
    }

    // MARK: - The reference notes (the bars)

    func testNotesUseTheTransformedViewAxis() {
        let environment = SessionEnvironment(latencyOffset_ms: 0, tuningCents: 0,
                                             transpositionSemitones: 0, tempoScale: 1.0)
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        XCTAssertEqual(notes.count, 2)
        XCTAssertEqual(notes[0].start_s, 1.0, accuracy: 1e-9)
        XCTAssertEqual(notes[0].end_s, 2.0, accuracy: 1e-9)
        XCTAssertEqual(notes[1].start_s, 2.5, accuracy: 1e-9)
    }

    func testNotesCarryTheTransposedReferencePitch() {
        // C-20 §1: the key shift moves the reference; the grader grades
        // against the SHIFTED pitch — the highway must draw that pitch.
        let environment = SessionEnvironment(tuningCents: 0, transpositionSemitones: 2)
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        XCTAssertEqual(notes[0].midi, 50)
        XCTAssertEqual(notes[0].absoluteCents, 5000, accuracy: 1e-9)
    }

    func testNotesCarryTheTuningOffsetInTheReferencePitch() {
        // D-22: the recording's tuning offset moves the REFERENCE, never the
        // audio — so the bar (and the reference the trace is judged against)
        // moves with it.
        let environment = SessionEnvironment(tuningCents: 32)
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        XCTAssertEqual(notes[0].absoluteCents, 4832, accuracy: 1e-9)
        XCTAssertEqual(notes[0].referenceCentsRef, 32, accuracy: 1e-9)
    }

    func testNotesCarryTheLiveVerdict() {
        let environment = SessionEnvironment()
        let markers: [Int: SessionFeedback.Marker] = [0: .hit(centerCents: 3), 1: .silent]
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: markers)
        XCTAssertEqual(notes[0].marker, .hit(centerCents: 3))
        XCTAssertEqual(notes[1].marker, .silent)
    }

    func testTempoScaleMovesTheNotesOnTheViewAxis() {
        // C-20 §1: t' = t / tempoScale — the view axis the transport plays.
        let environment = SessionEnvironment(tempoScale: 2.0)
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        XCTAssertEqual(notes[0].start_s, 0.5, accuracy: 1e-9)
        XCTAssertEqual(notes[0].end_s, 1.0, accuracy: 1e-9)
    }

    // MARK: - The trace (the live pitch)

    func testTracePointIsInTuneWhenTheSingerMatchesTheReference() {
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        // C3 (midi 48) at t = 1.5 s — inside the first note.
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: PitchMath.hz(forMidi: 48)),
                                              notes: notes, environment: environment,
                                              config: config())
        XCTAssertEqual(point.state, .inTune)
        XCTAssertNotNil(point.cents)
        XCTAssertEqual(point.cents ?? 0, 4800, accuracy: 1.0)
    }

    func testTracePointIsFlatWhenTheSingerIsFlat() {
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let flatHz = PitchMath.hz(forMidi: 48) * pow(2.0, -30.0 / 1200.0)
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: flatHz),
                                              notes: notes, environment: environment,
                                              config: config(tolerance: 10))
        XCTAssertEqual(point.state, .flat)
    }

    func testTracePointIsSharpWhenTheSingerIsSharp() {
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let sharpHz = PitchMath.hz(forMidi: 48) * pow(2.0, 30.0 / 1200.0)
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: sharpHz),
                                              notes: notes, environment: environment,
                                              config: config(tolerance: 10))
        XCTAssertEqual(point.state, .sharp)
    }

    func testTheToleranceDecidesInTune() {
        // ±30¢ against a ±50¢ tolerance is IN TUNE (the C-19 default) — the
        // trace's states are the tolerance's decision, not a second one.
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let flatHz = PitchMath.hz(forMidi: 48) * pow(2.0, -30.0 / 1200.0)
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: flatHz),
                                              notes: notes, environment: environment,
                                              config: config(tolerance: 50))
        XCTAssertEqual(point.state, .inTune)
    }

    func testUnvoicedFrameIsAGapNeverAnInterpolatedPitch() {
        // THE HONESTY RULE: a silent frame leaves a GAP. It never invents a
        // pitch — a missed note must stay visibly missed.
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: 0, confidence: 0.0),
                                              notes: notes, environment: environment,
                                              config: config())
        XCTAssertNil(point.cents)
        XCTAssertEqual(point.state, .unvoiced)
    }

    func testFrameBelowTheBreathGateIsNotSung() {
        // C-19: below the breath gate there is no voice — the line breaks
        // even when the pitch tracker reports a pitch.
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: PitchMath.hz(forMidi: 48),
                                                           loudness: -80),
                                              notes: notes, environment: environment,
                                              config: config(breathGate: -60))
        XCTAssertNil(point.cents)
        XCTAssertEqual(point.state, .unvoiced)
    }

    func testLowConfidenceIsFlaggedForTheDashedTrace() {
        // UX §3.7: 0.5 ≤ confidence < 0.75 ⇒ dim + dashed (the render flag).
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: PitchMath.hz(forMidi: 48),
                                                           confidence: 0.6),
                                              notes: notes, environment: environment,
                                              config: config())
        XCTAssertTrue(point.lowConfidence)
        XCTAssertEqual(point.state, .inTune)
    }

    func testTraceIsJudgedAgainstTheTunedReference() {
        // D-22: a singer who faithfully reproduces a +32¢ recording is
        // IN TUNE — the reference carries the offset, the audio does not move.
        let environment = SessionEnvironment(tuningCents: 32)
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let sung = PitchMath.hz(forMidi: 48) * pow(2.0, 32.0 / 1200.0)
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: sung),
                                              notes: notes, environment: environment,
                                              config: config())
        XCTAssertEqual(point.state, .inTune)
    }

    func testTraceSitsAtTheLatencyCorrectedTime() {
        // C-20 §4: the live path is LATE by the latency offset ⇒ the sound
        // in a frame captured at t was sung at t − offset. The trace is
        // drawn there — the grader's comparison, visualized.
        let environment = SessionEnvironment(latencyOffset_ms: 50)
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 1.5, hz: PitchMath.hz(forMidi: 48)),
                                              notes: notes, environment: environment,
                                              config: config())
        XCTAssertEqual(point.t, 1.45, accuracy: 1e-9)
        // …and the playhead stays at the frame's own time (the reference is
        // playing NOW).
        XCTAssertEqual(SessionHighway.playheadTime(for: frame(t: 1.5, hz: 440)), 1.5, accuracy: 1e-9)
    }

    func testTraceInAGapUsesTheNearestSemitoneReference() {
        // In a rest there is no reference note — nobody is graded on a rest;
        // the mapper falls back to the nearest semitone (the tuner's rule).
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let point = SessionHighway.tracePoint(id: 0,
                                              frame: frame(t: 2.25, hz: PitchMath.hz(forMidi: 48)),
                                              notes: notes, environment: environment,
                                              config: config())
        XCTAssertNotNil(point.cents)
        XCTAssertEqual(point.state, .inTune)
    }

    // MARK: - The scroll + the pitch window

    func testScrollKeepsThePlayheadAtTheTunerAnchor() {
        // UX §3.2 — the tuner's own rule: the playhead is FIXED at 30% of
        // the width and the notes scroll under it.
        let layout = SessionHighway.layout(playheadT: 10.0,
                                           viewportWidth: 300,
                                           viewportHeight: 200,
                                           centsRange: 3600.0...6000.0)
        let expectedScroll = 10.0 - (300 * SessionHighway.playheadFraction) / SessionHighway.pixelsPerSecond
        XCTAssertEqual(layout.scrollSeconds, expectedScroll, accuracy: 1e-9)
        // The playhead's own x is the 30% anchor.
        let playheadX = layout.x(forTime: 10.0)
        XCTAssertEqual(playheadX, 300 * SessionHighway.playheadFraction, accuracy: 1e-6)
    }

    func testScrollMovesWithThePlayhead() {
        let range = 3600.0...6000.0
        let early = SessionHighway.layout(playheadT: 5, viewportWidth: 300,
                                          viewportHeight: 200, centsRange: range)
        let late = SessionHighway.layout(playheadT: 9, viewportWidth: 300,
                                         viewportHeight: 200, centsRange: range)
        XCTAssertEqual((late.scrollSeconds - early.scrollSeconds), 4, accuracy: 1e-9)
    }

    func testVisibleCentsRangeCoversTheReferenceWithAMargin() {
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let range = SessionHighway.visibleCentsRange(notes: notes)
        XCTAssertLessThanOrEqual(range.lowerBound, 4800)
        XCTAssertGreaterThanOrEqual(range.upperBound, 5100)
        XCTAssertGreaterThan(range.upperBound - range.lowerBound,
                             SessionHighway.minimumCentsSpan)
    }

    func testVisibleCentsRangeIsNeverEmpty() {
        // An empty reference ⇒ a neutral window (the canvas is never blank).
        let range = SessionHighway.visibleCentsRange(notes: [])
        XCTAssertGreaterThan(range.upperBound, range.lowerBound)
    }

    func testVisibleCentsRangeHoldsTheMinimumSpan() {
        let environment = SessionEnvironment()
        let notes = SessionHighway.notes(reference: track(), environment: environment, markers: [:])
        let range = SessionHighway.visibleCentsRange(notes: notes)
        XCTAssertGreaterThanOrEqual(range.upperBound - range.lowerBound,
                                    SessionHighway.minimumCentsSpan)
    }
}
