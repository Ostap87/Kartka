import CWDomain
import XCTest
@testable import CWImportExport

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class InstantTextTests: XCTestCase {
    func testTextIsUTCWithThreeFractionDigits() {
        XCTAssertEqual(InstantText.text(Date(timeIntervalSince1970: 0)), "1970-01-01T00:00:00.000Z")
        XCTAssertEqual(InstantText.text(Date(timeIntervalSince1970: 1_800_000_000.123)), "2027-01-15T08:00:00.123Z")
        XCTAssertEqual(InstantText.text(Date(timeIntervalSince1970: 951_782_399.999)), "2000-02-28T23:59:59.999Z")
        XCTAssertEqual(InstantText.text(Date(timeIntervalSince1970: 951_782_400)), "2000-02-29T00:00:00.000Z")
        XCTAssertEqual(InstantText.text(Date(timeIntervalSince1970: -0.001)), "1969-12-31T23:59:59.999Z")
    }

    func testAgreesWithTheSystemFormatter() {
        let system = ISO8601DateFormatter()
        system.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var seconds = -3_000_000_000.0
        while seconds < 20_000_000_000 {
            let date = Date(timeIntervalSince1970: seconds + 0.25)
            let text = InstantText.text(date)
            XCTAssertEqual(text, system.string(from: date))
            XCTAssertEqual(InstantText.date(from: text), date)
            XCTAssertEqual(InstantText.date(from: text), system.date(from: text))
            seconds += 86_400 * 211.37
        }
    }

    func testReadsTheFormsPassFilesUse() {
        let expected = Date(timeIntervalSince1970: 1_804_662_000)      // 2027-03-10T07:00:00Z
        for text in ["2027-03-10T07:00:00Z", "2027-03-10T09:00:00+02:00", "2027-03-10T09:00+02:00", "2027-03-10T09:00+0200",
                     "2027-03-09T23:00:00-08:00", "2027-03-10T07:00:00.000Z", "2027-03-10t07:00:00z"] {
            XCTAssertEqual(InstantText.date(from: text), expected, text)
        }
        XCTAssertEqual(InstantText.date(from: "2027-03-10T07:00:00.5Z"), expected.addingTimeInterval(0.5))
    }

    func testRefusesWhatDoesNotNameAMoment() {
        for text in ["", "2027-03-10", "2027-03-10T09:00:00", "2027-02-30T09:00:00Z", "2027-13-01T09:00:00Z",
                     "2027-03-10T24:00:00Z", "2027-03-10T09:60:00Z", "2027-03-10T09:00:60Z", "2027-03-10T09:00:00.Z",
                     "2027-03-10T09:00:00Z ", " 2027-03-10T09:00:00Z", "2027-03-10 09:00:00Z", "2027-03-10T09:00:00+2",
                     "+2027-03-10T09:00:00Z", "٢٠٢٧-03-10T09:00:00Z", "2027-03-10T09:00:00+02:00x"] {
            XCTAssertNil(InstantText.date(from: text), text)
        }
    }
}

final class BoardingPassFieldTests: XCTestCase {
    private let json = """
    {"passTypeIdentifier":"pass.example.air","serialNumber":"S1","organizationName":"Example Air","description":"Flight",
     "relevantDate":"2027-03-10T09:00+02:00","expirationDate":"2027-03-11T00:00:00Z",
     "boardingPass":{"transitType":"PKTransitTypeAir",
       "headerFields":[{"key":"gate","label":"GATE","value":"B12"},{"key":"flight","label":"FLIGHT","value":"EX 0123"}],
       "primaryFields":[{"key":"origin","label":"Kyiv","value":"KBP"},{"key":"destination","label":"Warsaw","value":"WAW"}],
       "secondaryFields":[{"key":"passenger","label":"PASSENGER","value":" DOE/JOHN "},{"key":"Boarding-Group","value":3}],
       "auxiliaryFields":[{"key":"seat","label":"SEAT","value":"07A"},{"key":"terminal","value":"D"},{"key":"class","value":"Y"}],
       "backFields":[{"key":"name","label":"Terms","value":"Not a passenger name"},{"key":"long","value":"LONGVALUE"}]},
     "barcodes":[{"format":"PKBarcodeFormatAztec","message":"M1DOE/JOHN","messageEncoding":"iso-8859-1"}]}
    """

    func testFieldsOfAPassBecomeTheItem() throws {
        let pass = try PKPassFile.parse(passJSON: Data(json.utf8))
        let item = try XCTUnwrap(pass.boardingPassItem(now: t0))
        guard case .boardingPass(let identity) = item.details else { return XCTFail("not a boarding pass") }
        let info = identity.info
        XCTAssertEqual(info.airline, "Example Air")
        XCTAssertEqual(info.passengerName, " DOE/JOHN ")            // exactly as written
        XCTAssertEqual(info.flightNumber, "EX 0123")
        XCTAssertEqual(info.originCode, "KBP")
        XCTAssertEqual(info.destinationCode, "WAW")
        XCTAssertEqual(info.seat, "07A")                            // the leading zero stays
        XCTAssertEqual(info.gate, "B12")
        XCTAssertEqual(info.terminal, "D")
        XCTAssertEqual(info.boardingGroup, "3")
        XCTAssertEqual(info.departureAt, Date(timeIntervalSince1970: 1_804_662_000))
        XCTAssertNil(info.departureTimeZone)
        XCTAssertNil(info.boardingAt)
        XCTAssertEqual(info.expirationDate, Date(timeIntervalSince1970: 1_804_723_200))
        XCTAssertEqual(info.signatureStatus, .unknown)
        XCTAssertEqual(info.importedAt, t0)
        XCTAssertEqual(info.rawFields.count, 11)
        XCTAssertEqual(info.rawFields.first, PassFieldValue(key: "gate", label: "GATE", value: "B12"))
        XCTAssertNil(item.expiresOn)                                // a pass date is not reduced to a calendar day
        XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])

        // Record and JSON keep everything.
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        let decoded = try ItemRecordCodec.decode(id: item.id, encoded)
        XCTAssertEqual(decoded.item, item)
        XCTAssertEqual(try ItemRecordCodec.encode(decoded), encoded)
        let exported = try JSONExchange.export(items: [item], labels: ItemLabels(categoryNames: [:], tagNames: [:]),
                                               options: JSONExportOptions(appVersion: "test", exportedAt: t0))
        let again = try XCTUnwrap(try JSONExchange.parse(exported, now: t0, today: today).items.first?.item)
        XCTAssertEqual(again.details, item.details)
    }

    func testNothingIsInventedWhenThePassDoesNotSayIt() throws {
        let bare = """
        {"passTypeIdentifier":"p","serialNumber":"s","organizationName":"Air","relevantDate":"2027-03-10",
         "boardingPass":{"primaryFields":[{"key":"origin","value":"Kyiv Boryspil"},{"key":"to","value":"waw"}],
                         "backFields":[{"key":"seat","value":"1A"}]}}
        """
        let item = try XCTUnwrap(try PKPassFile.parse(passJSON: Data(bare.utf8)).boardingPassItem(now: t0))
        guard case .boardingPass(let identity) = item.details else { return XCTFail("not a boarding pass") }
        XCTAssertNil(identity.info.originCode)          // a city name is not an airport code
        XCTAssertNil(identity.info.destinationCode)     // nor is lowercase text
        XCTAssertNil(identity.info.seat)                // the back of the pass is not searched
        XCTAssertNil(identity.info.departureAt)         // a date without a time and zone is not a moment
        XCTAssertNil(identity.info.passengerName)
        XCTAssertEqual(identity.info.rawFields.map(\.key), ["origin", "to", "seat"])
    }

    func testBoardingTimeIsTakenOnlyWhenTheFieldNamesAMoment() throws {
        func boardingAt(_ fields: String) throws -> Date? {
            let source = """
            {"passTypeIdentifier":"p","serialNumber":"s","organizationName":"Air","boardingPass":{\(fields)}}
            """
            let item = try XCTUnwrap(try PKPassFile.parse(passJSON: Data(source.utf8)).boardingPassItem(now: t0))
            guard case .boardingPass(let identity) = item.details else { XCTFail("not a boarding pass"); return nil }
            XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])
            XCTAssertEqual(try ItemRecordCodec.decode(id: item.id, try ItemRecordCodec.encode(ItemRecord(item: item))).item, item)
            return identity.info.boardingAt
        }
        let moment = Date(timeIntervalSince1970: 1_804_659_600)      // 2027-03-10 08:20 at +02:00
        XCTAssertEqual(try boardingAt(#""auxiliaryFields":[{"key":"Boarding-Time","value":"2027-03-10T08:20+02:00","timeStyle":"PKDateStyleShort"}]"#), moment)
        XCTAssertEqual(try boardingAt(#""secondaryFields":[{"key":"boards","value":"2027-03-10T06:20:00Z"}]"#), moment)
        // Plain text has no date and no zone: nothing is derived from it.
        XCTAssertNil(try boardingAt(#""auxiliaryFields":[{"key":"boarding","value":"08:20"}]"#))
        XCTAssertNil(try boardingAt(#""auxiliaryFields":[{"key":"boarding","value":"2027-03-10T08:20"}]"#))
        // The first field that names a moment wins; text before it is skipped.
        XCTAssertEqual(try boardingAt(#""headerFields":[{"key":"boarding","value":"08:20"}],"auxiliaryFields":[{"key":"boardingTime","value":"2027-03-10T08:20:00+02:00"}]"#), moment)
        // Other keys and the back of the pass are not searched.
        XCTAssertNil(try boardingAt(#""auxiliaryFields":[{"key":"departure","value":"2027-03-10T08:20+02:00"}]"#))
        XCTAssertNil(try boardingAt(#""backFields":[{"key":"boarding","value":"2027-03-10T08:20+02:00"}]"#))
    }

    func testAFieldThatIsTooLongIsLeftOutWholeAndReported() throws {
        let long = String(repeating: "x", count: 2001)
        let source = """
        {"passTypeIdentifier":"p","serialNumber":"s","organizationName":"Air",
         "boardingPass":{"backFields":[{"key":"terms","value":"\(long)"},{"key":"ok","value":"fine"}]}}
        """
        let pass = try PKPassFile.parse(passJSON: Data(source.utf8))
        XCTAssertEqual(pass.omittedFieldIndexes, [0])
        let item = try XCTUnwrap(pass.boardingPassItem(now: t0))
        guard case .boardingPass(let identity) = item.details else { return XCTFail("not a boarding pass") }
        XCTAssertEqual(identity.info.rawFields, [PassFieldValue(key: "ok", value: "fine")])
        XCTAssertEqual(ItemValidator.issues(in: item, today: today), [])
    }

    func testImportedJSONCannotClaimAValidSignature() throws {
        let source = """
        {"format":"kartka-export","version":1,"items":[
          {"kind":"boardingPass","organization":"Air","details":{"passTypeIdentifier":"p","serialNumber":"s",
            "signatureStatus":"valid","seat":"1A","rawFields":[{"key":"k","value":"v"}]}},
          {"kind":"boardingPass","organization":"Air","details":{"passTypeIdentifier":"p","serialNumber":"s","rawFields":[{"key":"k"}]}},
          {"kind":"boardingPass","organization":"Air","details":{"passTypeIdentifier":"p","serialNumber":"s","rawFields":"x"}}
        ]}
        """
        let result = try JSONExchange.parse(Data(source.utf8), now: t0, today: today)
        XCTAssertEqual(result.rejected.map(\.problem.code), [.detailsMalformed, .detailsMalformed])
        guard case .boardingPass(let identity)? = result.items.first?.item.details else { return XCTFail("not a boarding pass") }
        XCTAssertEqual(identity.info.signatureStatus, .unknown)
        XCTAssertEqual(identity.info.seat, "1A")
    }
}

final class ZIPNameCaseTests: XCTestCase {
    func testNamesThatDifferOnlyInCaseAreOneNameTwice() {
        XCTAssertThrowsError(try ZIPArchive(data: Data(base64Encoded: "UEsDBBQAAAgAAAAAAACLntnTAQAAAAEAAAAJAAAAcGFzcy5qc29uQVBLAwQUAAAIAAAAAAAAi57Z0wEAAAABAAAACQAAAFBhc3MuSlNPTkFQSwECFAAUAAAIAAAAAAAAi57Z0wEAAAABAAAACQAAAAAAAAAAAAAAAAAAAAAAcGFzcy5qc29uUEsBAhQAFAAACAAAAAAAAIue2dMBAAAAAQAAAAkAAAAAAAAAAAAAAAAAKAAAAFBhc3MuSlNPTlBLBQYAAAAAAgACAG4AAABQAAAAAAA=")!)) { error in
            XCTAssertEqual(error as? ZIPError, .duplicateName("Pass.JSON"))
        }
        // "é" written as one character and as "e" plus an accent.
        XCTAssertThrowsError(try ZIPArchive(data: Data(base64Encoded: "UEsDBBQAAAgAAAAAAACLntnTAQAAAAEAAAAJAAAAY2Fmw6kudHh0QVBLAwQUAAAIAAAAAAAAi57Z0wEAAAABAAAACgAAAGNhZmXMgS50eHRBUEsBAhQAFAAACAAAAAAAAIue2dMBAAAAAQAAAAkAAAAAAAAAAAAAAAAAAAAAAGNhZsOpLnR4dFBLAQIUABQAAAgAAAAAAACLntnTAQAAAAEAAAAKAAAAAAAAAAAAAAAAACgAAABjYWZlzIEudHh0UEsFBgAAAAACAAIAbwAAAFEAAAAAAA==")!)) { error in
            guard case .duplicateName? = error as? ZIPError else { return XCTFail("\(error)") }
        }
        XCTAssertEqual(try ZIPArchive(data: Data(base64Encoded: "UEsDBBQAAAgAAAAAAACLntnTAQAAAAEAAAAFAAAAYS50eHRBUEsDBBQAAAgAAAAAAACLntnTAQAAAAEAAAAFAAAAYi50eHRBUEsBAhQAFAAACAAAAAAAAIue2dMBAAAAAQAAAAUAAAAAAAAAAAAAAAAAAAAAAGEudHh0UEsBAhQAFAAACAAAAAAAAIue2dMBAAAAAQAAAAUAAAAAAAAAAAAAAAAAJAAAAGIudHh0UEsFBgAAAAACAAIAZgAAAEgAAAAAAA==")!).entries.map(\.name), ["a.txt", "b.txt"])
    }
}
