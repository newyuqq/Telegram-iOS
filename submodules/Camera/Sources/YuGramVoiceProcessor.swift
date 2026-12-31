import Foundation

/// A streaming effect for one PCM channel. Keep one instance per channel for a
/// recording so packet boundaries never reset the pitch, phase or delay line.
public final class YuGramVoiceProcessor {
    enum Effect: String {
        case high, low, robot, echo, radio, giant, helium, tremolo, crush, chorus, cave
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
        let ratio: Double?
        switch effect {
        case .high: ratio = 1.33
        case .low: ratio = 0.75
        case .giant: ratio = 0.55
        case .helium: ratio = 1.65
        default: ratio = nil
        }
        self.pitch = ratio.map { YuGramPitchShifter(sampleRate: sampleRate, ratio: $0) }

        let delayCount: Int
        switch effect {
        case .echo: delayCount = max(1, Int((sampleRate * 0.18).rounded()))
        case .chorus: delayCount = Int((sampleRate * 0.04).rounded()) + 2
        case .cave: delayCount = max(3, Int((sampleRate * 0.113).rounded()))
        default: delayCount = 0
        }
        self.delay = Array(repeating: 0.0, count: delayCount)
        let modulationHz: Double
        switch effect {
        case .robot: modulationHz = 82.0
        case .tremolo: modulationHz = 6.0
        case .chorus: modulationHz = 1.15
        default: modulationHz = 0.0
        }
        self.phaseStep = 2.0 * .pi * modulationHz / sampleRate
        self.bassAlpha = 1.0 - exp(-2.0 * .pi * 380.0 / sampleRate)
        self.trebleAlpha = 1.0 - exp(-2.0 * .pi * 3100.0 / sampleRate)
    }

    private func advancePhase() {
        self.phase += self.phaseStep
        if self.phase >= 2.0 * .pi { self.phase -= 2.0 * .pi }
    }

    // Linear interpolation allows the chorus delay to move between samples.
    private func delayedSample(_ fraction: Double) -> Double {
        var tap = Double(self.position) - fraction * Double(self.delay.count - 2)
        if tap < 0.0 { tap += Double(self.delay.count) }
        let index = Int(tap)
        let amount = tap - Double(index)
        let next = (index + 1) % self.delay.count
        return self.delay[index] * (1.0 - amount) + self.delay[next] * amount
    }

    /// Samples in and out are normalized to the same full-scale range.
    func process(_ input: Double) -> Double {
        switch self.effect {
        case .high, .low, .giant, .helium:
            return self.pitch?.process(input) ?? input
        case .robot:
            let output = input * (0.18 + 0.82 * cos(self.phase))
            self.advancePhase()
            return output
        case .tremolo:
            let output = input * (0.62 + 0.38 * cos(self.phase))
            self.advancePhase()
            return output
        case .crush:
            return (input * 128.0).rounded(.toNearestOrEven) / 128.0
        case .chorus:
            self.delay[self.position] = input
            let doubled = self.delayedSample(0.46 + 0.08 * sin(self.phase))
            self.advancePhase()
            self.position = (self.position + 1) % self.delay.count
            return 0.62 * input + 0.38 * doubled
        case .cave:
            // Dampen the two reflections before feeding them back into the room.
            let tail = 0.58 * self.delay[self.position] + 0.42 * self.delayedSample(0.63)
            self.treble += self.trebleAlpha * (tail - self.treble)
            self.delay[self.position] = 0.38 * input + 0.62 * self.treble
            self.position = (self.position + 1) % self.delay.count
            return 0.60 * input + 0.40 * self.treble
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
