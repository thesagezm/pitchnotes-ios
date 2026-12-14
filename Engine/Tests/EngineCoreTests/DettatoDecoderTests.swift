import XCTest
@testable import EngineCore

// R-07 (PAUL lane, under D-67's solo deviation) · the PEAK PICKER's tests.
//
// WHAT THIS PROVES: the Swift decoder implements upstream's `decode.py` rules
// exactly — the local-maximum onset (plateaus keep their FIRST frame), the
// strength-ordered non-maximum suppression, the three ways a note can end (an
// offset peak, a low-frame run, the next onset on the same key), the
// sub-frame refinement, the 20 ms minimum duration, the confidence frame and
// the output order.
//
// These are the RULES, checked one by one against hand-built maps — the
// end-to-end parity against upstream's Python (the same notes from the same
// maps) is measured separately by the ONNX parity spike
// (Tests/Spikes/GroundTruth/r07-onnx-parity.json).

final class DettatoDecoderTests: XCTestCase {

    private let keyCount = 88
    private let hop = 0.02

    /// A frame-major map builder (the layout the ONNX session hands over).
    private func makeMap(frameCount: Int) -> [Float] {
        [Float](repeating: 0, count: frameCount * keyCount)
    }

    private func set(_ map: inout [Float], key: Int, _ values: [Int: Float]) {
        for (frame, value) in values {
            map[frame * keyCount + key] = value
        }
    }

    private func decode(_ onset: [Float], _ frame: [Float], _ offset: [Float],
                        frameCount: Int,
                        thresholds: DettatoThresholds = .upstreamDefaults,
                        key: Int = 40) -> [DettatoDecodedNote] {
        DettatoDecoder.decode(onset: onset, frame: frame, offset: offset,
                              frameCount: frameCount, hop: hop,
                              thresholds: thresholds,
                              onsetGate: thresholds.onset, slot: 1)
            .filter { $0.midi == DettatoDecoder.pitchLow + key }
    }

    // MARK: - the onset

    /// A plain onset peak becomes a note at the peak's time, on the peak's key.
    func testOnsetPeakBecomesANote() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        XCTAssertEqual(notes[0].midi, 61)
        XCTAssertEqual(notes[0].onset, 0.10, accuracy: 1e-9, "frame 5 = 0.10 s")
        XCTAssertEqual(notes[0].confidence, 0.9, accuracy: 1e-6)
        XCTAssertEqual(notes[0].slot, 1)
    }

    /// A plateau keeps its FIRST frame (upstream: `p > left & p >= right`).
    func testPlateauKeepsItsFirstFrame() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.6, 6: 0.6])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1, "the plateau's SECOND frame is not a peak")
        // the first frame's position, refined: the next frame is equal, so the
        // sub-frame refinement leans half a frame forward (upstream's rule).
        XCTAssertEqual(notes[0].onset, 5.5 * hop, accuracy: 1e-9)
    }

    /// A value below the gate is not an onset at all.
    func testOnsetBelowTheGateIsIgnored() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.2])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        XCTAssertTrue(decode(onset, frame, offset, frameCount: frames).isEmpty)
    }

    /// The NMS drops the weaker peak within the radius of the stronger one.
    func testOnsetNMSKeepsOnlyTheStrongerPeak() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9, 8: 0.8])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        var thresholds = DettatoThresholds.upstreamDefaults
        thresholds.onsetNMS = 3
        let notes = decode(onset, frame, offset, frameCount: frames, thresholds: thresholds)
        XCTAssertEqual(notes.count, 1, "the peak at frame 8 is within the NMS radius of frame 5")
        XCTAssertEqual(notes[0].onset, 0.10, accuracy: 1e-9)

        thresholds.onsetNMS = 1
        let kept = decode(onset, frame, offset, frameCount: frames, thresholds: thresholds)
        XCTAssertEqual(kept.count, 2, "a radius of 1 frame does not reach frame 8")
    }

    // MARK: - the three ways a note ends

    /// The frame probability staying low for `lowFrames` consecutive frames
    /// ends the note (upstream: `u1 = e_fr - 0.5`).
    func testNoteEndsWhenTheFrameProbabilityDrops() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9])
        for f in 5..<10 { set(&frame, key: 40, [f: 0.9]) }

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        // the low run starts at frame 10; the note ends half a frame earlier
        XCTAssertEqual(notes[0].offset, 9.5 * hop, accuracy: 1e-9)
    }

    /// An offset peak (at least two frames after the onset) ends the note.
    func testNoteEndsAtTheOffsetPeak() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }
        set(&offset, key: 40, [12: 0.7])

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        XCTAssertEqual(notes[0].offset, 12 * hop, accuracy: 1e-9)
    }

    /// An offset peak BEFORE the onset + 2 frames is not used.
    func testOffsetPeakTooCloseToTheOnsetIsIgnored() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }
        set(&offset, key: 40, [6: 0.7])

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        // no low run and no next onset: the note runs to the last frame
        XCTAssertEqual(notes[0].offset, (Double(frames) - 0.5) * hop, accuracy: 1e-9)
    }

    /// The next onset on the SAME key ends the note.
    func testNoteEndsAtTheNextOnsetOnTheSameKey() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9, 20: 0.8])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 2)
        XCTAssertEqual(notes[0].onset, 0.10, accuracy: 1e-9)
        XCTAssertEqual(notes[0].offset, 20 * hop, accuracy: 1e-9)
        XCTAssertEqual(notes[1].onset, 20 * hop, accuracy: 1e-9)
    }

    /// A note is never shorter than 20 ms (upstream's `min_dur`).
    func testMinimumDurationIsTwentyMilliseconds() {
        let frames = 10
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9])
        set(&frame, key: 40, [5: 0.9])

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        XCTAssertEqual(notes[0].onset, 0.10, accuracy: 1e-9)
        // the frame map falls low right after the onset: the raw end is frame
        // 5.5 (0.11 s), which is shorter than 20 ms — the minimum duration
        // pushes the end to onset + 0.02 s.
        XCTAssertEqual(notes[0].offset, 0.12, accuracy: 1e-9)
    }

    // MARK: - the refinement and the confidence

    /// The onset is refined to a sub-frame position from its two neighbours.
    func testOnsetIsRefinedToASubFramePosition() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        // a symmetric peak refines to the frame itself; a leaning peak moves
        set(&onset, key: 40, [5: 0.9, 4: 0.2, 6: 0.4])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        // refine = (b - a) / (2 * (c - min(a, b))) = (0.4 - 0.2) / (2 * 0.7)
        let expected = 5 + (0.4 - 0.2) / (2 * (0.9 - 0.2))
        XCTAssertEqual(notes[0].onset, expected * hop, accuracy: 1e-6)
    }

    /// The confidence is the onset probability AT THE ONSET FRAME (the frame
    /// the note starts on — not the refined position, not the peak's value at
    /// another key).
    func testConfidenceIsTheOnsetProbabilityAtTheOnsetFrame() {
        let frames = 30
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [5: 0.9])
        set(&onset, key: 41, [5: 0.42])
        for f in 0..<frames { set(&frame, key: 40, [f: 0.9]) }

        let notes = decode(onset, frame, offset, frameCount: frames)
        XCTAssertEqual(notes.count, 1)
        XCTAssertEqual(notes[0].confidence, 0.9, accuracy: 1e-6)
    }

    // MARK: - the shape of the output

    /// The notes come back sorted by (onset, offset, pitch).
    func testNotesAreSortedByOnsetOffsetPitch() {
        let frames = 40
        var onset = makeMap(frameCount: frames)
        var frame = makeMap(frameCount: frames)
        var offset = makeMap(frameCount: frames)
        set(&onset, key: 40, [10: 0.9])
        set(&onset, key: 41, [10: 0.8])
        set(&onset, key: 41, [5: 0.9])
        for f in 0..<frames {
            set(&frame, key: 40, [f: 0.9])
            set(&frame, key: 41, [f: 0.9])
        }

        let notes = DettatoDecoder.decode(onset: onset, frame: frame, offset: offset,
                                          frameCount: frames, hop: hop,
                                          thresholds: .upstreamDefaults,
                                          onsetGate: DettatoThresholds.upstreamDefaults.onset,
                                          slot: 1)
        XCTAssertEqual(notes.count, 3)
        XCTAssertEqual(notes.map { $0.midi }, [62, 61, 62], "onset 0.10 s first, then pitch order")
    }

    /// An empty map decodes to nothing (and does not crash).
    func testEmptyMapsDecodeToNothing() {
        XCTAssertTrue(DettatoDecoder.decode(onset: [], frame: [], offset: [],
                                            frameCount: 0, hop: hop,
                                            thresholds: .upstreamDefaults,
                                            onsetGate: 0.25, slot: 1).isEmpty)
    }

    /// R-06's measured configuration is the one the app uses; upstream's
    /// defaults stay available.
    func testThresholdPresets() {
        XCTAssertEqual(DettatoThresholds.upstreamDefaults.onset, 0.25)
        XCTAssertEqual(DettatoThresholds.upstreamDefaults.onsetSecondVoice, 0.30)
        XCTAssertEqual(DettatoThresholds.upstreamDefaults.frame, 0.40)
        XCTAssertEqual(DettatoThresholds.upstreamDefaults.offset, 0.30)
        XCTAssertEqual(DettatoThresholds.upstreamDefaults.lowFrames, 2)
        XCTAssertEqual(DettatoThresholds.upstreamDefaults.onsetNMS, 3)

        XCTAssertEqual(DettatoThresholds.bestOnRealAudio.onset, 0.05)
        XCTAssertEqual(DettatoThresholds.bestOnRealAudio.onsetSecondVoice, 0.05)
        XCTAssertEqual(DettatoThresholds.bestOnRealAudio.frame, 0.10)
        XCTAssertEqual(DettatoThresholds.bestOnRealAudio.offset, 0.15)
        XCTAssertEqual(DettatoThresholds.bestOnRealAudio.lowFrames, 2)
        XCTAssertEqual(DettatoThresholds.bestOnRealAudio.onsetNMS, 1)
    }
}
