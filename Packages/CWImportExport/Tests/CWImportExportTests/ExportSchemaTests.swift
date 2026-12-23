import CWDomain
import XCTest
@testable import CWImportExport

// The published schema (docs/kartka-export-v1.schema.json) and the exporter
// must not drift apart. Here: every key the exporter writes is declared in
// the schema. CI also validates the sample written below against the schema
// with an independent validator (python-jsonschema).

final class ExportSchemaTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func everyKind() -> ([WalletItem], ItemLabels) {
        let category = UUID(), tag = UUID()
        let day = LocalDate(year: 2027, month: 1, day: 31)!
        func item(_ details: KindDetails, barcodes: [Barcode] = [], reminder: ItemReminder = .standard) -> WalletItem {
            WalletItem(organization: "Сільпо", displayName: "Власний рахунок", cardNumber: "0012345678905",
                       barcodes: barcodes, notes: "n", expiresOn: day, details: details, pin: "0042", categoryID: category,
                       tagIDs: [tag], isFavorite: true, colorRGBA: 0xFF6A00FF, reminder: reminder, attachmentIDs: [UUID()],
                       createdAt: t0, updatedAt: t0, lastUsedAt: t0, archivedAt: t0)
        }
        var info = BoardingPassInfo()
        info.airline = "Air"; info.passengerName = "DOE/JOHN"; info.flightNumber = "EX123"
        info.originCode = "KBP"; info.destinationCode = "WAW"; info.departureAt = t0; info.departureTimeZone = "Europe/Kyiv"
        info.boardingAt = t0; info.seat = "07A"; info.gate = "B12"; info.terminal = "D"; info.boardingGroup = "3"
        info.expirationDate = t0; info.importedAt = t0
        info.rawFields = [PassFieldValue(key: "gate", label: "GATE", value: "B12"), PassFieldValue(key: "x", value: "")]
        let items = [
            item(.loyaltyCard(LoyaltyDetails(pointsBalance: Decimal(string: "120.5"))),
                 barcodes: [Barcode(symbology: .ean13, payloadString: "0012345678905", displayHint: .upcA, label: "front"),
                            Barcode(symbology: .aztec, payloadBytes: Data([0, 255, 16]), isPrimary: false)],
                 reminder: .daysBefore(14)),
            item(.membership(MembershipDetails(memberName: "A", membershipID: "B", level: "C", issuingOrganization: "D", validFrom: day)),
                 reminder: .off),
            item(.giftCard(GiftCardDetails(balance: Decimal(string: "250.00"), currency: "UAH", purchasedOn: day,
                                           initialValue: Decimal(500)))),
            item(.coupon(CouponDetails(title: "T", descriptionText: "D", discountText: "-10%", promoCode: "+SALE",
                                       singleUse: true, usedAt: t0, validFrom: day))),
            item(.boardingPass(BoardingPassIdentity(passTypeIdentifier: "p", serialNumber: "s", voided: true, info: info)))
        ]
        return (items, ItemLabels(categoryNames: [category: "Groceries"], tagNames: [tag: "family"]))
    }

    private func sample() throws -> Data {
        let (items, labels) = everyKind()
        return try JSONExchange.export(items: items, labels: labels,
                                       options: JSONExportOptions(includePIN: true, appVersion: "test", exportedAt: t0))
    }

    func testEveryExportedKeyIsDeclaredInTheSchema() throws {
        // Tests/CWImportExportTests/<file> → repository root is four levels up.
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let schemaURL = root.appendingPathComponent("docs/kartka-export-v1.schema.json")
        guard let schemaData = try? Data(contentsOf: schemaURL) else {
            throw XCTSkip("schema file not present next to the packages (only the Packages folder was copied)")
        }
        let schema = try XCTUnwrap(try JSONSerialization.jsonObject(with: schemaData) as? [String: Any])
        let defs = try XCTUnwrap(schema["$defs"] as? [String: Any])
        func declared(_ name: String) throws -> Set<String> {
            let object = try XCTUnwrap(defs[name] as? [String: Any])
            return Set(try XCTUnwrap(object["properties"] as? [String: Any]).keys)
        }
        let itemKeys = try declared("item"), barcodeKeys = try declared("barcode"), detailKeys = try declared("details")
        let topKeys = Set(try XCTUnwrap(schema["properties"] as? [String: Any]).keys)

        let export = try XCTUnwrap(try JSONSerialization.jsonObject(with: try sample()) as? [String: Any])
        XCTAssertEqual(Set(export.keys).subtracting(topKeys), [])
        let items = try XCTUnwrap(export["items"] as? [[String: Any]])
        XCTAssertEqual(items.count, 5)
        var seenItem = Set<String>(), seenBarcode = Set<String>(), seenDetail = Set<String>()
        for item in items {
            seenItem.formUnion(item.keys)
            for barcode in (item["barcodes"] as? [[String: Any]]) ?? [] { seenBarcode.formUnion(barcode.keys) }
            seenDetail.formUnion(((item["details"] as? [String: Any]) ?? [:]).keys)
        }
        XCTAssertEqual(seenItem.subtracting(itemKeys), [])
        XCTAssertEqual(seenBarcode.subtracting(barcodeKeys), [])
        XCTAssertEqual(seenDetail.subtracting(detailKeys), [])
        // And the other way round: the sample uses every declared key, so a key
        // added to the schema without the exporter knowing it is noticed too.
        XCTAssertEqual(itemKeys.subtracting(seenItem), [])
        XCTAssertEqual(barcodeKeys.subtracting(seenBarcode), [])
        XCTAssertEqual(detailKeys.subtracting(seenDetail), [])
    }

    /// Writes the sample for the independent validator when CI asks for it.
    func testWritesTheSampleWhenAsked() throws {
        guard let path = ProcessInfo.processInfo.environment["KARTKA_EXPORT_SAMPLE"], !path.isEmpty else { return }
        try sample().write(to: URL(fileURLWithPath: path))
    }

    func testTheSampleImportsBackWithoutRejections() throws {
        let result = try JSONExchange.parse(try sample(), now: t0, today: LocalDate(year: 2026, month: 12, day: 23)!)
        XCTAssertEqual(result.rejected.count, 0)
        XCTAssertEqual(result.items.count, 5)
    }
}
