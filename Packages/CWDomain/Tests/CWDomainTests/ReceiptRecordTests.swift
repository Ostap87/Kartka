import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private func id(_ n: Int) -> UUID { UUID(uuidString: String(format: "00000000-0000-0000-0000-%012X", n))! }

final class ReceiptRecordTests: XCTestCase {
    private func full() -> Receipt {
        Receipt(id: id(1), purchasedOn: LocalDate(year: 2026, month: 12, day: 5)!, merchant: "Епіцентр", title: "Дриль",
                total: Decimal(string: "2499.90"), currency: "UAH", notes: "Гарантія в коробці", categoryID: id(2),
                tagIDs: [id(3), id(4)], linkedItemID: id(5), returnUntil: LocalDate(year: 2026, month: 12, day: 19)!,
                warrantyUntil: LocalDate(year: 2028, month: 12, day: 5)!, qrText: "https://example.invalid/r?id=0012 ",
                pageAttachmentIDs: [id(7), id(6)], createdAt: t0, updatedAt: t0.addingTimeInterval(60.5),
                archivedAt: t0.addingTimeInterval(120), deletedAt: t0.addingTimeInterval(180))
    }

    func testEveryFieldSurvivesTheRecord() throws {
        let receipt = full()
        let encoded = try ReceiptRecordCodec.encode(ReceiptRecord(receipt: receipt))
        let decoded = try ReceiptRecordCodec.decode(id: receipt.id, encoded)
        XCTAssertEqual(decoded.receipt, receipt)
        XCTAssertEqual(decoded.unknownHeader, [])
        XCTAssertEqual(decoded.unknownBody, [])
        XCTAssertEqual(try ReceiptRecordCodec.encode(decoded), encoded)
        XCTAssertEqual(try ReceiptRecordCodec.decodeHeader(id: receipt.id, encoded.header), ReceiptHeader(receipt: receipt))
        // Page order is kept, and the QR text is not trimmed.
        XCTAssertEqual(decoded.receipt.pageAttachmentIDs, [id(7), id(6)])
        XCTAssertEqual(decoded.receipt.qrText, "https://example.invalid/r?id=0012 ")
    }

    func testFieldNumbersAndAbsentValues() throws {
        let bare = Receipt(id: id(1), purchasedOn: LocalDate(year: 2026, month: 1, day: 2)!, pageAttachmentIDs: [id(9)],
                           createdAt: t0, updatedAt: t0)
        let encoded = try ReceiptRecordCodec.encode(ReceiptRecord(receipt: bare))
        guard case .map(let header) = try CBOR.decode(encoded.header), case .map(let body) = try CBOR.decode(encoded.body) else {
            return XCTFail("not maps")
        }
        // Absent values are left out, never written as null.
        XCTAssertEqual(header.map(\.key), [1, 7, 10, 11].map { CBORValue.unsigned($0) })
        XCTAssertEqual(body.map(\.key), [CBORValue.unsigned(33)])
        XCTAssertEqual(header.first?.value, .text("2026-01-02"))
        XCTAssertEqual(header[2].value, .unsigned(1_800_000_000_000))

        let all = try ReceiptRecordCodec.encode(ReceiptRecord(receipt: full()))
        guard case .map(let fullHeader) = try CBOR.decode(all.header), case .map(let fullBody) = try CBOR.decode(all.body) else {
            return XCTFail("not maps")
        }
        XCTAssertEqual(fullHeader.map(\.key), (1...13).map { CBORValue.unsigned(UInt64($0)) })
        XCTAssertEqual(fullBody.map(\.key), (30...33).map { CBORValue.unsigned(UInt64($0)) })
        XCTAssertEqual(fullHeader[3].value, .text("2499.9"))            // canonical decimal text
        // Notes, the QR text and the linked card are not in the header.
        XCTAssertNil(String(data: all.header, encoding: .isoLatin1)?.range(of: "example.invalid"))
    }

    func testUnknownFieldsAreKept() throws {
        var record = ReceiptRecord(receipt: full())
        record.unknownHeader = [CBORPair(.unsigned(20), .text("later"))]
        record.unknownBody = [CBORPair(.unsigned(40), .array([.unsigned(1)]))]
        let encoded = try ReceiptRecordCodec.encode(record)
        let decoded = try ReceiptRecordCodec.decode(id: record.receipt.id, encoded)
        XCTAssertEqual(decoded, record)
        XCTAssertEqual(try ReceiptRecordCodec.encode(decoded), encoded)
    }

    func testMalformedRecordsAreRefused() throws {
        let good = try ReceiptRecordCodec.encode(ReceiptRecord(receipt: full()))
        func header(_ change: (inout [CBORPair]) -> Void) throws -> EncodedReceiptRecord {
            guard case .map(var pairs) = try CBOR.decode(good.header) else { fatalError() }
            change(&pairs)
            return EncodedReceiptRecord(header: try CBOR.encode(.map(pairs)), body: good.body)
        }
        func error(_ record: EncodedReceiptRecord) -> RecordError? {
            do { _ = try ReceiptRecordCodec.decode(id: id(1), record); return nil } catch { return error as? RecordError }
        }
        XCTAssertEqual(error(try header { $0.removeAll { $0.key == .unsigned(1) } }), .missing(.header, field: 1))
        XCTAssertEqual(error(try header { $0[0].value = .text("2026-02-30") }), .invalidValue(.header, field: 1))
        XCTAssertEqual(error(try header { $0[0].value = .unsigned(5) }), .wrongType(.header, field: 1))
        XCTAssertEqual(error(try header { $0[3].value = .text("1e3") }), .invalidValue(.header, field: 4))
        XCTAssertEqual(error(try header { $0.removeAll { $0.key == .unsigned(10) } }), .missing(.header, field: 10))
        XCTAssertEqual(error(try header { $0[6].value = .array([.bytes(Data([1, 2]))]) }), .invalidValue(.header, field: 7))
        let noPages = EncodedReceiptRecord(header: good.header, body: try CBOR.encode(.map([])))
        XCTAssertEqual(error(noPages), .missing(.body, field: 33))
        XCTAssertEqual(error(EncodedReceiptRecord(header: good.header, body: try CBOR.encode(.array([])))), .notAMap(.body))
    }

    func testValuesTheRecordCannotHoldAreNotWritten() {
        var receipt = full()
        receipt.createdAt = Date(timeIntervalSince1970: -1)
        XCTAssertThrowsError(try ReceiptRecordCodec.encode(ReceiptRecord(receipt: receipt))) {
            XCTAssertEqual($0 as? RecordError, .invalidValue(.header, field: 10))
        }
        receipt = full()
        receipt.total = Decimal.nan
        XCTAssertThrowsError(try ReceiptRecordCodec.encode(ReceiptRecord(receipt: receipt))) {
            XCTAssertEqual($0 as? RecordError, .invalidValue(.header, field: 4))
        }
    }
}

final class CurrencyMinorUnitTests: XCTestCase {
    /// Every code whose minor unit is not 2 in ISO 4217 List One as published
    /// by the maintenance agency (SIX Group) on 2026-09-17; copied from that
    /// file by a script, not typed from memory. Codes without a minor unit
    /// (gold, test codes and the like) are not money amounts and are left out.
    func testMinorUnitsMatchThePublishedTable() {
        let published: [Int: [String]] = [
            0: ["BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG", "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF"],
            3: ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"],
            4: ["CLF", "UYW"]
        ]
        XCTAssertEqual(ItemValidator.zeroDecimalCurrencies, Set(published[0]!))
        XCTAssertEqual(ItemValidator.threeDecimalCurrencies, Set(published[3]!))
        XCTAssertEqual(ItemValidator.fourDecimalCurrencies, Set(published[4]!))
        for (digits, codes) in published { for code in codes { XCTAssertEqual(ItemValidator.fractionDigits(for: code), digits, code) } }
        for code in ["UAH", "EUR", "USD", "PLN", "GBP", "CHF"] { XCTAssertEqual(ItemValidator.fractionDigits(for: code), 2, code) }
    }
}
