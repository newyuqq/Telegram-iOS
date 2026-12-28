import CoreImage
import Foundation
import UIKit
import Vision

/// Applied to the upright, square camera composition before the circular border,
/// thumbnail generation, and live upload. All frames are processed on the device.
public final class YuGramRoundVideoMask {
    private enum Mode: String {
        case pixel, blur, clown, question

        static var current: Mode? {
            return UserDefaults.standard.string(forKey: "YuGram.mask").flatMap(Mode.init(rawValue:))
        }
    }

    public static var isEnabled: Bool {
        return Mode.current != nil
    }

    private let mode: Mode
    private let sticker: CIImage?
    private var faces: [CGRect] = []
    private var framesUntilDetection = 0

    init?() {
        guard let mode = Mode.current else {
            return nil
        }
        self.mode = mode
        switch mode {
        case .clown:
            self.sticker = Self.makeSticker("🤡")
        case .question:
            self.sticker = Self.makeSticker("?")
        case .pixel, .blur:
            self.sticker = nil
        }
    }

    private static func makeSticker(_ text: NSString) -> CIImage? {
        let size = CGSize(width: 320, height: 320)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let image = UIGraphicsImageRenderer(size: size, format: format).image { renderer in
            let attributes: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 250, weight: .heavy),
                .foregroundColor: UIColor.white
            ]
            let bounds = text.size(withAttributes: attributes)
            renderer.cgContext.setShadow(offset: CGSize(width: 0, height: 4), blur: 12, color: UIColor.black.withAlphaComponent(0.55).cgColor)
            text.draw(at: CGPoint(x: (size.width - bounds.width) / 2, y: (size.height - bounds.height) / 2), withAttributes: attributes)
        }
        return CIImage(image: image)
    }

    /// Amortize detection across frames. Do not reuse the previous camera's
    /// face positions during a camera switch or rely on detection for anonymity.
    private func updateFaces(in image: CIImage, switching: Bool) {
        if switching {
            self.faces = []
            self.framesUntilDetection = 0
            return
        }
        if self.framesUntilDetection > 0 {
            self.framesUntilDetection -= 1
            return
        }
        self.framesUntilDetection = 3
        let request = VNDetectFaceRectanglesRequest()
        do {
            try VNImageRequestHandler(ciImage: image, options: [:]).perform([request])
            self.faces = (request.results ?? []).map { observation in
                let rect = observation.boundingBox
                return CGRect(
                    x: image.extent.minX + image.extent.width * rect.minX,
                    y: image.extent.minY + image.extent.height * rect.minY,
                    width: image.extent.width * rect.width,
                    height: image.extent.height * rect.height
                )
            }
        } catch {
            self.faces = []
        }
    }

    private func applyingSticker(to image: CIImage, at center: CGPoint, size: CGFloat) -> CIImage {
        guard let sticker = self.sticker else {
            return image
        }
        let transform = CGAffineTransform(translationX: center.x - size / 2, y: center.y - size / 2)
            .scaledBy(x: size / sticker.extent.width, y: size / sticker.extent.height)
        return sticker.transformed(by: transform).composited(over: image).cropped(to: image.extent)
    }

    func render(_ image: CIImage, switching: Bool) -> CIImage {
        let bounds = image.extent
        let center = CGPoint(x: bounds.midX, y: bounds.midY)
        switch self.mode {
        case .blur, .question:
            let blurred = image.clampedToExtent().applyingGaussianBlur(sigma: Double(bounds.width) * 0.045).cropped(to: bounds)
            return self.applyingSticker(to: blurred, at: center, size: bounds.width * 0.8)
        case .pixel:
            self.updateFaces(in: image, switching: switching)
            let pixelated = image.clampedToExtent().applyingFilter("CIPixellate", parameters: [
                kCIInputScaleKey: bounds.width * 0.045,
                kCIInputCenterKey: CIVector(x: center.x, y: center.y)
            ]).cropped(to: bounds)
            guard !self.faces.isEmpty, self.faces.count <= 4 else {
                return pixelated
            }
            var result = image
            for face in self.faces {
                let radius = max(face.width, face.height) * 0.85
                guard let mask = CIFilter(name: "CIRadialGradient", parameters: [
                    kCIInputCenterKey: CIVector(x: face.midX, y: face.midY),
                    "inputRadius0": radius * 0.9, "inputRadius1": radius,
                    "inputColor0": CIColor.white, "inputColor1": CIColor.black
                ])?.outputImage else {
                    return pixelated
                }
                result = pixelated.applyingFilter("CIBlendWithMask", parameters: [
                    kCIInputMaskImageKey: mask.cropped(to: bounds),
                    kCIInputBackgroundImageKey: result
                ])
            }
            return result.cropped(to: bounds)
        case .clown:
            self.updateFaces(in: image, switching: switching)
            guard !self.faces.isEmpty else {
                return self.applyingSticker(to: image, at: center, size: bounds.width * 0.8)
            }
            var result = image
            for face in self.faces.prefix(4) {
                let point = CGPoint(x: face.midX, y: face.midY)
                result = self.applyingSticker(to: result, at: point, size: max(face.width, face.height) * 1.9)
            }
            return result
        }
    }
}
