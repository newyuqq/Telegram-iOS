import XCTest

final class YuGramPitchShifterTests: XCTestCase {
    func testPitchAtMicrophoneSampleRates() throws {
        // Count upward crossings after the delay line has filled. The input
        // and output each contain exactly one second of audio after warm-up.
        for rate in [8000, 16000, 44100, 48000] {
            for (name, ratio) in [("low", 0.75), ("high", 1.33), ("giant", 0.55), ("helium", 1.65)] {
                let shifter = try XCTUnwrap(YuGramVoiceProcessor(voice: name, sampleRate: Double(rate)))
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
        for rate in [8000, 16000, 32000, 44100, 48000, 96000, 192000] {
            let angularStep = 2.0 * Double.pi * 217.0 / Double(rate)
            // The final partial packet and samples spanning the full Int16 range
            // exercise delay wraps, saturation and state across buffer boundaries.
            var input = (0 ..< (rate / 3 + 1)).map { Int16(25000.0 * sin(angularStep * Double($0))) }
            input[0] = .min
            input[1] = .max
            var outputs = Set<[Int16]>()
            for name in ["high", "low", "robot", "echo", "radio", "giant", "helium", "tremolo", "crush", "chorus", "cave"] {
                let continuous = try XCTUnwrap(YuGramVoiceProcessor(voice: name, sampleRate: Double(rate)))
                let chunked = try XCTUnwrap(YuGramVoiceProcessor(voice: name, sampleRate: Double(rate)))
                var reference = input
                reference.withUnsafeMutableBufferPointer { continuous.processPCM($0) }
                var packets = input
                packets.withUnsafeMutableBufferPointer { buffer in
                    for offset in stride(from: 0, to: buffer.count, by: 960) {
                        let end = min(offset + 960, buffer.count)
                        chunked.processPCM(UnsafeMutableBufferPointer(rebasing: buffer[offset ..< end]))
                    }
                }
                XCTAssertTrue(reference == packets, name)
                XCTAssertTrue(input != packets, name)
                XCTAssertTrue(packets.contains { abs(Int($0)) > 1000 }, name)
                XCTAssertTrue(outputs.insert(packets).inserted, name)
            }
        }
    }

    func testTremoloAndBitDepth() throws {
        let tremolo = try XCTUnwrap(YuGramVoiceProcessor(voice: "tremolo", sampleRate: 48000))
        let amplitudes = (0 ... 8000).map { _ in tremolo.process(1) }
        XCTAssertEqual(amplitudes[0], 1, accuracy: 0.0001)
        XCTAssertEqual(amplitudes[4000], 0.24, accuracy: 0.0001)
        XCTAssertEqual(amplitudes[8000], 1, accuracy: 0.0001)

        let crush = try XCTUnwrap(YuGramVoiceProcessor(voice: "crush", sampleRate: 48000))
        XCTAssertEqual(crush.process(0.5 / 128), 0)
        XCTAssertEqual(crush.process(-1.5 / 128), -2.0 / 128)
        XCTAssertEqual(crush.process(0.122), 16.0 / 128)
    }

    func testChorusAndCaveReflections() throws {
        for (name, direct, earliest, latest) in [("chorus", 0.62, 720, 1050), ("cave", 0.60, 3400, 5500)] {
            let processor = try XCTUnwrap(YuGramVoiceProcessor(voice: name, sampleRate: 48000))
            XCTAssertEqual(processor.process(1), direct, accuracy: 0.0001)
            let response = (1 ... 48000).map { _ in processor.process(0) }
            XCTAssertTrue(response.prefix(earliest).allSatisfy { $0 == 0 }, name)
            XCTAssertTrue(response.prefix(latest).contains { $0 > 0.01 }, name)
            XCTAssertTrue(response.suffix(1000).allSatisfy { abs($0) < 0.001 }, name)
            XCTAssertEqual(response.dropFirst(latest).contains { $0 > 0.001 }, name == "cave")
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
