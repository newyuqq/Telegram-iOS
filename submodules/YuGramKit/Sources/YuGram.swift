import UIKit

/// Shared entry points for both generations of Telegram's settings and profile screens.
public enum YuGram {
    public static let title = "Настройки YuGram"
    static let statusChanged = Notification.Name("YuGram.Status")
    static let preferencesChanged = Notification.Name("YuGram.Preferences")

    public static func start() {
        DeviceModeration.shared.start()
    }

    public static func showSettings(
        account: Int64,
        keepDeletedMessages: Bool,
        setKeepDeletedMessages: @escaping (Bool) -> Void,
        removeDeletedMessages: @escaping () -> Void,
        artwork: ((Data, CGFloat) -> UIView?)? = nil
    ) {
        guard var controller = self.scene?.windows.first(where: { $0.isKeyWindow })?.rootViewController else { return }
        while let presented = controller.presentedViewController {
            controller = presented
        }
        if (controller as? UINavigationController)?.viewControllers.first is YuGramSettings {
            return
        }
        let settings = YuGramSettings(
            account: account,
            keepDeletedMessages: keepDeletedMessages,
            setKeepDeletedMessages: setKeepDeletedMessages,
            removeDeletedMessages: removeDeletedMessages,
            artwork: artwork
        )
        let navigation = UINavigationController(rootViewController: settings)
        navigation.modalPresentationStyle = .formSheet
        controller.present(navigation, animated: true)
    }

    static var scene: UIWindowScene? {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first { $0.activationState == .foregroundActive }
    }

    public static func icon(size: CGFloat = 30) -> UIImage? {
        guard let image = UIImage(named: "YuGramIcon") else { return nil }
        return UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { _ in
            image.draw(in: CGRect(x: 0, y: 0, width: size, height: size))
        }
    }

    public static func copyID(_ id: String) {
        UIPasteboard.general.string = id
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        UIAccessibility.post(notification: .announcement, argument: "ID скопирован")
    }

    public struct ProfileRow {
        public let key: String
        public let title: String
        public let value: String
        public let icon: UIImage?
    }

    public static func rows(id: Int64, collectibleNames: [String], isSelf: Bool) -> [ProfileRow] {
        var rows = [ProfileRow(key: "yugram.id", title: "Telegram ID", value: String(id), icon: nil)]
        if !collectibleNames.isEmpty, UserDefaults.standard.object(forKey: "YuGram.usernames") as? Bool != false {
            rows.append(ProfileRow(key: "yugram.names", title: "Коллекционные имена", value: collectibleNames.map { "@\($0)" }.joined(separator: "  "), icon: self.pill("NFT", color: .systemBlue)))
        }
        if isSelf, UserDefaults.standard.object(forKey: "YuGram.localNFT") as? Bool != false {
            let gifts = LocalCollection.load(id).summary
            if !gifts.isEmpty {
                rows.append(ProfileRow(key: "yugram.gifts", title: "Локальные NFT · YuGram", value: gifts, icon: self.pill("NFT", color: .systemPurple)))
            }
        }
        return rows
    }

    private static func pill(_ text: String, color: UIColor) -> UIImage {
        let size = CGSize(width: 32, height: 22)
        return UIGraphicsImageRenderer(size: size).image { _ in
            color.setFill()
            UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 11).fill()
            let label = NSAttributedString(string: text, attributes: [.font: UIFont.monospacedSystemFont(ofSize: 11, weight: .bold), .foregroundColor: UIColor.white])
            label.draw(at: CGPoint(x: (size.width - label.size().width) / 2, y: (size.height - label.size().height) / 2))
        }
    }
}

extension YuGram {
    public enum ProfileBadge: String {
        case owner, admin, coder

        public var title: String {
            switch self {
            case .owner: return "Владелец YuGram"
            case .admin: return "Админ YuGram"
            case .coder: return "Разработчик YuGram"
            }
        }

        public var image: UIImage {
            switch self {
            case .owner, .admin: return Self.plane
            case .coder: return Self.braces
            }
        }

        private static let plane = YuGram.icon(size: 24) ?? draw("✈", color: .systemBlue)
        private static let braces = draw("{}", color: .systemIndigo)

        private static func draw(_ text: String, color: UIColor) -> UIImage {
            let size = CGSize(width: 24, height: 24)
            return UIGraphicsImageRenderer(size: size).image { _ in
                color.setFill()
                UIBezierPath(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 6).fill()
                let label = NSAttributedString(string: text, attributes: [
                    .font: UIFont.monospacedSystemFont(ofSize: 14, weight: .bold),
                    .foregroundColor: UIColor.white
                ])
                label.draw(at: CGPoint(x: (size.width - label.size().width) / 2, y: (size.height - label.size().height) / 2))
            }
        }
    }

    static let badgesChanged = Notification.Name("YuGram.BadgesChanged")

    public static func profileBadge(id: Int64) -> ProfileBadge? {
        return DeviceModeration.shared.badges[String(id)].flatMap(ProfileBadge.init(rawValue:))
    }

    /// Refresh the open profile when its role changes, or when YuGram preferences or the collection change.
    public final class ProfileBadgeBinding: NSObject {
        private var userId: Int64?
        private var role: ProfileBadge?
        public var onChange: (() -> Void)?

        public override init() {
            super.init()
            NotificationCenter.default.addObserver(self, selector: #selector(self.refresh(_:)), name: YuGram.badgesChanged, object: nil)
            NotificationCenter.default.addObserver(self, selector: #selector(self.refresh(_:)), name: YuGram.preferencesChanged, object: nil)
        }

        public func bind(id: Int64?) -> ProfileBadge? {
            if self.userId != id {
                self.userId = id
                self.role = id.flatMap(YuGram.profileBadge(id:))
            }
            return self.role
        }

        @objc private func refresh(_ notification: Notification) {
            guard let userId = self.userId else { return }
            let updated = YuGram.profileBadge(id: userId)
            guard updated != self.role || notification.name == YuGram.preferencesChanged else { return }
            self.role = updated
            self.onChange?()
        }
    }
}
