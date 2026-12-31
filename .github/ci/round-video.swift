// Encode a second of test frames with the same compression properties as the
// two iOS recorders. This checks the writer, not a physical camera's throughput.
import AVFoundation
import CoreVideo
import Foundation

@main
struct RoundVideoWriterTest {
    static func main() async throws {
        for (size, baseBitRate) in [(400, 1_000_000), (480, 1_200_000)] {
            for fps in [30, 60] {
                try await check(size: size, baseBitRate: baseBitRate, fps: fps)
            }
        }
    }

    static func check(size: Int, baseBitRate: Int, fps: Int) async throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: url) }
        let writer = try AVAssetWriter(url: url, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: size,
            AVVideoHeightKey: size,
            AVVideoCompressionPropertiesKey: YuGramRoundVideoRate.compressionProperties(frameRate: Double(fps), baseBitRate: baseBitRate)
        ]
        precondition(writer.canApply(outputSettings: settings, forMediaType: .video))
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: size,
            kCVPixelBufferHeightKey as String: size
        ])
        writer.add(input)
        precondition(writer.startWriting())
        writer.startSession(atSourceTime: .zero)
        let deadline = Date().addingTimeInterval(20)
        for frame in 0 ..< fps {
            while !input.isReadyForMoreMediaData {
                precondition(writer.status == .writing && Date() < deadline)
                try await Task.sleep(nanoseconds: 1_000_000)
            }
            var buffer: CVPixelBuffer?
            precondition(CVPixelBufferPoolCreatePixelBuffer(nil, adaptor.pixelBufferPool!, &buffer) == kCVReturnSuccess)
            let image = buffer!
            CVPixelBufferLockBaseAddress(image, [])
            memset(CVPixelBufferGetBaseAddress(image)!, Int32(frame * 4), CVPixelBufferGetBytesPerRow(image) * size)
            CVPixelBufferUnlockBaseAddress(image, [])
            precondition(adaptor.append(image, withPresentationTime: CMTime(value: Int64(frame), timescale: Int32(fps))))
        }
        writer.endSession(atSourceTime: CMTime(value: 1, timescale: 1))
        input.markAsFinished()
        await writer.finishWriting()
        precondition(writer.status == .completed)
        let asset = AVURLAsset(url: url)
        let tracks = try await asset.loadTracks(withMediaType: .video)
        let rate = try await tracks[0].load(.nominalFrameRate)
        let duration = try await asset.load(.duration)
        precondition(abs(Double(rate) - Double(fps)) < 0.01 && abs(duration.seconds - 1) < 0.001)
        print("H.264 \(size)x\(size): \(rate) fps, \(duration.seconds)s")
    }
}
