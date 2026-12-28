import UIKit

extension YuGram {
    public static func installSnow(in host: UIView) {
        let overlay = ChatSnow(frame: host.bounds)
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.addSubview(overlay)
    }
}

/// Keep hit testing and scrolling entirely with the chat. Use Core Animation
/// instead of polling or allocating one view for every flake.
private final class ChatSnow: UIView {
    private var emitter: CAEmitterLayer?

    override init(frame: CGRect) {
        super.init(frame: frame)
        self.isUserInteractionEnabled = false
        self.accessibilityElementsHidden = true
        self.clipsToBounds = true
        self.backgroundColor = .clear
        for name in [YuGram.preferencesChanged, UIAccessibility.reduceMotionStatusDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(self.refresh), name: name, object: nil)
        }
    }

    required init?(coder: NSCoder) { return nil }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        self.refresh()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        self.emitter?.frame = self.bounds
        self.emitter?.emitterPosition = CGPoint(x: self.bounds.midX, y: -10)
        self.emitter?.emitterSize = CGSize(width: self.bounds.width, height: 1)
    }

    @objc private func refresh() {
        guard self.window != nil, UserDefaults.standard.bool(forKey: "YuGram.snow"),
              !UIAccessibility.isReduceMotionEnabled, !ProcessInfo.processInfo.isLowPowerModeEnabled else {
            self.emitter?.removeFromSuperlayer()
            self.emitter = nil
            return
        }
        guard self.emitter == nil else { return }
        let flake = CAEmitterCell()
        let icon = UIImage(systemName: "snowflake", withConfiguration: UIImage.SymbolConfiguration(pointSize: 16, weight: .medium))
        flake.contents = icon?.withTintColor(.white, renderingMode: .alwaysOriginal).cgImage
        flake.contentsScale = icon?.scale ?? 1
        flake.birthRate = 5
        flake.lifetime = 17
        flake.velocity = 85
        flake.velocityRange = 22
        flake.emissionLongitude = .pi / 2
        flake.emissionRange = .pi / 8
        flake.spinRange = 1.2
        flake.scale = 0.72
        flake.scaleRange = 0.28
        flake.alphaRange = 0.25
        let emitter = CAEmitterLayer()
        emitter.emitterShape = .line
        emitter.emitterCells = [flake]
        emitter.opacity = 0.7
        emitter.shadowColor = UIColor.systemBlue.cgColor
        emitter.shadowOpacity = 0.4
        emitter.shadowRadius = 1
        emitter.shadowOffset = .zero
        self.layer.addSublayer(emitter)
        self.emitter = emitter
        self.setNeedsLayout()
    }
}
