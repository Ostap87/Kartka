import XCTest
@testable import CWDomain

// Tests for the defects found in the code review of 2026-12-23
// (docs/REVIEW-2026-12-23.md §4, C-01…C-13).

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

private func card(_ organization: String, name: String? = nil, number: String? = nil, barcodes: [Barcode] = [],
                  notes: String? = nil, expiresOn: LocalDate? = nil, details: KindDetails = .loyalty,
                  pin: String? = nil, categoryID: UUID? = nil, tagIDs: [UUID] = [], pinned: UInt16? = nil,
                  created: TimeInterval = 0, deleted: Bool = false) -> WalletItem {
    WalletItem(organization: organization, displayName: name, cardNumber: number, barcodes: barcodes, notes: notes,
               expiresOn: expiresOn, details: details, pin: pin, categoryID: categoryID, tagIDs: tagIDs,
               pinnedRank: pinned, createdAt: t0.addingTimeInterval(created), updatedAt: t0.addingTimeInterval(created),
               deletedAt: deleted ? t0 : nil)
}

// MARK: C-01 header alone

final class ItemHeaderTests: XCTestCase {
    func testHeaderIsDecodedWithoutBodyOrSecrets() throws {
        let category = UUID()
        let tag = UUID()
        let item = card("Сільпо", name: "Власний рахунок", number: "0012 3456-789", pin: "0421",
                        categoryID: category, tagIDs: [tag], pinned: 2)
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))

        let header = try ItemRecordCodec.decodeHeader(id: item.id, encoded.header)
        XCTAssertEqual(header, ItemHeader(item: item))
        XCTAssertEqual(header.organization, "Сільпо")
        XCTAssertEqual(header.kind, .loyalty)
        XCTAssertEqual(header.numberSuffix, "6789")
        XCTAssertEqual(header.pinnedRank, 2)
        XCTAssertEqual(header.tagIDs, [tag])

        XCTAssertEqual(try ItemRecordCodec.decodePIN(encoded.secrets), "0421")
        XCTAssertNil(try ItemRecordCodec.decodePIN(try ItemRecordCodec.encode(ItemRecord(item: card("A"))).secrets))
        // A body is not a header.
        XCTAssertThrowsError(try ItemRecordCodec.decodeHeader(id: item.id, encoded.body)) {
            XCTAssertEqual($0 as? RecordError, .missing(.header, field: 1))
        }
    }

    func testShortNumberHasNoSuffix() throws {
        let item = card("A", number: "1234567")
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        XCTAssertNil(try ItemRecordCodec.decodeHeader(id: item.id, encoded.header).numberSuffix)
    }

    func testFilterAndSortGiveTheSameOrderForHeadersAndItems() {
        let items = [card("Б", created: 1), card("А", created: 2), card("В", pinned: 1, created: 3),
                     card("Г", created: 4, deleted: true)]
        let headers = items.map(ItemHeader.init(item:))
        for sort in [ItemSort.name, .created, .recentlyUsed, .custom] {
            XCTAssertEqual(ItemListing.sorted(headers, by: sort).map(\.id), ItemListing.sorted(items, by: sort).map(\.id))
        }
        XCTAssertEqual(ItemListing.filter(headers, .active).map(\.id), ItemListing.filter(items, .active).map(\.id))
        XCTAssertEqual(ItemListing.filter(headers, .deleted).map(\.organization), ["Г"])
    }

    func testHeaderSearch() {
        let groceries = UUID()
        let family = UUID()
        let silpo = ItemHeader(item: card("Сільпо", name: "Власний рахунок", number: "0012 3456-789",
                                          categoryID: groceries, tagIDs: [family]))
        let fora = ItemHeader(item: card("Fora", number: "1234567"))
        let all = [silpo, fora]
        func found(_ query: String) -> [String] {
            ItemListing.search(all, query: query, categoryNames: [groceries: "Продукти"], tagNames: [family: "Родина"])
                .map(\.organization)
        }
        XCTAssertEqual(found(""), ["Сільпо", "Fora"])
        XCTAssertEqual(found("сіль"), ["Сільпо"])
        XCTAssertEqual(found("РАХУНОК сільпо"), ["Сільпо"])
        XCTAssertEqual(found("продукти"), ["Сільпо"])
        XCTAssertEqual(found("родина"), ["Сільпо"])
        // The number is known only by its last four characters.
        XCTAssertEqual(found("6789"), ["Сільпо"])
        XCTAssertEqual(found("0012-3456-789"), ["Сільпо"])
        XCTAssertEqual(found("789"), [])
        XCTAssertEqual(found("3456"), [])
        // A number shorter than 8 characters has no suffix in its header.
        XCTAssertEqual(found("4567"), [])
        XCTAssertEqual(found("fora"), ["Fora"])
    }

    func testPinLimit() {
        let seven = (1...7).map { card("P\($0)", pinned: UInt16($0)) }
        XCTAssertTrue(ItemListing.canPinAnother(in: seven))
        XCTAssertFalse(ItemListing.canPinAnother(in: seven + [card("P8", pinned: 8)]))
        // A pinned item in Recently Deleted does not take a place.
        XCTAssertTrue(ItemListing.canPinAnother(in: seven + [card("P8", pinned: 8, deleted: true)]))
    }
}

// MARK: C-04 name order

final class NameOrderTests: XCTestCase {
    private static let alphabet = Array("абвгґдеєжзиіїйклмнопрстуфхцчшщьюя")

    private func ukrainian(_ x: String, _ y: String) -> ComparisonResult {
        // Names arrive as stored, so the comparison handles case itself, as a locale comparison does.
        let a = x.lowercased().map { NameOrderTests.alphabet.firstIndex(of: $0) ?? 1000 }
        let b = y.lowercased().map { NameOrderTests.alphabet.firstIndex(of: $0) ?? 1000 }
        if a == b { return .orderedSame }
        return a.lexicographicallyPrecedes(b) ? .orderedAscending : .orderedDescending
    }

    func testInjectedComparisonGivesDictionaryOrder() {
        let items = [card("Яблуко"), card("Єва"), card("Іва"), card("Ґанок"), card("Гай")]
        // Code-point order puts є, і and ґ after я.
        XCTAssertEqual(ItemListing.sorted(items, by: .name).map(\.organization), ["Гай", "Яблуко", "Єва", "Іва", "Ґанок"])
        XCTAssertEqual(ItemListing.sorted(items, by: .name, compareNames: ukrainian).map(\.organization),
                       ["Гай", "Ґанок", "Єва", "Іва", "Яблуко"])
    }

    func testEqualNamesStillHaveAStableOrder() {
        let a = card("Fora"), b = card("FORA")
        let first = ItemListing.sorted([a, b], by: .name).map(\.id)
        XCTAssertEqual(ItemListing.sorted([b, a], by: .name).map(\.id), first)
        XCTAssertEqual(ItemListing.sorted([b, a], by: .name, compareNames: { _, _ in .orderedSame }).map(\.id), first)
    }
}

// MARK: C-05 duplicate index

final class DuplicateIndexTests: XCTestCase {
    func testIndexGivesTheSameAnswersInTheSameOrder() {
        let pass = BoardingPassIdentity(passTypeIdentifier: "pass.example", serialNumber: "1")
        let existing = [
            card("Fora", number: "0012-3456"),
            card("fora ", barcodes: [Barcode(symbology: .ean13, payloadString: "00123456")]),
            card("Fora", number: "999"),
            card("Сільпо", number: "0012 3456"),
            card("Air", details: .boardingPass(pass)),
            card("Fora", number: "00123456", deleted: true)
        ]
        let index = DuplicateIndex(existing)
        let candidate = card("FORA", number: "0012 3456")
        XCTAssertEqual(index.duplicates(of: candidate).map(\.itemID), [existing[0].id, existing[1].id])
        XCTAssertEqual(DuplicateDetector.duplicates(of: candidate, in: existing), index.duplicates(of: candidate))
        XCTAssertEqual(index.duplicates(of: card("Other", details: .boardingPass(pass))),
                       [DuplicateMatch(itemID: existing[4].id, reason: .sameSourceIdentifier)])
        // An item is never its own duplicate.
        XCTAssertEqual(index.duplicates(of: existing[2]), [])
        XCTAssertEqual(index.duplicates(of: card("Fora")), [])
    }
}

// MARK: C-03, C-09 what is written can be read back

final class WriteReadSafetyTests: XCTestCase {
    private func giftCard(balance: Decimal?, initial: Decimal? = nil, history: [BalanceEntry] = []) -> WalletItem {
        card("Gift", details: .giftCard(GiftCardDetails(balance: balance, currency: "UAH", initialValue: initial,
                                                        balanceHistory: history)))
    }

    func testAmountsThatCouldNotBeReadAreNotWritten() {
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: giftCard(balance: Decimal.nan)))) {
            XCTAssertEqual($0 as? RecordError, .invalidValue(.details, field: 1))
        }
        let huge = Decimal(sign: .plus, exponent: 100, significand: 1)
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: giftCard(balance: 1, initial: huge)))) {
            XCTAssertEqual($0 as? RecordError, .invalidValue(.details, field: 4))
        }
        let entry = BalanceEntry(at: t0, previous: nil, new: Decimal.nan)
        XCTAssertThrowsError(try ItemRecordCodec.encode(ItemRecord(item: giftCard(balance: 1, history: [entry])))) {
            XCTAssertEqual($0 as? RecordError, .invalidValue(.balanceEntry, field: 4))
        }
        XCTAssertTrue(ItemValidator.issues(in: giftCard(balance: Decimal.nan), today: today).contains(.amountInvalid))
        XCTAssertTrue(ItemValidator.issues(in: giftCard(balance: 1, history: [entry]), today: today).contains(.amountInvalid))
    }

    func testDecimalTextDigitLimit() {
        XCTAssertNotNil(DecimalText.parse(String(repeating: "9", count: 38)))
        XCTAssertNil(DecimalText.parse(String(repeating: "9", count: 39)))
        XCTAssertNotNil(DecimalText.parse("0." + String(repeating: "1", count: 37)))
        XCTAssertNil(DecimalText.parse("0." + String(repeating: "1", count: 38)))
        XCTAssertEqual(DecimalText.parse("150.50"), Decimal(string: "150.5"))
    }

    func testEncoderRefusesWhatTheDecoderWouldRefuse() throws {
        XCTAssertNoThrow(try CBOR.encode(.bytes(Data(count: (1 << 20) - 8))))
        XCTAssertThrowsError(try CBOR.encode(.bytes(Data(count: 1 << 20)))) {
            XCTAssertEqual($0 as? CBORError, .tooLarge)
        }
    }

    func testTextLimitsAlsoCountBytes() {
        // 100 visible characters, each carrying 200 combining marks: about 40 kB.
        let stacked = String(repeating: "a" + String(repeating: "\u{301}", count: 200), count: 100)
        XCTAssertEqual(stacked.count, 100)
        XCTAssertEqual(ItemValidator.issues(in: card("A", notes: stacked), today: today),
                       [.textTooLong(field: "notes", limit: 4000)])
        // Ordinary long text in any script is not affected.
        XCTAssertEqual(ItemValidator.issues(in: card("A", notes: String(repeating: "ї", count: 4000)), today: today), [])
        XCTAssertEqual(ItemValidator.issues(in: card("A", notes: String(repeating: "😀", count: 4000)), today: today), [])
    }

    func testDatesAreStoredAsWholeMilliseconds() throws {
        let precise = Date(timeIntervalSince1970: 1_800_000_000.123456)
        let rounded = precise.roundedToMilliseconds
        XCTAssertEqual(rounded.roundedToMilliseconds, rounded)

        var item = card("A")
        item.createdAt = rounded
        item.updatedAt = rounded
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        XCTAssertEqual(try ItemRecordCodec.decode(id: item.id, encoded).item, item)

        item.createdAt = precise
        item.updatedAt = precise
        let stored = try ItemRecordCodec.decode(id: item.id, try ItemRecordCodec.encode(ItemRecord(item: item))).item
        XCTAssertEqual(stored.createdAt, rounded)
    }
}

// MARK: C-08, C-10 validation

final class ValidationRuleTests: XCTestCase {
    func testValidFromMustNotBeAfterExpiry() {
        let from = LocalDate(iso: "2027-01-01")
        let membership = card("Gym", expiresOn: LocalDate(iso: "2026-12-31"),
                              details: .membership(MembershipDetails(validFrom: from)))
        XCTAssertEqual(ItemValidator.issues(in: membership, today: today), [.expiresBeforeValidFrom])
        let coupon = card("Shop", expiresOn: LocalDate(iso: "2026-12-31"),
                          details: .coupon(CouponDetails(title: "-10%", promoCode: "X", validFrom: from)))
        XCTAssertEqual(ItemValidator.issues(in: coupon, today: today), [.expiresBeforeValidFrom])
        let fine = card("Gym", expiresOn: from, details: .membership(MembershipDetails(validFrom: from)))
        XCTAssertEqual(ItemValidator.issues(in: fine, today: today), [])
    }

    func testBarcodeHoldsTextOrBytesNotBoth() {
        let both = card("A", barcodes: [Barcode(symbology: .qr, payloadString: "x", payloadBytes: Data([1]))])
        XCTAssertEqual(ItemValidator.issues(in: both, today: today), [.barcodePayloadAmbiguous(index: 0)])
    }

    func testInitialValuePrecision() {
        let item = card("Gift", details: .giftCard(GiftCardDetails(balance: 1, currency: "UAH",
                                                                    initialValue: Decimal(string: "10.123"))))
        XCTAssertEqual(ItemValidator.issues(in: item, today: today), [.balanceTooPrecise(maximumFractionDigits: 2)])
    }

    func testCode128Length() {
        XCTAssertNil(Symbology.code128.validate(String(repeating: "A", count: 80)))
        XCTAssertEqual(Symbology.code128.validate(String(repeating: "A", count: 81)), .tooLong(limit: 80))
    }

    func testCodabarStartAndStopCharacters() {
        XCTAssertNil(Symbology.codabar.validate("1234-56"))
        XCTAssertNil(Symbology.codabar.validate("A1234B"))
        XCTAssertNil(Symbology.codabar.validate("AB"))
        XCTAssertEqual(Symbology.codabar.validate("12A34"), .invalidCharacter("A"))
        XCTAssertEqual(Symbology.codabar.validate("A1234"), .invalidLength(actual: 5))
        XCTAssertEqual(Symbology.codabar.validate("1234D"), .invalidLength(actual: 5))
        XCTAssertEqual(Symbology.codabar.validate("A"), .invalidLength(actual: 1))
    }

    func testLookAlikeCharactersAreNotAccepted() {
        // U+212A KELVIN SIGN is canonically equal to "K" but is a different code point.
        let kelvin = "\u{212A}"
        XCTAssertNotEqual(Array(kelvin.utf8), Array("K".utf8))
        XCTAssertNil(Symbology.code39.validate("K1"))
        XCTAssertNotNil(Symbology.code39.validate(kelvin + "1"))
        XCTAssertNotNil(Symbology.code39Mod43.validate(kelvin + "1"))
        XCTAssertNotNil(Symbology.code128.validate(kelvin))
        // A digit followed by a combining mark is not a digit.
        XCTAssertNotNil(Symbology.ean8.validate("9638507\u{301}"))
        XCTAssertNotNil(Symbology.i2of5.validate("12\u{301}"))
    }
}

// MARK: C-11 vCard

final class VCardLineBreakTests: XCTestCase {
    func testUnicodeLineBreakInANoteCannotAddAProperty() throws {
        var card = ContactCard(givenName: "A")
        card.note = "x\u{2028}TEL:123"
        let decoded = try VCard.decode(try VCard.encode(card))
        XCTAssertEqual(decoded.phones, [])
        XCTAssertEqual(decoded.note, "x\nTEL:123")
    }

    func testOnlyCRAndLFEndALine() throws {
        let text = "BEGIN:VCARD\r\nVERSION:3.0\r\nN:;A;;;\r\nFN:A\r\nNOTE:x\u{2028}TEL:999\u{85}EMAIL:a@b.c\r\nEND:VCARD\r\n"
        let decoded = try VCard.decode(text)
        XCTAssertEqual(decoded.phones, [])
        XCTAssertEqual(decoded.emails, [])
        XCTAssertEqual(decoded.note, "x\u{2028}TEL:999\u{85}EMAIL:a@b.c")
    }

    func testEscapedSeparatorsInLinksAreUndone() throws {
        let text = "BEGIN:VCARD\nVERSION:3.0\nN:;A;;;\nFN:A\nURL:http\\://example.com/a\\,b\nTEL:+380\\;ext=1\nEMAIL:a\\\\b@example.com\nEND:VCARD\n"
        let decoded = try VCard.decode(text)
        XCTAssertEqual(decoded.urls, ["http://example.com/a,b"])
        XCTAssertEqual(decoded.phones, ["+380;ext=1"])
        // Any other backslash is kept as it is.
        XCTAssertEqual(decoded.emails, ["a\\\\b@example.com"])
        XCTAssertEqual(VCard.unescapeSeparators("a\\"), "a\\")
        XCTAssertEqual(VCard.unescapeSeparators("a\\n\\:"), "a\\n:")
    }
}

// MARK: receipt text

final class ReceiptNumberTests: XCTestCase {
    func testManyDigitGroupsDoNotOverflow() {
        let groups = Array(repeating: "000", count: 60).joined(separator: " ")
        let suggestion = ReceiptTextScanner.suggestion(from: "TOTAL 1 \(groups),00\n23.12.2026", today: today)
        XCTAssertFalse(suggestion.total?.isNaN ?? false)
        XCTAssertEqual(suggestion.purchasedOn, today)
    }

    func testDigitWithACombiningMarkIsNotADigit() {
        let suggestion = ReceiptTextScanner.suggestion(from: "TOTAL 15\u{301},00", today: today)
        XCTAssertNotEqual(suggestion.total, 15)
        XCTAssertEqual(ReceiptTextScanner.suggestion(from: "TOTAL 15,00", today: today).total, 15)
    }
}
