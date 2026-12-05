import Foundation

// L-620 · The pitch-tracked isolation — the DSP behind a per-voice STEM.
//
// WHAT THIS IS (D-63 §4): a BEST-EFFORT SEPARATION WITH AUDIBLE BLEED. It is
// never "an isolated voice" — not in the code, not in a caption, not in a
// document.
//
// WHY IT EXISTS: the human's words (2026-12-03) — "for the track i import
// cause everything is being taken as vocals and is not being seperated based
// on the voice e.g T1". The import could already WRITE per-voice notes
// (P-302 → P-303), but every lane still carried the SAME audio: the mixed
// vocal stem. A lane whose notes are drawn over the mix leaves that complaint
// exactly where it was, so a per-voice lane gets audio of its own.
//
// HOW IT WORKS — a time-varying HARMONIC MASK driven by the note tracks:
//   · the input is the MIXED vocal stem (one channel);
//   · the guide is the per-part `NoteTrack` the import just produced — the
//     piano roll IS the mask's plan: while a part sings MIDI m, the bins at
//     m's fundamental and its harmonics belong to that part;
//   · each STFT frame (a Hann window) is masked bin by bin. Where ONE part
//     claims a bin it keeps the bin whole; where SEVERAL parts claim the same
//     bin (a shared harmonic — a fifth apart shares its 2nd/3rd, 4th/6th…)
//     the bin is SPLIT between them by their combs' weights; where NO part
//     claims a bin (breath, consonants, room) a singing part keeps a little
//     (`residualGain`) — so a lane keeps its singer's consonants and also a
//     trace of everything else;
//   · a part that is NOT singing in a frame is near-silent (`silentGain`);
//   · a frame NOBODY sings in (a rest) is kept at `unvoicedGain` in every
//     lane. A rest is not always silent: a voice the assignment MISSED, or
//     the instruments' residue in the vocal stem, is in there — it stays
//     faintly audible instead of vanishing, because a silent lane that should
//     have sung is the worse lie.
//
// THE FRAME FOLLOWS THE WHOLE WINDOW: a frame's mask keeps every pitch its
// part sings ANYWHERE inside the frame's window, not only at the frame's
// centre. A note that ends 40 ms after a frame's centre is still in that
// frame's audio, so its release is kept instead of cut.
//
// WHAT IT CANNOT DO (measured on the Linux runner — synthetic steady voices,
// `PitchTrackedIsolationTests`; not a statement about a real recording):
//   · two voices a SEMITONE apart in the same register share their partials'
//     resolution cells — the split there is a split in name only (the other
//     voice's fundamental stays at ~44 % in each lane); a minor third apart
//     in the bass is better, not clean (~7 %); a fifth apart is where it
//     works (the other's fundamental at the −24 dB residual, a shared
//     harmonic split by the combs' weights);
//   · a wrong note track makes a wrong stem: the mask follows the track
//     exactly, so a passage assigned to the wrong part goes to the wrong lane;
//   · the mask changes once per hop, so a note's onset and release are
//     smeared by about half a window (−6 dB within ±46 ms at 44.1 kHz);
//   · `cents_ref` is not used (the track builders write 0): the comb sits on
//     equal temperament and `toleranceCents` is what absorbs a detuned
//     recording.
//
// THE NUMBERS BELOW ARE NAMED DEFAULTS — never tuned on a benchmark and NOT
// device-verified (D-51 §5). The synthetic-voice tests state what is
// MEASURED on a runner; everything past them is an estimate.
//
// PORTABILITY: Foundation-only — no vDSP / Accelerate / AVFoundation (AGENTS
// §0; the sibling ports reuse it unchanged). The transform is `ComplexFFT`.

// MARK: - The plan the mask follows

/// The per-part pitch plan the mask follows: which MIDI pitch each part
/// sings, when.
///
/// Built from the contract's `NoteTrack`s, so what the piano roll shows is
/// exactly what the stem keeps. It is a value type: a consumer can edit the
/// plan (correct a passage) and re-run the isolation.
public struct VoicePitchTimeline: Equatable, Sendable {

    /// One sounding note of the plan.
    public struct Segment: Equatable, Sendable {
        /// Seconds from song start.
        public var start: Double
        /// Seconds from song start (exclusive).
        public var end: Double
        /// The equal-tempered MIDI note number.
        public var midi: Int

        public init(start: Double, end: Double, midi: Int) {
            self.start = start
            self.end = end
            self.midi = midi
        }

        /// Half-open: `[start, end)`.
        public func intersects(from start: Double, to end: Double) -> Bool {
            end > start && self.start < end && self.end > start
        }
    }

    private var segmentsByPart: [Part: [Segment]]
    private var longestDuration: Double

    /// The plan as the contract's tracks state it.
    public init(tracks: [Part: NoteTrack]) {
        self.init(segments: tracks.mapValues { track in
            track.notes.map { Segment(start: $0.start_s, end: $0.end_s, midi: $0.midi) }
        })
    }

    /// The plan stated directly (a hand-built plan, a corrected one).
    ///
    /// A segment that is not a real interval (end ≤ start, or a non-finite
    /// end) is dropped — it keeps nothing. The segments of a part are sorted
    /// by start; overlapping segments are tolerated, not trusted.
    public init(segments: [Part: [Segment]]) {
        var sorted: [Part: [Segment]] = [:]
        var longest = 0.0
        for (part, list) in segments {
            let valid = list
                .filter { $0.start.isFinite && $0.end.isFinite && $0.end > $0.start }
                .sorted { $0.start == $1.start ? $0.midi < $1.midi : $0.start < $1.start }
            guard !valid.isEmpty else { continue }
            sorted[part] = valid
            longest = max(longest, valid.map { $0.end - $0.start }.max() ?? 0)
        }
        segmentsByPart = sorted
        longestDuration = longest
    }

    /// The parts that have at least one segment, in the contract's display
    /// order.
    public var parts: [Part] {
        segmentsByPart.keys.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// True when no part has a segment.
    public var isEmpty: Bool { segmentsByPart.isEmpty }

    /// The number of segments in the plan.
    public var noteCount: Int { segmentsByPart.values.reduce(0) { $0 + $1.count } }

    /// A part's segments, sorted by start.
    public func segments(of part: Part) -> [Segment] { segmentsByPart[part] ?? [] }

    /// The MIDI pitches a part sings anywhere inside `[start, end)`.
    ///
    /// Several segments of the part may overlap the range (two notes whose
    /// boundary falls inside it); every distinct pitch is returned, lowest
    /// first. A part with no segment there returns an empty list.
    public func pitches(of part: Part, intersectingFrom start: Double, to end: Double) -> [Int] {
        guard end > start, let list = segmentsByPart[part] else { return [] }
        // The first segment that starts at or after `end` cannot intersect.
        var low = 0
        var high = list.count
        while low < high {
            let mid = (low + high) / 2
            if list[mid].start < end { low = mid + 1 } else { high = mid }
        }
        var found = Set<Int>()
        var index = low - 1
        while index >= 0 {
            let segment = list[index]
            if segment.end > start {
                found.insert(segment.midi)
            } else if segment.start + longestDuration <= start {
                // Nothing that starts this early can still be sounding.
                break
            }
            index -= 1
        }
        return found.sorted()
    }

    /// The MIDI pitch a part sings at one instant (nil ⇒ it does not).
    ///
    /// When the plan has overlapping segments at that instant (it should not:
    /// V8), the LATEST-starting one wins.
    public func pitch(of part: Part, at time: Double) -> Int? {
        guard time.isFinite, let list = segmentsByPart[part] else { return nil }
        var low = 0
        var high = list.count
        while low < high {
            let mid = (low + high) / 2
            if list[mid].start <= time { low = mid + 1 } else { high = mid }
        }
        var index = low - 1
        while index >= 0 {
            let segment = list[index]
            if segment.end > time { return segment.midi }
            if segment.start + longestDuration <= time { return nil }
            index -= 1
        }
        return nil
    }
}

// MARK: - The options

/// Every knob of the isolation, named.
///
/// The defaults are the L-620 defaults: chosen from the geometry of the
/// window and the combs, MEASURED on the synthetic voices of the test file,
/// and never tuned on real audio. A change to one is a visible change.
public struct PitchTrackedIsolationOptions: Equatable, Sendable {

    /// The STFT window length in samples — a power of two.
    public var fftSize: Int

    /// How far (in cents) a partial may sit from its equal-tempered place
    /// and still be claimed whole by its harmonic's comb.
    public var toleranceCents: Double
    /// A comb's half-width never falls below this many bins, whatever the
    /// frequency — the Hann main lobe is ±2 bins wide and a comb narrower
    /// than the lobe would filter the voice it is meant to keep.
    public var minimumHalfWidthBins: Double
    /// … and never exceeds this many bins, so a high harmonic's comb does not
    /// swallow its neighbours' partials.
    public var maximumHalfWidthBins: Double
    /// The fraction of the half-width over which a comb falls from 1 to 0 (a
    /// raised cosine). 0 ⇒ a hard edge.
    public var shoulderFraction: Double
    /// The roll-off of the harmonics' claims: harmonic h claims with weight
    /// `h^(−rollOff)`. A shared harmonic is split by these weights, so this
    /// is the prior for "whose partial is this" — 1 is a 1/h spectrum.
    public var harmonicRollOff: Double
    /// The amplitude kept by a SINGING part in the bins nobody claims.
    public var residualGain: Double
    /// The amplitude kept by a part that is NOT singing while others are.
    public var silentGain: Double
    /// The amplitude kept by every part in a frame nobody sings in.
    public var unvoicedGain: Double

    /// The window is the shortest power of two that lasts at least this long.
    public static let minimumWindowSeconds: Double = 0.17
    /// The hop is the window divided by this.
    public static let hopsPerWindow = 4

    public init(fftSize: Int,
                toleranceCents: Double = 80,
                minimumHalfWidthBins: Double = 2,
                maximumHalfWidthBins: Double = 12,
                shoulderFraction: Double = 0.4,
                harmonicRollOff: Double = 1,
                residualGain: Double = 0.063,
                silentGain: Double = 0.010,
                unvoicedGain: Double = 0.1255) {
        self.fftSize = fftSize
        self.toleranceCents = toleranceCents
        self.minimumHalfWidthBins = minimumHalfWidthBins
        self.maximumHalfWidthBins = maximumHalfWidthBins
        self.shoulderFraction = shoulderFraction
        self.harmonicRollOff = harmonicRollOff
        self.residualGain = residualGain
        self.silentGain = silentGain
        self.unvoicedGain = unvoicedGain
    }

    /// The options for a stem at `sampleRate`.
    ///
    /// The window is chosen for FREQUENCY resolution, because close low
    /// voices are the case that separates badly: at 44.1 kHz it is 8192
    /// samples (186 ms, 5.38 Hz bins), at which a baritone's fundamental a
    /// minor third above the bass's no longer sits inside the bass's comb.
    /// The price is time: a note's edges are smeared by about half the window.
    public static func standard(sampleRate: Double) -> PitchTrackedIsolationOptions {
        let minimum = max(64.0, minimumWindowSeconds * sampleRate)
        let fftSize = Int(pow(2.0, ceil(log2(minimum))))
        return PitchTrackedIsolationOptions(fftSize: fftSize)
    }

    /// The hop between two frames' centres, in samples.
    public var hopSize: Int { fftSize / Self.hopsPerWindow }

    /// The width of one bin, in Hz.
    public func binHz(sampleRate: Double) -> Double { sampleRate / Double(fftSize) }

    /// The window's duration in seconds at `sampleRate`.
    public func windowSeconds(sampleRate: Double) -> Double {
        Double(fftSize) / sampleRate
    }

    /// The lowest power of two the transform accepts.
    public static let minimumFFTSize = 64

    /// Throws when an option is outside its valid range (the message names it).
    public func validate() throws {
        guard fftSize >= Self.minimumFFTSize, fftSize & (fftSize - 1) == 0 else {
            throw PitchTrackedIsolation.IsolationError.invalidOptions(
                "fftSize must be a power of two of at least \(Self.minimumFFTSize) (got \(fftSize))")
        }
        guard toleranceCents.isFinite, toleranceCents >= 0, toleranceCents <= 300 else {
            throw PitchTrackedIsolation.IsolationError.invalidOptions(
                "toleranceCents must be in [0, 300] (got \(toleranceCents))")
        }
        guard minimumHalfWidthBins.isFinite, maximumHalfWidthBins.isFinite,
              minimumHalfWidthBins >= 0, maximumHalfWidthBins >= minimumHalfWidthBins else {
            throw PitchTrackedIsolation.IsolationError.invalidOptions(
                "the comb half-width must satisfy 0 ≤ minimum ≤ maximum "
                + "(got \(minimumHalfWidthBins)…\(maximumHalfWidthBins))")
        }
        guard shoulderFraction.isFinite, shoulderFraction >= 0, shoulderFraction < 1 else {
            throw PitchTrackedIsolation.IsolationError.invalidOptions(
                "shoulderFraction must be in [0, 1) (got \(shoulderFraction))")
        }
        guard harmonicRollOff.isFinite, harmonicRollOff >= 0 else {
            throw PitchTrackedIsolation.IsolationError.invalidOptions(
                "harmonicRollOff must be ≥ 0 (got \(harmonicRollOff))")
        }
        for (name, gain) in [("residualGain", residualGain), ("silentGain", silentGain),
                             ("unvoicedGain", unvoicedGain)] {
            guard gain.isFinite, gain >= 0, gain <= 1 else {
                throw PitchTrackedIsolation.IsolationError.invalidOptions(
                    "\(name) must be an amplitude in [0, 1] (got \(gain))")
            }
        }
    }
}

// MARK: - The isolation

/// The pitch-tracked isolation (L-620) — a best-effort separation with
/// audible bleed.
public enum PitchTrackedIsolation {

    /// The engine version to report for a stem made by this file.
    public static let version = "pitch-tracked-isolation-0.1.0"

    /// How often (in frames) the `checkpoint` closure is called.
    private static let checkpointStride = 64

    /// Called every ~64 frames while the split runs: report progress, or
    /// throw to cancel (the error ends the split and propagates verbatim).
    public typealias Checkpoint = @Sendable (_ frame: Int, _ frameCount: Int) throws -> Void

    public enum IsolationError: Error, Equatable, Sendable {
        /// The input held no samples.
        case emptyInput
        /// The input held a NaN or an infinity.
        case nonFiniteInput
        /// The sample rate was not a positive finite number.
        case invalidSampleRate(Double)
        /// An option was outside its valid range (the message names it).
        case invalidOptions(String)
    }

    /// Split the mixed vocal stem into one buffer per part.
    ///
    /// - Parameters:
    ///   - samples: the mixed vocal stem, ONE channel.
    ///   - sampleRate: the stem's sample rate.
    ///   - timeline: the pitch plan — the per-part note tracks the import
    ///     just produced.
    ///   - parts: the parts to produce. EVERY asked-for part gets a buffer,
    ///     including a part the plan never mentions (it is the input at the
    ///     floors, never a dropped key).
    ///   - options: the configuration.
    ///   - checkpoint: called every ~64 frames with the frame's index and the
    ///     frame count, so the caller can report progress and cancel (a
    ///     thrown error ends the split and propagates).
    /// - Returns: one buffer per part, the input's length, the input's rate.
    ///   The buffers do not sum to the input: the floors add a little, the
    ///   shared harmonics split, and what nobody claims is mostly dropped.
    public static func isolate(samples: [Float],
                               sampleRate: Double,
                               timeline: VoicePitchTimeline,
                               parts: [Part],
                               options: PitchTrackedIsolationOptions,
                               checkpoint: Checkpoint? = nil) throws -> [Part: [Float]] {
        try options.validate()
        guard sampleRate.isFinite, sampleRate > 0 else {
            throw IsolationError.invalidSampleRate(sampleRate)
        }
        guard !samples.isEmpty else { throw IsolationError.emptyInput }
        for sample in samples where !sample.isFinite { throw IsolationError.nonFiniteInput }

        let asked = orderedParts(parts)
        guard !asked.isEmpty else { return [:] }
        let length = samples.count

        // A plan with no notes is one long rest: every lane is the input at
        // the unvoiced floor. The frames would only say the same thing once
        // per hop.
        if timeline.isEmpty {
            var rested: [Part: [Float]] = [:]
            let gain = Float(options.unvoicedGain)
            for part in asked { rested[part] = samples.map { gain * $0 } }
            return rested
        }

        let layout = Layout(options: options, sampleRate: sampleRate, length: length)
        try checkpoint?(0, layout.frameCount)
        let n = options.fftSize
        let bins = layout.halfWindow + 1
        let fft = ComplexFFT(size: n)

        var real = [Double](repeating: 0, count: n)
        var imag = [Double](repeating: 0, count: n)
        var maskedReal = [Double](repeating: 0, count: n)
        var maskedImag = [Double](repeating: 0, count: n)
        // Lane buffers are indexed by the part's position in `asked`.
        var lanes: [[Float]] = (0..<asked.count).map { _ in [Float](repeating: 0, count: length) }
        var combs: [[Double]] = asked.map { _ in [Double](repeating: 0, count: bins) }
        var isActive = [Bool](repeating: false, count: asked.count)
        var total = [Double](repeating: 0, count: bins)
        var combCache: [Int: [Double]] = [:]

        for frame in 0..<layout.frameCount {
            // (Frame 0 was reported before the loop, with the frame count.)
            if frame > 0 && frame % checkpointStride == 0 {
                try checkpoint?(frame, layout.frameCount)
            }
            let center = frame * layout.hop
            let from = Double(max(0, center - layout.halfWindow)) / sampleRate
            let to = Double(min(length, center + layout.halfWindow)) / sampleRate
            layout.windowedFrame(center: center, samples: samples,
                                 real: &real, imag: &imag)

            // 1. The combs of this frame — every pitch each part sings
            //    anywhere inside the window.
            var anyActive = false
            for p in asked.indices {
                let midis = timeline.pitches(of: asked[p], intersectingFrom: from, to: to)
                guard !midis.isEmpty else {
                    isActive[p] = false
                    continue
                }
                anyActive = true
                isActive[p] = true
                for k in 0..<bins { combs[p][k] = 0 }
                for midi in midis {
                    let comb = combCache[midi]
                        ?? self.comb(midi: midi, options: options, sampleRate: sampleRate)
                    combCache[midi] = comb
                    for k in 0..<bins { combs[p][k] = max(combs[p][k], comb[k]) }
                }
            }

            // 2. The lanes whose mask is flat need no transform: a constant
            //    gain on a spectrum is the same gain on the frame.
            for p in asked.indices where !isActive[p] {
                layout.accumulate(into: &lanes[p], center: center,
                                  gain: anyActive ? options.silentGain : options.unvoicedGain,
                                  buffer: real)
            }
            guard anyActive else { continue }

            // 3. Who claims each bin, and by how much in total.
            for k in 0..<bins {
                var sum = 0.0
                for p in asked.indices where isActive[p] { sum += combs[p][k] }
                total[k] = sum
            }

            // 4. The frame's spectrum — once, shared by every active lane.
            fft.forward(real: &real, imag: &imag)

            // 5. The active lanes: the ratio mask, mirrored, back to time.
            for p in asked.indices where isActive[p] {
                applyMask(real: real, imag: imag, comb: combs[p], total: total,
                          residualGain: options.residualGain,
                          intoReal: &maskedReal, intoImag: &maskedImag)
                fft.inverse(real: &maskedReal, imag: &maskedImag)
                layout.accumulate(into: &lanes[p], center: center,
                                  gain: 1 / Double(n), buffer: maskedReal)
            }
        }

        var result: [Part: [Float]] = [:]
        result.reserveCapacity(asked.count)
        for (p, part) in asked.enumerated() { result[part] = lanes[p] }
        return result
    }

    /// One note's claim on the spectrum: 1 at the fundamental and its
    /// harmonics, falling off through a raised-cosine shoulder, 0 between.
    ///
    /// Exposed so a test or a benchmark can inspect the mask's plan without
    /// running a split.
    public static func comb(midi: Int,
                            options: PitchTrackedIsolationOptions,
                            sampleRate: Double) -> [Double] {
        let bins = options.fftSize / 2 + 1
        let binHz = options.binHz(sampleRate: sampleRate)
        let nyquist = sampleRate / 2
        var comb = [Double](repeating: 0, count: bins)
        let f0 = 440.0 * pow(2.0, (Double(midi) - 69.0) / 12.0)
        guard f0.isFinite, f0 > 0, f0 < nyquist else { return comb }
        let ratio = pow(2.0, options.toleranceCents / 1200.0) - 1.0
        let lower = options.minimumHalfWidthBins * binHz
        let upper = max(lower, options.maximumHalfWidthBins * binHz)
        var harmonic = 1
        while true {
            let frequency = Double(harmonic) * f0
            guard frequency < nyquist else { break }
            let weight = pow(Double(harmonic), -options.harmonicRollOff)
            guard weight >= 0.001 else { break }
            let halfWidth = min(max(frequency * ratio, lower), upper)
            let core = halfWidth * (1.0 - options.shoulderFraction)
            let shoulder = halfWidth - core
            let first = max(0, Int(((frequency - halfWidth) / binHz).rounded(.down)))
            let last = min(bins - 1, Int(((frequency + halfWidth) / binHz).rounded(.up)))
            for k in first...last {
                let distance = abs(Double(k) * binHz - frequency)
                let value: Double
                if distance <= core {
                    value = 1
                } else if distance >= halfWidth {
                    // The bin range is rounded outwards, so its last bins can
                    // sit past the comb's edge — and a raised cosine RISES
                    // again beyond its own end. They claim nothing.
                    value = 0
                } else if shoulder > 0 {
                    value = 0.5 * (1 + cos(.pi * (distance - core) / shoulder))
                } else {
                    value = 0
                }
                comb[k] = max(comb[k], value * weight)
            }
            harmonic += 1
        }
        return comb
    }

    // MARK: - Internals

    /// The asked-for parts, unique, in the contract's display order.
    private static func orderedParts(_ parts: [Part]) -> [Part] {
        var seen = Set<Part>()
        var unique: [Part] = []
        for part in parts where !seen.contains(part) {
            seen.insert(part)
            unique.append(part)
        }
        return unique.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// The ratio mask on a frame's spectrum, with the Hermitian mirror.
    private static func applyMask(real: [Double], imag: [Double],
                                  comb: [Double], total: [Double], residualGain: Double,
                                  intoReal: inout [Double], intoImag: inout [Double]) {
        let n = real.count
        let halfWindow = n / 2
        intoReal.withUnsafeMutableBufferPointer { outReal in
            intoImag.withUnsafeMutableBufferPointer { outImag in
                real.withUnsafeBufferPointer { inReal in
                    imag.withUnsafeBufferPointer { inImag in
                        comb.withUnsafeBufferPointer { claim in
                            total.withUnsafeBufferPointer { sum in
                                for k in 0...halfWindow {
                                    // A bin this part does not claim is the
                                    // residual; a claimed bin is its share.
                                    let mask = claim[k] > 0
                                        ? max(claim[k] / sum[k], residualGain)
                                        : residualGain
                                    outReal[k] = inReal[k] * mask
                                    outImag[k] = inImag[k] * mask
                                }
                                // The real signal's spectrum is conjugate-symmetric.
                                for k in 1..<halfWindow {
                                    outReal[n - k] = outReal[k]
                                    outImag[n - k] = -outImag[k]
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    /// The unmasked round trip — the identity the masked path relies on.
    ///
    /// Not a public step: it exists so a test can prove that the windows, the
    /// overlap-add and its normalisation turn a frame stream back into the
    /// input when the mask is 1 everywhere.
    static func roundTrip(samples: [Float], sampleRate: Double,
                          options: PitchTrackedIsolationOptions) throws -> [Float] {
        try options.validate()
        guard sampleRate.isFinite, sampleRate > 0 else {
            throw IsolationError.invalidSampleRate(sampleRate)
        }
        guard !samples.isEmpty else { throw IsolationError.emptyInput }
        for sample in samples where !sample.isFinite { throw IsolationError.nonFiniteInput }

        let layout = Layout(options: options, sampleRate: sampleRate, length: samples.count)
        let n = options.fftSize
        let fft = ComplexFFT(size: n)
        var real = [Double](repeating: 0, count: n)
        var imag = [Double](repeating: 0, count: n)
        var output = [Float](repeating: 0, count: samples.count)
        for frame in 0..<layout.frameCount {
            let center = frame * layout.hop
            layout.windowedFrame(center: center, samples: samples, real: &real, imag: &imag)
            fft.forward(real: &real, imag: &imag)
            fft.inverse(real: &real, imag: &imag)
            layout.accumulate(into: &output, center: center, gain: 1 / Double(n), buffer: real)
        }
        return output
    }

    /// The windows, the frame grid and the overlap-add normalisation of one
    /// split — everything about the STFT that does not depend on the plan.
    private struct Layout {
        let size: Int
        let hop: Int
        let halfWindow: Int
        let length: Int
        let frameCount: Int
        let analysis: [Double]
        let synthesis: [Double]
        /// Σ (analysis · synthesis) over the frames covering each sample.
        let norm: [Double]

        init(options: PitchTrackedIsolationOptions, sampleRate: Double, length: Int) {
            let size = options.fftSize
            let hop = options.hopSize
            let halfWindow = size / 2
            let hops = PitchTrackedIsolationOptions.hopsPerWindow
            self.size = size
            self.hop = hop
            self.halfWindow = halfWindow
            self.length = length
            // Frame centres run 0, hop, 2·hop…; a frame's window reaches
            // `halfWindow` either side of its centre. The last frame is the
            // first one whose window no longer reaches the last sample.
            self.frameCount = (length - 1) / hop + hops / 2 + 1

            var analysis = [Double](repeating: 0, count: size)
            var synthesis = [Double](repeating: 0, count: size)
            for j in 0..<size {
                // The PERIODIC Hann (w[0] = 0), the one overlap-add sums.
                let window = 0.5 * (1 - cos(2 * .pi * Double(j) / Double(size)))
                analysis[j] = window
                synthesis[j] = window.squareRoot()
            }
            self.analysis = analysis
            self.synthesis = synthesis

            // Away from the two ends every sample is covered by exactly
            // `hops` frames, so the sum is periodic with the hop.
            var period = [Double](repeating: 0, count: hop)
            for r in 0..<hop {
                var sum = 0.0
                for k in 0..<hops {
                    let j = r + k * hop
                    sum += analysis[j] * synthesis[j]
                }
                period[r] = sum
            }
            var norm = [Double](repeating: 0, count: length)
            for i in 0..<length {
                if i >= halfWindow && i <= length - 1 - halfWindow {
                    norm[i] = period[i % hop]
                    continue
                }
                var sum = 0.0
                var k = 0
                while k < frameCount {
                    let j = i - k * hop + halfWindow
                    if j < 0 { break }
                    if j < size { sum += analysis[j] * synthesis[j] }
                    k += 1
                }
                norm[i] = sum
            }
            self.norm = norm
        }

        /// The analysis-windowed frame centred on input sample `center`.
        func windowedFrame(center: Int, samples: [Float],
                           real: inout [Double], imag: inout [Double]) {
            let start = center - halfWindow
            real.withUnsafeMutableBufferPointer { out in
                analysis.withUnsafeBufferPointer { window in
                    samples.withUnsafeBufferPointer { input in
                        if start >= 0 && start + size <= length {
                            for j in 0..<size { out[j] = Double(input[start + j]) * window[j] }
                        } else {
                            for j in 0..<size {
                                let i = start + j
                                out[j] = (i >= 0 && i < length)
                                    ? Double(input[i]) * window[j]
                                    : 0
                            }
                        }
                    }
                }
            }
            for j in 0..<size { imag[j] = 0 }
        }

        /// Add one synthesised frame (already scaled) into a lane.
        func accumulate(into lane: inout [Float], center: Int, gain: Double, buffer: [Double]) {
            let start = center - halfWindow
            let first = max(0, -start)
            let last = min(size, length - start)
            guard first < last else { return }
            lane.withUnsafeMutableBufferPointer { out in
                norm.withUnsafeBufferPointer { weight in
                    buffer.withUnsafeBufferPointer { frame in
                        synthesis.withUnsafeBufferPointer { window in
                            for j in first..<last {
                                let i = start + j
                                let total = weight[i]
                                if total > 1e-12 {
                                    out[i] += Float(frame[j] * window[j] * gain / total)
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
