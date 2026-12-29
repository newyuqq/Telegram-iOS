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

final class YuGramVoiceProcessorTests: XCTestCase {
    func testDisabledAndUnknownEffectsBypass() {
        for name: String? in [nil, "off", "unknown"] {
            XCTAssertNil(YuGramVoiceProcessor(voice: name, sampleRate: 48000))
        }
        XCTAssertNil(YuGramVoiceProcessor(voice: "echo", sampleRate: 0))
    }

    func testOpusPacketBoundariesDoNotAffectOutput() throws {
        var input = (0 ..< 19200).map { Int16(25000.0 * sin(2.0 * .pi * Double($0) * 217.0 / 48000.0)) }
        input[0] = .min
        input[1] = .max
        for name in ["high", "low", "robot", "echo", "radio"] {
            let continuous = try XCTUnwrap(YuGramVoiceProcessor(voice: name, sampleRate: 48000))
            let chunked = try XCTUnwrap(YuGramVoiceProcessor(voice: name, sampleRate: 48000))
            var reference = input
            reference.withUnsafeMutableBufferPointer { continuous.processPCM($0) }
            var packets = input
            packets.withUnsafeMutableBufferPointer { buffer in
                for offset in stride(from: 0, to: buffer.count, by: 960) {
                    chunked.processPCM(UnsafeMutableBufferPointer(rebasing: buffer[offset ..< offset + 960]))
                }
            }
            XCTAssertTrue(reference == packets, name)
            XCTAssertTrue(input != packets, name)
            XCTAssertTrue(packets.contains { abs(Int($0)) > 1000 }, name)
        }
    }

    func testDelayAndFreshRecordingIsolation() throws {
        let echo = try XCTUnwrap(YuGramVoiceProcessor(voice: "echo", sampleRate: 48000))
        XCTAssertEqual(echo.process(1), 0.70, accuracy: 0.001)
        for _ in 1 ..< 8640 {
            XCTAssertEqual(echo.process(0), 0)
        }
        XCTAssertEqual(echo.process(0), 0.225, accuracy: 0.001)
        let fresh = try XCTUnwrap(YuGramVoiceProcessor(voice: "echo", sampleRate: 48000))
        for _ in 0 ..< 9600 {
            XCTAssertEqual(fresh.process(0), 0)
        }
    }
}
