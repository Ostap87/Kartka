import XCTest
@testable import CWDomain

// Tests for the requirements changed or added on 2026-12-23 (SPEC §5.0).

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

private func header(_ organization: String, kind: ItemKind = .loyalty, category: UUID? = nil, expires: String? = nil,
                    used: Bool = false, lastUsed: TimeInterval? = nil, archived: Bool = false) -> ItemHeader {
    ItemHeader(id: UUID(), kind: kind, organization: organization, categoryID: category,
               expiresOn: expires.flatMap { LocalDate(iso: $0) }, createdAt: t0, updatedAt: t0,
               lastUsedAt: lastUsed.map { t0.addingTimeInterval($0) }, archivedAt: archived ? t0 : nil,
               usedAt: used ? t0 : nil)
}

final class SearchFoldTests: XCTestCase {
    func testLatinAccentsAreIgnored() {
        XCTAssertEqual(Normalization.organization("Café Crème"), "cafe creme")
        XCTAssertEqual(Normalization.organization("ŻABKA"), "zabka")
        XCTAssertEqual(Normalization.organization("Müller"), Normalization.organization("MULLER"))
        // Decomposed input gives the same result as precomposed input.
        XCTAssertEqual(Normalization.organization("Cafe\u{301}"), "cafe")
    }

    func testUkrainianLettersAreNeverFolded() {
        // й, ї, є, ґ are letters of their own, not accented и, і, е, г.
        XCTAssertNotEqual(Normalization.organization("Мийка"), Normalization.organization("Миика"))
        XCTAssertNotEqual(Normalization.organization("Їжак"), Normalization.organization("Іжак"))
        XCTAssertNotEqual(Normalization.organization("Ґанок"), Normalization.organization("Ганок"))
        XCTAssertEqual(Normalization.organization("ЇЖАК"), "їжак")
        XCTAssertEqual(Array(Normalization.organization("Київ").utf8), Array("київ".utf8))
        // Decomposed й (и + breve) is the same letter as precomposed й.
        XCTAssertEqual(Normalization.organization("Ки\u{456}\u{308}в"), Normalization.organization("Київ"))   // і + diaeresis
        XCTAssertNotEqual(Normalization.organization("Ки\u{456}\u{308}в"), Normalization.organization("Кив"))
        XCTAssertNotEqual(Normalization.organization("Єва"), Normalization.organization("Ева"))
        XCTAssertEqual(Normalization.organization("Мии\u{306}ка"), Normalization.organization("Мийка"))
    }

    func testApostropheFormsAreTheSame() {
        let plain = Normalization.organization("Комп'ютер")
        XCTAssertEqual(Normalization.organization("Комп\u{2019}ютер"), plain)
        XCTAssertEqual(Normalization.organization("Комп\u{02BC}ютер"), plain)
    }

    func testSearchUsesTheFold() {
        let cafe = ItemHeader(id: UUID(), kind: .loyalty, organization: "Café Kyïv", createdAt: t0, updatedAt: t0)
        let wash = ItemHeader(id: UUID(), kind: .loyalty, organization: "Мийка", createdAt: t0, updatedAt: t0)
        XCTAssertEqual(ItemListing.search([cafe, wash], query: "cafe kyiv").map(\.organization), ["Café Kyïv"])
        XCTAssertEqual(ItemListing.search([cafe, wash], query: "мийка").map(\.organization), ["Мийка"])
        XCTAssertEqual(ItemListing.search([cafe, wash], query: "миика"), [])
    }

    func testDuplicateDetectionIgnoresLatinAccents() {
        let existing = WalletItem(organization: "Café", cardNumber: "12345678", createdAt: t0, updatedAt: t0)
        let candidate = WalletItem(organization: "CAFE", cardNumber: "1234-5678", createdAt: t0, updatedAt: t0)
        XCTAssertEqual(DuplicateDetector.duplicates(of: candidate, in: [existing]).map(\.itemID), [existing.id])
    }
}

final class HeaderCriteriaTests: XCTestCase {
    func testFiltersCombineWithAnd() {
        let groceries = UUID()
        let all = [
            header("Loyalty", category: groceries),
            header("Expired gift", kind: .giftCard, expires: "2026-12-22"),
            header("Valid today", kind: .giftCard, expires: "2026-12-23"),
            header("Used coupon", kind: .coupon, category: groceries, used: true),
            header("New coupon", kind: .coupon, expires: "2027-01-01")
        ]
        func names(_ criteria: ItemCriteria) -> [String] {
            ItemListing.filter(all, matching: criteria, today: today).map(\.organization)
        }
        XCTAssertEqual(names(ItemCriteria()).count, 5)
        XCTAssertEqual(names(ItemCriteria(kinds: [.giftCard])), ["Expired gift", "Valid today"])
        XCTAssertEqual(names(ItemCriteria(categoryID: groceries)), ["Loyalty", "Used coupon"])
        XCTAssertEqual(names(ItemCriteria(expired: true)), ["Expired gift"])
        XCTAssertEqual(names(ItemCriteria(expired: false)).count, 4)
        XCTAssertEqual(names(ItemCriteria(used: true)), ["Used coupon"])
        XCTAssertEqual(names(ItemCriteria(used: false)), ["New coupon"])
        XCTAssertEqual(names(ItemCriteria(kinds: [.coupon], categoryID: groceries, expired: false, used: true)), ["Used coupon"])
        XCTAssertEqual(names(ItemCriteria(kinds: [.loyalty], used: false)), [])
    }

    func testUsedTimeTravelsInTheHeader() throws {
        let used = WalletItem(organization: "Shop", details: .coupon(CouponDetails(title: "-10%", promoCode: "X", usedAt: t0)),
                              createdAt: t0, updatedAt: t0)
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: used))
        let decodedHeader = try ItemRecordCodec.decodeHeader(id: used.id, encoded.header)
        XCTAssertEqual(decodedHeader.usedAt, t0)
        XCTAssertEqual(decodedHeader, ItemHeader(item: used))
        // The whole item still round-trips and keeps no unknown header field.
        let decoded = try ItemRecordCodec.decode(id: used.id, encoded)
        XCTAssertEqual(decoded.item, used)
        XCTAssertEqual(decoded.unknownHeader, [])
        let loyalty = WalletItem(organization: "Shop", createdAt: t0, updatedAt: t0)
        XCTAssertNil(try ItemRecordCodec.decodeHeader(id: loyalty.id, try ItemRecordCodec.encode(ItemRecord(item: loyalty)).header).usedAt)
    }

    func testExpirationSortPutsSoonestFirstAndNeverLast() {
        let all = [header("Never"), header("Later", expires: "2027-06-01"), header("Soon", expires: "2026-12-24"),
                   header("Also never")]
        XCTAssertEqual(ItemListing.sorted(all, by: .expiration).map(\.organization), ["Soon", "Later", "Also never", "Never"])
    }

    func testRecentSection() {
        let all = [header("Old", lastUsed: 10), header("Never"), header("New", lastUsed: 30), header("Mid", lastUsed: 20),
                   header("Archived", lastUsed: 40, archived: true)]
        XCTAssertEqual(ItemListing.recent(all).map(\.organization), ["New", "Mid", "Old"])
        XCTAssertEqual(ItemListing.recent(all, limit: 2).map(\.organization), ["New", "Mid"])
        XCTAssertEqual(ItemListing.recent(all, limit: 0), [])
    }
}

final class ReminderPlannerTests: XCTestCase {
    func testOnlyTheSoonestFutureRemindersAreChosen() {
        let now = t0
        let all = (0..<100).map { PlannedReminder(ownerID: UUID(), kind: .expiration, fireAt: now.addingTimeInterval(Double(100 - $0) * 3600)) }
        let past = PlannedReminder(ownerID: UUID(), kind: .expiration, fireAt: now.addingTimeInterval(-60))
        let atNow = PlannedReminder(ownerID: UUID(), kind: .expiration, fireAt: now)
        let chosen = ReminderPlanner.select(all + [past, atNow], now: now)
        XCTAssertEqual(chosen.count, 60)
        XCTAssertEqual(chosen.first?.fireAt, now.addingTimeInterval(3600))
        XCTAssertEqual(chosen.last?.fireAt, now.addingTimeInterval(60 * 3600))
        XCTAssertFalse(chosen.contains(past))
        XCTAssertFalse(chosen.contains(atNow))
        // Never more than the system keeps, whatever is asked for.
        XCTAssertEqual(ReminderPlanner.select(all, now: now, limit: 1000).count, 64)
        XCTAssertEqual(ReminderPlanner.select(all, now: now, limit: -1), [])
    }

    func testEqualTimesHaveAStableOrder() {
        let time = t0.addingTimeInterval(60)
        let reminders = (0..<10).map { _ in PlannedReminder(ownerID: UUID(), kind: .expiration, fireAt: time) }
        let first = ReminderPlanner.select(reminders, now: t0, limit: 3)
        XCTAssertEqual(ReminderPlanner.select(reminders.reversed(), now: t0, limit: 3), first)
    }
}
