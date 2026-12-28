import AVFAudio
import UIKit

final class BlockScreen: UIViewController {
    private let play = UIButton(type: .system)
    private let status = UILabel()
    private var player: AVAudioPlayer?
    private var loading = false
    private var hasMusic = false

    override func viewDidLoad() {
        super.viewDidLoad()
        self.view.backgroundColor = .systemBackground
        self.view.accessibilityViewIsModal = true
        let duck = UILabel()
        duck.text = "🦆"
        duck.font = .systemFont(ofSize: 78)
        duck.textAlignment = .center
        duck.backgroundColor = UIColor.systemRed.withAlphaComponent(0.1)
        duck.layer.cornerRadius = 64
        duck.clipsToBounds = true
        let cross = UIImageView(image: UIImage(systemName: "xmark.circle.fill"))
        cross.tintColor = .systemRed
        cross.backgroundColor = .systemBackground
        cross.layer.cornerRadius = 21
        cross.translatesAutoresizingMaskIntoConstraints = false
        let title = UILabel()
        title.text = "Вы забанены, а пока наслаждайтесь музыкой)"
        title.numberOfLines = 0
        title.textAlignment = .center
        title.font = .preferredFont(forTextStyle: .title2)
        self.status.textAlignment = .center
        self.status.numberOfLines = 0
        self.status.textColor = .secondaryLabel
        self.status.font = .preferredFont(forTextStyle: .footnote)
        self.play.configuration = .filled()
        self.play.setTitle("▶  Слушать", for: .normal)
        self.play.addTarget(self, action: #selector(self.toggle), for: .touchUpInside)
        let retry = UIButton(type: .system)
        retry.setTitle("Проверить блокировку", for: .normal)
        retry.addAction(UIAction { _ in DeviceModeration.shared.refresh() }, for: .touchUpInside)
        let stack = UIStackView(arrangedSubviews: [duck, title, self.status, self.play, retry])
        stack.axis = .vertical
        stack.spacing = 18
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        self.view.addSubview(stack)
        self.view.addSubview(cross)
        NSLayoutConstraint.activate([
            stack.centerYAnchor.constraint(equalTo: self.view.safeAreaLayoutGuide.centerYAnchor),
            stack.centerXAnchor.constraint(equalTo: self.view.centerXAnchor),
            stack.widthAnchor.constraint(lessThanOrEqualToConstant: 360),
            stack.widthAnchor.constraint(lessThanOrEqualTo: self.view.safeAreaLayoutGuide.widthAnchor, constant: -44),
            duck.widthAnchor.constraint(equalToConstant: 128), duck.heightAnchor.constraint(equalToConstant: 128),
            cross.centerXAnchor.constraint(equalTo: duck.trailingAnchor, constant: -16),
            cross.centerYAnchor.constraint(equalTo: duck.bottomAnchor, constant: -16),
            cross.widthAnchor.constraint(equalToConstant: 42), cross.heightAnchor.constraint(equalToConstant: 42)
        ])
        if !UIAccessibility.isReduceMotionEnabled {
            duck.transform = CGAffineTransform(translationX: 0, y: -150).scaledBy(x: 0.3, y: 0.3)
            UIView.animate(withDuration: 0.65, delay: 0, usingSpringWithDamping: 0.66, initialSpringVelocity: 0, options: [], animations: {
                duck.transform = .identity
            })
        }
    }

    func update(_ status: DeviceModeration.Status?) {
        self.loadViewIfNeeded()
        self.hasMusic = status?.music == true
        self.play.isHidden = !self.hasMusic
        if !self.hasMusic {
            self.pause()
            self.player = nil
        }
        self.status.text = status.map { "YuGram · Устройство " + $0.device } ?? "Ожидание ответа сервера…"
    }

    func pause() {
        self.player?.pause()
        self.play.setTitle("▶  Слушать", for: .normal)
    }

    @objc private func toggle() {
        if let player = self.player {
            if player.isPlaying {
                self.pause()
            } else if player.play() {
                self.play.setTitle("Ⅱ  Пауза", for: .normal)
            }
            return
        }
        guard !self.loading else { return }
        self.loading = true
        self.play.setTitle("Загрузка…", for: .normal)
        DeviceModeration.shared.music { [weak self] data in
            guard let self else { return }
            self.loading = false
            guard self.hasMusic, let data, let player = try? AVAudioPlayer(data: data) else {
                self.play.setTitle("Загрузить снова", for: .normal)
                return
            }
            self.player = player
            player.numberOfLoops = -1
            self.pause()
            if self.view.window?.windowScene?.activationState == .foregroundActive { self.toggle() }
        }
    }
}
