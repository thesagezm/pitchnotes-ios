import XCTest
@testable import DettatoKit
import EngineCore

// R-07 (PAUL lane, under D-67's solo deviation) · the ONNX seam's tests.
//
// WHAT THIS PROVES HERE (no model, no network): the wrapper's contract — the
// head names and their order, the output frame rate, the input tensor's shape
// and the fact that a missing model fails loudly instead of silently.
//
// The end-to-end parity against upstream's Python (the same notes from the
// same audio) is measured by the ONNX parity spike
// (Tests/Spikes/GroundTruth/r07-onnx-parity.json); the golden-vector test of
// the FRONT END lives in EngineCore's DettatoFrontEndTests.

final class DettatoKitTests: XCTestCase {

    /// The graph's six heads, in upstream's order.
    func testHeadNamesAndOrder() {
        XCTAssertEqual(OnnxDettatoTranscriber.headNames,
                       ["onset", "frame", "offset", "onset2", "frame2", "offset2"])
    }

    /// dettato's output frame is 20 ms (0.01 s × the stride 2).
    func testHopSeconds() {
        XCTAssertEqual(OnnxDettatoTranscriber.hopSeconds, 0.02, accuracy: 1e-12)
    }

    /// A missing model must fail loudly — the app must never run a
    /// half-initialised session.
    func testMissingModelThrows() {
        let missing = URL(fileURLWithPath: "/tmp/dettato-does-not-exist-\(UUID().uuidString).onnx")
        XCTAssertThrowsError(try OnnxDettatoTranscriber(modelURL: missing))
    }

    /// The window layout the wrapper uses is upstream's: an 8 s window, a 4 s
    /// hop at the default, and the Hann-weighted average of the covering
    /// windows.
    func testDefaultHopIsFourSeconds() {
        let layout = DettatoWindowLayout(sampleCount: 16000 * 40, hopFraction: 0.5)
        XCTAssertEqual(layout.windowSamples, 128_000)
        XCTAssertEqual(layout.windowFrames, 400)
        XCTAssertEqual(layout.songFrames, 2000)
        XCTAssertEqual(layout.step, 64_000, "half the window = 4 s")
        XCTAssertEqual(layout.pad, 64_000)
        XCTAssertEqual(layout.gPad, 200)
        XCTAssertEqual(layout.starts.first, 0)
        XCTAssertEqual(layout.starts.last, 640_000, "the tail is covered")
        XCTAssertEqual(layout.starts.count, 11)
    }
}
