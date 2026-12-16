import Accelerate
import Foundation

/// Lightweight 512-point real FFT analyzer built on Apple's Accelerate framework (vDSP).
/// Maps frequency bins logarithmically into 20 visual bands (Bass -> Mids -> Treble).
final class FFTSpectrumAnalyzer {
    private let fftSize = 512
    private let log2n: vDSP_Length = 9 // 2^9 = 512
    private let bandCount = 20
    private let fftSetup: FFTSetup?
    private var window: [Float]
    private var smoothed: [Float]

    init() {
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
        smoothed = [Float](repeating: 0, count: bandCount)
    }

    deinit {
        if let setup = fftSetup {
            vDSP_destroy_fftsetup(setup)
        }
    }

    func reset() -> [Float] {
        for i in 0..<bandCount {
            smoothed[i] *= 0.72
            if smoothed[i] < 0.005 { smoothed[i] = 0 }
        }
        return smoothed
    }

    func process(samples: UnsafeMutablePointer<Float>, frameCount: Int) -> [Float] {
        guard let setup = fftSetup, frameCount >= fftSize else {
            return smoothed
        }

        // Apply Hann window to first 512 samples
        var windowed = [Float](repeating: 0, count: fftSize)
        vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(fftSize))

        let halfN = fftSize / 2
        var real = [Float](repeating: 0, count: halfN)
        var imag = [Float](repeating: 0, count: halfN)
        var magnitudes = [Float](repeating: 0, count: halfN)

        real.withUnsafeMutableBufferPointer { realPtr in
            imag.withUnsafeMutableBufferPointer { imagPtr in
                guard let rBase = realPtr.baseAddress, let iBase = imagPtr.baseAddress else { return }
                var split = DSPSplitComplex(realp: rBase, imagp: iBase)

                windowed.withUnsafeBufferPointer { winPtr in
                    winPtr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { complexPtr in
                        vDSP_ctoz(complexPtr, 2, &split, 1, vDSP_Length(halfN))
                    }
                }

                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magnitudes, 1, vDSP_Length(halfN))
            }
        }

        // Logarithmic bin grouping into 20 bands (sub-bass on left, treble on right)
        let minBin = 1.0
        let maxBin = Double(halfN - 1)
        let ratio = pow(maxBin / minBin, 1.0 / Double(bandCount))

        var lower = minBin
        for band in 0..<bandCount {
            let upper = min(maxBin, lower * ratio)
            let startIdx = max(1, Int(floor(lower)))
            let endIdx = max(startIdx, Int(ceil(upper)))

            var sum: Float = 0
            var count = 0
            for bin in startIdx...endIdx where bin < halfN {
                sum += sqrtf(max(0, magnitudes[bin]))
                count += 1
            }

            let avg = count > 0 ? (sum / Float(count)) : 0
            // Scale & compress into visually energetic 0.0 ... 1.0 range
            let db = 20.0 * log10f(max(avg / Float(halfN), 1e-5))
            // Boost higher bands slightly to balance natural pink-noise music tilt
            let tiltBoost = Float(band) * 0.65
            let norm = max(0.0, min(1.0, (db + 52.0 + tiltBoost) / 48.0))

            if norm >= smoothed[band] {
                smoothed[band] = smoothed[band] + (norm - smoothed[band]) * 0.58
            } else {
                smoothed[band] = smoothed[band] + (norm - smoothed[band]) * 0.24
            }
            lower = upper
        }

        return smoothed
    }
}
