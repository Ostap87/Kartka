import CWDomain
import XCTest
@testable import CWImportExport

private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
private let today = LocalDate(year: 2026, month: 12, day: 23)!

final class CompressedSizeRuleTests: XCTestCase {
    // One file "a.txt" holding "A". The DEFLATE stream is valid, but is
    // preceded by empty stored blocks, so it is far larger than its output.
    // Built by hand and checked with zlib (scratch generator, 2026-12-23).
    private let smallStream = "UEsDBBQAAAAIAAAAIQCLntnTHwAAAAEAAAAFAAAAYS50eHQAAAD//wAAAP//AAAA//8AAAD//wAAAP//AQEA/v9BUEsBAhQAFAAAAAgAAAAhAIue2dMfAAAAAQAAAAUAAAAAAAAAAAAAAAAAAAAAAGEudHh0UEsFBgAAAAABAAEAMwAAAEIAAAAAAA=="     // 31 compressed bytes: allowed
    private let paddedStream = "UEsDBBQAAAAIAAAAIQCLntnTagAAAAEAAAAFAAAAYS50eHQAAAD//wAAAP//AAAA//8AAAD//wAAAP//AAAA//8AAAD//wAAAP//AAAA//8AAAD//wAAAP//AAAA//8AAAD//wAAAP//AAAA//8AAAD//wAAAP//AAAA//8AAAD//wAAAP//AQEA/v9BUEsBAhQAFAAAAAgAAAAhAIue2dNqAAAAAQAAAAUAAAAAAAAAAAAAAAAAAAAAAGEudHh0UEsFBgAAAAABAAEAMwAAAI0AAAAAAA=="   // 106 compressed bytes: refused

    func testAStreamWithinTheRuleIsRead() throws {
        let archive = try ZIPArchive(data: Data(base64Encoded: smallStream)!, limits: ZIPLimits())
        XCTAssertEqual(Array(try archive.contents(of: "a.txt")), [0x41])
    }

    func testAStreamFarLargerThanItsOutputIsRefused() {
        XCTAssertThrowsError(try ZIPArchive(data: Data(base64Encoded: paddedStream)!, limits: ZIPLimits())) { error in
            XCTAssertEqual(error as? ZIPError, .malformed("compressed size far above uncompressed size"))
        }
    }
}

final class ImportProblemCodeTests: XCTestCase {
    func testJSONProblemsCarryCodes() throws {
        let json = """
        {"format":"kartka-export","version":1,"items":[
          7,
          {"kind":"loyalty"},
          {"kind":"spaceship","organization":"X"},
          {"kind":"giftCard","organization":"X","details":{"balance":12.5}},
          {"kind":"loyalty","organization":"X","expiresOn":"31.12.2027"},
          {"kind":"loyalty","organization":"X","barcodes":[{"symbology":"hologram","payload":"1"}]}
        ]}
        """
        let result = try JSONExchange.parse(Data(json.utf8), now: t0, today: today)
        XCTAssertEqual(result.items.count, 0)
        XCTAssertEqual(result.rejected.map(\.problem.code),
                       [.notAnObject, .organizationMissing, .kindUnknown, .notDecimal, .notDate, .symbologyUnknown])
        XCTAssertEqual(result.rejected.map(\.problem.field),
                       [nil, "organization", "kind", "balance", "expiresOn", "symbology"])
        // The English text is still there for logs.
        XCTAssertTrue(result.rejected.allSatisfy { !$0.reason.isEmpty })
    }

    func testCSVProblemsCarryCodesAndTheOffendingText() {
        let csv = "kind,organization,barcode_format,barcode_value,expires_on,balance\r\n"
            + "spaceship,Shop,hologram,123,soon,\r\n"
            + "giftCard,Shop,,123,,twelve\r\n"
            + "loyalty,,,,,\r\n"
        let rows = try! CSVItems.items(from: CSV.parse(csv), now: t0, today: today)
        XCTAssertEqual(rows.count, 3)
        XCTAssertEqual(rows[0].details.map(\.code), [.kindUnknown, .symbologyUnknown, .notDate])
        XCTAssertEqual(rows[0].details.map(\.value), ["spaceship", "hologram", "soon"])
        XCTAssertEqual(rows[1].details.map(\.code), [.barcodeFormatMissing, .notDecimal])
        XCTAssertEqual(rows[2].details.map(\.code), [.organizationMissing])
        XCTAssertNil(rows[2].item)
        XCTAssertEqual(rows[2].problems, ["organization is empty"])
    }
}

final class CSVPointsTests: XCTestCase {
    func testPointsColumnRoundTrips() throws {
        let card = WalletItem(organization: "Сільпо", cardNumber: "12345678",
                              details: .loyaltyCard(LoyaltyDetails(pointsBalance: Decimal(string: "95.5"))),
                              createdAt: t0, updatedAt: t0)
        let plain = WalletItem(organization: "АТБ", createdAt: t0, updatedAt: t0)
        let text = CSVItems.export(items: [card, plain], labels: ItemLabels(categoryNames: [:], tagNames: [:]))
        // The new column is the last one, so older files keep their order.
        XCTAssertTrue(text.split(separator: "\r\n").first?.hasSuffix(",membership_id,points") ?? false)
        let rows = try CSVItems.items(from: CSV.parse(text), now: t0, today: today)
        XCTAssertEqual(rows.map(\.problems), [[], []])
        XCTAssertEqual(rows[0].item?.item.details, card.details)
        XCTAssertEqual(rows[1].item?.item.details, .loyalty)
    }

    func testBadPointsAreReportedAndLeftEmpty() throws {
        let rows = try CSVItems.items(from: CSV.parse("organization,points\r\nShop,many\r\n"), now: t0, today: today)
        XCTAssertEqual(rows[0].details.map(\.code), [.notDecimal])
        XCTAssertEqual(rows[0].item?.item.details, .loyalty)
    }
}

final class SecondReviewImportTests: XCTestCase {
    func testDetailsOfTheWrongTypeIsRejectedNotIgnored() throws {
        let json = """
        {"format":"kartka-export","version":1,"items":[
          {"kind":"loyalty","organization":"X","details":[{"pointsBalance":"5"}]},
          {"kind":"loyalty","organization":"X","details":"x"},
          {"kind":"loyalty","organization":"X","details":null},
          {"kind":"loyalty","organization":"X","createdAt":"1969-12-31T00:00:00Z"}
        ]}
        """
        let result = try JSONExchange.parse(Data(json.utf8), now: t0, today: today)
        XCTAssertEqual(result.rejected.map(\.index), [0, 1])
        XCTAssertEqual(result.rejected.map(\.problem.code), [.detailsMalformed, .detailsMalformed])
        XCTAssertEqual(result.items.count, 2)
        XCTAssertEqual(result.items[0].issues, [])
        // A time the record cannot hold is reported on the review screen, before saving.
        XCTAssertTrue(result.items[1].issues.contains(.timeOutOfRange(field: "createdAt")))
    }

    func testImportedTimesAreWholeMilliseconds() throws {
        let json = """
        {"format":"kartka-export","version":1,"items":[
          {"kind":"loyalty","organization":"X","createdAt":"2026-12-23T10:00:00.123Z","updatedAt":"2026-12-23T10:00:00.457Z"}
        ]}
        """
        let item = try XCTUnwrap(try JSONExchange.parse(Data(json.utf8), now: t0, today: today).items.first?.item)
        XCTAssertEqual(item.createdAt, item.createdAt.roundedToMilliseconds)
        let encoded = try ItemRecordCodec.encode(ItemRecord(item: item))
        XCTAssertEqual(try ItemRecordCodec.decode(id: item.id, encoded).item, item)
    }
}
