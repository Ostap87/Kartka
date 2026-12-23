import XCTest
import CWDomain
@testable import CWImportExport

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

final class PointsExchangeTests: XCTestCase {
    func testPointsBalanceTravelsInJSON() throws {
        let item = WalletItem(organization: "Сільпо", cardNumber: "12345678",
                              details: .loyaltyCard(LoyaltyDetails(pointsBalance: Decimal(string: "95.5"))),
                              createdAt: t0, updatedAt: t0)
        let data = try JSONExchange.export(items: [item], labels: ItemLabels(categoryNames: [:], tagNames: [:]), options: JSONExportOptions(appVersion: "test", exportedAt: t0))
        XCTAssertTrue(String(decoding: data, as: UTF8.self).contains("\"pointsBalance\""))
        let result = try JSONExchange.parse(data, now: t0, today: LocalDate(year: 2026, month: 12, day: 23)!)
        XCTAssertEqual(result.rejected, [])
        XCTAssertEqual(result.items.first?.item.details, item.details)
    }

    func testACardWithoutPointsWritesNoPointsKey() throws {
        let item = WalletItem(organization: "АТБ", cardNumber: "12345678", createdAt: t0, updatedAt: t0)
        let data = try JSONExchange.export(items: [item], labels: ItemLabels(categoryNames: [:], tagNames: [:]), options: JSONExportOptions(appVersion: "test", exportedAt: t0))
        XCTAssertFalse(String(decoding: data, as: UTF8.self).contains("pointsBalance"))
    }
}
