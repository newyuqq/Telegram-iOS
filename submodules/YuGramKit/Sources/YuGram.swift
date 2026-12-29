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
        removeDeletedMessages: @escaping () -> Void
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
            removeDeletedMessages: removeDeletedMessages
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
        let badge = DeviceModeration.shared.badges[String(id)]
        var title = "Telegram ID"
        var icon: UIImage?
        switch badge {
        case "owner":
            title += "  ·  Владелец YuGram"
            icon = self.icon(size: 24)
        case "admin":
            title += "  ·  Админ YuGram"
            icon = self.icon(size: 24)
        case "coder":
            title += "  ·  Разработчик YuGram"
            icon = self.pill("{}", color: .systemIndigo)
        default:
            break
        }
        var rows = [ProfileRow(key: "yugram.id", title: title, value: String(id), icon: icon)]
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
            let label = NSAttributedString(string: text, attributes: [.font: UIFont.monospacedSystemFont(ofSize: text == "{}" ? 15 : 11, weight: .bold), .foregroundColor: UIColor.white])
            label.draw(at: CGPoint(x: (size.width - label.size().width) / 2, y: (size.height - label.size().height) / 2))
        }
    }
}
