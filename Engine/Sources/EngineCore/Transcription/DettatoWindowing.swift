import Foundation

// R-07 (PAUL lane, under D-67's solo deviation) · dettato's WINDOWING — the
// port of upstream's `Transcriber._layout` / `Transcriber.run` (the Hann
// weighted average over the covering windows).
//
// WHY IT MATTERS: upstream does NOT transcribe the whole song in one pass.
// It runs an 8 s window every `hop` seconds (R-06 measured 4 s as the sane
// CPU choice: the same accuracy for ~47 % less time) and AVERAGES the
// overlapping windows' head maps with a Hann weight.  The average is what the
// peak picker sees, so the windowing is part of the detector — a port that
// ran one window would not reproduce upstream's notes.
//
// THE MATH (upstream, one for one):
//   · W  = 8 s · 16 kHz = 128000 samples, Fw = 8 s / 20 ms = 400 frames;
//   · T  = ceil(n / 16 kHz / 20 ms) — the song's frame count;
//   · the signal is zero-padded by W/2 at both ends and the windows start at
//     0, step, 2·step, … up to n + W/2 (so the song's tail is covered);
//   · window s0 covers song frames [g0, g0 + Fw) with
//     g0 = round(s0 / 320) - round((W/2) / 320);
//   · every covered frame is weighted by `np.hanning(Fw + 2)[1:-1]` and the
//     maps are divided by the accumulated weight.
//
// PORTABILITY: Foundation only (no ONNX, no Accelerate) — the sibling ports
// reuse it unchanged.

/// The window layout of one transcription pass.
public struct DettatoWindowLayout: Sendable {

    /// The window's length in samples (128000 = 8 s).
    public let windowSamples: Int
    /// The window's length in output frames (400 = 8 s / 20 ms).
    public let windowFrames: Int
    /// The song's frame count.
    public let songFrames: Int
    /// The padded-sample start of every window.
    public let starts: [Int]
    /// The zero padding at both ends (W / 2).
    public let pad: Int
    /// The padding expressed in frames (`g_pad`).
    public let gPad: Int
    /// The distance between two windows, in samples.
    public let step: Int
    /// The seconds per output frame.
    public let hopSeconds: Double

    /// - Parameters:
    ///   - sampleCount: the audio's length in samples (16 kHz).
    ///   - hopFraction: the window hop as a fraction of the window (0.25 = 2 s,
    ///     0.50 = 4 s — R-06's measured choice).
    ///   - windowSeconds: the window's length (upstream: 8 s).
    ///   - hopSeconds: the seconds per output frame (upstream: 0.02).
    public init(sampleCount: Int, hopFraction: Double,
                windowSeconds: Double = 8.0, hopSeconds: Double = 0.02) {
        let sampleRate = DettatoFrontEnd.sampleRate
        let windowSamples = Int((windowSeconds * Double(sampleRate)).rounded())
        let windowFrames = Int((windowSeconds / hopSeconds).rounded())
        let songFrames = Int((Double(sampleCount) / Double(sampleRate) / hopSeconds).rounded(.up))
        let step = max(1, Int((Double(windowSamples) * hopFraction).rounded()))
        let pad = windowSamples / 2
        let gPad = Int((Double(pad) / Double(sampleRate) / hopSeconds).rounded())

        self.windowSamples = windowSamples
        self.windowFrames = windowFrames
        self.songFrames = songFrames
        self.pad = pad
        self.gPad = gPad
        self.step = step
        self.hopSeconds = hopSeconds

        // upstream: starts = list(range(0, n + pad, step))
        var starts: [Int] = []
        starts.reserveCapacity(max(1, (sampleCount + pad) / step + 1))
        var s0 = 0
        while s0 < sampleCount + pad {
            starts.append(s0)
            s0 += step
        }
        self.starts = starts
    }

    /// The song frame at which window `s0` starts (upstream's `frame_offset`).
    public func frameOffset(ofWindowStartingAt s0: Int) -> Int {
        let frames = Double(s0) / Double(DettatoFrontEnd.sampleRate) / hopSeconds
        return Int(frames.rounded(.toNearestOrEven)) - gPad
    }

    /// The Hann weights of the window's frames — upstream's
    /// `np.hanning(Fw + 2)[1:-1]`, i.e. `0.5 - 0.5·cos(2π(i+1)/(Fw+1))`.
    public static func hannWeights(frameCount: Int) -> [Float] {
        (0..<frameCount).map { i in
            Float(0.5 - 0.5 * cos(2.0 * Double.pi * Double(i + 1) / Double(frameCount + 1)))
        }
    }
}

/// The Hann-weighted accumulator of the head maps.
public struct DettatoMapAccumulator: Sendable {

    /// The number of keys per frame.
    public static let keyCount = 88

    /// The song's frame count.
    public let frameCount: Int

    private var sums: [[Float]]
    private var weightSums: [Float]

    /// - Parameter frameCount: the song's frame count.
    /// - Parameter headCount: how many head maps are accumulated (6 upstream:
    ///   onset/frame/offset and their second-voice twins).
    public init(frameCount: Int, headCount: Int = 6) {
        self.frameCount = frameCount
        self.sums = (0..<headCount).map { _ in
            [Float](repeating: 0, count: frameCount * Self.keyCount)
        }
        self.weightSums = [Float](repeating: 0, count: frameCount)
    }

    /// Add one window's head maps (each `windowFrames × 88`, frame-major).
    ///
    /// - Parameters:
    ///   - maps: the window's maps, one per head.
    ///   - g0: the song frame at which the window starts.
    ///   - windowWeights: the Hann weights (the window's frame count).
    public mutating func add(_ maps: [[Float]], g0: Int, windowWeights: [Float]) {
        let songFrames = frameCount
        let windowFrames = windowWeights.count
        let a = max(0, g0)
        let b = min(songFrames, g0 + windowFrames)
        guard b > a else { return }
        for (head, map) in maps.enumerated() where head < sums.count {
            var destination = sums[head]
            for frame in a..<b {
                let sourceFrame = frame - g0
                let weight = windowWeights[sourceFrame]
                let source = sourceFrame * Self.keyCount
                let out = frame * Self.keyCount
                for key in 0..<Self.keyCount {
                    destination[out + key] += weight * map[source + key]
                }
            }
            sums[head] = destination
        }
        for frame in a..<b {
            weightSums[frame] += windowWeights[frame - g0]
        }
    }

    /// The averaged maps — each `frameCount × 88`, frame-major.
    public func finish() -> [[Float]] {
        var out: [[Float]] = []
        out.reserveCapacity(sums.count)
        for sum in sums {
            var map = sum
            for frame in 0..<frameCount {
                let divisor = max(weightSums[frame], 1e-6)
                let base = frame * Self.keyCount
                for key in 0..<Self.keyCount {
                    map[base + key] /= divisor
                }
            }
            out.append(map)
        }
        return out
    }
}
