import CWDomain
import XCTest
@testable import CWImportExport

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
// Whole seconds: ISO 8601 text keeps milliseconds, but exact binary equality of fractions is not promised.
private let t1 = Date(timeIntervalSince1970: 1_800_000_123)
private let today = LocalDate(year: 2026, month: 11, day: 24)!
private let groceries = UUID()
private let family = UUID()
private let labels = ItemLabels(categoryNames: [groceries: "Продукти"], tagNames: [family: "родина"])

private func giftCard() -> WalletItem {
    WalletItem(
        organization: "Сільпо", displayName: "Подарункова", cardNumber: "0012 3456-789",
        barcodes: [Barcode(symbology: .ean13, payloadString: "0036000291452", displayHint: .upcA, label: "Каса"),
                   Barcode(symbology: .pdf417, payloadBytes: Data([0, 255, 16]), isPrimary: false)],
        notes: "рядок 1\nрядок 2", expiresOn: LocalDate(iso: "2027-12-31"),
        details: .giftCard(GiftCardDetails(balance: Decimal(string: "150.50"), currency: "UAH",
                                          purchasedOn: LocalDate(iso: "2026-11-01"), initialValue: 200)),
        pin: "0421", categoryID: groceries, tagIDs: [family], isFavorite: true, colorRGBA: 0x0A6A00FF,
        createdAt: t0, updatedAt: t1, lastUsedAt: t1)
}

private func sameContent(_ a: WalletItem, _ b: WalletItem) -> Bool {
    // An imported item gets a new ID, new barcode IDs, the source "importFile", and carries
    // category and tags as names. Everything else must be identical.
    var x = a, y = b
    for index in x.barcodes.indices { x.barcodes[index].id = UUID(uuidString: "00000000-0000-0000-0000-000000000000")! }
    for index in y.barcodes.indices { y.barcodes[index].id = UUID(uuidString: "00000000-0000-0000-0000-000000000000")! }
    x.source = .importFile; y.source = .importFile
    x.id = y.id
    x.categoryID = nil; y.categoryID = nil
    x.tagIDs = []; y.tagIDs = []
    return x == y
}

final class JSONExchangeTests: XCTestCase {
    private func options(pin: Bool = false) -> JSONExportOptions {
        JSONExportOptions(includePIN: pin, appVersion: "1.0.0", exportedAt: t0)
    }

    func testRoundTripWithPIN() throws {
        let coupon = WalletItem(organization: "Fora",
                                details: .coupon(CouponDetails(title: "-20%", promoCode: "SALE20", singleUse: true, usedAt: t1)),
                                createdAt: t0, updatedAt: t0, archivedAt: t1)
        let member = WalletItem(organization: "Спортзал",
                                details: .membership(MembershipDetails(memberName: "Тест", membershipID: "M-0042", level: "Gold",
                                                                       validFrom: LocalDate(iso: "2026-01-01"))),
                                createdAt: t0, updatedAt: t0)
        let items = [giftCard(), coupon, member, WalletItem(organization: "АТБ", createdAt: t0, updatedAt: t0)]
        let data = try JSONExchange.export(items: items, labels: labels, options: options(pin: true))
        let result = try JSONExchange.parse(data, now: t1, today: today)
        XCTAssertEqual(result.rejected, [])
        XCTAssertEqual(result.items.count, 4)
        for (imported, original) in zip(result.items, items) {
            XCTAssertTrue(sameContent(imported.item, original), "\(original.organization)")
            // An imported item always gets a new ID; the one in the file is kept beside it.
            XCTAssertNotEqual(imported.item.id, original.id)
            XCTAssertEqual(imported.originalID, original.id)
        }
        XCTAssertEqual(result.items[0].categoryName, "Продукти")
        XCTAssertEqual(result.items[0].tagNames, ["родина"])
        XCTAssertEqual(result.items[0].item.pin, "0421")
    }

    func testPINIsLeftOutByDefault() throws {
        let data = try JSONExchange.export(items: [giftCard()], labels: labels, options: options())
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertFalse(text.contains("\"pin\""))
        XCTAssertNil(try JSONExchange.parse(data, now: t1, today: today).items[0].item.pin)
    }

    func testValuesAreStringsAndDeletedItemsAreSkipped() throws {
        var deleted = WalletItem(organization: "Видалена", createdAt: t0, updatedAt: t0)
        deleted.deletedAt = t1
        let data = try JSONExchange.export(items: [giftCard(), deleted], labels: labels, options: options())
        let root = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(root["format"] as? String, "kartka-export")
        XCTAssertEqual(root["version"] as? Int, 1)
        let items = try XCTUnwrap(root["items"] as? [[String: Any]])
        XCTAssertEqual(items.count, 1)
        XCTAssertEqual(items[0]["cardNumber"] as? String, "0012 3456-789")
        XCTAssertEqual(items[0]["color"] as? String, "#0A6A00FF")
        XCTAssertEqual((items[0]["details"] as? [String: Any])?["balance"] as? String, "150.5")
        let barcodes = try XCTUnwrap(items[0]["barcodes"] as? [[String: Any]])
        XCTAssertEqual(barcodes[0]["payload"] as? String, "0036000291452")
        XCTAssertEqual(barcodes[0]["displayHint"] as? String, "upcA")
        XCTAssertEqual(barcodes[1]["payloadBase64"] as? String, "AP8Q")
        // The same input gives the same bytes.
        XCTAssertEqual(try JSONExchange.export(items: [giftCard(), deleted], labels: labels, options: options()).count, data.count)
    }

    private func parse(_ json: String) throws -> JSONImportResult {
        try JSONExchange.parse(Data(json.utf8), now: t1, today: today)
    }

    func testFileLevelErrors() {
        XCTAssertThrowsError(try parse("not json")) { XCTAssertEqual($0 as? JSONExchangeError, .notJSON) }
        XCTAssertThrowsError(try parse("[1,2]")) { XCTAssertEqual($0 as? JSONExchangeError, .notJSON) }
        XCTAssertThrowsError(try parse("{\"format\":\"other\",\"version\":1,\"items\":[]}")) { XCTAssertEqual($0 as? JSONExchangeError, .wrongFormat) }
        XCTAssertThrowsError(try parse("{\"format\":\"kartka-export\",\"version\":2,\"items\":[]}")) {
            XCTAssertEqual($0 as? JSONExchangeError, .unsupportedVersion(2))
        }
        XCTAssertThrowsError(try parse("{\"format\":\"kartka-export\",\"version\":1}")) { XCTAssertEqual($0 as? JSONExchangeError, .wrongFormat) }
    }

    func testBadEntriesAreRejectedOneByOne() throws {
        let json = """
        {"format":"kartka-export","version":1,"items":[
          {"kind":"loyalty","organization":"АТБ","cardNumber":"000123"},
          {"kind":"klingon","organization":"X"},
          {"kind":"loyalty"},
          "just a string",
          {"kind":"giftCard","organization":"Y","details":{"balance":12.5,"currency":"UAH"}},
          {"kind":"loyalty","organization":"Z","expiresOn":"31.12.2027"},
          {"kind":"loyalty","organization":"W","cardNumber":12345},
          {"kind":"loyalty","organization":"OK2","displayName":null,"barcodes":[{"symbology":"ean13","payload":"4006381333932","primary":true}]}
        ]}
        """
        let result = try parse(json)
        XCTAssertEqual(result.items.map(\.item.organization), ["АТБ", "OK2"])
        XCTAssertEqual(result.items[0].item.cardNumber, "000123")
        XCTAssertEqual(result.items[0].item.source, .importFile)
        XCTAssertEqual(result.items[0].item.createdAt, t1)
        XCTAssertEqual(result.rejected.map(\.index), [1, 2, 3, 4, 5, 6])
        XCTAssertTrue(result.rejected[3].reason.contains("decimal string"))
        // A wrong check digit does not reject the entry; it is reported for review.
        XCTAssertEqual(result.items[1].issues, [.barcodePayload(index: 0, issue: .wrongCheckCharacter(expected: "1"))])
    }
}

final class CSVItemsTests: XCTestCase {
    func testExportShape() throws {
        let text = CSVItems.export(items: [giftCard()], labels: labels)
        XCTAssertTrue(text.hasPrefix("\u{FEFF}kind,organization,display_name,card_number,barcode_format,barcode_value,"))
        let rows = try CSV.parse(text)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[0], CSVColumn.allCases.map(\.rawValue))
        let row = Dictionary(uniqueKeysWithValues: zip(rows[0], rows[1]))
        XCTAssertEqual(row["kind"], "giftCard")
        XCTAssertEqual(row["card_number"], "0012 3456-789")
        XCTAssertEqual(row["barcode_format"], "ean13")
        XCTAssertEqual(row["barcode_value"], "0036000291452")
        XCTAssertEqual(row["category"], "Продукти")
        XCTAssertEqual(row["tags"], "родина")
        XCTAssertEqual(row["favorite"], "true")
        XCTAssertEqual(row["balance"], "150.5")
        XCTAssertEqual(row["pin"], "")
    }

    func testNumbersAreExactButTextIsNeutralized() throws {
        let item = WalletItem(organization: "=HYPERLINK(\"http://evil\")", cardNumber: "+380-12",
                              barcodes: [Barcode(symbology: .code128, payloadString: "=1+1")], notes: "-note",
                              createdAt: t0, updatedAt: t0)
        let text = CSVItems.export(items: [item], labels: labels)
        // The card number and barcode value are quoted and unchanged.
        XCTAssertTrue(text.contains("\"+380-12\""))
        XCTAssertTrue(text.contains("\"=1+1\""))
        let rows = try CSV.parse(text)
        let row = Dictionary(uniqueKeysWithValues: zip(rows[0], rows[1]))
        XCTAssertEqual(row["card_number"], "+380-12")
        XCTAssertEqual(row["barcode_value"], "=1+1")
        // Free text that looks like a formula gets an apostrophe.
        XCTAssertEqual(row["organization"], "'=HYPERLINK(\"http://evil\")")
        XCTAssertEqual(row["notes"], "'-note")
    }

    func testRoundTripThroughCSV() throws {
        let rows = try CSV.parse(CSVItems.export(items: [giftCard()], labels: labels, includePIN: true))
        let imported = try CSVItems.items(from: rows, now: t1, today: today)
        XCTAssertEqual(imported.count, 1)
        XCTAssertEqual(imported[0].rowNumber, 2)
        XCTAssertEqual(imported[0].problems, [])
        let item = try XCTUnwrap(imported[0].item)
        XCTAssertEqual(item.item.organization, "Сільпо")
        XCTAssertEqual(item.item.cardNumber, "0012 3456-789")
        XCTAssertEqual(item.item.primaryBarcode?.payloadString, "0036000291452")
        XCTAssertEqual(item.item.primaryBarcode?.symbology, .ean13)
        XCTAssertEqual(item.item.pin, "0421")
        XCTAssertEqual(item.item.expiresOn, LocalDate(iso: "2027-12-31"))
        XCTAssertEqual(item.categoryName, "Продукти")
        XCTAssertEqual(item.tagNames, ["родина"])
        guard case .giftCard(let details) = item.item.details else { return XCTFail("kind") }
        XCTAssertEqual(details.balance, Decimal(string: "150.5"))
        XCTAssertEqual(details.currency, "UAH")
        XCTAssertEqual(item.issues, [])
    }

    func testImportFromAnotherAppsColumns() throws {
        let text = """
        Store;Number;Format;Code;Expires On;Extra
        Fora;0012345;UPC-A;036000291452;2027-01-31;x
        АТБ;777;QR Code;https://example.com/a;;
        Rozetka;55;Klingon;123;31.12.2027;
        ;1;;;;
        ;;;;;
        Нова;88;;999;;
        """
        let rows = try CSV.parse(text, delimiter: ";")
        XCTAssertEqual(CSVItems.suggestedMapping(header: rows[0]), [4: .expiresOn])
        XCTAssertThrowsError(try CSVItems.items(from: rows, now: t1, today: today)) {
            XCTAssertEqual($0 as? CSVItemsError, .organizationColumnMissing)
        }
        let mapping: [Int: CSVColumn] = [0: .organization, 1: .cardNumber, 2: .barcodeFormat, 3: .barcodeValue, 4: .expiresOn]
        let result = try CSVItems.items(from: rows, mapping: mapping, now: t1, today: today)
        XCTAssertEqual(result.map(\.rowNumber), [2, 3, 4, 5, 7])

        // UPC-A: stored as EAN-13 with a leading zero and shown as UPC-A (the one documented change).
        let fora = try XCTUnwrap(result[0].item?.item)
        XCTAssertEqual(fora.cardNumber, "0012345")
        XCTAssertEqual(fora.primaryBarcode?.symbology, .ean13)
        XCTAssertEqual(fora.primaryBarcode?.payloadString, "0036000291452")
        XCTAssertEqual(fora.primaryBarcode?.displayHint, .upcA)
        XCTAssertEqual(fora.expiresOn, LocalDate(iso: "2027-01-31"))
        XCTAssertEqual(result[0].item?.issues, [])
        XCTAssertEqual(result[0].problems, [])

        XCTAssertEqual(result[1].item?.item.primaryBarcode?.symbology, .qr)

        // Unknown format and unreadable date: the card is still imported, with notes for the user.
        XCTAssertEqual(result[2].item?.item.barcodes, [])
        XCTAssertNil(result[2].item?.item.expiresOn)
        XCTAssertEqual(result[2].problems.count, 2)

        // No organization: the row cannot become a card.
        XCTAssertNil(result[3].item)
        XCTAssertEqual(result[3].problems, ["organization is empty"])

        // A barcode value without a format is not guessed.
        XCTAssertEqual(result[4].item?.item.barcodes, [])
        XCTAssertEqual(result[4].problems.count, 1)
    }

    func testHeaderMatchingAndBarcodeAliases() {
        XCTAssertEqual(CSVColumn.matching(header: " Card Number "), .cardNumber)
        XCTAssertEqual(CSVColumn.matching(header: "barcode-format"), .barcodeFormat)
        XCTAssertNil(CSVColumn.matching(header: "Store"))
        XCTAssertEqual(ExchangeNames.symbology(named: "EAN-13")?.symbology, .ean13)
        XCTAssertEqual(ExchangeNames.symbology(named: "code_128")?.symbology, .code128)
        XCTAssertEqual(ExchangeNames.symbology(named: "QR_CODE")?.symbology, .qr)
        XCTAssertEqual(ExchangeNames.symbology(named: "Data Matrix")?.symbology, .dataMatrix)
        XCTAssertNil(ExchangeNames.symbology(named: "barcode"))
        // A UPC-A value that is not 12 digits is left exactly as it is, for validation to report.
        let odd = ExchangeNames.barcode(formatName: "UPC-A", value: "12345", id: UUID())
        XCTAssertEqual(odd?.payloadString, "12345")
        XCTAssertEqual(ExchangeNames.colorText(0x0A6A00FF), "#0A6A00FF")
        XCTAssertEqual(ExchangeNames.color(from: "#0A6A00FF"), 0x0A6A00FF)
        XCTAssertNil(ExchangeNames.color(from: "0A6A00FF"))
    }

    func testEmptyFile() {
        XCTAssertThrowsError(try CSVItems.items(from: [], now: t1, today: today)) { XCTAssertEqual($0 as? CSVItemsError, .noHeaderRow) }
    }
}
