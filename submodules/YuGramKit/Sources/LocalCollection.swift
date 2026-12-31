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
    // Optional keys preserve the original wallet format on upgrades.
    private var starFraction: Int64?
    private var gramFraction: Int64?
    private var purchases: [Purchase]?
    var collection: [Purchase] { self.purchases ?? [] }

    struct Purchase: Codable, Equatable {
        let item: YuGramListing
        let currency: Currency
    }

    func balance(_ currency: Currency) -> Int64 {
        let whole = currency == .stars ? self.stars : self.gram
        let fraction = (currency == .stars ? self.starFraction : self.gramFraction) ?? 0
        guard (0 ... 1_000_000_000).contains(whole), (0 ..< YuGramListing.scale).contains(fraction) else { return 0 }
        return Int64(whole) * YuGramListing.scale + fraction
    }

    func balanceText(_ currency: Currency) -> String {
        YuGramListing.format(self.balance(currency))
    }

    mutating func purchase(_ item: YuGramListing, using currency: Currency) -> Bool {
        guard !self.collection.contains(where: { $0.item.id == item.id }),
              let amount = item.cost(currency), amount > 0, self.balance(currency) >= amount else {
            return false
        }
        let left = self.balance(currency) - amount
        let whole = Int(left / YuGramListing.scale)
        let fraction = left % YuGramListing.scale
        switch currency {
        case .stars:
            self.stars = whole
            self.starFraction = fraction
        case .gram:
            self.gram = whole
            self.gramFraction = fraction
        }
        if self.purchases == nil { self.purchases = [] }
        self.purchases?.append(Purchase(item: item, currency: currency))
        return true
    }

    mutating func buy(_ currency: Currency, amount: Int) -> Bool {
        guard (1 ... 1_000_000).contains(amount) else { return false }
        guard self.balance(currency) <= Int64(1_000_000_000 - amount) * YuGramListing.scale else { return false }
        switch currency {
        case .stars:
            guard (0 ... 1_000_000_000 - amount).contains(self.stars) else { return false }
            self.stars += amount
        case .gram:
            guard (0 ... 1_000_000_000 - amount).contains(self.gram) else { return false }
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

    @discardableResult
    func save(_ id: Int64, defaults: UserDefaults = .standard) -> Bool {
        if let data = try? JSONEncoder().encode(self) {
            defaults.set(data, forKey: "YuGram.wallet.\(id)")
            return true
        }
        return false
    }

    var summary: String {
        if let latest = self.collection.last {
            let others = self.collection.count + self.gifts.count - 1
            return latest.item.name + (others > 0 ? "  +\(others)" : "")
        }
        return self.gifts.compactMap { index -> String? in
            guard Self.catalog.indices.contains(index) else { return nil }
            return Self.catalog[index].0
        }.joined(separator: "  ")
    }
}


/// Prices use integer billionths. The market supplies a pair for Stars, but a
/// single integer already in nanograms for GRAM. Never round either into a free item.
public struct YuGramListing: Codable, Equatable {
    static let scale: Int64 = 1_000_000_000
    let id: Int64
    let title: String
    let number: Int32
    let attributes: [String]
    private let stars: Int64?
    private let gram: Int64?

    public init(id: Int64, title: String, number: Int32, attributes: [String],
                stars: Int64?, nanos: Int32, nanograms: Int64?) {
        self.id = id
        self.title = title
        self.number = number
        self.attributes = attributes
        if let stars, (0 ... 1_000_000_000).contains(stars), (0 ..< 1_000_000_000).contains(nanos),
           stars > 0 || nanos > 0 {
            self.stars = stars * Self.scale + Int64(nanos)
        } else {
            self.stars = nil
        }
        self.gram = nanograms.flatMap { $0 > 0 ? $0 : nil }
    }

    var name: String { "\(self.title) #\(self.number)" }

    func cost(_ currency: LocalCollection.Currency) -> Int64? {
        currency == .stars ? self.stars : self.gram
    }

    static func format(_ amount: Int64) -> String {
        let whole = String(amount / Self.scale)
        let remainder = amount % Self.scale
        if remainder == 0 { return whole }
        var fraction = String(String(remainder + Self.scale).dropFirst())
        while fraction.last == "0" { fraction.removeLast() }
        return whole + "," + fraction
    }
}
