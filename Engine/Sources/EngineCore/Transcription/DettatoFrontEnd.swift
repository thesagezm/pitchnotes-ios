import Foundation

// R-07 (PAUL lane, under D-67's solo deviation) · dettato's HCQT FRONT END —
// the native port of upstream's `dettato/transcriber/frontend.py`.
//
// WHY A NATIVE PORT: `torch.stft` has no ONNX equivalent, so the exported
// graph starts AFTER the front end (see `scripts/models/export_dettato_onnx.py`).
// The app has to compute the spectrogram itself; this file is that
// computation, transcribed from upstream's numpy/torch code.
//
// THE MATH (upstream, one for one):
//   · 16 kHz mono, hop 160 (10 ms);
//   · a 2048-point Hann-windowed STFT with ZERO padding (torch.stft's
//     centre=True + pad_mode="constant"), and a second 512-point STFT for the
//     sharp-onset channel;
//   · the POWER spectrum (|X|²) is projected onto a triangular log-frequency
//     filterbank (3 bins per semitone from 27.5 Hz), every row normalised to
//     sum 1, and the result is logged (natural log, eps 1e-5);
//   · one channel per harmonic: the log-frequency axis is SHIFTED so that
//     harmonic h of a note lands on the note's own bin.  The shifts are
//     round(36·log2 h) bins: -36, 0, 36, 57, 72, 84, 93, 101 — so the
//     filterbank spans 425 bins (288 + 101 - (-36)) from 13.75 Hz;
//   · the frame count is `n // hop` (torch.stft produces one frame more; the
//     last one is dropped upstream).
//
// PORTABILITY: Foundation only — the transform is the repo's own `ComplexFFT`
// (no vDSP / Accelerate), so the sibling ports (AGENTS §0) reuse this file
// unchanged.  A device build may later bind the FFT to Accelerate; the
// arithmetic stays exactly the same.
//
// HONESTY: this is a NUMERIC port, not a new detector.  Its parity against
// upstream is measured by the R-07 golden-vector test
// (Tests/EngineCoreTests/DettatoFrontEndTests.swift).

/// The front end's output — the ONNX graph's input, in the ONNX layout.
public struct DettatoSpectrogram: Sendable {
    /// The number of channels (one per harmonic + one per extra window).
    public let channels: Int
    /// The number of frames (10 ms each).
    public let frames: Int
    /// The number of log-frequency bins per frame (288).
    public let bins: Int
    /// The values, channel-major: `data[(channel * frames + frame) * bins + bin]`
    /// — the shape the exported graph expects, (1, C, T, F).
    public let data: [Float]

    public init(channels: Int, frames: Int, bins: Int, data: [Float]) {
        self.channels = channels
        self.frames = frames
        self.bins = bins
        self.data = data
    }
}

/// dettato's HCQT front end.
public struct DettatoFrontEnd: Sendable {

    // MARK: - upstream's constants

    /// dettato's sample rate (the front end runs at 16 kHz mono).
    public static let sampleRate = 16000
    /// The spectrogram hop — 10 ms.
    public static let hop = 160
    /// The log-frequency bins per frame (3 per semitone from A0).
    public static let nBins = 288
    /// The bins per semitone of the log-frequency axis.
    public static let binsPerSemitone = 3
    /// The lowest log-frequency centre (A0, 27.5 Hz).
    public static let fmin = 27.5
    /// The log epsilon (upstream's `log_eps`).
    public static let logEpsilon: Float = 1e-5

    // MARK: - the configuration

    /// The long STFT's size (upstream's `n_fft`).
    public let nFFT: Int
    /// The harmonics (one channel each).
    public let harmonics: [Double]
    /// The extra (shorter) STFTs — one extra channel each.
    public let extraNFFTs: [Int]
    /// The harmonic shifts, in bins.
    public let shifts: [Int]
    /// The lowest shift (the filterbank starts there).
    public let lowShift: Int

    /// One filterbank row — the triangle's non-zero span only.
    ///
    /// The dense upstream row is zero everywhere outside the triangle, so the
    /// sparse form is the SAME matrix with the zeros dropped (the row is
    /// normalised over its support either way).
    struct Row: Sendable {
        /// The first FFT bin with a non-zero weight.
        let start: Int
        /// The weights (already normalised to sum 1).
        let weights: [Float]
    }

    private let filterbank: [Row]
    private let extraFilterbanks: [[Row]]
    private let window: [Float]
    private let extraWindows: [[Float]]
    private let fft: ComplexFFT
    private let extraFFTs: [ComplexFFT]

    /// - Parameters:
    ///   - nFFT: the long STFT's size (upstream: 2048).
    ///   - harmonics: the harmonics (upstream: 0.5, 1, 2, 3, 4, 5, 6, 7).
    ///   - extraNFFTs: the extra STFT sizes (upstream: 512).
    public init(nFFT: Int = 2048,
                harmonics: [Double] = [0.5, 1, 2, 3, 4, 5, 6, 7],
                extraNFFTs: [Int] = [512]) {
        precondition(nFFT > 0 && nFFT & (nFFT - 1) == 0,
                     "DettatoFrontEnd needs a power-of-two nFFT (got \(nFFT))")
        self.nFFT = nFFT
        self.harmonics = harmonics
        self.extraNFFTs = extraNFFTs

        // upstream: shifts = [int(round(12 * bps * log2(h))) for h in harmonics]
        let shifts = harmonics.map { h -> Int in
            let raw = 12.0 * Double(Self.binsPerSemitone) * log2(h)
            return Int(raw.rounded(.toNearestOrEven))
        }
        self.shifts = shifts
        let low = min(0, shifts.min() ?? 0)
        let high = max(0, shifts.max() ?? 0)
        self.lowShift = low

        // upstream: the filterbank spans n_bins + high - low bins and starts at
        // fmin * 2**(low / (12 * bps)).
        let bankBins = Self.nBins + high - low
        let bankFmin = Self.fmin * pow(2.0, Double(low) / (12.0 * Double(Self.binsPerSemitone)))
        self.filterbank = (0..<bankBins).map { index in
            Self.filterbankRow(index: index, nFFT: nFFT, fmin: bankFmin)
        }
        self.extraFilterbanks = extraNFFTs.map { nf in
            (0..<Self.nBins).map { index in
                Self.filterbankRow(index: index, nFFT: nf, fmin: Self.fmin)
            }
        }

        self.window = Self.hannWindow(nFFT)
        self.extraWindows = extraNFFTs.map { Self.hannWindow($0) }
        self.fft = ComplexFFT(size: nFFT)
        self.extraFFTs = extraNFFTs.map { ComplexFFT(size: $0) }
    }

    /// The number of channels this front end produces.
    public var channelCount: Int { harmonics.count + extraNFFTs.count }

    /// The spectrogram of `audio` (16 kHz mono).
    ///
    /// - Returns: the (channels, frames, bins) values in the ONNX input layout.
    public func spectrogram(_ audio: [Float]) -> DettatoSpectrogram {
        let frames = audio.count / Self.hop
        guard frames > 0 else {
            return DettatoSpectrogram(channels: channelCount, frames: 0, bins: Self.nBins,
                                      data: [])
        }

        // ---- 1. the long window's power spectrum
        let nFreq = nFFT / 2 + 1
        var power = [Float](repeating: 0, count: frames * nFreq)
        Self.powerSpectrum(audio, nFFT: nFFT, window: window, fft: fft, frames: frames,
                           into: &power)

        // ---- 2. the log-frequency projection of the long window
        let bankCount = filterbank.count
        var logFreq = [Float](repeating: 0, count: frames * bankCount)
        for frame in 0..<frames {
            let row = frame * nFreq
            for (b, filter) in filterbank.enumerated() {
                var sum: Float = 0
                let base = row + filter.start
                for (i, weight) in filter.weights.enumerated() {
                    sum += weight * power[base + i]
                }
                logFreq[frame * bankCount + b] = Self.logged(sum)
            }
        }

        // ---- 3. the harmonic channels (the shifted slices of the log axis)
        var channels: [[Float]] = []
        channels.reserveCapacity(channelCount)
        let padValue = Self.logged(0)
        for shift in shifts {
            let start = shift - lowShift
            var channel = [Float](repeating: padValue, count: frames * Self.nBins)
            for frame in 0..<frames {
                let base = frame * bankCount
                let out = frame * Self.nBins
                for bin in 0..<Self.nBins {
                    let b = start + bin
                    if b >= 0 && b < bankCount {
                        channel[out + bin] = logFreq[base + b]
                    }
                }
            }
            channels.append(channel)
        }

        // ---- 4. the extra (shorter) windows — no shift, their own filterbank
        for (index, nf) in extraNFFTs.enumerated() {
            let nFreqX = nf / 2 + 1
            var powerX = [Float](repeating: 0, count: frames * nFreqX)
            Self.powerSpectrum(audio, nFFT: nf, window: extraWindows[index],
                               fft: extraFFTs[index], frames: frames, into: &powerX)
            var channel = [Float](repeating: 0, count: frames * Self.nBins)
            for frame in 0..<frames {
                let row = frame * nFreqX
                for (b, filter) in extraFilterbanks[index].enumerated() {
                    var sum: Float = 0
                    let base = row + filter.start
                    for (i, weight) in filter.weights.enumerated() {
                        sum += weight * powerX[base + i]
                    }
                    channel[frame * Self.nBins + b] = Self.logged(sum)
                }
            }
            channels.append(channel)
        }

        // ---- 5. the ONNX layout: (channels, frames, bins)
        var data = [Float](repeating: 0, count: channelCount * frames * Self.nBins)
        for (c, channel) in channels.enumerated() {
            let out = c * frames * Self.nBins
            for i in 0..<(frames * Self.nBins) {
                data[out + i] = channel[i]
            }
        }
        return DettatoSpectrogram(channels: channelCount, frames: frames,
                                  bins: Self.nBins, data: data)
    }

    // MARK: - the pieces (upstream's helpers, one for one)

    /// `torch.log(x + eps)` — the natural log, computed in Double and rounded
    /// to Float (upstream logs a float32 tensor; the difference is ~1e-7).
    private static func logged(_ value: Float) -> Float {
        Float(log(Double(value) + Double(logEpsilon)))
    }

    /// torch's PERIODIC Hann window: `0.5 - 0.5·cos(2πn/N)`.
    static func hannWindow(_ n: Int) -> [Float] {
        (0..<n).map { i in
            Float(0.5 - 0.5 * cos(2.0 * Double.pi * Double(i) / Double(n)))
        }
    }

    /// upstream's `logfreq_filterbank` — ONE row, kept sparse.
    ///
    /// The triangle is centred on `fmin · 2^(index / (12·bps))`, half as wide
    /// as one semitone/3 on each side, but at least `min_width_bins` FFT bins
    /// wide; the weights rise linearly to the centre and fall linearly after
    /// it, and the row is normalised to sum 1.
    static func filterbankRow(index: Int, nFFT: Int, fmin: Double,
                              bps: Double = Double(binsPerSemitone),
                              minWidthBins: Double = 2.0) -> Row {
        let nFreq = nFFT / 2 + 1
        let step = Double(Self.sampleRate) / Double(nFFT)
        let centre = fmin * pow(2.0, Double(index) / (12.0 * bps))
        let halfLo = centre * pow(2.0, -1.0 / (12.0 * bps))
        let halfHi = centre * pow(2.0, 1.0 / (12.0 * bps))
        let width = max(halfHi - halfLo, minWidthBins * Double(Self.sampleRate) / Double(nFFT))
        let lo = centre - width / 2
        let hi = centre + width / 2

        // the support: the bins whose frequency lies strictly inside (lo, hi)
        var start = 0
        var end = -1
        for k in 0..<nFreq {
            let f = Double(k) * step
            if f > lo && f < hi {
                if end < start { start = k }
                end = k
            }
        }
        guard end >= start else { return Row(start: 0, weights: []) }

        var values = [Double](repeating: 0, count: end - start + 1)
        var sum = 0.0
        for k in start...end {
            let f = Double(k) * step
            let up = (f - lo) / max(centre - lo, 1e-9)
            let down = (hi - f) / max(hi - centre, 1e-9)
            let value = max(0.0, min(up, down))
            values[k - start] = value
            sum += value
        }
        guard sum > 0 else { return Row(start: 0, weights: []) }
        let weights = values.map { Float($0 / sum) }
        return Row(start: start, weights: weights)
    }

    /// The STFT's power spectrum — the frames' |X|².
    ///
    /// The framing is torch.stft's `center=True, pad_mode="constant"`: the
    /// signal is conceptually zero-padded by `nFFT / 2` at both ends and the
    /// frames are cut from the PADDED signal, so frame t starts at
    /// `t·hop - nFFT/2` in the original signal's coordinates (the samples
    /// before 0 and after the end are zeros).
    ///
    /// NOTE: this is NOT `nFFT/2 + t·hop` — that would shift every frame by a
    /// whole window (2048 samples = 128 ms) and land the spectrogram on the
    /// wrong audio.  The numpy mirror (scratch/r05/hcqt_reference.py) caught
    /// exactly that during R-07.
    private static func powerSpectrum(_ audio: [Float], nFFT: Int, window: [Float],
                                      fft: ComplexFFT, frames: Int,
                                      into power: inout [Float]) {
        let nFreq = nFFT / 2 + 1
        let half = nFFT / 2
        var real = [Double](repeating: 0, count: nFFT)
        var imaginary = [Double](repeating: 0, count: nFFT)
        for frame in 0..<frames {
            let base = frame * hop - half
            for i in 0..<nFFT {
                let index = base + i
                if index >= 0 && index < audio.count {
                    real[i] = Double(audio[index] * window[i])
                } else {
                    real[i] = 0
                }
                imaginary[i] = 0
            }
            fft.forward(real: &real, imag: &imaginary)
            let out = frame * nFreq
            for k in 0..<nFreq {
                let re = real[k]
                let im = imaginary[k]
                power[out + k] = Float(re * re + im * im)
            }
        }
    }
}
