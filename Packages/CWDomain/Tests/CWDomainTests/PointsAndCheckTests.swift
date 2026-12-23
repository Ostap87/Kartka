import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class LoyaltyPointsTests: XCTestCase {
    private func card(_ details: LoyaltyDetails) -> WalletItem {
        WalletItem(organization: "Сільпо", cardNumber: "12345678", details: .loyaltyCard(details), createdAt: t0, updatedAt: t0)
    }

    func testACardWithoutPointsIsStillThePlainLoyaltyCard() throws {
        let plain = WalletItem(organization: "АТБ", createdAt: t0, updatedAt: t0)
        XCTAssertEqual(plain.details, .loyalty)
        XCTAssertEqual(plain.kind, .loyalty)
        XCTAssertEqual(card(LoyaltyDetails()).details, .loyalty)
        // Nothing is added to the stored record of a card without points.
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: plain))
        XCTAssertEqual(try ItemRecordCodec.decode(id: plain.id, encoded).item, plain)
        let withPoints = try ItemRecordCodec.encode(ItemRecord(item: WalletItem(
            id: plain.id, organization: "АТБ", details: .loyaltyCard(LoyaltyDetails(pointsBalance: 7)), createdAt: t0, updatedAt: t0)))
        XCTAssertLessThan(encoded.body.count, withPoints.body.count)
        XCTAssertEqual(encoded.header, withPoints.header)
    }

    func testPointsAndHistoryRoundTrip() throws {
        var details = LoyaltyDetails()
        details.updatePoints(to: Decimal(string: "120")!, at: t0)
        details.updatePoints(to: Decimal(string: "95.5")!, at: t0.addingTimeInterval(60), note: "Кава")
        XCTAssertEqual(details.pointsBalance, Decimal(string: "95.5"))
        XCTAssertEqual(details.pointsHistory.map(\.previous), [nil, Decimal(string: "120")])
        XCTAssertEqual(details.pointsHistory.map(\.new), [Decimal(string: "120"), Decimal(string: "95.5")])

        let item = card(details)
        XCTAssertEqual(item.kind, .loyalty)
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        let decoded = try ItemRecordCodec.decode(id: item.id, encoded)
        XCTAssertEqual(decoded.item, item)
        XCTAssertEqual(decoded.unknownBody, [])
        XCTAssertEqual(try ItemRecordCodec.encode(decoded), encoded)
        XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])
    }

    func testHistoryIsCapped() {
        var details = LoyaltyDetails()
        for index in 0..<(BalanceEntry.maximumHistory + 5) {
            details.updatePoints(to: Decimal(index), at: t0.addingTimeInterval(Double(index)))
        }
        XCTAssertEqual(details.pointsHistory.count, BalanceEntry.maximumHistory)
        XCTAssertEqual(details.pointsHistory.first?.new, Decimal(5))
    }

    func testPointsRules() {
        func issues(_ text: String) -> [ValidationIssue] {
            ItemValidator.issues(in: card(LoyaltyDetails(pointsBalance: Decimal(string: text)!)), today: today)
        }
        XCTAssertEqual(issues("0"), [])
        XCTAssertEqual(issues("1500.125"), [])
        XCTAssertEqual(issues("-1"), [.balanceNegative])
        XCTAssertEqual(issues("1.0001"), [.balanceTooPrecise(maximumFractionDigits: 3)])
        XCTAssertTrue(issues("100000000000").contains(.balanceTooLarge))
        XCTAssertEqual(ItemValidator.issues(in: card(LoyaltyDetails(pointsBalance: Decimal.nan)), today: today), [.amountInvalid])
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: card(LoyaltyDetails(pointsBalance: Decimal.nan)))))
    }
}

final class CheckCharacterHintTests: XCTestCase {
    func testCheckCharacterOfABody() {
        // The same published numbers the validation tests use.
        XCTAssertEqual(Symbology.ean13.checkCharacter(forBody: "400638133393"), "1")
        XCTAssertEqual(Symbology.ean13.checkCharacter(forBody: "003600029145"), "2")
        XCTAssertEqual(Symbology.ean8.checkCharacter(forBody: "7351353"), "7")
        XCTAssertEqual(Symbology.itf14.checkCharacter(forBody: "1001234567890"), "2")
        XCTAssertEqual(Symbology.code39Mod43.checkCharacter(forBody: "CODE39"), "W")
    }

    func testTheHintAgreesWithValidation() {
        for body in ["400638133393", "000000000000", "999999999999", "590123412345"] {
            let check = Symbology.ean13.checkCharacter(forBody: body)!
            XCTAssertNil(Symbology.ean13.validate(body + String(check)))
            let wrong: Character = check == "0" ? "1" : "0"
            XCTAssertEqual(Symbology.ean13.validate(body + String(wrong)), .wrongCheckCharacter(expected: check))
        }
    }

    func testNoHintForWhatCannotBeChecked() {
        XCTAssertNil(Symbology.ean13.checkCharacter(forBody: "40063813339"))        // too short
        XCTAssertNil(Symbology.ean13.checkCharacter(forBody: "4006381333931"))      // already complete
        XCTAssertNil(Symbology.ean13.checkCharacter(forBody: "40063813339A"))
        XCTAssertNil(Symbology.ean13.checkCharacter(forBody: "40063813339\u{0663}")) // Arabic-Indic digit
        XCTAssertNil(Symbology.code39Mod43.checkCharacter(forBody: ""))
        XCTAssertNil(Symbology.code39Mod43.checkCharacter(forBody: "code"))
        XCTAssertNil(Symbology.code128.checkCharacter(forBody: "12345"))
        XCTAssertNil(Symbology.qr.checkCharacter(forBody: "12345"))
        XCTAssertNil(Symbology.upce.checkCharacter(forBody: "0123456"))
    }

    func testCompletionOfANumberTypedWithoutItsLastDigit() {
        XCTAssertEqual(Symbology.ean13.completedPayload("400638133393"), "4006381333931")
        XCTAssertEqual(Symbology.ean8.completedPayload("7351353"), "73513537")
        XCTAssertEqual(Symbology.itf14.completedPayload("1001234567890"), "10012345678902")
        XCTAssertNil(Symbology.ean13.completedPayload("4006381333931"))
        XCTAssertNil(Symbology.ean13.completedPayload("40063813339"))
        XCTAssertNil(Symbology.code39Mod43.completedPayload("CODE39"))   // any length is valid there
        XCTAssertNil(Symbology.code128.completedPayload("400638133393"))
    }
}
