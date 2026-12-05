import XCTest
@testable import EngineCore

// L-620 · The complex FFT's tests.
//
// A sign error in a transform is a SILENT one: the mask would still "work"
// and the stems would still sound like something. So this file checks the
// transform against the definition (a naive O(N²) DFT), against the two
// algebraic identities the masked STFT relies on, and against two spectra
// whose shape is known by heart.

final class ComplexFFTTests: XCTestCase {

    // MARK: - Against the definition

    func testForwardMatchesTheNaiveDFT() {
        for size in [2, 8, 64, 256] {
            let (real, imag) = deterministicPair(count: size, seed: UInt64(size))
            var outReal = real
            var outImag = imag
            ComplexFFT(size: size).forward(real: &outReal, imag: &outImag)
            for k in 0..<size {
                let (expectedReal, expectedImag) = naiveDFT(real: real, imag: imag, k: k)
                XCTAssertEqual(outReal[k], expectedReal, accuracy: 1e-9,
                               "real part, size \(size), bin \(k)")
                XCTAssertEqual(outImag[k], expectedImag, accuracy: 1e-9,
                               "imaginary part, size \(size), bin \(k)")
            }
        }
    }

    func testTheInverseTransformIsTheMirroredForwardTransform() {
        // With the e^(+i) kernel, inverse(x)[k] == forward(x)[(N − k) mod N]
        // — the definition of "the other direction" for an unnormalized
        // transform, for COMPLEX input (no conjugation: that only appears
        // for a real signal).
        let size = 128
        let (real, imag) = deterministicPair(count: size, seed: 7)
        var forwardReal = real
        var forwardImag = imag
        ComplexFFT(size: size).forward(real: &forwardReal, imag: &forwardImag)
        var inverseReal = real
        var inverseImag = imag
        ComplexFFT(size: size).inverse(real: &inverseReal, imag: &inverseImag)
        for k in 0..<size {
            let mirrored = (size - k) % size
            XCTAssertEqual(inverseReal[k], forwardReal[mirrored], accuracy: 1e-9)
            XCTAssertEqual(inverseImag[k], forwardImag[mirrored], accuracy: 1e-9)
        }
    }

    // MARK: - The identities

    func testInverseUndoesForwardUpToTheScale() {
        for size in [8, 256, 1024, 4096] {
            let (real, imag) = deterministicPair(count: size, seed: 11)
            var outReal = real
            var outImag = imag
            let fft = ComplexFFT(size: size)
            fft.forward(real: &outReal, imag: &outImag)
            fft.inverse(real: &outReal, imag: &outImag)
            for n in 0..<size {
                XCTAssertEqual(outReal[n] / Double(size), real[n], accuracy: 1e-12,
                               "real, size \(size), sample \(n)")
                XCTAssertEqual(outImag[n] / Double(size), imag[n], accuracy: 1e-12,
                               "imaginary, size \(size), sample \(n)")
            }
        }
    }

    func testTheTransformAcceptsLongerBuffers() {
        // The STFT hands over arrays of exactly `size`; a caller with a
        // longer buffer must still get its first `size` values transformed
        // and the rest left alone.
        let size = 16
        let source = (0..<40).map { sin(Double($0)) }
        var real = source
        var imag = [Double](repeating: 0, count: 40)
        ComplexFFT(size: size).forward(real: &real, imag: &imag)
        let head = Array(source.prefix(size))
        for k in [0, 3, size - 1] {
            let (expectedReal, expectedImag) = naiveDFT(real: head,
                                                         imag: [Double](repeating: 0, count: size),
                                                         k: k)
            XCTAssertEqual(real[k], expectedReal, accuracy: 1e-9)
            XCTAssertEqual(imag[k], expectedImag, accuracy: 1e-9)
        }
        for index in size..<40 {
            XCTAssertEqual(real[index], source[index], accuracy: 0)
            XCTAssertEqual(imag[index], 0, accuracy: 0)
        }
    }

    // MARK: - The known spectra

    func testACConstantIsAnImpulseAtZero() {
        let size = 64
        var real = [Double](repeating: 0.75, count: size)
        var imag = [Double](repeating: 0, count: size)
        ComplexFFT(size: size).forward(real: &real, imag: &imag)
        XCTAssertEqual(real[0], 0.75 * Double(size), accuracy: 1e-9)
        for k in 1..<size {
            XCTAssertEqual(real[k], 0, accuracy: 1e-9)
            XCTAssertEqual(imag[k], 0, accuracy: 1e-9)
        }
    }

    func testASinePeaksAtItsBinAndItsMirror() {
        // sin(2π·k·n/N) = (e^{+iωn} − e^{−iωn}) / 2i: the forward transform
        // (e^{−iωkn}) puts +N/2·(−i) at bin k and its conjugate at N − k.
        let size = 128
        let bin = 10
        var real = (0..<size).map { sin(2 * .pi * Double(bin) * Double($0) / Double(size)) }
        var imag = [Double](repeating: 0, count: size)
        ComplexFFT(size: size).forward(real: &real, imag: &imag)
        XCTAssertEqual(real[bin], 0, accuracy: 1e-9)
        XCTAssertEqual(imag[bin], -Double(size) / 2, accuracy: 1e-9)
        XCTAssertEqual(real[size - bin], 0, accuracy: 1e-9)
        XCTAssertEqual(imag[size - bin], Double(size) / 2, accuracy: 1e-9)
        for k in 0..<size where k != bin && k != size - bin {
            XCTAssertEqual(real[k], 0, accuracy: 1e-9)
            XCTAssertEqual(imag[k], 0, accuracy: 1e-9)
        }
    }

    // MARK: - Helpers

    /// A deterministic pseudo-random pair in [−1, 1]².
    private func deterministicPair(count: Int, seed: UInt64) -> ([Double], [Double]) {
        var state = seed &* 0x9E37_79B9_7F4A_7C15 | 1
        var real: [Double] = []
        var imag: [Double] = []
        real.reserveCapacity(count)
        imag.reserveCapacity(count)
        for _ in 0..<count {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            real.append(Double(Int64(bitPattern: state >> 11)) / Double(Int64.max))
            state = state &* 6364136223846793005 &+ 1442695040888963407
            imag.append(Double(Int64(bitPattern: state >> 11)) / Double(Int64.max))
        }
        return (real, imag)
    }

    /// X[k] = Σ x[n]·e^(−2πi·kn/N), straight from the definition.
    private func naiveDFT(real: [Double], imag: [Double], k: Int) -> (Double, Double) {
        let n = real.count
        var sumReal = 0.0
        var sumImag = 0.0
        for index in 0..<n {
            let angle = -2 * .pi * Double(k) * Double(index) / Double(n)
            let c = cos(angle)
            let s = sin(angle)
            sumReal += real[index] * c - imag[index] * s
            sumImag += real[index] * s + imag[index] * c
        }
        return (sumReal, sumImag)
    }
}
