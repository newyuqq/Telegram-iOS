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
