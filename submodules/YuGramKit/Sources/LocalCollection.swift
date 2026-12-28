import Foundation

/// A separate per-account sandbox. Nothing here calls Telegram's payment or gifts APIs.
struct LocalCollection: Codable, Equatable {
    enum Currency: String, Codable {
        case stars = "Stars"
        case gram = "GRAM"
    }

    static let catalog = [
        ("🪐", "Орбита", 100),
        ("❄️", "Северное сияние", 250),
        ("🦆", "Утёнок", 500),
        ("💎", "Кристалл", 1000)
    ]

    private(set) var stars = 0
    private(set) var gram = 0
    private(set) var gifts: [Int] = []

    mutating func buy(_ currency: Currency, amount: Int) -> Bool {
        guard (1 ... 1_000_000).contains(amount) else { return false }
        switch currency {
        case .stars:
            guard self.stars <= 1_000_000_000 - amount else { return false }
            self.stars += amount
        case .gram:
            guard self.gram <= 1_000_000_000 - amount else { return false }
            self.gram += amount
        }
        return true
    }

    mutating func unlock(_ index: Int, using currency: Currency) -> Bool {
        guard Self.catalog.indices.contains(index), !self.gifts.contains(index) else { return false }
        let cost = Self.catalog[index].2
        switch currency {
        case .stars:
            guard self.stars >= cost else { return false }
            self.stars -= cost
        case .gram:
            guard self.gram >= cost else { return false }
            self.gram -= cost
        }
        self.gifts.append(index)
        return true
    }

    static func load(_ id: Int64, defaults: UserDefaults = .standard) -> Self {
        if let data = defaults.data(forKey: "YuGram.wallet.\(id)"), let value = try? JSONDecoder().decode(Self.self, from: data) {
            return value
        }
        return Self()
    }

    func save(_ id: Int64, defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: "YuGram.wallet.\(id)")
        }
    }

    var summary: String {
        self.gifts.compactMap { index -> String? in
            guard Self.catalog.indices.contains(index) else { return nil }
            return Self.catalog[index].0
        }.joined(separator: "  ")
    }
}
