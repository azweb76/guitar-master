import Accelerate
import Foundation

/// Hann-windowed power spectrum of a fixed-size real frame (vDSP DFT).
final class Spectrum {
    let size: Int
    let sampleRate: Double
    private let setup: vDSP_DFT_Setup
    private var window: [Float]
    private var windowed: [Float]
    private var evens: [Float]
    private var odds: [Float]
    private var outReal: [Float]
    private var outImag: [Float]
    /// Power per bin, `size / 2` bins; bin k is at `k * sampleRate / size` Hz.
    private(set) var power: [Float]

    init(size: Int, sampleRate: Double) {
        precondition(size >= 32 && size & (size - 1) == 0, "size must be a power of two")
        self.size = size
        self.sampleRate = sampleRate
        guard let s = vDSP_DFT_zrop_CreateSetup(nil, vDSP_Length(size), .FORWARD) else {
            fatalError("vDSP DFT setup failed for size \(size)")
        }
        setup = s
        window = vDSP.window(ofType: Float.self, usingSequence: .hanningDenormalized, count: size, isHalfWindow: false)
        windowed = [Float](repeating: 0, count: size)
        evens = [Float](repeating: 0, count: size / 2)
        odds = [Float](repeating: 0, count: size / 2)
        outReal = [Float](repeating: 0, count: size / 2)
        outImag = [Float](repeating: 0, count: size / 2)
        power = [Float](repeating: 0, count: size / 2)
    }

    deinit { vDSP_DFT_DestroySetup(setup) }

    var binHz: Double { sampleRate / Double(size) }

    /// Computes `power` from the last `size` samples of `frame`.
    func compute(_ frame: UnsafeBufferPointer<Float>) {
        precondition(frame.count >= size)
        let start = frame.count - size
        vDSP.multiply(UnsafeBufferPointer(rebasing: frame[start...]), window, result: &windowed)
        for i in 0..<(size / 2) {
            evens[i] = windowed[2 * i]
            odds[i] = windowed[2 * i + 1]
        }
        vDSP_DFT_Execute(setup, evens, odds, &outReal, &outImag)
        // zrop packs Nyquist into imag[0]; DC power only.
        outImag[0] = 0
        outReal.withUnsafeMutableBufferPointer { re in
            outImag.withUnsafeMutableBufferPointer { im in
                var split = DSPSplitComplex(realp: re.baseAddress!, imagp: im.baseAddress!)
                vDSP_zvmags(&split, 1, &power, 1, vDSP_Length(size / 2))
            }
        }
    }
}
