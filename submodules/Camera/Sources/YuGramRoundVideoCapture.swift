import AVFoundation
import CoreMedia
import CoreVideo

extension YuGramRoundVideoRate {
    /// Called with the device locked. Widen the range before narrowing it again
    /// so switching from a fixed 60 Hz format to 30 Hz is valid at every step.
    public static func apply(_ duration: CMTime, to device: AVCaptureDevice) {
        if #available(iOS 18.0, *), device.activeFormat.isAutoVideoFrameRateSupported, device.isAutoVideoFrameRateEnabled {
            device.isAutoVideoFrameRateEnabled = false
        }
        if CMTimeCompare(duration, device.activeVideoMaxFrameDuration) > 0 {
            device.activeVideoMaxFrameDuration = duration
            device.activeVideoMinFrameDuration = duration
        } else {
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
        }
    }

    /// The masked recorder crops to 400 square. Prefer VGA to keep Vision and
    /// Core Image responsive; some front cameras only offer 60 Hz in HD.
    public static func maskedFormat(in formats: [AVCaptureDevice.Format]) -> AVCaptureDevice.Format? {
        let sizes: [(Int32, Int32)] = [(640, 480), (1280, 720), (1280, 960), (1920, 1080)]
        for (width, height) in sizes {
            if let format = formats.first(where: { format in
                let dimensions = CMVideoFormatDescriptionGetDimensions(format.formatDescription)
                let subtype = CMFormatDescriptionGetMediaSubType(format.formatDescription)
                return dimensions.width == width && dimensions.height == height
                    && (subtype == kCVPixelFormatType_420YpCbCr8BiPlanarVideoRange || subtype == kCVPixelFormatType_420YpCbCr8BiPlanarFullRange)
                    && format.videoSupportedFrameRateRanges.contains(where: { $0.minFrameRate <= 60.0 && $0.maxFrameRate >= 60.0 })
            }) {
                return format
            }
        }
        return nil
    }
}
