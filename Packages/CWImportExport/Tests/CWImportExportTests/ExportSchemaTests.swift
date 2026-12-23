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

    private func receipts(linkedTo item: WalletItem, labels: ItemLabels) -> [Receipt] {
        let day = LocalDate(year: 2026, month: 12, day: 5)!
        let full = Receipt(purchasedOn: day, merchant: "Епіцентр", title: "Дриль", total: Decimal(string: "2499.90"),
                           currency: "UAH", notes: "n", categoryID: labels.categoryNames.keys.first,
                           tagIDs: Array(labels.tagNames.keys), linkedItemID: item.id,
                           returnUntil: LocalDate(year: 2026, month: 12, day: 19)!,
                           warrantyUntil: LocalDate(year: 2028, month: 12, day: 5)!, qrText: "https://example.invalid/r?id=0012",
                           pageAttachmentIDs: [UUID(), UUID()], createdAt: t0, updatedAt: t0, archivedAt: t0)
        let bare = Receipt(purchasedOn: day, pageAttachmentIDs: [UUID()], createdAt: t0, updatedAt: t0)
        let deleted = Receipt(purchasedOn: day, merchant: "Gone", pageAttachmentIDs: [UUID()], createdAt: t0, updatedAt: t0, deletedAt: t0)
        return [full, bare, deleted]
    }

    private func sample() throws -> Data {
        let (items, labels) = everyKind()
        return try JSONExchange.export(items: items, receipts: receipts(linkedTo: items[0], labels: labels), labels: labels,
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

        let receiptKeys = try declared("receipt")
        let receipts = try XCTUnwrap(export["receipts"] as? [[String: Any]])
        XCTAssertEqual(receipts.count, 2)                                  // the deleted one is not exported
        var seenReceipt = Set<String>()
        for receipt in receipts { seenReceipt.formUnion(receipt.keys) }
        XCTAssertEqual(seenReceipt.subtracting(receiptKeys), [])
        XCTAssertEqual(receiptKeys.subtracting(seenReceipt), [])
        XCTAssertEqual(receipts[0]["total"] as? String, "2499.9")
        XCTAssertEqual(receipts[0]["pages"] as? Int, 2)
        XCTAssertEqual(receipts[0]["linkedItemID"] as? String, (items[0]["id"] as? String))
        XCTAssertEqual(Set(receipts[1].keys), ["id", "purchasedOn", "pages", "attachments", "createdAt", "updatedAt", "tags"])
    }

    func testReceiptsAreWrittenButNotImported() throws {
        let (items, labels) = everyKind()
        let without = try JSONExchange.export(items: items, labels: labels, options: JSONExportOptions(appVersion: "test", exportedAt: t0))
        XCTAssertNil((try JSONSerialization.jsonObject(with: without) as? [String: Any])?["receipts"])
        XCTAssertEqual(try JSONExchange.parse(without, now: t0, today: LocalDate(year: 2026, month: 12, day: 23)!).receiptsNotImported, 0)
        let result = try JSONExchange.parse(try sample(), now: t0, today: LocalDate(year: 2026, month: 12, day: 23)!)
        XCTAssertEqual(result.receiptsNotImported, 2)
        XCTAssertEqual(result.items.count, 5)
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

final class PassStyleTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let today = LocalDate(year: 2026, month: 12, day: 23)!

    private func pass(_ style: String, description: String? = "Club card", organization: String = "Shop") throws -> ParsedPass {
        let descriptionPart = description.map { "\"description\":\"\($0)\"," } ?? ""
        let source = """
        {"passTypeIdentifier":"p","serialNumber":"s","organizationName":"\(organization)",\(descriptionPart)
         "expirationDate":"2027-03-11T00:00:00+02:00",
         "\(style)":{"primaryFields":[{"key":"balance","label":"BALANCE","value":25.5,"currencyCode":"EUR"}],
                     "secondaryFields":[{"key":"member","value":"0012345"}]},
         "barcodes":[{"format":"PKBarcodeFormatCode128","message":"0012345","messageEncoding":"iso-8859-1","altText":"0012345"},
                     {"format":"PKBarcodeFormatUnknown","message":"x"}]}
        """
        return try PKPassFile.parse(passJSON: Data(source.utf8))
    }

    func testStylesAreOfferedAsTheMatchingKind() throws {
        let expected: [(String, ItemKind?)] = [("storeCard", .loyalty), ("coupon", .coupon), ("generic", .membership),
                                               ("boardingPass", .boardingPass), ("eventTicket", nil)]
        for (style, kind) in expected {
            let parsed = try pass(style)
            XCTAssertEqual(parsed.suggestedKind, kind, style)
            let item = parsed.walletItem(now: t0)
            XCTAssertEqual(item?.kind, kind, style)
            guard let item else { continue }
            XCTAssertEqual(item.organization, "Shop")
            XCTAssertEqual(item.displayName, "Club card")
            XCTAssertEqual(item.source, .pkpass)
            XCTAssertEqual(item.barcodes.count, 1)                       // the unknown format is left out and reported
            XCTAssertEqual(item.barcodes.first?.payloadString, "0012345")   // the leading zeros stay
            XCTAssertEqual(item.barcodes.first?.isPrimary, true)
            XCTAssertEqual(parsed.unconvertedBarcodeIndexes, [1])
            XCTAssertEqual(ItemValidator.issues(in: item, today: today), [], style)
            XCTAssertEqual(try ItemRecordCodec.decode(id: item.id, try ItemRecordCodec.encode(ItemRecord(item: item))).item, item)
        }
    }

    func testNothingIsDerivedFromTheFields() throws {
        let card = try XCTUnwrap(try pass("storeCard").walletItem(now: t0))
        XCTAssertNil(card.cardNumber)                 // a pass does not say which text is the number
        XCTAssertNil(card.expiresOn)                  // a moment with an offset is not a calendar day
        XCTAssertEqual(card.details, .loyalty)        // no points or balance are read from a snapshot
        // The fields and the date stay available for the import screen.
        let parsed = try pass("storeCard")
        XCTAssertEqual(parsed.fields.map(\.value), ["25.5", "0012345"])
        XCTAssertEqual(parsed.expirationDate, "2027-03-11T00:00:00+02:00")
    }

    func testCouponTitle() throws {
        guard case .coupon(let withDescription)? = try pass("coupon").walletItem(now: t0)?.details else { return XCTFail("not a coupon") }
        XCTAssertEqual(withDescription.title, "Club card")
        guard case .coupon(let without)? = try pass("coupon", description: nil).walletItem(now: t0)?.details else {
            return XCTFail("not a coupon")
        }
        XCTAssertEqual(without.title, "Shop")
        XCTAssertFalse(without.singleUse)
        XCTAssertNil(without.usedAt)
    }

    func testAPassWithoutAnOrganizationIsNotAnItem() throws {
        XCTAssertNil(try pass("storeCard", organization: "").walletItem(now: t0))
        XCTAssertNil(try pass("coupon", organization: "").walletItem(now: t0))
    }
}
