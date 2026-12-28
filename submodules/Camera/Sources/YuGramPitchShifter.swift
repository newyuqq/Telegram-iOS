import Foundation

/// One channel of a video note. The two delay taps wrap half a cycle apart,
/// so the tap that jumps back to the start of its window has zero weight.
/// One sample in, one sample out keeps audio in sync across capture buffers.
final class YuGramPitchShifter {
    private var samples: [Double]
    private var cursor = 0
    private var phase = 0.0
    private let window: Double
    private let phaseStep: Double

    init(sampleRate: Double, ratio: Double) {
        self.window = max(2.0, (sampleRate * 0.04).rounded())
        self.samples = Array(repeating: 0, count: Int(self.window) + 2)
        self.phaseStep = (1.0 - ratio) / self.window
    }

    private func read(_ phase: Double) -> Double {
        var position = Double(self.cursor) - phase * self.window
        if position < 0.0 {
            position += Double(self.samples.count)
        }
        let index = Int(position) % self.samples.count
        let fraction = position - position.rounded(.down)
        let next = (index + 1) % self.samples.count
        return self.samples[index] * (1.0 - fraction) + self.samples[next] * fraction
    }

    func process(_ input: Double) -> Double {
        self.samples[self.cursor] = input
        let otherPhase = self.phase < 0.5 ? self.phase + 0.5 : self.phase - 0.5
        let weight = 0.5 - 0.5 * cos(2.0 * Double.pi * self.phase)
        let result = self.read(self.phase) * weight + self.read(otherPhase) * (1.0 - weight)
        self.phase += self.phaseStep
        self.phase -= self.phase.rounded(.down)
        self.cursor = (self.cursor + 1) % self.samples.count
        return result
    }
}
