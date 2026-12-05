import Foundation

/// An iterative radix-2 complex FFT (Cooley–Tukey), dependency-free.
///
/// WHY A NEW TRANSFORM: the only FFT EngineCore had is `Radix2FFT`
/// (Import/TuningEstimator.swift) — internal and MAGNITUDE-ONLY, because a
/// tuning estimate only needs to know how much energy sits at a pitch. A
/// MASK needs the complex spectrum: the mask is applied bin by bin to the
/// real AND the imaginary parts, and the result has to come BACK to the
/// time domain — so this type carries a forward AND an inverse transform
/// (L-620, the per-voice split's stem path).
///
/// THE CONVENTIONS (stated, because a sign error here is a silent one):
///   · `forward`  computes X[k] = Σ x[n]·e^(−2πi·kn/N)   (UNNORMALIZED);
///   · `inverse`  computes x[n] = Σ X[k]·e^(+2πi·kn/N)   (UNNORMALIZED — the
///     caller scales by 1/N), so `inverse(forward(x)) == N·x`.
///
/// PORTABILITY: Foundation-only — no vDSP / Accelerate (AGENTS §0; the
/// sibling ports reuse it unchanged). The butterflies run on raw pointers
/// because this is the per-voice split's hottest loop and a checked index is
/// a third of the arithmetic.
public struct ComplexFFT: Sendable {

    /// The transform length (a power of two).
    public let size: Int

    private let cosTable: [Double]
    private let sinTable: [Double]
    private let reversal: [Int]

    /// - Precondition: `size` is a power of two ≥ 2.
    public init(size: Int) {
        precondition(size >= 2 && size & (size - 1) == 0,
                     "ComplexFFT needs a power-of-two size (got \(size))")
        self.size = size
        let half = size / 2
        var cosTable = [Double](repeating: 0, count: half)
        var sinTable = [Double](repeating: 0, count: half)
        for j in 0..<half {
            // Computed from the angle directly (never recursively) so the
            // twiddles are exact to the last bit at every size.
            let angle = 2.0 * Double.pi * Double(j) / Double(size)
            cosTable[j] = cos(angle)
            sinTable[j] = sin(angle)
        }
        self.cosTable = cosTable
        self.sinTable = sinTable
        var reversal = [Int](repeating: 0, count: size)
        let bits = size.trailingZeroBitCount
        for i in 0..<size {
            var r = 0
            var v = i
            for _ in 0..<bits {
                r = (r << 1) | (v & 1)
                v >>= 1
            }
            reversal[i] = r
        }
        self.reversal = reversal
    }

    /// The in-place forward transform. `real` and `imag` must hold at least
    /// `size` values each (the first `size` are transformed).
    public func forward(real: inout [Double], imag: inout [Double]) {
        transform(real: &real, imag: &imag, inverse: false)
    }

    /// The in-place INVERSE transform (unnormalized: the caller scales by
    /// `1 / size`). `real` and `imag` must hold at least `size` values each.
    public func inverse(real: inout [Double], imag: inout [Double]) {
        transform(real: &real, imag: &imag, inverse: true)
    }

    private func transform(real: inout [Double], imag: inout [Double], inverse: Bool) {
        let n = size
        precondition(real.count >= n && imag.count >= n,
                     "ComplexFFT(\(n)) needs \(n) values per array")
        real.withUnsafeMutableBufferPointer { re in
            imag.withUnsafeMutableBufferPointer { im in
                // Decimation in time starts from the bit-reversed order.
                for i in 0..<n {
                    let j = reversal[i]
                    if j > i {
                        let tr = re[i]
                        re[i] = re[j]
                        re[j] = tr
                        let ti = im[i]
                        im[i] = im[j]
                        im[j] = ti
                    }
                }
                cosTable.withUnsafeBufferPointer { cos in
                    sinTable.withUnsafeBufferPointer { sin in
                        var m = 2
                        var half = 1
                        var stride = n / 2
                        while m <= n {
                            var base = 0
                            while base < n {
                                var k = 0
                                var twiddle = 0
                                while k < half {
                                    let c = cos[twiddle]
                                    // forward: e^(−iθ) = cos − i·sin;  inverse: e^(+iθ).
                                    let s = inverse ? sin[twiddle] : -sin[twiddle]
                                    let i0 = base + k
                                    let i1 = i0 + half
                                    let re1 = re[i1]
                                    let im1 = im[i1]
                                    let tr = re1 * c - im1 * s
                                    let ti = re1 * s + im1 * c
                                    re[i1] = re[i0] - tr
                                    im[i1] = im[i0] - ti
                                    re[i0] += tr
                                    im[i0] += ti
                                    k += 1
                                    twiddle += stride
                                }
                                base += m
                            }
                            m <<= 1
                            half <<= 1
                            stride >>= 1
                        }
                    }
                }
            }
        }
    }
}
