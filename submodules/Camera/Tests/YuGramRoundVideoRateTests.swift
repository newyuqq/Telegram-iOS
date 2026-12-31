import XCTest

final class YuGramRoundVideoRateTests: XCTestCase {
    func testDisabledOnlyTriesThirty() {
        var tried: [Double] = []
        let selected = YuGramRoundVideoRate.select(prefer60: false) { rate in
            tried.append(rate)
            return true
        }
        XCTAssertEqual(selected, 30.0)
        XCTAssertEqual(tried, [30.0])
    }

    func testHighRateHasPriority() {
        var tried: [Double] = []
        let selected = YuGramRoundVideoRate.select(prefer60: true) { rate in
            tried.append(rate)
            return true
        }
        XCTAssertEqual(selected, 60.0)
        XCTAssertEqual(tried, [60.0])
    }

    func testUnavailableRateOrOverBudgetFallsBack() {
        var tried: [Double] = []
        let selected = YuGramRoundVideoRate.select(prefer60: true) { rate in
            tried.append(rate)
            return rate <= 30.0
        }
        XCTAssertEqual(selected, 30.0)
        XCTAssertEqual(tried, [60.0, 30.0])
        XCTAssertNil(YuGramRoundVideoRate.select(prefer60: true) { _ in false })
    }
}
