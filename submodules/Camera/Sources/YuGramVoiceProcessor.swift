import Foundation

/// A streaming effect for one PCM channel. Keep one instance per channel for a
/// recording so packet boundaries never reset the pitch, phase or delay line.
public final class YuGramVoiceProcessor {
    enum Effect: String {
        case high, low, robot, echo, radio
    }

    private let effect: Effect
    private let pitch: YuGramPitchShifter?
    private var delay: [Double]
    private var position = 0
    private var phase = 0.0
    private let phaseStep: Double
    private let bassAlpha: Double
    private let trebleAlpha: Double
    private var bass = 0.0
    private var treble = 0.0

    /// Returns nil for the default or an unknown effect, preserving the raw recording.
    public convenience init?(voice: String?, sampleRate: Double) {
        guard let voice, let effect = Effect(rawValue: voice), (8000 ... 192000).contains(sampleRate) else { return nil }
        self.init(effect: effect, sampleRate: sampleRate)
    }

    init(effect: Effect, sampleRate: Double) {
        self.effect = effect
        switch effect {
        case .high, .low:
            self.pitch = YuGramPitchShifter(sampleRate: sampleRate, ratio: effect == .high ? 1.33 : 0.75)
        default:
            self.pitch = nil
        }
        self.delay = effect == .echo ? Array(repeating: 0.0, count: Int((sampleRate * 0.18).rounded())) : []
        self.phaseStep = 2.0 * .pi * 82.0 / sampleRate
        self.bassAlpha = 1.0 - exp(-2.0 * .pi * 380.0 / sampleRate)
        self.trebleAlpha = 1.0 - exp(-2.0 * .pi * 3100.0 / sampleRate)
    }

    /// Samples in and out are normalized to the same full-scale range.
    func process(_ input: Double) -> Double {
        switch self.effect {
        case .high, .low:
            return self.pitch?.process(input) ?? input
        case .robot:
            let output = input * (0.18 + 0.82 * cos(self.phase))
            self.phase += self.phaseStep
            if self.phase >= 2.0 * .pi { self.phase -= 2.0 * .pi }
            return output
        case .echo:
            let previous = self.delay[self.position]
            self.delay[self.position] = 0.75 * input + 0.25 * previous
            self.position = (self.position + 1) % self.delay.count
            return 0.70 * input + 0.30 * previous
        case .radio:
            self.bass += self.bassAlpha * (input - self.bass)
            self.treble += self.trebleAlpha * (input - self.treble)
            return 0.72 * tanh(2.8 * (self.treble - self.bass))
        }
    }

    /// Change a complete mono voice-message packet in place, without changing its duration.
    public func processPCM(_ samples: UnsafeMutableBufferPointer<Int16>) {
        for index in samples.indices {
            let output = self.process(Double(samples[index]) / 32768.0)
            samples[index] = Int16(clamping: Int((output * 32768.0).rounded()))
        }
    }
}
