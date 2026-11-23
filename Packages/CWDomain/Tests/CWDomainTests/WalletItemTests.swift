import XCTest
@testable import CWDomain

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 11, day: 23)!

private func item(_ organization: String = "Сільпо", number: String? = nil, barcodes: [Barcode] = [],
                  details: KindDetails = .loyalty, expiresOn: LocalDate? = nil) -> WalletItem {
    WalletItem(organization: organization, cardNumber: number, barcodes: barcodes, expiresOn: expiresOn,
               details: details, createdAt: t0, updatedAt: t0)
}

final class LocalDateTests: XCTestCase {
    func testValidity() {
        XCTAssertNotNil(LocalDate(year: 2024, month: 2, day: 29))
        XCTAssertNil(LocalDate(year: 2026, month: 2, day: 29))
        XCTAssertNil(LocalDate(year: 1900, month: 2, day: 29))
        XCTAssertNotNil(LocalDate(year: 2000, month: 2, day: 29))
        XCTAssertNil(LocalDate(year: 2026, month: 4, day: 31))
        XCTAssertNil(LocalDate(year: 2026, month: 13, day: 1))
        XCTAssertNil(LocalDate(year: 2026, month: 0, day: 1))
        XCTAssertNil(LocalDate(year: 0, month: 1, day: 1))
    }

    func testISOText() {
        XCTAssertEqual(LocalDate(iso: "2026-11-23"), today)
        XCTAssertEqual(today.description, "2026-11-23")
        XCTAssertEqual(LocalDate(year: 987, month: 1, day: 5)?.description, "0987-01-05")
        XCTAssertNil(LocalDate(iso: "2026-2-03"))
        XCTAssertNil(LocalDate(iso: "2026/11/23"))
        XCTAssertNil(LocalDate(iso: "2026-02-30"))
        XCTAssertNil(LocalDate(iso: "٢٠٢٦-١١-٢٣"))
    }

    func testOrdering() {
        XCTAssertLessThan(LocalDate(iso: "2026-11-22")!, today)
        XCTAssertLessThan(LocalDate(iso: "2025-12-31")!, LocalDate(iso: "2026-01-01")!)
        XCTAssertFalse(today < today)
    }
}

final class SymbologyTests: XCTestCase {
    func testGS1Symbologies() {
        XCTAssertNil(Symbology.ean13.validate("4006381333931"))
        XCTAssertEqual(Symbology.ean13.validate("4006381333932"), .wrongCheckCharacter(expected: "1"))
        XCTAssertEqual(Symbology.ean13.validate("400638133393"), .invalidLength(actual: 12))
        XCTAssertEqual(Symbology.ean13.validate("40063813339 1"), .invalidCharacter(" "))
        XCTAssertNil(Symbology.ean8.validate("73513537"))
        XCTAssertNil(Symbology.itf14.validate("10012345678902"))
        XCTAssertEqual(Symbology.itf14.validate("10012345678903"), .wrongCheckCharacter(expected: "2"))
        XCTAssertNil(Symbology.ean13.validate("0000000000000"))
    }

    func testCode39() {
        XCTAssertNil(Symbology.code39.validate("CARD 0012-34.5/+%$"))
        XCTAssertEqual(Symbology.code39.validate("card"), .invalidCharacter("c"))
        XCTAssertEqual(Symbology.code39.validate("A*B"), .invalidCharacter("*"))
        // "CODE39": C12 O24 D13 E14 3 9 = 75; 75 mod 43 = 32 → "W".
        XCTAssertNil(Symbology.code39Mod43.validate("CODE39W"))
        XCTAssertEqual(Symbology.code39Mod43.validate("CODE39X"), .wrongCheckCharacter(expected: "W"))
        XCTAssertEqual(Symbology.code39Mod43.validate("A"), .invalidLength(actual: 1))
    }

    func testOtherSymbologies() {
        XCTAssertNil(Symbology.code128.validate("Abc-123 ~"))
        XCTAssertEqual(Symbology.code128.validate("Картка"), .invalidCharacter("К"))
        XCTAssertNil(Symbology.i2of5.validate("001234"))
        XCTAssertEqual(Symbology.i2of5.validate("12345"), .invalidLength(actual: 5))
        XCTAssertNil(Symbology.upce.validate("01234565"))
        XCTAssertEqual(Symbology.upce.validate("0123456"), .invalidLength(actual: 7))
        XCTAssertNil(Symbology.codabar.validate("A12-34$B"))
        XCTAssertEqual(Symbology.codabar.validate("A12E"), .invalidCharacter("E"))
        XCTAssertNil(Symbology.qr.validate("https://example.com/картка"))
    }

    func testCommonRules() {
        for symbology in Symbology.allCases {
            XCTAssertEqual(symbology.validate(""), .empty, "\(symbology)")
        }
        XCTAssertEqual(Symbology.qr.validate(String(repeating: "x", count: 4097)), .tooLong(limit: 4096))
        XCTAssertTrue(PayloadIssue.wrongCheckCharacter(expected: "1").isOverridable)
        XCTAssertFalse(PayloadIssue.invalidCharacter("x").isOverridable)
    }
}

final class NormalizationTests: XCTestCase {
    func testNumber() {
        XCTAssertEqual(Normalization.number(" 1234-5678.90 ab"), "1234567890AB")
        XCTAssertEqual(Normalization.number("１２３４"), "1234")              // full-width digits (NFKC)
        XCTAssertEqual(Normalization.number("12–34—56"), "123456")           // en and em dash
        XCTAssertEqual(Normalization.number("0012"), "0012")                 // leading zeros kept
        XCTAssertNotEqual(Normalization.number("0012"), Normalization.number("12"))
        XCTAssertEqual(Normalization.number(" - . "), "")
    }

    func testOrganization() {
        XCTAssertEqual(Normalization.organization("  Сільпо  "), Normalization.organization("СІЛЬПО"))
        XCTAssertEqual(Normalization.organization("Fora   Market"), "fora market")
        XCTAssertNotEqual(Normalization.organization("ATB"), Normalization.organization("ATB Market"))
    }
}

final class ItemValidatorTests: XCTestCase {
    func testValidLoyaltyCard() {
        let card = item(number: "0012 3456", barcodes: [Barcode(symbology: .ean13, payloadString: "4006381333931")])
        XCTAssertEqual(ItemValidator.issues(in: card, today: today), [])
        XCTAssertEqual(card.kind, .loyalty)
        XCTAssertEqual(card.primaryBarcode?.payloadString, "4006381333931")
    }

    func testOrganizationAndLimits() {
        XCTAssertEqual(ItemValidator.issues(in: item("   "), today: today), [.organizationEmpty])
        let long = item(String(repeating: "о", count: 121), number: String(repeating: "1", count: 129))
        XCTAssertEqual(ItemValidator.issues(in: long, today: today),
                       [.textTooLong(field: "organization", limit: 120), .textTooLong(field: "cardNumber", limit: 128)])
    }

    func testBarcodeRules() {
        let two = [Barcode(symbology: .qr, payloadString: "a"), Barcode(symbology: .qr, payloadString: "b")]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: two), today: today), [.primaryBarcodeCount(actual: 2)])

        let none = [Barcode(symbology: .qr, payloadString: "a", isPrimary: false)]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: none), today: today), [.primaryBarcodeCount(actual: 0)])

        let empty = [Barcode(symbology: .qr)]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: empty), today: today), [.barcodePayloadMissing(index: 0)])

        let six = (0..<6).map { Barcode(symbology: .qr, payloadString: "\($0)", isPrimary: $0 == 0) }
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: six), today: today), [.tooManyBarcodes(limit: 5)])

        let bytesOnly = [Barcode(symbology: .pdf417, payloadBytes: Data([0, 1, 2]))]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: bytesOnly), today: today), [])
    }

    func testUPCAHint() {
        let ok = [Barcode(symbology: .ean13, payloadString: "0036000291452", displayHint: .upcA)]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: ok), today: today), [])
        let notZero = [Barcode(symbology: .ean13, payloadString: "4006381333931", displayHint: .upcA)]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: notZero), today: today), [.upcAHintNotAllowed(index: 0)])
        let wrongSymbology = [Barcode(symbology: .code128, payloadString: "0036000291452", displayHint: .upcA)]
        XCTAssertEqual(ItemValidator.issues(in: item(barcodes: wrongSymbology), today: today), [.upcAHintNotAllowed(index: 0)])
    }

    func testCheckDigitOverride() {
        var card = item(barcodes: [Barcode(symbology: .ean13, payloadString: "4006381333932")])
        let expected: [ValidationIssue] = [.barcodePayload(index: 0, issue: .wrongCheckCharacter(expected: "1"))]
        XCTAssertEqual(ItemValidator.issues(in: card, today: today), expected)
        XCTAssertEqual(ItemValidator.blockingIssues(in: card, today: today), expected)
        card.validationOverride = true
        // Still reported, but no longer blocks saving.
        XCTAssertEqual(ItemValidator.issues(in: card, today: today), expected)
        XCTAssertEqual(ItemValidator.blockingIssues(in: card, today: today), [])
        // An invalid character can never be overridden.
        card.barcodes[0].payloadString = "40063813339AB"
        XCTAssertEqual(ItemValidator.blockingIssues(in: card, today: today).count, 1)
    }

    func testTagsAndTimestamps() {
        var card = item()
        let tag = UUID()
        card.tagIDs = [tag, tag]
        card.updatedAt = t0.addingTimeInterval(-1)
        XCTAssertEqual(ItemValidator.issues(in: card, today: today), [.duplicateTags, .updatedBeforeCreated])
        card.tagIDs = (0..<21).map { _ in UUID() }
        card.updatedAt = t0
        XCTAssertEqual(ItemValidator.issues(in: card, today: today), [.tooManyTags(limit: 20)])
    }

    func testGiftCard() {
        func gift(_ details: GiftCardDetails, expires: LocalDate? = nil) -> [ValidationIssue] {
            ItemValidator.issues(in: item(details: .giftCard(details), expiresOn: expires), today: today)
        }
        XCTAssertEqual(gift(GiftCardDetails(balance: Decimal(string: "150.50"), currency: "UAH")), [])
        XCTAssertEqual(gift(GiftCardDetails(balance: 100)), [.currencyMissing])
        XCTAssertEqual(gift(GiftCardDetails(balance: 100, currency: "uah")), [.currencyInvalid])
        XCTAssertEqual(gift(GiftCardDetails(balance: -1, currency: "UAH")), [.balanceNegative])
        XCTAssertEqual(gift(GiftCardDetails(balance: Decimal(string: "1000000000.01"), currency: "UAH")), [.balanceTooLarge])
        XCTAssertEqual(gift(GiftCardDetails(balance: Decimal(string: "10.123"), currency: "UAH")),
                       [.balanceTooPrecise(maximumFractionDigits: 2)])
        XCTAssertEqual(gift(GiftCardDetails(balance: Decimal(string: "10.5"), currency: "JPY")),
                       [.balanceTooPrecise(maximumFractionDigits: 0)])
        XCTAssertEqual(gift(GiftCardDetails(balance: Decimal(string: "10.125"), currency: "KWD")), [])
        XCTAssertEqual(gift(GiftCardDetails(purchasedOn: LocalDate(iso: "2026-11-24"))), [.purchaseInFuture])
        XCTAssertEqual(gift(GiftCardDetails(purchasedOn: LocalDate(iso: "2026-06-01")), expires: LocalDate(iso: "2026-05-31")),
                       [.expiresBeforePurchase])
        XCTAssertEqual(gift(GiftCardDetails(purchasedOn: today), expires: today), [])
    }

    func testFractionDigits() {
        XCTAssertEqual(ItemValidator.fractionDigitCount(Decimal(string: "12")!), 0)
        XCTAssertEqual(ItemValidator.fractionDigitCount(Decimal(string: "12.50")!), 1)
        XCTAssertEqual(ItemValidator.fractionDigitCount(Decimal(string: "12.345")!), 3)
        XCTAssertEqual(ItemValidator.fractionDigitCount(Decimal(string: "0.01")!), 2)
    }

    func testCoupon() {
        func coupon(_ details: CouponDetails, barcodes: [Barcode] = []) -> [ValidationIssue] {
            ItemValidator.issues(in: item(barcodes: barcodes, details: .coupon(details)), today: today)
        }
        XCTAssertEqual(coupon(CouponDetails(title: "-20%", promoCode: "SALE20")), [])
        XCTAssertEqual(coupon(CouponDetails(title: "-20%")), [.couponHasNoContent])
        XCTAssertEqual(coupon(CouponDetails(title: "-20%"), barcodes: [Barcode(symbology: .qr, payloadString: "x")]), [])
        XCTAssertEqual(coupon(CouponDetails(title: " ", descriptionText: "2 for 1")), [.couponTitleEmpty])
    }

    func testBoardingPassAndExpiry() {
        let pass = item(details: .boardingPass(BoardingPassIdentity(passTypeIdentifier: "", serialNumber: "1")))
        XCTAssertEqual(ItemValidator.issues(in: pass, today: today), [.boardingPassIdentityMissing])
        XCTAssertTrue(item(expiresOn: LocalDate(iso: "2026-11-22")).isExpired(today: today))
        // A date without a time lasts until the end of that day.
        XCTAssertFalse(item(expiresOn: today).isExpired(today: today))
        XCTAssertFalse(item().isExpired(today: today))
    }
}

final class DuplicateDetectorTests: XCTestCase {
    func testSameNumberAndOrganization() {
        let existing = item("Сільпо", number: "1234 5678")
        let candidate = item("  сільпо ", number: "1234-5678")
        XCTAssertEqual(DuplicateDetector.duplicates(of: candidate, in: [existing]),
                       [DuplicateMatch(itemID: existing.id, reason: .sameNumberAndOrganization)])
    }

    func testDifferentOrganizationOrNumber() {
        let existing = item("Сільпо", number: "12345678")
        XCTAssertEqual(DuplicateDetector.duplicates(of: item("АТБ", number: "12345678"), in: [existing]), [])
        XCTAssertEqual(DuplicateDetector.duplicates(of: item("Сільпо", number: "12345679"), in: [existing]), [])
        // Leading zeros are significant.
        XCTAssertEqual(DuplicateDetector.duplicates(of: item("Сільпо", number: "012345678"), in: [existing]), [])
        // An item without any number never matches by number.
        XCTAssertEqual(DuplicateDetector.duplicates(of: item("Сільпо"), in: [existing, item("Сільпо")]), [])
    }

    func testTypedNumberMatchesBarcode() {
        let scanned = item("Fora", barcodes: [Barcode(symbology: .ean13, payloadString: "4006381333931")])
        let typed = item("Fora", number: "4006 3813 3393 1")
        XCTAssertEqual(DuplicateDetector.duplicates(of: typed, in: [scanned]).map(\.itemID), [scanned.id])
    }

    func testSamePayloadDifferentSymbologyIsNotADuplicate() {
        let code128 = item("Fora", barcodes: [Barcode(symbology: .code128, payloadString: "12345678")])
        let i2of5 = item("Fora", barcodes: [Barcode(symbology: .i2of5, payloadString: "12345678")])
        XCTAssertEqual(DuplicateDetector.duplicates(of: i2of5, in: [code128]), [])
        let same = item("Fora", barcodes: [Barcode(symbology: .code128, payloadString: "12345678")])
        XCTAssertEqual(DuplicateDetector.duplicates(of: same, in: [code128]).count, 1)
    }

    func testIgnoresItselfAndDeletedButNotArchived() {
        var deleted = item("Fora", number: "777")
        deleted.deletedAt = t0
        var archived = item("Fora", number: "777")
        archived.archivedAt = t0
        let candidate = item("Fora", number: "777")
        XCTAssertEqual(DuplicateDetector.duplicates(of: candidate, in: [candidate, deleted, archived]).map(\.itemID), [archived.id])
    }

    func testBoardingPassSourceIdentifier() {
        let identity = BoardingPassIdentity(passTypeIdentifier: "pass.com.example.air", serialNumber: "ABC123")
        let existing = item("Air One", details: .boardingPass(identity))
        let again = item("Air 1 (renamed)", details: .boardingPass(identity))
        XCTAssertEqual(DuplicateDetector.duplicates(of: again, in: [existing]),
                       [DuplicateMatch(itemID: existing.id, reason: .sameSourceIdentifier)])
        let other = item("Air One", details: .boardingPass(BoardingPassIdentity(passTypeIdentifier: "pass.com.example.air", serialNumber: "XYZ")))
        XCTAssertEqual(DuplicateDetector.duplicates(of: other, in: [existing]), [])
    }
}
