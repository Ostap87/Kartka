import XCTest
@testable import CWDomain

// Tests for the findings of the second independent review (2026-12-23).

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class SecondReviewTests: XCTestCase {
    func testValidatorReportsATimeTheRecordCannotHold() {
        let before1970 = Date(timeIntervalSince1970: -86_400)
        let item = WalletItem(organization: "X", createdAt: before1970, updatedAt: t0, lastUsedAt: before1970)
        XCTAssertEqual(ItemValidator.issues(in: item, today: today),
                       [.timeOutOfRange(field: "createdAt"), .timeOutOfRange(field: "lastUsedAt")])
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: item)))
        let coupon = WalletItem(organization: "X", details: .coupon(CouponDetails(title: "t", promoCode: "c", usedAt: before1970)),
                                createdAt: t0, updatedAt: t0)
        XCTAssertEqual(ItemValidator.issues(in: coupon, today: today), [.timeOutOfRange(field: "usedAt")])
        XCTAssertEqual(ItemValidator.issues(in: WalletItem(organization: "X", createdAt: t0, updatedAt: t0), today: today), [])
    }

    func testLatinLettersWithoutAnAccentToRemove() {
        XCTAssertEqual(Normalization.organization("Łódź"), "lodz")
        XCTAssertEqual(Normalization.organization("Søstrene Grene"), "sostrene grene")
        XCTAssertEqual(Normalization.organization("Işık"), "isik")
        XCTAssertEqual(Normalization.organization("Straße"), Normalization.organization("STRASSE"))
        XCTAssertEqual(Normalization.organization("Œuvre Æsop"), "oeuvre aesop")
        // Still nothing Cyrillic is touched.
        XCTAssertEqual(Array(Normalization.organization("Їжак і Ґанок").utf8), Array("їжак і ґанок".utf8))
    }

    func testNumberSuffixFallsBackToTheBarcode() {
        let ean = Barcode(symbology: .ean13, payloadString: "4006381333931")
        func suffix(_ number: String?) -> String? {
            Normalization.numberSuffix(of: WalletItem(organization: "X", cardNumber: number, barcodes: [ean], createdAt: t0, updatedAt: t0))
        }
        XCTAssertEqual(suffix("VIP-12"), "3931")          // too short to expose: the barcode is used
        XCTAssertEqual(suffix(""), "3931")
        XCTAssertEqual(suffix(nil), "3931")
        XCTAssertEqual(suffix("1234 5678"), "5678")       // a long card number still wins
        XCTAssertNil(Normalization.numberSuffix(of: WalletItem(organization: "X", cardNumber: "VIP-12", createdAt: t0, updatedAt: t0)))
        // Header search finds it, as whole-item search does.
        let item = WalletItem(organization: "X", cardNumber: "VIP-12", barcodes: [ean], createdAt: t0, updatedAt: t0)
        XCTAssertEqual(ItemListing.search([ItemHeader(item: item)], query: "3931").map(\.id), [item.id])
    }

    func testACompleteUPCAIsNotCompletedAsAnotherNumber() {
        XCTAssertNil(Symbology.gs1("036000291452", length: 12))
        XCTAssertEqual(Symbology.ean13.completedPayload("036000291452"), "0036000291452")
        XCTAssertNil(Symbology.ean13.validate("0036000291452"))
        // Twelve digits that are not a valid UPC-A are still a body.
        XCTAssertEqual(Symbology.ean13.completedPayload("400638133393"), "4006381333931")
    }

    func testTheCallersComparisonSeesNamesAsStored() {
        func item(_ name: String) -> WalletItem { WalletItem(organization: name, createdAt: t0, updatedAt: t0) }
        var seen: [String] = []
        // A comparison that puts names starting with "Å" last, as Swedish does.
        let swedish: (String, String) -> ComparisonResult = { a, b in
            seen += [a, b]
            let aLast = a.hasPrefix("Å"), bLast = b.hasPrefix("Å")
            if aLast != bLast { return aLast ? .orderedDescending : .orderedAscending }
            return a == b ? .orderedSame : (a < b ? .orderedAscending : .orderedDescending)
        }
        let sorted = ItemListing.sorted([item("Åhléns"), item("Zara"), item("Apotek")], by: .name, compareNames: swedish)
        XCTAssertEqual(sorted.map(\.organization), ["Apotek", "Zara", "Åhléns"])
        XCTAssertTrue(seen.contains("Åhléns"))
        // Without one, the comparison form decides: "ahlens" comes before "zara".
        XCTAssertEqual(ItemListing.sorted([item("Zara"), item("Åhléns")], by: .name).map(\.organization), ["Åhléns", "Zara"])
    }

    func testALateAdditionStillGetsAReminder() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        func date(_ day: Int, _ hour: Int) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour))!
        }
        func header(_ kind: ItemKind) -> ItemHeader {
            ItemHeader(id: UUID(), kind: kind, organization: "X", expiresOn: LocalDate(year: 2027, month: 3, day: 10),
                       createdAt: t0, updatedAt: t0)
        }
        let coupon = header(.coupon)
        func fire(now: Date) -> [Date] {
            ReminderPlanner.select(ReminderPlanner.candidates(items: [coupon], receipts: [], rule: ReminderRule(),
                                                              calendar: calendar, now: now), now: now).map(\.fireAt)
        }
        XCTAssertEqual(fire(now: date(1, 12)), [date(7, 9)])      // the usual three days before
        XCTAssertEqual(fire(now: date(8, 12)), [date(10, 9)])     // added late: on the day itself
        XCTAssertEqual(fire(now: date(10, 12)), [])               // nothing left to remind about
        // Every kind with a date except a boarding pass.
        let kinds = ReminderPlanner.candidates(items: [header(.loyalty), header(.boardingPass), header(.giftCard), header(.membership)],
                                               receipts: [], rule: ReminderRule(), calendar: calendar, now: date(1, 12))
        XCTAssertEqual(kinds.count, 3)
    }

    func testExpirationSortForHeadersAndItemsAgree() {
        let items = (0..<12).map { index in
            WalletItem(organization: "Shop \(index % 4)", expiresOn: index % 3 == 0 ? nil : LocalDate(year: 2027, month: 1 + index % 5, day: 1 + index),
                       customRank: index % 2 == 0 ? "r\(11 - index)" : nil, createdAt: t0.addingTimeInterval(Double(index)),
                       updatedAt: t0.addingTimeInterval(Double(index)), lastUsedAt: index % 4 == 1 ? t0.addingTimeInterval(Double(100 - index)) : nil)
        }
        let headers = items.map(ItemHeader.init(item:))
        for sort in [ItemSort.recentlyUsed, .name, .created, .custom, .expiration] {
            XCTAssertEqual(ItemListing.sorted(headers, by: sort).map(\.id), ItemListing.sorted(items, by: sort).map(\.id), "\(sort)")
            XCTAssertEqual(ItemListing.sorted(headers.reversed(), by: sort).map(\.id), ItemListing.sorted(headers, by: sort).map(\.id), "\(sort)")
        }
        // The data is not degenerate: the orders really differ.
        XCTAssertNotEqual(ItemListing.sorted(headers, by: .expiration).map(\.id), ItemListing.sorted(headers, by: .created).map(\.id))
        XCTAssertNotEqual(ItemListing.sorted(headers, by: .custom).map(\.id), ItemListing.sorted(headers, by: .recentlyUsed).map(\.id))
    }
}
