import XCTest
@testable import CWDomain

final class SocialProfileTests: XCTestCase {
    func testHandleBecomesURL() {
        XCTAssertEqual(SocialProfile.make(service: "Instagram", handleOrURL: "@kartka.app")?.url, "https://instagram.com/kartka.app")
        XCTAssertEqual(SocialProfile.make(service: "telegram", handleOrURL: " kartka ")?.url, "https://t.me/kartka")
        XCTAssertEqual(SocialProfile.make(service: "tiktok", handleOrURL: "kartka")?.url, "https://www.tiktok.com/@kartka")
        XCTAssertEqual(SocialProfile.make(service: "instagram", handleOrURL: "x")?.service, "instagram")
    }

    func testFullURLIsKeptAsTyped() {
        XCTAssertEqual(SocialProfile.make(service: "mastodon", handleOrURL: "https://example.social/@me")?.url, "https://example.social/@me")
        XCTAssertEqual(SocialProfile.make(service: "instagram", handleOrURL: "HTTPS://instagram.com/Me")?.url, "HTTPS://instagram.com/Me")
    }

    func testRejectedInput() {
        XCTAssertNil(SocialProfile.make(service: "instagram", handleOrURL: "   "))
        XCTAssertNil(SocialProfile.make(service: "instagram", handleOrURL: "@"))
        XCTAssertNil(SocialProfile.make(service: "instagram", handleOrURL: "two words"))
        XCTAssertNil(SocialProfile.make(service: "instagram", handleOrURL: "name/../x"))
        // A bare handle for a service we have no URL pattern for can't become a link.
        XCTAssertNil(SocialProfile.make(service: "mastodon", handleOrURL: "me"))
    }
}

final class VCardTests: XCTestCase {
    private func sample() -> ContactCard {
        ContactCard(
            givenName: "Олександр", familyName: "Тест",
            organization: "Kartka; Test, Org",
            phones: ["+380501234567"], emails: ["test@example.com"],
            urls: ["https://example.com/page?a=1,2;b=3"],
            socialProfiles: [SocialProfile.make(service: "instagram", handleOrURL: "@kartka.test")!,
                             SocialProfile.make(service: "telegram", handleOrURL: "kartka_test")!],
            note: "Рядок 1\nРядок 2; з комою, і \\ слешем")
    }

    func testEncodedTextIsAVCard3() throws {
        let text = try VCard.encode(sample())
        XCTAssertTrue(text.hasPrefix("BEGIN:VCARD\r\nVERSION:3.0\r\n"))
        XCTAssertTrue(text.hasSuffix("END:VCARD\r\n"))
        XCTAssertTrue(text.contains("N:Тест;Олександр;;;\r\n"))
        XCTAssertTrue(text.contains("FN:Олександр Тест\r\n"))
        XCTAssertTrue(text.contains("ORG:Kartka\\; Test\\, Org\r\n"))
        XCTAssertTrue(text.contains("TEL;TYPE=CELL:+380501234567\r\n"))
        XCTAssertTrue(text.contains("X-SOCIALPROFILE;TYPE=instagram:https://instagram.com/kartka.test\r\n"))
        // The profile is also a plain URL for phones that ignore the extension.
        XCTAssertTrue(text.contains("URL:https://instagram.com/kartka.test\r\n"))
        XCTAssertTrue(text.contains("NOTE:Рядок 1\\nРядок 2\\; з комою\\, і \\\\ слешем\r\n"))
        XCTAssertTrue(VCard.looksLikeVCard(text))
    }

    func testRoundTrip() throws {
        let card = sample()
        XCTAssertEqual(try VCard.decode(try VCard.encode(card)), card)
    }

    func testRoundTripMinimalAndOrganizationOnly() throws {
        let minimal = ContactCard(givenName: "A")
        XCTAssertEqual(try VCard.decode(try VCard.encode(minimal)), minimal)
        let company = ContactCard(organization: "Kartka", urls: ["https://example.com"])
        XCTAssertEqual(try VCard.decode(try VCard.encode(company)), company)
    }

    func testOnlyChosenFieldsAreEncoded() throws {
        // FR-141: a field that is switched off is simply not in the card that is encoded.
        var card = sample()
        card.phones = []
        card.note = nil
        let text = try VCard.encode(card)
        XCTAssertFalse(text.contains("TEL"))
        XCTAssertFalse(text.contains("NOTE"))
        XCTAssertFalse(text.contains("+380501234567"))
    }

    func testNotShareableWithoutAName() {
        XCTAssertThrowsError(try VCard.encode(ContactCard(phones: ["+1"]))) {
            XCTAssertEqual($0 as? VCardError, .notShareable)
        }
    }

    func testSizeLimits() throws {
        var card = ContactCard(givenName: "A")
        card.note = String(repeating: "x", count: 400)
        let bytes = try XCTUnwrap(VCard.encodedByteCount(card))
        XCTAssertGreaterThan(bytes, 400)
        XCTAssertLessThan(bytes, VCard.recommendedMaximumBytes)
        card.note = String(repeating: "x", count: 2000)
        XCTAssertThrowsError(try VCard.encode(card))
        XCTAssertNil(VCard.encodedByteCount(card))
        let huge = "BEGIN:VCARD\r\nFN:" + String(repeating: "y", count: 3000) + "\r\nEND:VCARD\r\n"
        XCTAssertThrowsError(try VCard.decode(huge)) { error in
            guard case .tooLarge? = error as? VCardError else { return XCTFail("expected tooLarge, got \(error)") }
        }
    }

    func testLineBreakCannotInjectAProperty() throws {
        // A phone number with an embedded line break must not create a second property.
        let card = ContactCard(givenName: "A", phones: ["+1\r\nURL:https://evil.example"])
        let decoded = try VCard.decode(try VCard.encode(card))
        XCTAssertTrue(decoded.urls.isEmpty)
        XCTAssertEqual(decoded.phones.count, 1)
    }

    func testDecodesOtherAppsVariations() throws {
        let text = """
        begin:vcard
        VERSION:4.0
        N:Doe;Jane;;;
        FN:Jane Doe
        item1.TEL;type=CELL;type=VOICE:+1 555 0100
        EMAIL;TYPE=INTERNET:jane@example.com
        item2.URL;type=pref:https://example.com/a-very-long-path
         /continued
        X-SOCIALPROFILE;type=instagram;x-user=jane:https://instagram.com/jane
        PHOTO;ENCODING=b:AAAA
        X-UNKNOWN:ignored
        END:VCARD
        """
        let card = try VCard.decode(text)
        XCTAssertEqual(card.givenName, "Jane")
        XCTAssertEqual(card.familyName, "Doe")
        XCTAssertEqual(card.phones, ["+1 555 0100"])
        XCTAssertEqual(card.emails, ["jane@example.com"])
        XCTAssertEqual(card.urls, ["https://example.com/a-very-long-path/continued"])
        XCTAssertEqual(card.socialProfiles, [SocialProfile(service: "instagram", url: "https://instagram.com/jane")])
    }

    func testFormattedNameOnly() throws {
        let card = try VCard.decode("BEGIN:VCARD\nVERSION:3.0\nFN:Solo Name\nEND:VCARD\n")
        XCTAssertEqual(card.displayName, "Solo Name")
    }

    func testRejectsNonVCardsAndTruncatedCards() {
        XCTAssertThrowsError(try VCard.decode("https://example.com")) { XCTAssertEqual($0 as? VCardError, .notAVCard) }
        XCTAssertThrowsError(try VCard.decode("")) { XCTAssertEqual($0 as? VCardError, .notAVCard) }
        XCTAssertThrowsError(try VCard.decode("BEGIN:VCARD\r\nFN:Cut off")) { XCTAssertEqual($0 as? VCardError, .notAVCard) }
        XCTAssertFalse(VCard.looksLikeVCard("WIFI:S:net;;"))
    }

    func testEscapeHelpers() {
        XCTAssertEqual(VCard.unescape(VCard.escape("a;b,c\\d\ne")), "a;b,c\\d\ne")
        XCTAssertEqual(VCard.splitUnescaped("a\\;b;c;;", separator: ";"), ["a\\;b", "c", "", ""])
        XCTAssertEqual(VCard.unescape("trailing\\"), "trailing\\")
    }
}
