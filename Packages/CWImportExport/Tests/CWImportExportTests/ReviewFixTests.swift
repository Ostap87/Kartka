import CWDomain
import XCTest
@testable import CWImportExport

// Tests for the defects found in the code review of 2026-12-23
// (docs/REVIEW-2026-12-23.md §4, C-01…C-13).

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let t1 = Date(timeIntervalSince1970: 1_800_000_123)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

// MARK: C-02 imported items never keep the ID from the file

final class ImportIdentityTests: XCTestCase {
    private let options = JSONExportOptions(appVersion: "1.0.0", exportedAt: t0)

    func testReimportOfAnExportIsReportedAsDuplicates() throws {
        let wallet = [
            WalletItem(organization: "Сільпо", cardNumber: "0012 3456-789", createdAt: t0, updatedAt: t0),
            WalletItem(organization: "Fora", barcodes: [Barcode(symbology: .ean13, payloadString: "0036000291452")],
                       createdAt: t0, updatedAt: t0)
        ]
        let data = try JSONExchange.export(items: wallet, labels: ItemLabels(), options: options)
        let result = try JSONExchange.parse(data, now: t1, today: today)
        XCTAssertEqual(result.rejected, [])
        XCTAssertEqual(result.items.count, 2)

        let index = DuplicateIndex(wallet)
        for (imported, original) in zip(result.items, wallet) {
            XCTAssertNotEqual(imported.item.id, original.id)
            XCTAssertEqual(imported.originalID, original.id)
            XCTAssertEqual(index.duplicates(of: imported.item),
                           [DuplicateMatch(itemID: original.id, reason: .sameNumberAndOrganization)])
        }
        XCTAssertEqual(Set(result.items.map(\.item.id)).count, 2)
    }

    func testAnIDRepeatedInsideOneFileIsRejected() throws {
        let item = WalletItem(organization: "A", cardNumber: "12345678", createdAt: t0, updatedAt: t0)
        let other = WalletItem(organization: "B", createdAt: t0, updatedAt: t0)
        let data = try JSONExchange.export(items: [item, other, item], labels: ItemLabels(), options: options)
        let result = try JSONExchange.parse(data, now: t1, today: today)
        XCTAssertEqual(result.items.map(\.item.organization), ["A", "B"])
        XCTAssertEqual(result.rejected.map(\.index), [2])
        XCTAssertEqual(result.rejected.first?.problem.code, .repeatedID)
        XCTAssertEqual(result.rejected.first?.reason, "id repeats an earlier entry")
    }

    func testEntriesWithoutAnIDAreAllAccepted() throws {
        let json = "{\"format\":\"kartka-export\",\"version\":1,\"items\":[{\"kind\":\"loyalty\",\"organization\":\"A\"},{\"kind\":\"loyalty\",\"organization\":\"A\"}]}"
        let result = try JSONExchange.parse(Data(json.utf8), now: t1, today: today)
        XCTAssertEqual(result.items.count, 2)
        XCTAssertNil(result.items[0].originalID)
        XCTAssertNotEqual(result.items[0].item.id, result.items[1].item.id)
    }
}

// MARK: C-06, C-10, C-13 CSV

final class CSVExactnessTests: XCTestCase {
    func testCodesThatLookLikeFormulasSurviveExportAndImport() throws {
        let coupon = WalletItem(organization: "Shop", details: .coupon(CouponDetails(title: "Sale", promoCode: "+SALE")),
                                pin: "-0123", createdAt: t0, updatedAt: t0)
        let member = WalletItem(organization: "Gym", details: .membership(MembershipDetails(membershipID: "=M-0042")),
                                pin: "@77", createdAt: t0, updatedAt: t0)
        let text = CSVItems.export(items: [coupon, member], labels: ItemLabels(), includePIN: true)
        XCTAssertFalse(text.contains("'+SALE"))
        XCTAssertFalse(text.contains("'-0123"))
        XCTAssertFalse(text.contains("'=M-0042"))

        let imported = try CSVItems.items(from: try CSV.parse(text), now: t1, today: today).compactMap(\.item)
        XCTAssertEqual(imported.count, 2)
        XCTAssertEqual(imported[0].item.pin, "-0123")
        XCTAssertEqual(imported[1].item.pin, "@77")
        guard case .coupon(let couponDetails) = imported[0].item.details,
              case .membership(let memberDetails) = imported[1].item.details else { return XCTFail("kind") }
        XCTAssertEqual(couponDetails.promoCode, "+SALE")
        XCTAssertEqual(memberDetails.membershipID, "=M-0042")
    }

    func testFormulaStartIsFoundByCodePoint() {
        // "=" followed by a combining mark is one character, but still starts a formula.
        XCTAssertEqual(CSV.write([["=\u{301}1+1"]]), "'=\u{301}1+1\r\n")
        XCTAssertEqual(CSV.write([["plain"]]), "plain\r\n")
    }

    func testMappingWithBadOrRepeatedIndices() throws {
        let rows = [["a", "b", "c"], ["First", "Second", "note"]]
        let mapping: [Int: CSVColumn] = [-1: .notes, 0: .organization, 1: .organization, 2: .notes, 9: .displayName]
        for _ in 0..<20 {
            let imported = try CSVItems.items(from: rows, mapping: mapping, now: t1, today: today)
            XCTAssertEqual(imported.count, 1)
            // The leftmost filled column wins, every time.
            XCTAssertEqual(imported[0].item?.item.organization, "First")
            XCTAssertEqual(imported[0].item?.item.notes, "note")
        }
    }

    func testColourTextIsHexOnly() {
        XCTAssertEqual(ExchangeNames.color(from: "#0A6A00FF"), 0x0A6A00FF)
        XCTAssertNil(ExchangeNames.color(from: "#+1234567"))
        XCTAssertNil(ExchangeNames.color(from: "#-1234567"))
        XCTAssertNil(ExchangeNames.color(from: "#0A6A00F"))
    }

    func testResultTypesCanBeBuiltOutsideThePackage() {
        let item = WalletItem(organization: "A", createdAt: t0, updatedAt: t0)
        let imported = ImportedItem(item: item, tagNames: [], issues: [])
        XCTAssertNil(imported.originalID)
        XCTAssertEqual(CSVImportRow(rowNumber: 2, item: imported, details: []).rowNumber, 2)
        XCTAssertEqual(JSONImportResult(items: [imported], rejected: []).items.count, 1)
        let pass = ParsedPass(passTypeIdentifier: "p", serialNumber: "1", organizationName: "Air",
                              barcodes: [PassBarcode(symbology: .qr, formatName: "PKBarcodeFormatQR", message: "m")],
                              fields: [PassField(section: "primaryFields", key: "k", value: "v")], voided: false)
        XCTAssertEqual(pass.barcodes.count, 1)
    }
}

// MARK: C-07 cost of hostile input

final class HostileCostTests: XCTestCase {
    /// DEFLATE packs bits starting from the least significant bit of each byte.
    private struct BitWriter {
        var bytes: [UInt8] = []
        var used = 8
        mutating func put(_ bit: UInt8) {
            if used == 8 { bytes.append(0); used = 0 }
            bytes[bytes.count - 1] |= bit << UInt8(used)
            used += 1
        }
    }

    func testManyEmptyFixedBlocksAreCheap() throws {
        // An empty fixed block is 10 bits: BFINAL, BTYPE = 01, then the 7-bit end-of-block code.
        var writer = BitWriter()
        let blocks = 300_000
        for index in 0..<blocks {
            writer.put(index == blocks - 1 ? 1 : 0)
            writer.put(1)
            writer.put(0)
            for _ in 0..<7 { writer.put(0) }
        }
        XCTAssertEqual(writer.bytes.count, 375_000)
        XCTAssertEqual(try Inflate.inflate(writer.bytes, maximumOutput: 16), [])
    }

    func testPassJSONSizeLimit() {
        XCTAssertThrowsError(try PKPassFile.parse(passJSON: Data(count: PKPassFile.maximumPassJSONBytes + 1))) {
            XCTAssertEqual($0 as? PKPassError, .passJSONTooLarge(limit: 1024 * 1024))
        }
        XCTAssertThrowsError(try PKPassFile.parse(passJSON: Data("{}".utf8))) {
            XCTAssertEqual($0 as? PKPassError, .missingIdentifier)
        }
    }

    func testJSONImportSizeLimit() {
        XCTAssertEqual(JSONExchange.maximumBytes, 10 * 1024 * 1024)
        XCTAssertThrowsError(try JSONExchange.parse(Data(count: JSONExchange.maximumBytes + 1), now: t1, today: today)) {
            XCTAssertEqual($0 as? JSONExchangeError, .tooLarge(limit: 10 * 1024 * 1024))
        }
    }
}
