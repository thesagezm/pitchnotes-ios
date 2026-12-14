import Foundation

// R-07 (PAUL lane, under D-67's solo deviation) · dettato's PEAK PICKER —
// the port of upstream's `dettato/transcriber/decode.py`.
//
// WHY A PORT AND NOT A CALL: the app must not link Python, and the ONNX graph
// only carries the NETWORK (the exported graph starts after the HCQT front
// end, because torch.stft has no ONNX equivalent).  The decoder is parameter-
// free peak picking — the same rules, the same arithmetic, the same order of
// operations as upstream's numpy code, so the ONNX path and the Python path
// decode the SAME maps into the SAME notes.
//
// THE RULES (upstream `decode.py`, transcribed):
//   · a note starts at every ONSET PEAK >= on_th (a local maximum: the value
//     is >= the threshold, > the previous frame and >= the next frame; a
//     plateau keeps its FIRST frame);
//   · peaks within `onNMS` frames of a STRONGER peak are dropped (the NMS
//     walks the peaks from the strongest down);
//   · a note ends at the FIRST of: an offset peak >= off_th (at least
//     `offMinimumFrames` frames after the onset), the frame probability
//     staying below fr_th for fr_low_frames consecutive frames, or the next
//     onset on the same key;
//   · the onset and the end are refined to a SUB-FRAME position from the two
//     neighbours (clipped to +-0.5 frame).
//
// PORTABILITY: Foundation only — no ONNX, no Accelerate, no UIKit.  The
// sibling ports (AGENTS §0) reuse this file unchanged.
//
// HONESTY: these thresholds are NOT calibrated probabilities; they are the
// upstream decoder's own gates.  R-06 measured which of them matter on real
// a cappella (the onset gate is the only axis that moves the score) and this
// port keeps ALL of them, because the port must reproduce the Python path
// exactly — the tuning is a separate decision.

/// One decoded note — the transcriber's own note event (not a contract Note).
public struct DettatoDecodedNote: Equatable, Sendable {
    /// Onset in seconds, song-relative.
    public let onset: Double
    /// Offset in seconds, song-relative.
    public let offset: Double
    /// MIDI pitch (21 = A0).
    public let midi: Int
    /// The ONSET probability at the onset frame — the transcriber's own
    /// confidence.  NOT a calibrated probability (AGENTS §11).
    public let confidence: Float
    /// 1 = the first voice on that key, 2 = the second (dettato models two
    /// voices per key).
    public let slot: Int

    public init(onset: Double, offset: Double, midi: Int, confidence: Float, slot: Int) {
        self.onset = onset
        self.offset = offset
        self.midi = midi
        self.confidence = confidence
        self.slot = slot
    }
}

/// dettato's decoder gates.  The defaults are upstream's; R-06's measured best
/// configuration on real a cappella is `bestOnRealAudio`.
public struct DettatoThresholds: Equatable, Sendable {
    /// The onset gate of the FIRST voice.
    public var onset: Float
    /// The onset gate of the SECOND voice (nil = the second voice is off).
    public var onsetSecondVoice: Float?
    /// The frame gate (the note dies when the frame probability stays below it).
    public var frame: Float
    /// The offset gate.
    public var offset: Float
    /// How many consecutive low frames end a note.
    public var lowFrames: Int
    /// The onset non-maximum suppression radius, in frames (0 = off).
    public var onsetNMS: Int

    public init(onset: Float, onsetSecondVoice: Float?, frame: Float, offset: Float,
                lowFrames: Int, onsetNMS: Int) {
        self.onset = onset
        self.onsetSecondVoice = onsetSecondVoice
        self.frame = frame
        self.offset = offset
        self.lowFrames = lowFrames
        self.onsetNMS = onsetNMS
    }

    /// Upstream's own defaults (`config.json`).
    public static let upstreamDefaults = DettatoThresholds(onset: 0.25, onsetSecondVoice: 0.30,
                                                           frame: 0.40, offset: 0.30,
                                                           lowFrames: 2, onsetNMS: 3)

    /// R-06's measured best configuration on the real a cappella excerpt:
    /// onset / voice-2 .05 / .05, frame .10, offset .15, NMS 1, low frames 2
    /// (the default).  `Docs/R1-DETTATO-SWEEP.md` §5.
    public static let bestOnRealAudio = DettatoThresholds(onset: 0.05, onsetSecondVoice: 0.05,
                                                          frame: 0.10, offset: 0.15,
                                                          lowFrames: 2, onsetNMS: 1)
}

/// The pure peak picker — the port of upstream's `decode.py`.
///
/// The maps are frame-major flat arrays: `map[frame * 88 + key]`, one map per
/// head, each `frameCount` long.  That is the same layout the ONNX session
/// hands over (the exported graph's outputs are (1, frames, 88)).
public enum DettatoDecoder {

    /// The number of keys (MIDI 21…108).
    public static let keyCount = 88
    /// The MIDI pitch of lane 0.
    public static let pitchLow = 21

    /// Decode one voice's three maps into notes.
    ///
    /// - Parameters:
    ///   - onset: the onset probability map (frame-major, 88 keys per frame).
    ///   - frame: the frame probability map.
    ///   - offset: the offset probability map.
    ///   - frameCount: the number of frames in each map.
    ///   - hop: the seconds per frame (dettato's output frame is 20 ms).
    ///   - thresholds: the gates.
    ///   - onsetGate: the onset gate of THIS voice (voice 1 or voice 2).
    ///   - slot: 1 or 2 — which voice this is.
    /// - Returns: the notes, sorted by (onset, offset, pitch) — upstream's order.
    public static func decode(onset: [Float], frame: [Float], offset: [Float],
                              frameCount: Int, hop: Double,
                              thresholds: DettatoThresholds,
                              onsetGate: Float, slot: Int) -> [DettatoDecodedNote] {
        guard frameCount > 0, onset.count >= frameCount * keyCount else { return [] }

        let peakOn = peaks(onset, frameCount, threshold: onsetGate)
        let peakOff = peaks(offset, frameCount, threshold: thresholds.offset)
        let lowRun = lowFrameRuns(frame, frameCount, threshold: thresholds.frame,
                                  runLength: thresholds.lowFrames)

        var notes: [DettatoDecodedNote] = []
        notes.reserveCapacity(64)

        for key in 0..<keyCount {
            var onsets = peakOn[key]
            if onsets.isEmpty { continue }
            if thresholds.onsetNMS > 0 && onsets.count > 1 {
                onsets = suppress(onsets, onset, frameCount, key, radius: thresholds.onsetNMS)
            }
            let offs = peakOff[key]
            let lows = lowRun[key]

            for (i, t0) in onsets.enumerated() {
                let u0 = Double(t0) + refine(onset, frameCount, key, t0)
                let next = i + 1 < onsets.count ? onsets[i + 1] : frameCount

                // the first frame after the onset whose frame probability is low
                // for `lowFrames` consecutive frames
                var endFrame = frameCount
                if let j = lows.first(where: { $0 > t0 }) { endFrame = j }
                // the first offset peak at least `offMinimumFrames` after the onset
                var endOffset = frameCount
                if let j = offs.first(where: { $0 >= t0 + 2 }) { endOffset = j }

                let u1: Double
                if endOffset < frameCount && endOffset <= min(endFrame, next) {
                    u1 = Double(endOffset) + refine(offset, frameCount, key, endOffset)
                } else if endFrame <= next {
                    u1 = Double(endFrame) - 0.5
                } else {
                    u1 = next < frameCount
                        ? Double(next) + refine(onset, frameCount, key, next)
                        : Double(next)
                }

                let onsetSeconds = u0 * hop
                let offsetSeconds = max(u1 * hop, onsetSeconds + 0.02)
                // upstream rounds the ONSET FRAME with Python's round() (ties to
                // even) — Swift's plain .rounded() rounds ties away from zero,
                // so the explicit rule is used here.
                let confidenceFrame = min(max(Int(u0.rounded(.toNearestOrEven)), 0), frameCount - 1)
                let confidence = onset[confidenceFrame * keyCount + key]
                notes.append(DettatoDecodedNote(onset: onsetSeconds, offset: offsetSeconds,
                                                midi: pitchLow + key, confidence: confidence,
                                                slot: slot))
            }
        }

        notes.sort { a, b in
            if a.onset != b.onset { return a.onset < b.onset }
            if a.offset != b.offset { return a.offset < b.offset }
            return a.midi < b.midi
        }
        return notes
    }

    // MARK: - the pieces (upstream's private helpers, one for one)

    /// `_peaks` — the local maxima at or above the threshold.  Plateaus keep
    /// their FIRST frame (upstream: `p >= th & p > left & p >= right`).
    private static func peaks(_ p: [Float], _ frameCount: Int, threshold: Float) -> [[Int]] {
        var out = [[Int]](repeating: [], count: keyCount)
        for key in 0..<keyCount {
            for t in 0..<frameCount {
                let v = p[t * keyCount + key]
                guard v >= threshold else { continue }
                let left = t > 0 ? p[(t - 1) * keyCount + key] : -1.0
                let right = t + 1 < frameCount ? p[(t + 1) * keyCount + key] : -1.0
                if v > left && v >= right {
                    out[key].append(t)
                }
            }
        }
        return out
    }

    /// The frames whose frame probability stays below the threshold for
    /// `runLength` consecutive frames (upstream's `run`).
    private static func lowFrameRuns(_ p: [Float], _ frameCount: Int,
                                      threshold: Float, runLength: Int) -> [[Int]] {
        var out = [[Int]](repeating: [], count: keyCount)
        guard runLength > 0 else { return out }
        for key in 0..<keyCount {
            var t = 0
            while t < frameCount {
                guard p[t * keyCount + key] < threshold else { t += 1; continue }
                var end = t
                while end < frameCount && p[end * keyCount + key] < threshold { end += 1 }
                if end - t >= runLength {
                    for s in t...(end - runLength) { out[key].append(s) }
                }
                t = end
            }
        }
        return out
    }

    /// The onset non-maximum suppression: the peaks within `radius` frames of
    /// a STRONGER peak are dropped (upstream walks the peaks from the
    /// strongest down and keeps the first of each cluster).
    private static func suppress(_ onsets: [Int], _ p: [Float], _ frameCount: Int,
                                  _ key: Int, radius: Int) -> [Int] {
        var keep = [Bool](repeating: true, count: onsets.count)
        // upstream walks the peaks from the strongest down (`np.argsort`); the
        // tie-break on the index keeps the order DETERMINISTIC (Swift's sort is
        // not stable, numpy's argsort is not guaranteed stable either).
        let order = onsets.indices.sorted { a, b in
            let va = p[onsets[a] * keyCount + key]
            let vb = p[onsets[b] * keyCount + key]
            if va != vb { return va > vb }
            return onsets[a] < onsets[b]
        }
        for oi in order {
            guard keep[oi] else { continue }
            for (j, other) in onsets.enumerated() where j != oi {
                if abs(other - onsets[oi]) <= radius { keep[j] = false }
            }
        }
        return onsets.enumerated().filter { keep[$0.offset] }.map { $0.element }
    }

    /// `_refine` — the sub-frame position of a peak, from its two neighbours,
    /// clipped to +-0.5 frame.
    private static func refine(_ p: [Float], _ frameCount: Int, _ key: Int, _ t: Int) -> Double {
        let c = Double(p[t * keyCount + key])
        let a = t > 0 ? Double(p[(t - 1) * keyCount + key]) : c
        let b = t + 1 < frameCount ? Double(p[(t + 1) * keyCount + key]) : c
        let denominator = 2.0 * (c - min(a, b))
        guard denominator > 1e-6 else { return 0.0 }
        return min(0.5, max(-0.5, (b - a) / denominator))
    }
}
