import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class QuotedPrintableVCardTests: XCTestCase {
    func testVCard21WithUkrainianNames() throws {
        // What an older phone writes: UTF-8 bytes as quoted-printable, with a
        // soft line break ("=" at the end of a line) inside the value.
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\n"
            + "N;CHARSET=UTF-8;ENCODING=QUOTED-PRINTABLE:=D0=A8=D0=B5=D0=B2=D1=87=D0=B5=D0=BD=D0=BA=D0=BE;=D0=A2=D0=B0=D1=80=D0=B0=\r\n=D1=81\r\n"
            + "ORG;ENCODING=QUOTED-PRINTABLE:=D0=9A=D0=B0=D0=B2=3B=D1=8F=D1=80=D0=BD=D1=8F\r\n"
            + "TEL;CELL:+380501234567\r\n"
            + "NOTE;quoted-printable:=D1=80=D1=8F=D0=B4=D0=BE=D0=BA=20=31=0D=0A=D1=80=D1=8F=D0=B4=D0=BE=D0=BA=20=32\r\n"
            + "END:VCARD\r\n"
        let card = try VCard.decode(text)
        XCTAssertEqual(card.familyName, "Шевченко")
        XCTAssertEqual(card.givenName, "Тарас")
        // An encoded semicolon is text, not a separator between organization units.
        XCTAssertEqual(card.organization, "Кав;ярня")
        XCTAssertEqual(card.phones, ["+380501234567"])
        XCTAssertEqual(card.note, "рядок 1\nрядок 2")
    }

    func testAValueThatIsNotValidIsKeptAsItIs() throws {
        // =FF=FE is not UTF-8 and "=ZZ" is not quoted-printable: nothing is guessed.
        let text = "BEGIN:VCARD\r\nVERSION:2.1\r\nN;ENCODING=QUOTED-PRINTABLE:=FF=FE;A\r\n"
            + "NOTE;ENCODING=QUOTED-PRINTABLE:50=ZZ\r\nEND:VCARD\r\n"
        let card = try VCard.decode(text)
        XCTAssertEqual(card.familyName, "=FF=FE")
        XCTAssertEqual(card.givenName, "A")
        XCTAssertEqual(card.note, "50=ZZ")
    }

    func testAnEqualsSignWithoutTheEncodingIsOrdinaryText() throws {
        let card = try VCard.decode("BEGIN:VCARD\r\nVERSION:3.0\r\nN:B;A\r\nNOTE:x=D0=9E\r\nURL:https://e.example/?a=1\r\nEND:VCARD\r\n")
        XCTAssertEqual(card.note, "x=D0=9E")
        XCTAssertEqual(card.urls, ["https://e.example/?a=1"])
    }

    func testDecoder() {
        XCTAssertEqual(VCard.decodeQuotedPrintable("=D0=87=D1=97"), "Її")
        XCTAssertEqual(VCard.decodeQuotedPrintable("a=3Bb=2Cc=5Cd"), "a\\;b\\,c\\\\d")
        XCTAssertEqual(VCard.decodeQuotedPrintable("abc="), "abc")
        XCTAssertNil(VCard.decodeQuotedPrintable("=4"))
        XCTAssertNil(VCard.decodeQuotedPrintable("=G0"))
        XCTAssertNil(VCard.decodeQuotedPrintable("=D0"))      // half of a UTF-8 character
        XCTAssertEqual(VCard.decodeQuotedPrintable(""), "")
    }
}

final class ReceiptByteLimitTests: XCTestCase {
    func testTextLimitAlsoCountsBytes() {
        func receipt(merchant: String) -> Receipt {
            Receipt(purchasedOn: today, merchant: merchant, pageAttachmentIDs: [UUID()], createdAt: t0, updatedAt: t0)
        }
        XCTAssertEqual(ReceiptValidator.issues(in: receipt(merchant: String(repeating: "я", count: 80)), today: today), [])
        // One visible character carrying 400 combining marks: one "character", 802 bytes.
        let heavy = "a" + String(repeating: "\u{0301}", count: 400)
        XCTAssertEqual(heavy.count, 1)
        XCTAssertEqual(ReceiptValidator.issues(in: receipt(merchant: heavy), today: today),
                       [.textTooLong(field: "merchant", limit: ReceiptValidator.Limits.merchant)])
    }
}

final class ReminderCandidateTests: XCTestCase {
    private var kyivWinter: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 2 * 3600)!
        return calendar
    }

    func testFireDateIsThreeDaysBeforeAtNineLocal() {
        let date = ReminderPlanner.fireDate(for: LocalDate(year: 2027, month: 1, day: 2)!, rule: ReminderRule(), calendar: kyivWinter)
        // 2026-12-30 09:00 at UTC+2 = 2026-12-30 07:00 UTC.
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(secondsFromGMT: 0)!
        let parts = utc.dateComponents([.year, .month, .day, .hour, .minute], from: date!)
        XCTAssertEqual([parts.year, parts.month, parts.day, parts.hour, parts.minute], [2026, 12, 30, 7, 0])
    }

    func testCandidatesFromItemsAndReceipts() {
        func header(kind: ItemKind = .giftCard, expires: String?, used: Bool = false, deleted: Bool = false,
                    archived: Bool = false) -> ItemHeader {
            ItemHeader(id: UUID(), kind: kind, organization: "X", expiresOn: expires.flatMap { LocalDate(iso: $0) },
                       createdAt: t0, updatedAt: t0, archivedAt: archived ? t0 : nil, deletedAt: deleted ? t0 : nil,
                       usedAt: used ? t0 : nil)
        }
        let active = header(expires: "2027-03-10")
        let items = [active, header(expires: nil), header(expires: "2027-03-10", deleted: true),
                     header(expires: "2027-03-10", archived: true), header(kind: .coupon, expires: "2027-03-10", used: true)]
        let both = Receipt(purchasedOn: today, returnUntil: LocalDate(iso: "2027-01-06"),
                           warrantyUntil: LocalDate(iso: "2028-12-23"), pageAttachmentIDs: [UUID()], createdAt: t0, updatedAt: t0)
        let none = Receipt(purchasedOn: today, pageAttachmentIDs: [UUID()], createdAt: t0, updatedAt: t0)
        let deleted = Receipt(purchasedOn: today, returnUntil: LocalDate(iso: "2027-01-06"), pageAttachmentIDs: [UUID()],
                              createdAt: t0, updatedAt: t0, deletedAt: t0)

        let all = ReminderPlanner.candidates(items: items, receipts: [both, none, deleted], rule: ReminderRule(),
                                             calendar: kyivWinter, now: t0)
        XCTAssertEqual(all.map(\.ownerID), [active.id, both.id, both.id])
        XCTAssertEqual(all.map(\.kind), [.expiration, .returnUntil, .warrantyUntil])
        XCTAssertEqual(Set(all.map(\.id)).count, 3)
        XCTAssertEqual(all[1].id, "\(both.id.uuidString)/2")
        // A rebuilt schedule gives the same identifiers.
        XCTAssertEqual(ReminderPlanner.candidates(items: items, receipts: [both], rule: ReminderRule(), calendar: kyivWinter, now: t0).map(\.id),
                       all.map(\.id))
    }
}
