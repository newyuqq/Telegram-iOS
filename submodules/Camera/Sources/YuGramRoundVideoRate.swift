import Foundation

/// Decide once when configuring the camera, never by generating extra frames.
public enum YuGramRoundVideoRate {
    public static var prefer60: Bool {
        return UserDefaults.standard.object(forKey: "YuGram.round60") as? Bool ?? true
    }

    /// The predicate checks a complete camera configuration, including both inputs
    /// and the hardware budget when recording with a MultiCam session.
    public static func select(prefer60: Bool, supported: (Double) -> Bool) -> Double? {
        if prefer60 && supported(60.0) {
            return 60.0
        }
        return supported(30.0) ? 30.0 : nil
    }
}
