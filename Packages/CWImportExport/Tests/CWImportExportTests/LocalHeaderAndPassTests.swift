import CWDomain
import XCTest
@testable import CWImportExport

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

/// One file "a.txt" holding "A", built by hand (scratch generator, 2026-12-23).
/// In every archive the central directory is correct; only the local header differs.
final class LocalHeaderTests: XCTestCase {
    private func read(_ base64: String) throws -> [UInt8] {
        let archive = try ZIPArchive(data: Data(base64Encoded: base64)!, limits: ZIPLimits())
        return Array(try archive.contents(of: "a.txt"))
    }
    private func assertDiffers(_ base64: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try read(base64), file: file, line: line) { error in
            XCTAssertEqual(error as? ZIPError, .malformed("local header differs from the central directory"), file: file, line: line)
        }
    }

    func testAgreeingHeadersAreRead() throws {
        XCTAssertEqual(try read("UEsDBBQAAAAIAAAAIQCLntnTBgAAAAEAAAAFAAAAYS50eHQBAQD+/0FQSwECFAAUAAAACAAAACEAi57Z0wYAAAABAAAABQAAAAAAAAAAAAAAAAAAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAAKQAAAAAA"), [0x41])
    }

    func testADataDescriptorIsAccepted() throws {
        // Flag bit 3: sizes and checksum are zero in the local header and follow the data.
        XCTAssertEqual(try read("UEsDBBQACAAIAAAAIQAAAAAAAAAAAAAAAAAFAAAAYS50eHQBAQD+/0FQSwcIi57Z0wYAAAABAAAAUEsBAhQAFAAIAAgAAAAhAIue2dMGAAAAAQAAAAUAAAAAAAAAAAAAAAAAAAAAAGEudHh0UEsFBgAAAAABAAEAMwAAADkAAAAAAA=="), [0x41])
    }

    func testAnotherNameInTheLocalHeaderIsRefused() {
        assertDiffers("UEsDBBQAAAAIAAAAIQCLntnTBgAAAAEAAAAFAAAAYi50eHQBAQD+/0FQSwECFAAUAAAACAAAACEAi57Z0wYAAAABAAAABQAAAAAAAAAAAAAAAAAAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAAKQAAAAAA")
        assertDiffers("UEsDBBQAAAAIAAAAIQCLntnTBgAAAAEAAAAIAAAALi4vYS50eHQBAQD+/0FQSwECFAAUAAAACAAAACEAi57Z0wYAAAABAAAABQAAAAAAAAAAAAAAAAAAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAALAAAAAAA")
    }

    func testAnotherMethodInTheLocalHeaderIsRefused() {
        assertDiffers("UEsDBBQAAAAAAAAAIQCLntnTBgAAAAEAAAAFAAAAYS50eHQBAQD+/0FQSwECFAAUAAAACAAAACEAi57Z0wYAAAABAAAABQAAAAAAAAAAAAAAAAAAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAAKQAAAAAA")
    }

    func testAnotherChecksumOrSizeInTheLocalHeaderIsRefused() {
        assertDiffers("UEsDBBQAAAAIAAAAIQCKntnTBgAAAAEAAAAFAAAAYS50eHQBAQD+/0FQSwECFAAUAAAACAAAACEAi57Z0wYAAAABAAAABQAAAAAAAAAAAAAAAAAAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAAKQAAAAAA")
        assertDiffers("UEsDBBQAAAAIAAAAIQCLntnTBwAAAAEAAAAFAAAAYS50eHQBAQD+/0FQSwECFAAUAAAACAAAACEAi57Z0wYAAAABAAAABQAAAAAAAAAAAAAAAAAAAAAAYS50eHRQSwUGAAAAAAEAAQAzAAAAKQAAAAAA")
    }
}

final class PassEncodingTests: XCTestCase {
    private func barcode(_ message: String, _ encoding: String?) -> PassBarcode {
        PassBarcode(symbology: .pdf417, formatName: "PKBarcodeFormatPDF417", message: message, messageEncoding: encoding)
    }

    func testASCIIMessagesStayText() {
        for encoding in [nil, "iso-8859-1", "ISO_8859-1", "utf-8", "UTF8", "us-ascii", "windows-1252", "iso-8859-15"] {
            XCTAssertEqual(barcode("M1DOE/JOHN E7XKQ2", encoding).payload, .text("M1DOE/JOHN E7XKQ2"), "\(encoding ?? "nil")")
        }
    }

    func testNonASCIIMessagesBecomeTheBytesOfTheirEncoding() {
        // "é" is one byte in ISO-8859-1 and two in UTF-8: a scanner reads different data.
        XCTAssertEqual(barcode("Café", nil).payload, .bytes(Data([0x43, 0x61, 0x66, 0xE9])))
        XCTAssertEqual(barcode("Café", "iso-8859-1").payload, .bytes(Data([0x43, 0x61, 0x66, 0xE9])))
        XCTAssertEqual(barcode("Café", "utf-8").payload, .bytes(Data([0x43, 0x61, 0x66, 0xC3, 0xA9])))
        XCTAssertEqual(barcode("Київ", "utf-8").payload, .bytes(Data("Київ".utf8)))
    }

    func testNothingIsGuessed() {
        XCTAssertNil(barcode("Київ", nil).payload)                 // not representable in ISO-8859-1
        XCTAssertNil(barcode("Café", "windows-1252").payload)      // no exact table here
        XCTAssertNil(barcode("ABC", "utf-16").payload)             // ASCII text has other bytes in UTF-16
        XCTAssertNil(barcode("ABC", "shift_jis").payload)
    }

    func testItemCarriesBytesAndTheVoidedMark() throws {
        let json = """
        {"passTypeIdentifier":"pass.example.air","serialNumber":"S1","organizationName":"Air","description":"Flight",
         "voided":true,"boardingPass":{"transitType":"PKTransitTypeAir"},
         "barcodes":[
           {"format":"PKBarcodeFormatPDF417","message":"Café","messageEncoding":"iso-8859-1"},
           {"format":"PKBarcodeFormatQR","message":"PLAIN","messageEncoding":"iso-8859-1"},
           {"format":"PKBarcodeFormatQR","message":"Київ"},
           {"format":"PKBarcodeFormatHologram","message":"X"}]}
        """
        let pass = try PKPassFile.parse(passJSON: Data(json.utf8))
        XCTAssertEqual(pass.unconvertedBarcodeIndexes, [2, 3])
        let item = try XCTUnwrap(pass.boardingPassItem(now: t0))
        XCTAssertEqual(item.barcodes.count, 2)
        XCTAssertEqual(item.barcodes[0].payloadBytes, Data([0x43, 0x61, 0x66, 0xE9]))
        XCTAssertNil(item.barcodes[0].payloadString)
        XCTAssertEqual(item.barcodes[1].payloadString, "PLAIN")
        XCTAssertEqual(item.barcodes.map(\.isPrimary), [true, false])
        guard case .boardingPass(let identity) = item.details else { return XCTFail("not a boarding pass") }
        XCTAssertTrue(identity.voided)
        XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])

        // The mark survives the record and the JSON export, and does not hide a duplicate.
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        XCTAssertEqual(try ItemRecordCodec.decode(id: item.id, encoded).item, item)
        let exported = try JSONExchange.export(items: [item], labels: ItemLabels(categoryNames: [:], tagNames: [:]),
                                               options: JSONExportOptions(appVersion: "test", exportedAt: t0))
        let again = try XCTUnwrap(try JSONExchange.parse(exported, now: t0, today: today).items.first?.item)
        XCTAssertEqual(again.details, item.details)
        var fresh = item
        fresh.id = UUID()
        fresh.details = .boardingPass(BoardingPassIdentity(passTypeIdentifier: "pass.example.air", serialNumber: "S1"))
        XCTAssertEqual(DuplicateDetector.duplicates(of: fresh, in: [item]).map(\.reason), [.sameSourceIdentifier])
    }
}

final class ReminderExchangeTests: XCTestCase {
    func testReminderChoiceTravelsInJSON() throws {
        func card(_ reminder: ItemReminder) -> WalletItem {
            WalletItem(organization: "X", cardNumber: "12345678", reminder: reminder, createdAt: t0, updatedAt: t0)
        }
        let items = [card(.standard), card(.off), card(.daysBefore(14)), card(.daysBefore(0))]
        let data = try JSONExchange.export(items: items, labels: ItemLabels(categoryNames: [:], tagNames: [:]),
                                           options: JSONExportOptions(appVersion: "test", exportedAt: t0))
        let result = try JSONExchange.parse(data, now: t0, today: today)
        XCTAssertEqual(result.rejected, [])
        XCTAssertEqual(result.items.map(\.item.reminder), [.standard, .off, .daysBefore(14), .daysBefore(0)])
    }

    func testBadReminderValues() throws {
        let json = """
        {"format":"kartka-export","version":1,"items":[
          {"kind":"loyalty","organization":"X","reminderDaysBefore":"3"},
          {"kind":"loyalty","organization":"X","reminderDaysBefore":2.5},
          {"kind":"loyalty","organization":"X","reminderDaysBefore":true},
          {"kind":"loyalty","organization":"X","reminderDaysBefore":4000}
        ]}
        """
        let result = try JSONExchange.parse(Data(json.utf8), now: t0, today: today)
        XCTAssertEqual(result.rejected.map(\.problem.code), [.notNumber, .notNumber, .notNumber])
        // Out of range is read, and reported on the review screen.
        XCTAssertEqual(result.items.count, 1)
        XCTAssertEqual(result.items[0].issues, [.reminderDaysOutOfRange])
    }
}
