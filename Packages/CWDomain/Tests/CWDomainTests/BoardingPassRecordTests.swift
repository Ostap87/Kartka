import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class BoardingPassRecordTests: XCTestCase {
    private func pass(_ change: (inout BoardingPassInfo) -> Void) -> WalletItem {
        var info = BoardingPassInfo()
        change(&info)
        return WalletItem(organization: "Air", details: .boardingPass(BoardingPassIdentity(
            passTypeIdentifier: "p", serialNumber: "s", info: info)), createdAt: t0, updatedAt: t0)
    }

    func testEveryFieldSurvivesTheRecord() throws {
        let item = pass { info in
            info.airline = "Air"; info.passengerName = "DOE/JOHN"; info.flightNumber = "EX123"
            info.originCode = "KBP"; info.destinationCode = "WAW"
            info.departureAt = t0.addingTimeInterval(3600); info.departureTimeZone = "Europe/Kyiv"
            info.boardingAt = t0.addingTimeInterval(1800)
            info.seat = "07A"; info.gate = "B12"; info.terminal = "D"; info.boardingGroup = "3"
            info.signatureStatus = .invalid
            info.pkpassAttachmentID = UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")
            info.expirationDate = t0.addingTimeInterval(86_400)
            info.rawFields = [PassFieldValue(key: "a", label: "A", value: "1"), PassFieldValue(key: "b", value: "")]
            info.importedAt = t0
        }
        XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        let decoded = try ItemRecordCodec.decode(id: item.id, encoded)
        XCTAssertEqual(decoded.item, item)
        XCTAssertEqual(decoded.unknownBody, [])
        XCTAssertEqual(try ItemRecordCodec.encode(decoded), encoded)
        // None of it is in the header: listing a wallet shows no passenger or seat.
        XCTAssertEqual(try ItemRecordCodec.decodeHeader(id: item.id, encoded.header), ItemHeader(item: item))
        XCTAssertNil(String(data: encoded.header, encoding: .isoLatin1)?.range(of: "DOE"))
    }

    func testLimitsAndTimesAreReported() {
        let long = pass { $0.seat = String(repeating: "A", count: 17) }
        XCTAssertEqual(ItemValidator.issues(in: long, today: today), [.textTooLong(field: "seat", limit: 16)])
        let many = pass { $0.rawFields = (0..<101).map { PassFieldValue(key: "k\($0)", value: "v") } }
        XCTAssertEqual(ItemValidator.issues(in: many, today: today), [.tooManyPassFields(limit: 100)])
        let wide = pass { $0.rawFields = [PassFieldValue(key: "k", value: String(repeating: "x", count: 2001))] }
        XCTAssertEqual(ItemValidator.issues(in: wide, today: today), [.textTooLong(field: "rawFields", limit: 2000)])
        let early = pass { $0.departureAt = Date(timeIntervalSince1970: -1) }
        XCTAssertEqual(ItemValidator.issues(in: early, today: today), [.timeOutOfRange(field: "departureAt")])
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: early)))
    }

    func testTheSamePassIsStillFoundAsADuplicate() {
        let old = pass { $0.seat = "1A" }
        var new = pass { $0.seat = "22C"; $0.gate = "A1" }
        new.id = UUID()
        XCTAssertEqual(DuplicateDetector.duplicates(of: new, in: [old]).map(\.reason), [.sameSourceIdentifier])
    }
}
