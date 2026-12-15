import XCTest
@testable import EngineCore

// R-07 (PAUL lane, under D-67's solo deviation) · the HCQT FRONT END's
// golden-vector test.
//
// WHAT THIS PROVES: the Swift front end computes the same spectrogram as
// upstream's Python/torch front end.  The golden vector was produced by a
// numpy mirror of this very Swift file, and that mirror was validated against
// upstream's own torch HCQT (dettato @097b0bd, Apache-2.0) to <= 9.3e-4
// absolute in the log domain, with 100 % argmax-bin agreement, on BOTH a
// synthetic signal and the real 8 s excerpt of the user's own recording.
//
// WHAT IT DOES NOT PROVE: nothing about the MODEL — the weights are never in
// git and the network is exercised by the ONNX parity spike
// (Tests/Spikes/GroundTruth/r07-onnx-parity.json), not here.
//
// THE SIGNAL IS SYNTHETIC: the copyrighted audio never enters git.  The
// parameters below are the fixture's own ("signal" in the JSON), so the test
// regenerates exactly what the vector was computed from.

final class DettatoFrontEndTests: XCTestCase {

    // MARK: - the fixture

    /// The committed golden vector (locate it relative to this file — the same
    /// pattern as the other EngineCore tests).
    private func fixtureURL(_ name: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // EngineCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // Engine
            .deletingLastPathComponent() // repo root
            .appendingPathComponent("Tests/Spikes/Fixtures/\(name)")
    }

    /// The fixture's synthetic signal — a deterministic 1 s tone (NOT real
    /// audio): four harmonics of 220 Hz, a 1 kHz tone, 20 ms fades, gain 0.25.
    private func syntheticSignal() -> [Float] {
        let sampleRate = 16000
        let count = 16000
        var signal = [Double](repeating: 0, count: count)
        for k in 1...4 {
            let amplitude = pow(2.0, Double(-(k - 1)))
            let frequency = 220.0 * Double(k)
            for i in 0..<count {
                signal[i] += amplitude * sin(2.0 * Double.pi * frequency * Double(i) / Double(sampleRate))
            }
        }
        for i in 0..<count {
            signal[i] += 0.3 * sin(2.0 * Double.pi * 1000.0 * Double(i) / Double(sampleRate))
        }
        let fade = 320
        var envelope = [Double](repeating: 1, count: count)
        for i in 0..<fade {
            envelope[i] = Double(i) / Double(fade - 1)
            envelope[count - 1 - i] = Double(i) / Double(fade - 1)
        }
        return (0..<count).map { Float(signal[$0] * envelope[$0] * 0.25) }
    }

    // MARK: - the tests

    /// The front end reproduces the golden vector's VALUES (log domain).
    func testSpectrogramMatchesTheGoldenVector() throws {
        let url = fixtureURL("dettato_frontend_golden.json")
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let tolerance = ((root["tolerance"] as! [String: Any])["absolute_log_domain"] as! Double)

        let frontEnd = DettatoFrontEnd()
        let spectrogram = frontEnd.spectrogram(syntheticSignal())

        XCTAssertEqual(spectrogram.channels, 9, "8 harmonic channels + the 512-point extra")
        XCTAssertEqual(spectrogram.frames, 100, "1 s at a 10 ms hop")
        XCTAssertEqual(spectrogram.bins, 288)
        XCTAssertEqual(spectrogram.data.count, 9 * 100 * 288)

        let channels = root["channels"] as! [[String: Any]]
        let sampledFrames = (root["layout"] as! [String: Any])["sampled_frames"] as! [Int]
        let stride = (root["layout"] as! [String: Any])["bin_stride"] as! Int

        var worst = 0.0
        for (channel, golden) in channels.enumerated() {
            let values = golden["values"] as! [String: [Double]]
            for frame in sampledFrames {
                let expected = values[String(frame)]!
                for (i, gold) in expected.enumerated() {
                    let bin = i * stride
                    let index = (channel * spectrogram.frames + frame) * spectrogram.bins + bin
                    let actual = Double(spectrogram.data[index])
                    let delta = abs(actual - gold)
                    worst = max(worst, delta)
                    XCTAssertLessThanOrEqual(delta, tolerance,
                                             "channel \(channel), frame \(frame), bin \(bin): "
                                             + "\(actual) vs \(gold)")
                }
            }
        }
        XCTAssertLessThan(worst, tolerance)
    }

    /// The front end reproduces the golden vector's STRUCTURE — the strongest
    /// bin of every channel in every frame (a shift of one frame would break
    /// this even when the values are close).
    ///
    /// The golden bin must be within the fixture's tolerance of the Swift's own
    /// strongest bin: the vector was computed in float64 and the Swift in
    /// float32, so two bins whose values are nearly equal may swap places.  A
    /// frame shift, by contrast, moves the value by far more than the
    /// tolerance — so the check still catches the bug it was written for.
    func testSpectrogramArgmaxBinsMatchTheGoldenVector() throws {
        let url = fixtureURL("dettato_frontend_golden.json")
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let tolerance = ((root["tolerance"] as! [String: Any])["absolute_log_domain"] as! Double)
        let channels = root["channels"] as! [[String: Any]]

        let frontEnd = DettatoFrontEnd()
        let spectrogram = frontEnd.spectrogram(syntheticSignal())

        for (channel, golden) in channels.enumerated() {
            let expected = golden["argmax_bins"] as! [Int]
            XCTAssertEqual(expected.count, spectrogram.frames)
            for frame in 0..<spectrogram.frames {
                var bestValue = -Float.infinity
                for bin in 0..<spectrogram.bins {
                    let value = spectrogram.data[(channel * spectrogram.frames + frame) * spectrogram.bins + bin]
                    if value > bestValue { bestValue = value }
                }
                let goldenBin = expected[frame]
                let goldenValue = Double(spectrogram.data[(channel * spectrogram.frames + frame)
                                                          * spectrogram.bins + goldenBin])
                XCTAssertGreaterThanOrEqual(goldenValue, Double(bestValue) - tolerance,
                                            "channel \(channel), frame \(frame): the strongest bin moved")
            }
        }
    }

    /// The ONNX layout is channel-major: `data[(channel * frames + frame) * bins + bin]`.
    ///
    /// The exported graph's input is (1, C, T, F) — a channel-major layout, so
    /// a transposed layout would still produce the right SHAPE and the wrong
    /// signal.  This test pins the layout against the fixture's own samples.
    func testSpectrogramLayoutIsChannelMajor() throws {
        let url = fixtureURL("dettato_frontend_golden.json")
        let root = try JSONSerialization.jsonObject(with: Data(contentsOf: url)) as! [String: Any]
        let channels = root["channels"] as! [[String: Any]]
        let sampledFrames = (root["layout"] as! [String: Any])["sampled_frames"] as! [Int]
        let stride = (root["layout"] as! [String: Any])["bin_stride"] as! Int

        let spectrogram = DettatoFrontEnd().spectrogram(syntheticSignal())
        // channel 0 (the 0.5-harmonic) against channel 1 (the fundamental): the
        // fixture's values must land on their own channel's slice.
        for (channel, golden) in channels.enumerated() {
            let expected = (golden["values"] as! [String: [Double]])[String(sampledFrames[0])]!
            let index = (channel * spectrogram.frames + sampledFrames[0]) * spectrogram.bins
            for (i, gold) in expected.enumerated() {
                XCTAssertEqual(Double(spectrogram.data[index + i * stride]), gold, accuracy: 5e-3,
                               "channel \(channel) must own its own slice")
            }
        }
    }

    /// An empty (or silent) input yields the empty spectrogram, and a signal
    /// shorter than one hop yields no frames.
    func testFrontEndHandlesEmptyAndTinyInput() {
        let frontEnd = DettatoFrontEnd()
        let empty = frontEnd.spectrogram([])
        XCTAssertEqual(empty.frames, 0)
        XCTAssertTrue(empty.data.isEmpty)

        let tiny = frontEnd.spectrogram([Float](repeating: 0, count: 100))
        XCTAssertEqual(tiny.frames, 0)
    }

    /// A silent signal's spectrogram is the log-epsilon floor everywhere —
    /// upstream logs log(0 + 1e-5), and an EMPTY filterbank row (no FFT bin
    /// inside the triangle) must be the same floor, not zero.  The numpy
    /// mirror caught this class of bug during R-07.
    func testSilentSignalIsTheLogEpsilonFloor() {
        let frames = 20
        let samples = frames * DettatoFrontEnd.hop
        let spectrogram = DettatoFrontEnd().spectrogram([Float](repeating: 0, count: samples))
        let floor = Double(log(Double(DettatoFrontEnd.logEpsilon)))
        for (index, value) in spectrogram.data.enumerated() {
            XCTAssertEqual(Double(value), floor, accuracy: 1e-5,
                           "value \(index) is \(value), expected the log-epsilon floor")
        }
    }

    /// The periodic Hann window matches torch's `torch.hann_window`.
    func testHannWindowIsPeriodic() {
        let window = DettatoFrontEnd.hannWindow(8)
        let expected = [0.0, 0.1464466, 0.5, 0.8535534, 1.0, 0.8535533, 0.5, 0.1464465]
        for (index, value) in expected.enumerated() {
            XCTAssertEqual(Double(window[index]), value, accuracy: 1e-6)
        }
    }

    /// The harmonic shifts are upstream's: round(36·log2 h).
    func testHarmonicShifts() {
        let frontEnd = DettatoFrontEnd()
        XCTAssertEqual(frontEnd.shifts, [-36, 0, 36, 57, 72, 84, 93, 101])
        XCTAssertEqual(frontEnd.lowShift, -36)
        XCTAssertEqual(frontEnd.channelCount, 9)
    }
}
