import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class ItemReminderTests: XCTestCase {
    private var utc: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }
    private func date(_ day: Int, _ hour: Int) -> Date {
        utc.date(from: DateComponents(year: 2027, month: 3, day: day, hour: hour))!
    }
    private func header(_ kind: ItemKind = .loyalty, reminder: ItemReminder = .standard) -> ItemHeader {
        ItemHeader(id: UUID(), kind: kind, organization: "X", expiresOn: LocalDate(year: 2027, month: 3, day: 20),
                   createdAt: t0, updatedAt: t0, reminder: reminder)
    }
    private func fire(_ header: ItemHeader, rule: ReminderRule = ReminderRule()) -> [Date] {
        ReminderPlanner.candidates(items: [header], receipts: [], rule: rule, calendar: utc, now: date(1, 0)).map(\.fireAt)
    }

    func testALoyaltyCardWithAnExpirationDateGetsAReminder() {
        XCTAssertEqual(fire(header(.loyalty)), [date(17, 9)])
        XCTAssertEqual(fire(header(.membership)), [date(17, 9)])
        XCTAssertEqual(fire(header(.boardingPass)), [])
        let noDate = ItemHeader(id: UUID(), kind: .loyalty, organization: "X", createdAt: t0, updatedAt: t0)
        XCTAssertEqual(fire(noDate), [])
    }

    func testACardCanChooseItsOwnDaysOrTurnTheReminderOff() {
        XCTAssertEqual(fire(header(reminder: .off)), [])
        XCTAssertEqual(fire(header(reminder: .daysBefore(14))), [date(6, 9)])
        XCTAssertEqual(fire(header(reminder: .daysBefore(0))), [date(20, 9)])
        // The time of day is the wallet's; only the days are the card's.
        XCTAssertEqual(fire(header(reminder: .daysBefore(1)), rule: ReminderRule(daysBefore: 7, hour: 18, minute: 30)),
                       [utc.date(from: DateComponents(year: 2027, month: 3, day: 19, hour: 18, minute: 30))!])
        XCTAssertEqual(fire(header(reminder: .standard), rule: ReminderRule(daysBefore: 7)), [date(13, 9)])
        // A value that should never have been stored gives no reminder rather than a wrong one.
        XCTAssertEqual(fire(header(reminder: .daysBefore(-1))), [])
    }

    func testTheChoiceIsStoredInTheHeader() throws {
        for reminder in [ItemReminder.standard, .off, .daysBefore(0), .daysBefore(365)] {
            let item = WalletItem(organization: "X", reminder: reminder, createdAt: t0, updatedAt: t0)
            let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
            let decoded = try ItemRecordCodec.decode(id: item.id, encoded)
            XCTAssertEqual(decoded.item, item)
            XCTAssertEqual(decoded.unknownHeader, [])
            XCTAssertEqual(try ItemRecordCodec.decodeHeader(id: item.id, encoded.header).reminder, reminder)
            XCTAssertEqual(try ItemRecordCodec.encode(decoded), encoded)
            XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])
        }
        // The usual case adds nothing to the record.
        let plain = try ItemRecordCodec.encode(ItemRecord(item: WalletItem(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                                                                           organization: "X", createdAt: t0, updatedAt: t0)))
        let off = try ItemRecordCodec.encode(ItemRecord(item: WalletItem(id: UUID(uuidString: "00000000-0000-0000-0000-000000000001")!,
                                                                         organization: "X", reminder: .off, createdAt: t0, updatedAt: t0)))
        XCTAssertLessThan(plain.header.count, off.header.count)
    }

    func testOutOfRangeDaysAreReportedAndNotWritten() {
        for days in [-1, 366] {
            let item = WalletItem(organization: "X", reminder: .daysBefore(days), createdAt: t0, updatedAt: t0)
            XCTAssertEqual(ItemValidator.issues(in: item, today: today), [.reminderDaysOutOfRange])
            XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: item)))
        }
    }

    func testVoidedIsNotPartOfWhatMakesTwoPassesTheSame() {
        let a = BoardingPassIdentity(passTypeIdentifier: "p", serialNumber: "s", voided: true)
        let b = BoardingPassIdentity(passTypeIdentifier: "p", serialNumber: "s")
        XCTAssertNotEqual(a, b)
        XCTAssertEqual(a.sameAs, b.sameAs)
    }
}
