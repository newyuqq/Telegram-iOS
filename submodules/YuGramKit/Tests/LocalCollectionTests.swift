import Foundation
import XCTest

final class LocalCollectionTests: XCTestCase {
    func testBalanceValidation() {
        var wallet = LocalCollection()
        XCTAssertFalse(wallet.buy(.stars, amount: Int.max))
        XCTAssertFalse(wallet.buy(.gram, amount: 0))
        XCTAssertFalse(wallet.buy(.stars, amount: -100))
        XCTAssertTrue(wallet.buy(.gram, amount: 100))
        XCTAssertEqual(wallet.gram, 100)
        XCTAssertEqual(wallet.stars, 0)
    }

    func testUnlockIsAtomic() {
        var wallet = LocalCollection()
        XCTAssertFalse(wallet.unlock(0, using: .gram))
        XCTAssertTrue(wallet.buy(.stars, amount: 500))
        XCTAssertTrue(wallet.buy(.gram, amount: 1000))
        XCTAssertFalse(wallet.unlock(999, using: .stars))
        XCTAssertTrue(wallet.unlock(1, using: .stars))
        XCTAssertFalse(wallet.unlock(1, using: .gram))
        XCTAssertEqual(wallet.stars, 250)
        XCTAssertEqual(wallet.gram, 1000)
        XCTAssertTrue(wallet.unlock(3, using: .gram))
        XCTAssertEqual(wallet.gram, 0)
        XCTAssertEqual(wallet.gifts, [1, 3])
    }

    func testPersistenceAndAccountIsolation() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        var wallet = LocalCollection()
        XCTAssertTrue(wallet.buy(.stars, amount: 1000))
        XCTAssertTrue(wallet.unlock(0, using: .stars))
        wallet.save(12345678901, defaults: defaults)
        XCTAssertEqual(LocalCollection.load(12345678901, defaults: defaults), wallet)
        XCTAssertEqual(LocalCollection.load(333, defaults: defaults), LocalCollection())
        defaults.set(Data([255, 0]), forKey: "YuGram.wallet.12345678901")
        XCTAssertEqual(LocalCollection.load(12345678901, defaults: defaults), LocalCollection())
    }
}

extension LocalCollectionTests {
    func testExactLocalPricesAndDuplicates() {
        var wallet = LocalCollection()
        let item = YuGramListing(id: 9_001_000_000, title: "Orbit", number: 12, attributes: ["Blue"],
                                 stars: 9, nanos: 80_000_000, nanograms: 1_250_000_001)
        XCTAssertFalse(wallet.purchase(item, using: .stars))
        XCTAssertTrue(wallet.buy(.stars, amount: 10))
        XCTAssertTrue(wallet.buy(.gram, amount: 2))
        XCTAssertTrue(wallet.purchase(item, using: .gram))
        XCTAssertEqual(wallet.balanceText(.gram), "0,749999999")
        XCTAssertFalse(wallet.purchase(item, using: .stars))
        XCTAssertEqual(wallet.balanceText(.stars), "10")
        XCTAssertEqual(wallet.summary, "Orbit #12")
        let other = YuGramListing(id: 9_001_000_001, title: "Orbit", number: 13, attributes: [],
                                  stars: 9, nanos: 80_000_000, nanograms: nil)
        XCTAssertTrue(wallet.purchase(other, using: .stars))
        XCTAssertEqual(wallet.balanceText(.stars), "0,92")
        XCTAssertEqual(wallet.summary, "Orbit #13  +1")
    }

    func testSingleCurrencyAndInvalidPrices() {
        var wallet = LocalCollection()
        XCTAssertTrue(wallet.buy(.stars, amount: 100))
        XCTAssertTrue(wallet.buy(.gram, amount: 100))
        let original = wallet
        for amount: Int64? in [nil, -1, 0, Int64.max] {
            let invalid = YuGramListing(id: 1, title: "Test", number: 10, attributes: [],
                                        stars: amount, nanos: 0, nanograms: amount)
            XCTAssertFalse(wallet.purchase(invalid, using: .stars))
            XCTAssertFalse(wallet.purchase(invalid, using: .gram))
            XCTAssertEqual(wallet, original)
        }
        let gramOnly = YuGramListing(id: 2, title: "Test", number: 11, attributes: [],
                                     stars: nil, nanos: 0, nanograms: 100_000_000_000)
        XCTAssertFalse(wallet.purchase(gramOnly, using: .stars))
        XCTAssertTrue(wallet.purchase(gramOnly, using: .gram))
        XCTAssertEqual(wallet.balanceText(.gram), "0")
        XCTAssertEqual(wallet.balanceText(.stars), "100")
    }

    func testWalletUpgradeAndMarketPersistence() throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        defaults.set(Data(#"{"stars":120,"gram":8,"gifts":[1]}"#.utf8), forKey: "YuGram.wallet.444")
        var wallet = LocalCollection.load(444, defaults: defaults)
        XCTAssertEqual(wallet.summary, "❄️")
        let item = YuGramListing(id: 12, title: "Ring", number: 312, attributes: ["Gold"],
                                 stars: 100, nanos: 1, nanograms: 900_000_000)
        XCTAssertTrue(wallet.purchase(item, using: .stars))
        XCTAssertTrue(wallet.save(444, defaults: defaults))
        let restored = LocalCollection.load(444, defaults: defaults)
        XCTAssertEqual(restored.balanceText(.stars), "19,999999999")
        XCTAssertEqual(restored.collection.first?.item, item)
        XCTAssertEqual(restored.gifts, [1])
        XCTAssertEqual(LocalCollection.load(445, defaults: defaults).collection, [])
    }
}
