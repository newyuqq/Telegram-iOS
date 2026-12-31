import Foundation
import Security
import UIKit

/// Per-installation secret, restricted to this app's keychain group and this device.
/// Never send a phone number, Telegram session, contacts, or a hardware identifier.
private enum DeviceKeychain {
    private static func query(_ name: String) -> [String: Any] {
        return [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "app.yugram.moderation.v1",
            kSecAttrAccount as String: name
        ]
    }

    static func read(_ name: String) -> (OSStatus, String?) {
        var attributes = self.query(name)
        attributes[kSecReturnData as String] = true
        var result: CFTypeRef?
        let status = SecItemCopyMatching(attributes as CFDictionary, &result)
        return (status, (result as? Data).flatMap { String(data: $0, encoding: .utf8) })
    }

    static func store(_ value: String, name: String) -> Bool {
        var attributes = self.query(name)
        attributes[kSecValueData as String] = Data(value.utf8)
        attributes[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(attributes as CFDictionary, nil) == errSecSuccess
    }

    static func secret() -> String? {
        let (status, value) = self.read("installation")
        if status == errSecSuccess { return value }
        guard status == errSecItemNotFound else { return nil }
        var bytes = [UInt8](repeating: 0, count: 32)
        guard SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes) == errSecSuccess else { return nil }
        let secret = bytes.map { String(format: "%02x", $0) }.joined()
        return self.store(secret, name: "installation") ? secret : nil
    }

    static func cacheBan(_ banned: Bool) {
        if banned {
            _ = self.store("1", name: "blocked")
        } else {
            SecItemDelete(self.query("blocked") as CFDictionary)
        }
    }
}

final class DeviceModeration: NSObject {
    struct Status: Decodable {
        let device: String
        let banned: Bool
        let music: Bool
        let user_id: Int64?
        let pair_code: String?
        let bot_username: String?
    }

    private struct Directory: Decodable {
        let badges: [String: String]
    }

    static let shared = DeviceModeration()
    private let session = URLSession(configuration: .ephemeral)
    private var timer: Timer?
    private var checking = false
    private var lastBadges = Date.distantPast
    private var blockers: [String: UIWindow] = [:]
    private(set) var status: Status?
    private(set) var badges: [String: String] = [:]
    private(set) var unavailable = false
    private var banned = false

    func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(self.active), name: UIScene.didActivateNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.background), name: UIApplication.didEnterBackgroundNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(self.sceneGone(_:)), name: UIScene.didDisconnectNotification, object: nil)
        if YuGram.scene != nil { self.active() }
    }

    @objc private func active() {
        self.banned = DeviceKeychain.read("blocked").1 == "1" || UserDefaults.standard.bool(forKey: "YuGram.blocked")
        self.updateWindows()
        self.refresh()
        self.timer?.invalidate()
        self.timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in
            self?.refresh()
        }
    }

    @objc private func background() {
        self.timer?.invalidate()
        self.timer = nil
        for window in self.blockers.values {
            (window.rootViewController as? BlockScreen)?.pause()
        }
    }

    @objc private func sceneGone(_ notification: Notification) {
        if let scene = notification.object as? UIWindowScene {
            self.blockers.removeValue(forKey: scene.session.persistentIdentifier)
        }
    }

    private func request(_ path: String, method: String = "GET", completion: @escaping (Data?) -> Void) {
        guard let token = DeviceKeychain.secret(), let url = URL(string: "https://yugram-bot-production.up.railway.app/v1/" + path) else {
            completion(nil)
            return
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.httpMethod = method
        request.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
        self.session.dataTask(with: request) { data, response, error in
            let success = error == nil && (response as? HTTPURLResponse)?.statusCode == 200
            DispatchQueue.main.async { completion(success ? data : nil) }
        }.resume()
    }

    func pair(_ completion: @escaping (Status?) -> Void) {
        self.request("pair", method: "POST") { data in
            let value = data.flatMap { try? JSONDecoder().decode(Status.self, from: $0) }
            completion(value)
        }
    }

    func music(_ completion: @escaping (Data?) -> Void) {
        guard self.banned else { return completion(nil) }
        self.request("music.mp3") { data in
            completion(self.banned ? data : nil)
        }
    }

    func refresh() {
        guard !self.checking else { return }
        self.checking = true
        self.request("status") { data in
            self.checking = false
            guard let data, let status = try? JSONDecoder().decode(Status.self, from: data) else {
                // A failed request must never clear a previously confirmed ban.
                self.unavailable = true
                NotificationCenter.default.post(name: YuGram.statusChanged, object: nil)
                return
            }
            self.unavailable = false
            self.status = status
            if self.banned != status.banned {
                self.banned = status.banned
                DeviceKeychain.cacheBan(status.banned)
                UserDefaults.standard.set(status.banned, forKey: "YuGram.blocked")
            }
            self.updateWindows()
            NotificationCenter.default.post(name: YuGram.statusChanged, object: nil)
            if !status.banned && Date().timeIntervalSince(self.lastBadges) >= 55 {
                self.request("badges") { data in
                    guard let data, let directory = try? JSONDecoder().decode(Directory.self, from: data) else { return }
                    self.lastBadges = Date()
                    if self.badges != directory.badges {
                        self.badges = directory.badges
                        NotificationCenter.default.post(name: YuGram.badgesChanged, object: nil)
                    }
                }
            }
        }
    }

    private func updateWindows() {
        if !self.banned {
            for window in self.blockers.values {
                (window.rootViewController as? BlockScreen)?.pause()
                window.isHidden = true
            }
            self.blockers.removeAll()
            return
        }
        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes where scene.activationState == .foregroundActive {
            let key = scene.session.persistentIdentifier
            if self.blockers[key] == nil {
                let window = UIWindow(windowScene: scene)
                window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.alert.rawValue + 1)
                window.rootViewController = BlockScreen()
                window.makeKeyAndVisible()
                self.blockers[key] = window
            }
            (self.blockers[key]?.rootViewController as? BlockScreen)?.update(self.status)
        }
    }
}
