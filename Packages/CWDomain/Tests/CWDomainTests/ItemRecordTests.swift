import XCTest
@testable import CWDomain

final class ItemRecordTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private let t1 = Date(timeIntervalSince1970: 1_800_000_123.456)

    private func roundTrip(_ item: WalletItem, file: StaticString = #filePath, line: UInt = #line) throws -> EncodedItemRecord {
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        let decoded = try ItemRecordCodec.decode(id: item.id, encoded)
        XCTAssertEqual(decoded.item, item, file: file, line: line)
        XCTAssertEqual(decoded.unknownHeader, [], file: file, line: line)
        XCTAssertEqual(decoded.unknownBody, [], file: file, line: line)
        XCTAssertEqual(decoded.unknownSecrets, [], file: file, line: line)
        // Deterministic: encoding again gives the same bytes.
        XCTAssertEqual(try ItemRecordCodec.encode(decoded), encoded, file: file, line: line)
        return encoded
    }

    private func fullGiftCard() -> WalletItem {
        WalletItem(
            organization: "Сільпо", displayName: "Подарункова", cardNumber: "0012 3456-789",
            barcodes: [
                Barcode(symbology: .ean13, payloadString: "0036000291452", displayHint: .upcA, isPrimary: true,
                        label: "Каса", checksumState: .valid),
                Barcode(symbology: .pdf417, payloadBytes: Data([0, 255, 16]), isPrimary: false)
            ],
            notes: "рядок 1\nрядок 2", expiresOn: LocalDate(iso: "2027-12-31"),
            details: .giftCard(GiftCardDetails(balance: Decimal(string: "150.50"), currency: "UAH",
                                              purchasedOn: LocalDate(iso: "2026-11-01"), initialValue: 200,
                                              balanceHistory: [BalanceEntry(at: t0, previous: 200, new: Decimal(string: "150.50")!, note: "Кава")])),
            source: .camera, validationOverride: true, pin: "4321",
            categoryID: UUID(), tagIDs: [UUID(), UUID()], isFavorite: true,
            colorRGBA: 0xFF6A00FF, pinnedRank: 2, customRank: "a0V",
            thumbnailAttachmentID: UUID(), attachmentIDs: [UUID(), UUID()],
            createdAt: t0, updatedAt: t1, lastUsedAt: t1, archivedAt: t1, deletedAt: nil)
    }

    func testRoundTripEveryKind() throws {
        _ = try roundTrip(WalletItem(organization: "АТБ", createdAt: t0, updatedAt: t0))
        _ = try roundTrip(fullGiftCard())
        _ = try roundTrip(WalletItem(
            organization: "Спортзал",
            details: .membership(MembershipDetails(memberName: "Тест Тестенко", membershipID: "M-0042", level: "Gold",
                                                   issuingOrganization: "Клуб", validFrom: LocalDate(iso: "2026-01-01"))),
            source: .importFile, createdAt: t0, updatedAt: t0))
        _ = try roundTrip(WalletItem(
            organization: "Fora",
            details: .coupon(CouponDetails(title: "-20%", descriptionText: "На все", discountText: "-20%", promoCode: "SALE20",
                                           singleUse: true, usedAt: t1, validFrom: LocalDate(iso: "2026-11-01"))),
            source: .photo, createdAt: t0, updatedAt: t0, deletedAt: t1))
        _ = try roundTrip(WalletItem(
            organization: "Air One",
            details: .boardingPass(BoardingPassIdentity(passTypeIdentifier: "pass.com.example.air", serialNumber: "ABC123")),
            source: .pkpass, createdAt: t0, updatedAt: t0))
    }

    func testValuesAreStoredExactly() throws {
        let item = fullGiftCard()
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        guard case .map(let body) = try CBOR.decode(encoded.body) else { return XCTFail("body must be a map") }
        // The card number keeps its spaces, hyphen and leading zeros.
        XCTAssertEqual(body.first(where: { $0.key == .unsigned(30) })?.value, .text("0012 3456-789"))
        // Money is a decimal string, never a float.
        guard case .map(let details)? = body.first(where: { $0.key == .unsigned(34) })?.value else { return XCTFail("details") }
        XCTAssertEqual(details.first(where: { $0.key == .unsigned(1) })?.value, .text("150.5"))
        XCTAssertEqual(details.first(where: { $0.key == .unsigned(4) })?.value, .text("200"))
    }

    func testSensitiveFieldsStayOutOfTheHeader() throws {
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: fullGiftCard()))
        func contains(_ haystack: Data, _ needle: String) -> Bool {
            haystack.range(of: Data(needle.utf8)) != nil
        }
        // The header may be decrypted for listing; it must not carry the number, barcode, notes or PIN.
        for secret in ["0012 3456-789", "0036000291452", "рядок 1", "4321", "150.5"] {
            XCTAssertFalse(contains(encoded.header, secret), "header leaks \(secret)")
        }
        XCTAssertTrue(contains(encoded.header, "Сільпо"))
        // Deliberate, documented exception: the last 4 characters of the number (#16) are in the header.
        XCTAssertTrue(contains(encoded.header, "6789"))
        XCTAssertTrue(contains(encoded.body, "0012 3456-789"))
        // The PIN is only in the secrets part.
        XCTAssertFalse(contains(encoded.body, "4321"))
        XCTAssertTrue(contains(encoded.secrets, "4321"))
    }

    func testEmptySecretsIsAnEmptyMap() throws {
        let encoded = try roundTrip(WalletItem(organization: "АТБ", createdAt: t0, updatedAt: t0))
        XCTAssertEqual(encoded.secrets, Data([0xA0]))
    }

    func testUnknownFieldsArePreserved() throws {
        // A newer version added header #19 and #99, body #38 and secrets #51.
        let item = fullGiftCard()
        let record = ItemRecord(
            item: item,
            unknownHeader: [CBORPair(.unsigned(19), .unsigned(0xFF8800FF)), CBORPair(.unsigned(99), .text("future"))],
            unknownBody: [CBORPair(.unsigned(38), .array([]))],
            unknownSecrets: [CBORPair(.unsigned(51), .bytes(Data([1, 2])))])
        let encoded = try ItemRecordCodec.encode(record)
        let decoded = try ItemRecordCodec.decode(id: item.id, encoded)
        XCTAssertEqual(decoded, record)
        XCTAssertEqual(try ItemRecordCodec.encode(decoded), encoded)
    }

    func testUnknownFieldCannotOverwriteAKnownOne() {
        let record = ItemRecord(item: fullGiftCard(), unknownHeader: [CBORPair(.unsigned(2), .text("Інша"))])
        XCTAssertThrowsError(try ItemRecordCodec.encode(record)) { XCTAssertEqual($0 as? CBORError, .duplicateKey) }
    }

    // MARK: Malformed records

    private func encoded(header: CBORValue? = nil, body: CBORValue? = nil, secrets: CBORValue? = nil) throws -> EncodedItemRecord {
        var base = try ItemRecordCodec.encode(ItemRecord(item: WalletItem(organization: "АТБ", createdAt: t0, updatedAt: t0)))
        if let header { base.header = try CBOR.encode(header) }
        if let body { base.body = try CBOR.encode(body) }
        if let secrets { base.secrets = try CBOR.encode(secrets) }
        return base
    }

    private func pairs(_ entries: [(UInt64, CBORValue)]) -> CBORValue {
        .map(entries.map { CBORPair(.unsigned($0.0), $0.1) })
    }

    private func assertDecodeFails(_ record: EncodedItemRecord, _ expected: RecordError, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try ItemRecordCodec.decode(id: UUID(), record), file: file, line: line) {
            XCTAssertEqual($0 as? RecordError, expected, file: file, line: line)
        }
    }

    func testMalformedHeader() throws {
        let ms = CBORValue.unsigned(1_800_000_000_000)
        assertDecodeFails(try encoded(header: .array([])), .notAMap(.header))
        assertDecodeFails(try encoded(header: .map([CBORPair(.text("kind"), .unsigned(1))])), .nonIntegerKey(.header))
        assertDecodeFails(try encoded(header: pairs([(2, .text("АТБ")), (11, ms), (12, ms)])), .missing(.header, field: 1))
        assertDecodeFails(try encoded(header: pairs([(1, .unsigned(9)), (2, .text("АТБ")), (11, ms), (12, ms)])), .invalidValue(.header, field: 1))
        assertDecodeFails(try encoded(header: pairs([(1, .unsigned(1)), (2, .unsigned(5)), (11, ms), (12, ms)])), .wrongType(.header, field: 2))
        assertDecodeFails(try encoded(header: pairs([(1, .unsigned(1)), (2, .text("АТБ")), (12, ms)])), .missing(.header, field: 11))
        assertDecodeFails(try encoded(header: pairs([(1, .unsigned(1)), (2, .text("АТБ")), (10, .text("2026-02-30")), (11, ms), (12, ms)])),
                          .invalidValue(.header, field: 10))
        assertDecodeFails(try encoded(header: pairs([(1, .unsigned(1)), (2, .text("АТБ")), (5, .bytes(Data([1, 2, 3]))), (11, ms), (12, ms)])),
                          .invalidValue(.header, field: 5))
    }

    func testMalformedBody() throws {
        assertDecodeFails(try encoded(body: pairs([(35, .unsigned(1))])), .missing(.body, field: 34))
        assertDecodeFails(try encoded(body: pairs([(34, .map([])), (35, .unsigned(42))])), .invalidValue(.body, field: 35))
        assertDecodeFails(try encoded(body: pairs([(31, .text("x")), (34, .map([])), (35, .unsigned(1))])), .wrongType(.body, field: 31))
        let badBarcode = pairs([(1, .bytes(Data(count: 16))), (2, .text("klingon")), (5, .unsigned(0)), (8, .unsigned(0))])
        assertDecodeFails(try encoded(body: pairs([(31, .array([badBarcode])), (34, .map([])), (35, .unsigned(1))])),
                          .invalidValue(.barcode, field: 2))
    }

    func testMalformedMoney() throws {
        let ms = CBORValue.unsigned(1_800_000_000_000)
        let giftHeader = pairs([(1, .unsigned(3)), (2, .text("АТБ")), (11, ms), (12, ms)])
        for bad in ["12,50", "1e3", "12.", ".5", "12abc", "", "--1", "1.2.3", " 12"] {
            let body = pairs([(34, pairs([(1, .text(bad))])), (35, .unsigned(1))])
            assertDecodeFails(try encoded(header: giftHeader, body: body), .invalidValue(.details, field: 1))
        }
        XCTAssertEqual(ItemRecordCodec.decimal(from: "-0.05"), Decimal(string: "-0.05"))
        XCTAssertEqual(ItemRecordCodec.decimal(from: "150.50"), Decimal(string: "150.5"))
    }

    func testDatesBefore1970AreRefused() {
        let old = WalletItem(organization: "АТБ", createdAt: Date(timeIntervalSince1970: -1), updatedAt: t0)
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: old))) {
            XCTAssertEqual($0 as? RecordError, .invalidValue(.header, field: 11))
        }
    }

    func testEnumerationCodesAreStable() {
        // These numbers are part of the stored format (DATA_MODEL §3). Never renumber.
        XCTAssertEqual(ItemKind.allCases.map(\.rawValue), [1, 2, 3, 4, 5])
        XCTAssertEqual([ItemSource.manual, .camera, .photo, .importFile, .pkpass, .restore, .duplicate].map(ItemRecordCodec.sourceCode),
                       [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual([DisplayHint.none, .upcA, .groupedDigits, .hidden].map(ItemRecordCodec.displayHintCode), [0, 1, 2, 3])
        XCTAssertEqual([ChecksumState.notApplicable, .valid, .overridden].map(ItemRecordCodec.checksumCode), [0, 1, 2])
        XCTAssertEqual(Symbology.ean13.rawValue, "ean13")
        XCTAssertEqual(Symbology.allCases.count, 17)
    }
}
