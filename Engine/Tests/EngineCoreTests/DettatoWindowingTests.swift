import XCTest
@testable import EngineCore

// R-07 (PAUL lane, under D-67's solo deviation) · the WINDOWING's tests.
//
// WHAT THIS PROVES: the Swift windowing matches upstream's
// `Transcriber._layout` / `Transcriber.run` — the window's length and frame
// count, the song's frame count, the zero padding at both ends, the window
// starts, the song frame at which a window starts, the Hann weights and the
// Hann-weighted average of the covering windows' maps.
//
// The windowing is part of the DETECTOR, not plumbing: upstream does not
// transcribe the whole song in one pass, it averages the overlapping windows'
// head maps with a Hann weight, and the peak picker sees the average.

final class DettatoWindowingTests: XCTestCase {

    private let sampleRate = 16000

    /// The layout of a 40 s excerpt at the R-06 hop (every 4 s).
    func testLayoutOfAFortySecondExcerpt() {
        let samples = 40 * sampleRate
        let layout = DettatoWindowLayout(sampleCount: samples, hopFraction: 0.5)

        XCTAssertEqual(layout.windowSamples, 128_000, "8 s")
        XCTAssertEqual(layout.windowFrames, 400, "8 s / 20 ms")
        XCTAssertEqual(layout.songFrames, 2000, "40 s / 20 ms")
        XCTAssertEqual(layout.pad, 64_000, "W / 2")
        XCTAssertEqual(layout.gPad, 200, "the padding in frames")
        XCTAssertEqual(layout.step, 64_000, "4 s")
        XCTAssertEqual(layout.hopSeconds, 0.02)
    }

    /// The window starts are upstream's `range(0, n + pad, step)`.
    func testWindowStarts() {
        let samples = 40 * sampleRate
        let layout = DettatoWindowLayout(sampleCount: samples, hopFraction: 0.5)
        XCTAssertEqual(layout.starts, [0, 64_000, 128_000, 192_000, 256_000,
                                       320_000, 384_000, 448_000, 512_000,
                                       576_000, 640_000])
    }

    /// Upstream's default hop (every 2 s) halves the step and doubles the
    /// windows.
    func testUpstreamHopFraction() {
        let samples = 40 * sampleRate
        let layout = DettatoWindowLayout(sampleCount: samples, hopFraction: 0.25)
        XCTAssertEqual(layout.step, 32_000)
        XCTAssertEqual(layout.starts.count, 22, "0 … 672000 in steps of 32000")
    }

    /// The song frame at which a window starts — upstream's
    /// `round(s0 / 320) - g_pad` (the padded signal already carries the
    /// leading zeros, so the window that starts at `pad` begins at the song's
    /// frame 0).
    func testFrameOffsetOfAWindow() {
        let samples = 40 * sampleRate
        let layout = DettatoWindowLayout(sampleCount: samples, hopFraction: 0.5)
        XCTAssertEqual(layout.frameOffset(ofWindowStartingAt: 0), -200)
        XCTAssertEqual(layout.frameOffset(ofWindowStartingAt: 64_000), 0)
        XCTAssertEqual(layout.frameOffset(ofWindowStartingAt: 128_000), 200)
        XCTAssertEqual(layout.frameOffset(ofWindowStartingAt: 640_000), 1800)
    }

    /// The Hann weights are upstream's `np.hanning(Fw + 2)[1:-1]`, i.e.
    /// `0.5 - 0.5·cos(2π(i+1)/(Fw+1))` — the weights of the window's frames.
    func testHannWeights() {
        let weights = DettatoWindowLayout.hannWeights(frameCount: 4)
        XCTAssertEqual(weights.count, 4)
        for (index, weight) in weights.enumerated() {
            let expected = Float(0.5 - 0.5 * cos(2.0 * Double.pi * Double(index + 1) / 5.0))
            XCTAssertEqual(weight, expected, accuracy: 1e-6)
        }
        XCTAssertLessThan(weights[0], weights[1], "the window's edges are the lightest")
        XCTAssertEqual(weights[1], weights[2], accuracy: 1e-6, "the weight is symmetric")
        XCTAssertLessThan(weights[3], weights[2])
    }

    /// The accumulator averages the covering windows' maps with the Hann
    /// weight.
    func testAccumulatorAveragesTheOverlappingWindows() {
        var accumulator = DettatoMapAccumulator(frameCount: 4, headCount: 1)
        let weights: [Float] = [1, 1, 1, 1]

        var first = [Float](repeating: 0, count: 4 * DettatoMapAccumulator.keyCount)
        var second = [Float](repeating: 0, count: 4 * DettatoMapAccumulator.keyCount)
        for frame in 0..<4 {
            first[frame * DettatoMapAccumulator.keyCount] = 1.0
            second[frame * DettatoMapAccumulator.keyCount] = 3.0
        }
        accumulator.add([first], g0: 0, windowWeights: weights)
        accumulator.add([second], g0: 2, windowWeights: weights)

        let maps = accumulator.finish()
        XCTAssertEqual(maps.count, 1)
        let map = maps[0]
        // The map is FRAME-MAJOR (`frames × 88`), exactly as the decoder
        // reads it (`p[frame * keyCount + key]`), so frame `f`'s key 0 is at
        // `f * keyCount` — not at the flat index `f`.
        let keyCount = DettatoMapAccumulator.keyCount
        XCTAssertEqual(map[0 * keyCount], 1.0, accuracy: 1e-6, "only the first window covers frame 0")
        XCTAssertEqual(map[1 * keyCount], 1.0, accuracy: 1e-6)
        XCTAssertEqual(map[2 * keyCount], 2.0, accuracy: 1e-6, "the average of 1.0 and 3.0")
        XCTAssertEqual(map[3 * keyCount], 2.0, accuracy: 1e-6)
        // A frame's other keys are untouched.
        XCTAssertEqual(map[1 * keyCount + 1], 0.0, accuracy: 1e-6)
    }

    /// A window that hangs over the song's edges is clipped, not wrapped.
    func testAccumulatorClipsAtTheSongsEdges() {
        var accumulator = DettatoMapAccumulator(frameCount: 2, headCount: 1)
        let weights: [Float] = [1, 1]
        var map = [Float](repeating: 0, count: 2 * DettatoMapAccumulator.keyCount)
        map[0] = 1.0
        map[DettatoMapAccumulator.keyCount] = 1.0
        accumulator.add([map], g0: -1, windowWeights: weights)

        let out = accumulator.finish()[0]
        XCTAssertEqual(out[0], 1.0, accuracy: 1e-6, "frame 0 is covered")
        XCTAssertEqual(out[DettatoMapAccumulator.keyCount], 0.0, accuracy: 1e-6,
                       "frame 1 is outside the window")
    }

    /// The accumulator's key count is dettato's 88 lanes (MIDI 21…108).
    func testKeyCount() {
        XCTAssertEqual(DettatoMapAccumulator.keyCount, 88)
        XCTAssertEqual(DettatoDecoder.keyCount, 88)
        XCTAssertEqual(DettatoDecoder.pitchLow, 21)
    }
}
