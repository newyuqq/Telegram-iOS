import XCTest

final class YuGramPitchShifterTests: XCTestCase {
    func testPitchAtMicrophoneSampleRates() {
        // Count upward crossings after the delay line has filled. The input
        // and output each contain exactly one second of audio after warm-up.
        for rate in [8000, 16000, 44100, 48000] {
            for ratio in [0.75, 1.33] {
                let shifter = YuGramPitchShifter(sampleRate: Double(rate), ratio: ratio)
                var crossings = 0
                var previous = 0.0
                for frame in 0 ..< (rate + rate / 10) {
                    let input = sin(2 * Double.pi * 200 * Double(frame) / Double(rate))
                    let output = shifter.process(input)
                    XCTAssertLessThanOrEqual(abs(output), 1.00001)
                    if frame >= rate / 10 && output > 0 && previous <= 0 {
                        crossings += 1
                    }
                    previous = output
                }
                XCTAssertEqual(Double(crossings), 200 * ratio, accuracy: 1.0)
            }
        }
    }

    func testSilenceAndChannelIsolation() {
        let left = YuGramPitchShifter(sampleRate: 48000, ratio: 1.33)
        let right = YuGramPitchShifter(sampleRate: 48000, ratio: 1.33)
        for _ in 0 ..< 5000 {
            _ = left.process(1.0)
            XCTAssertEqual(right.process(0.0), 0.0)
        }
        XCTAssertEqual(left.process(1.0), 1.0, accuracy: 0.0001)
    }
}
