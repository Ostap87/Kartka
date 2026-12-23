import CWDomain
import XCTest
@testable import CWImportExport

private func bytes(_ base64: String) -> [UInt8] { Array(Data(base64Encoded: base64)!) }
private func data(_ base64: String) -> Data { Data(base64Encoded: base64)! }

private func zipError(_ base64: String, limits: ZIPLimits = ZIPLimits(), file: StaticString = #filePath,
                      line: UInt = #line) -> ZIPError? {
    do {
        let archive = try ZIPArchive(data: data(base64), limits: limits)
        for entry in archive.entries { _ = try archive.contents(of: entry.name) }
        XCTFail("the archive was accepted", file: file, line: line)
        return nil
    } catch let error as ZIPError {
        return error
    } catch {
        XCTFail("unexpected error \(error)", file: file, line: line)
        return nil
    }
}

final class InflateTests: XCTestCase {
    func testCRC32CheckValue() {
        XCTAssertEqual(CRC32.checksum(Array("123456789".utf8)), 0xCBF4_3926)
        XCTAssertEqual(ZIPVectors.crcOf123456789, 0xCBF4_3926)
        XCTAssertEqual(CRC32.checksum([UInt8]()), 0)
    }

    func testMatchesZlibForEveryBlockType() throws {
        for (name, compressed, expected) in ZIPVectors.deflate {
            let want = bytes(expected)
            XCTAssertEqual(try Inflate.inflate(bytes(compressed), maximumOutput: want.count), want, name)
        }
    }

    func testLargeMultiBlockStream() throws {
        let output = try Inflate.inflate(bytes(ZIPVectors.patternDeflated), maximumOutput: 70_000)
        XCTAssertEqual(output.count, 70_000)
        XCTAssertEqual(CRC32.checksum(output), ZIPVectors.patternCRC32)
        for index in stride(from: 0, to: 70_000, by: 997) {
            XCTAssertEqual(output[index], UInt8((index * 31 + index / 7) & 0xFF))
        }
    }

    func testEmptyFixedBlock() throws {
        XCTAssertEqual(try Inflate.inflate([0x03, 0x00], maximumOutput: 0), [])
    }

    func testOutputLimitIsEnforcedForEveryBlockType() {
        for (name, compressed, expected) in ZIPVectors.deflate {
            let size = bytes(expected).count
            guard size > 0 else { continue }
            XCTAssertThrowsError(try Inflate.inflate(bytes(compressed), maximumOutput: size - 1), name) { error in
                XCTAssertEqual(error as? InflateError, .outputTooLarge(limit: size - 1), name)
            }
        }
    }

    func testTruncatedInputIsRejectedAtEveryLength() {
        for (name, compressed, expected) in ZIPVectors.deflate {
            let input = bytes(compressed)
            let size = bytes(expected).count
            for length in 0..<input.count {
                // A cut stream must fail or, at worst, never return the full output as if complete.
                if let output = try? Inflate.inflate(Array(input[0..<length]), maximumOutput: size) {
                    XCTFail("\(name): accepted \(length) of \(input.count) bytes, returned \(output.count)")
                }
            }
        }
    }

    func testMalformedStreams() {
        XCTAssertThrowsError(try Inflate.inflate([], maximumOutput: 10)) { XCTAssertEqual($0 as? InflateError, .truncated) }
        // Block type 3 is reserved.
        XCTAssertThrowsError(try Inflate.inflate([0x07], maximumOutput: 10)) {
            XCTAssertEqual($0 as? InflateError, .invalidBlockType)
        }
        // Stored block whose length and its complement disagree.
        XCTAssertThrowsError(try Inflate.inflate([0x01, 0x05, 0x00, 0x00, 0x00], maximumOutput: 10)) {
            XCTAssertEqual($0 as? InflateError, .storedLengthMismatch)
        }
        // Fixed block that starts with a match: there is nothing to copy from.
        XCTAssertThrowsError(try Inflate.inflate([0x03, 0x02, 0x00], maximumOutput: 10)) {
            XCTAssertEqual($0 as? InflateError, .distanceTooFar)
        }
    }

    func testHuffmanTableValidation() {
        // Three codes of length 1 cannot exist.
        XCTAssertThrowsError(try Inflate.Huffman(lengths: [1, 1, 1], allowIncomplete: true))
        // One code of length 1 leaves the code incomplete.
        XCTAssertThrowsError(try Inflate.Huffman(lengths: [1, 0], allowIncomplete: false))
        XCTAssertNoThrow(try Inflate.Huffman(lengths: [1, 0], allowIncomplete: true))
        // Two codes that do not fill the code space are never allowed.
        XCTAssertThrowsError(try Inflate.Huffman(lengths: [2, 2], allowIncomplete: true))
        XCTAssertThrowsError(try Inflate.Huffman(lengths: [16], allowIncomplete: true))
        XCTAssertNoThrow(try Inflate.Huffman(lengths: [1, 2, 2], allowIncomplete: false))
    }
}

final class ZIPArchiveTests: XCTestCase {
    func testReadsStoredAndDeflatedEntriesAndSkipsDirectories() throws {
        let archive = try ZIPArchive(data: data(ZIPVectors.good))
        XCTAssertEqual(archive.entries.map(\.name), ["pass.json", "icon.png", "en.lproj/pass.strings"])
        let pass = try archive.contents(of: "pass.json")
        XCTAssertEqual(pass.count, ZIPVectors.passJSONByteCount)
        XCTAssertEqual(CRC32.checksum(pass), ZIPVectors.passJSONCRC32)
        XCTAssertEqual(Array(try archive.contents(of: "icon.png")), (0..<64).map { UInt8($0) })
        let strings = try archive.contents(of: "en.lproj/pass.strings")
        XCTAssertEqual(strings.count, ZIPVectors.stringsByteCount)
        XCTAssertTrue(String(decoding: strings, as: UTF8.self).hasPrefix("\"GATE\" = \"Вихід\";\n"))
        XCTAssertThrowsError(try archive.contents(of: "missing")) {
            XCTAssertEqual($0 as? ZIPError, .noSuchEntry("missing"))
        }
        XCTAssertThrowsError(try archive.contents(of: "en.lproj/")) {
            XCTAssertEqual($0 as? ZIPError, .noSuchEntry("en.lproj/"))
        }
    }

    func testUnsafeNamesAreRefused() {
        XCTAssertEqual(zipError(ZIPVectors.traversal), .unsafeName)
        XCTAssertEqual(zipError(ZIPVectors.absolute), .unsafeName)
        XCTAssertEqual(zipError(ZIPVectors.backslash), .unsafeName)
        XCTAssertEqual(zipError(ZIPVectors.dotComponent), .unsafeName)
    }

    func testNameRules() {
        for name in ["pass.json", "en.lproj/pass.strings", "a/b/c.png", "dir/", "файл.png", "a..b"] {
            XCTAssertTrue(ZIPArchive.isSafe(name), name)
        }
        for name in ["", "/a", "..", "../a", "a/../b", "a/..", "./a", "a//b", "a\\b", "C:/a", "a\u{0}b", "a\nb", "/",
                     String(repeating: "a", count: 256)] {
            XCTAssertFalse(ZIPArchive.isSafe(name), name)
        }
    }

    func testUnsupportedFeaturesAreRefused() {
        XCTAssertEqual(zipError(ZIPVectors.encrypted), .unsupported("encrypted entry"))
        XCTAssertEqual(zipError(ZIPVectors.badMethod), .unsupported("compression method 12"))
        XCTAssertEqual(zipError(ZIPVectors.symlink), .unsupported("symbolic link"))
        XCTAssertEqual(zipError(ZIPVectors.zip64), .unsupported("ZIP64"))
        XCTAssertEqual(zipError(ZIPVectors.duplicate), .duplicateName("pass.json"))
    }

    func testContentsMustMatchTheDeclaredSizeAndChecksum() {
        XCTAssertEqual(zipError(ZIPVectors.badCRC), .checksumMismatch(name: "pass.json"))
        XCTAssertEqual(zipError(ZIPVectors.declaredTooSmall), .sizeMismatch(name: "pass.json"))
        XCTAssertEqual(zipError(ZIPVectors.declaredTooLarge), .sizeMismatch(name: "pass.json"))
        XCTAssertEqual(zipError(ZIPVectors.storedSizeMismatch), .sizeMismatch(name: "pass.json"))
        XCTAssertEqual(zipError(ZIPVectors.corruptDeflate), .malformed("compressed data of pass.json"))
    }

    func testLimits() {
        XCTAssertEqual(zipError(ZIPVectors.ratioBomb), .suspiciousCompressionRatio(name: "zeros.bin"))
        XCTAssertEqual(zipError(ZIPVectors.good, limits: ZIPLimits(maximumArchiveBytes: 100)), .tooLarge(limit: 100))
        XCTAssertEqual(zipError(ZIPVectors.good, limits: ZIPLimits(maximumEntries: 3)), .tooManyEntries(limit: 3))
        XCTAssertEqual(zipError(ZIPVectors.good, limits: ZIPLimits(maximumEntryBytes: 100)),
                       .entryTooLarge(name: "pass.json", limit: 100))
        let total = ZIPVectors.passJSONByteCount + 10
        XCTAssertEqual(zipError(ZIPVectors.good, limits: ZIPLimits(maximumTotalBytes: total)), .totalTooLarge(limit: total))
        // The same archive is fine when the ratio limit is raised on purpose.
        XCTAssertNoThrow(try ZIPArchive(data: data(ZIPVectors.ratioBomb), limits: ZIPLimits(maximumRatio: 5000)))
    }

    func testNotAnArchive() {
        XCTAssertEqual(zipError(ZIPVectors.truncated), .notAZIPArchive)
        XCTAssertThrowsError(try ZIPArchive(data: Data())) { XCTAssertEqual($0 as? ZIPError, .notAZIPArchive) }
        XCTAssertThrowsError(try ZIPArchive(data: Data(repeating: 0x41, count: 5000))) {
            XCTAssertEqual($0 as? ZIPError, .notAZIPArchive)
        }
    }

    func testEveryPrefixAndEverySingleByteChangeIsHandledWithoutCrashing() {
        // The reader must throw or return data; it must never trap on hostile input.
        let good = bytes(ZIPVectors.good)
        for length in 0..<good.count {
            if let archive = try? ZIPArchive(data: Data(good[0..<length])) {
                for entry in archive.entries { _ = try? archive.contents(of: entry.name) }
            }
        }
        for index in 0..<good.count {
            for change: UInt8 in [0x01, 0x80, 0xFF] {
                var damaged = good
                damaged[index] ^= change
                if let archive = try? ZIPArchive(data: Data(damaged)) {
                    for entry in archive.entries { _ = try? archive.contents(of: entry.name) }
                }
            }
        }
    }
}

final class PKPassFileTests: XCTestCase {
    func testParsesABoardingPass() throws {
        let pass = try PKPassFile.parse(data(ZIPVectors.good))
        XCTAssertEqual(pass.passTypeIdentifier, "pass.com.example.air")
        XCTAssertEqual(pass.serialNumber, "ABC123")
        XCTAssertEqual(pass.organizationName, "Air One")
        XCTAssertEqual(pass.passDescription, "Boarding pass KBP–WAW")
        XCTAssertEqual(pass.style, .boardingPass)
        XCTAssertEqual(pass.expirationDate, "2027-01-31T10:00:00+02:00")
        XCTAssertEqual(pass.relevantDate, "2027-01-30T08:15:00+02:00")
        XCTAssertFalse(pass.voided)

        XCTAssertEqual(pass.barcodes.count, 2)
        XCTAssertEqual(pass.barcodes[0].symbology, .aztec)
        XCTAssertEqual(pass.barcodes[0].message, "M1TEST/PASSENGER EABC123 KBPWAWXX 0123 030Y012A0001 100")
        XCTAssertEqual(pass.barcodes[0].messageEncoding, "iso-8859-1")
        XCTAssertEqual(pass.barcodes[0].altText, "ABC123")
        XCTAssertNil(pass.barcodes[1].symbology)
        XCTAssertEqual(pass.barcodes[1].formatName, "PKBarcodeFormatUnknown")

        XCTAssertEqual(pass.fields.map(\.key), ["gate", "origin", "destination", "passenger", "seat", "group", "terms"])
        XCTAssertEqual(pass.fields[0], PassField(section: "headerFields", key: "gate", label: "GATE", value: "D12"))
        XCTAssertEqual(pass.fields[5].value, "3")   // a number in the pass is shown as text
        XCTAssertEqual(pass.fields[6].section, "backFields")
        XCTAssertEqual(pass.fields[6].value, "Умови перевезення")
    }

    func testBoardingPassBecomesAWalletItem() throws {
        let pass = try PKPassFile.parse(data(ZIPVectors.good))
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let item = try XCTUnwrap(pass.boardingPassItem(now: now))
        XCTAssertEqual(item.kind, .boardingPass)
        XCTAssertEqual(item.organization, "Air One")
        XCTAssertEqual(item.displayName, "Boarding pass KBP–WAW")
        XCTAssertEqual(item.source, .pkpass)
        guard case .boardingPass(let identity) = item.details else { return XCTFail("not a boarding pass") }
        XCTAssertEqual(identity.passTypeIdentifier, "pass.com.example.air")
        XCTAssertEqual(identity.serialNumber, "ABC123")
        XCTAssertEqual(identity.info.airline, "Air One")
        XCTAssertEqual(identity.info.importedAt, now)
        // The barcode of unknown format is left out; the text is copied unchanged.
        XCTAssertEqual(item.barcodes.count, 1)
        XCTAssertEqual(item.barcodes[0].symbology, .aztec)
        XCTAssertEqual(item.barcodes[0].payloadString, "M1TEST/PASSENGER EABC123 KBPWAWXX 0123 030Y012A0001 100")
        XCTAssertTrue(item.barcodes[0].isPrimary)
        XCTAssertNil(item.expiresOn)
        XCTAssertEqual(item.createdAt, now)
    }

    func testOtherStylesAndLegacyBarcode() throws {
        let json = """
        {"passTypeIdentifier":"pass.x","serialNumber":"1","organizationName":"Shop","voided":true,
         "barcode":{"format":"PKBarcodeFormatQR","message":" 00 12 "},
         "storeCard":{"primaryFields":[{"key":"balance","label":"Balance","value":12.5},{"label":"no key","value":"x"}]}}
        """
        let pass = try PKPassFile.parse(passJSON: Data(json.utf8))
        XCTAssertEqual(pass.style, .storeCard)
        XCTAssertTrue(pass.voided)
        XCTAssertEqual(pass.barcodes.count, 1)
        XCTAssertEqual(pass.barcodes[0].symbology, .qr)
        XCTAssertEqual(pass.barcodes[0].message, " 00 12 ")   // not trimmed
        XCTAssertEqual(pass.fields.count, 1)
        XCTAssertEqual(pass.fields[0].value, "12.5")
        XCTAssertNil(pass.boardingPassItem(now: Date()))
    }

    func testFormatNames() {
        XCTAssertEqual(PKPassFile.symbology(forFormat: "PKBarcodeFormatQR"), .qr)
        XCTAssertEqual(PKPassFile.symbology(forFormat: "PKBarcodeFormatPDF417"), .pdf417)
        XCTAssertEqual(PKPassFile.symbology(forFormat: "PKBarcodeFormatAztec"), .aztec)
        XCTAssertEqual(PKPassFile.symbology(forFormat: "PKBarcodeFormatCode128"), .code128)
        XCTAssertNil(PKPassFile.symbology(forFormat: "pkbarcodeformatqr"))
    }

    func testRejectsBadInput() {
        XCTAssertThrowsError(try PKPassFile.parse(data(ZIPVectors.noPassJSON))) {
            XCTAssertEqual($0 as? PKPassError, .noPassJSON)
        }
        XCTAssertThrowsError(try PKPassFile.parse(passJSON: Data("[1,2]".utf8))) {
            XCTAssertEqual($0 as? PKPassError, .invalidPassJSON)
        }
        XCTAssertThrowsError(try PKPassFile.parse(passJSON: Data("{not json".utf8))) {
            XCTAssertEqual($0 as? PKPassError, .invalidPassJSON)
        }
        XCTAssertThrowsError(try PKPassFile.parse(passJSON: Data(#"{"passTypeIdentifier":"p","serialNumber":""}"#.utf8))) {
            XCTAssertEqual($0 as? PKPassError, .missingIdentifier)
        }
        XCTAssertThrowsError(try PKPassFile.parse(data(ZIPVectors.traversal))) {
            XCTAssertEqual($0 as? ZIPError, .unsafeName)
        }
    }

    func testFieldCountIsLimited() throws {
        let fields = (0..<150).map { #"{"key":"k\#($0)","value":"v"}"# }.joined(separator: ",")
        let json = #"{"passTypeIdentifier":"p","serialNumber":"s","generic":{"backFields":[\#(fields)]}}"#
        XCTAssertEqual(try PKPassFile.parse(passJSON: Data(json.utf8)).fields.count, PKPassFile.maximumFields)
    }
}
