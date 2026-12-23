import XCTest
@testable import CWBarcode

// Check digits below were computed with an independent Node.js implementation
// of the GS1 mod-10 rule. Bar patterns are checked two ways: structural rules
// of each symbology here, and a real decode by zbar in CI (cwbarcode-dump).

final class GS1Tests: XCTestCase {
    func testCheckDigits() throws {
        XCTAssertEqual(try GS1.checkDigit(forBody: "400638133393"), 1)
        XCTAssertEqual(try GS1.checkDigit(forBody: "590123412345"), 7)
        XCTAssertEqual(try GS1.checkDigit(forBody: "03600029145"), 2)
        XCTAssertEqual(try GS1.checkDigit(forBody: "7351353"), 7)
        XCTAssertEqual(try GS1.checkDigit(forBody: "1001234567890"), 2)
        XCTAssertEqual(try GS1.checkDigit(forBody: "000000000000"), 0)
        XCTAssertEqual(try GS1.checkDigit(forBody: "1234567"), 0)
    }

    func testValidation() {
        XCTAssertTrue(GS1.hasValidCheckDigit("4006381333931"))
        XCTAssertFalse(GS1.hasValidCheckDigit("4006381333932"))
        XCTAssertTrue(GS1.hasValidCheckDigit("036000291452"))
        XCTAssertFalse(GS1.hasValidCheckDigit("40063813A3931"))
        XCTAssertFalse(GS1.hasValidCheckDigit(""))
        XCTAssertFalse(GS1.hasValidCheckDigit("7"))
    }

    func testNonASCIIDigitsAreRejected() {
        // Arabic-Indic digits must not be silently converted.
        XCTAssertThrowsError(try GS1.checkDigit(forBody: "٤٠٠٦٣٨١"))
        XCTAssertFalse(GS1.hasValidCheckDigit("٤٠٠٦٣٨١٣٣٣٩٣١"))
    }
}

final class EANTests: XCTestCase {
    func testTablesAreConsistent() {
        XCTAssertEqual(EANTables.setA.count, 10)
        XCTAssertEqual(Set(EANTables.setA).count, 10)
        for digit in 0..<10 {
            let a = EANTables.setA[digit], b = EANTables.setB[digit], c = EANTables.setC[digit]
            XCTAssertEqual(a.count, 7)
            // Set A starts with a space and ends with a bar; it has an odd number of bars.
            XCTAssertEqual(a.first, "0"); XCTAssertEqual(a.last, "1")
            XCTAssertEqual(a.filter { $0 == "1" }.count % 2, 1, "set A digit \(digit) must have odd parity")
            // Set C starts with a bar and ends with a space; even parity.
            XCTAssertEqual(c.first, "1"); XCTAssertEqual(c.last, "0")
            XCTAssertEqual(c.filter { $0 == "1" }.count % 2, 0)
            // Set B starts with a space and ends with a bar; even parity.
            XCTAssertEqual(b.first, "0"); XCTAssertEqual(b.last, "1")
            XCTAssertEqual(b.filter { $0 == "1" }.count % 2, 0)
            // Every code is made of exactly 4 runs (2 bars, 2 spaces).
            for code in [a, b, c] { XCTAssertEqual(runs(code), 4, "digit \(digit) code \(code)") }
        }
        // All 30 codes are distinct, so a decoder can tell digit and set apart.
        XCTAssertEqual(Set(EANTables.setA + EANTables.setB + EANTables.setC).count, 30)
        // Parity table: first digit 0 uses only set A; every other row has 3 A and 3 B and starts with A.
        XCTAssertEqual(EANTables.leftParity[0], "AAAAAA")
        XCTAssertEqual(Set(EANTables.leftParity).count, 10)
        for row in EANTables.leftParity.dropFirst() {
            XCTAssertEqual(row.filter { $0 == "B" }.count, 3)
            XCTAssertEqual(row.first, "A")
        }
    }

    private func runs(_ code: String) -> Int {
        var count = 0
        var previous: Character?
        for character in code where character != previous {
            count += 1
            previous = character
        }
        return count
    }

    func testEAN13Structure() throws {
        let pattern = try EAN13.encode("4006381333931")
        let bits = pattern.bitString
        XCTAssertEqual(bits.count, 95)
        XCTAssertTrue(bits.hasPrefix("101"))
        XCTAssertTrue(bits.hasSuffix("101"))
        let centre = bits.index(bits.startIndex, offsetBy: 45)
        XCTAssertEqual(String(bits[centre..<bits.index(centre, offsetBy: 5)]), "01010")
        XCTAssertGreaterThanOrEqual(pattern.quietZoneModules, 10)
        // First data digit after the guard: digit 0 in set A (first digit 4 → parity ABAABB).
        let first = bits.index(bits.startIndex, offsetBy: 3)
        XCTAssertEqual(String(bits[first..<bits.index(first, offsetBy: 7)]), EANTables.setA[0])
    }

    func testEAN13Rejections() {
        XCTAssertThrowsError(try EAN13.encode("400638133393")) { XCTAssertEqual($0 as? BarcodeError, .invalidLength(actual: 12)) }
        XCTAssertThrowsError(try EAN13.encode("4006381333932")) { XCTAssertEqual($0 as? BarcodeError, .wrongCheckDigit(expected: 1, actual: 2)) }
        XCTAssertThrowsError(try EAN13.encode("40063813 3393")) { XCTAssertEqual($0 as? BarcodeError, .invalidCharacter(" ")) }
        XCTAssertThrowsError(try EAN13.encode(""))
    }

    func testLeadingZerosArePreserved() throws {
        let zeros = try EAN13.encode("0000000000000")
        XCTAssertEqual(zeros.modules.count, 95)
        XCTAssertNotEqual(zeros, try EAN13.encode("4006381333931"))
    }

    func testUPCAIsEAN13WithLeadingZero() throws {
        XCTAssertEqual(try UPCA.encode("036000291452"), try EAN13.encode("0036000291452"))
        XCTAssertThrowsError(try UPCA.encode("0036000291452"))
        XCTAssertThrowsError(try UPCA.encode("036000291453"))
    }

    func testEAN8() throws {
        let bits = try EAN8.encode("73513537").bitString
        XCTAssertEqual(bits.count, 67)
        XCTAssertTrue(bits.hasPrefix("101" + EANTables.setA[7]))
        XCTAssertTrue(bits.hasSuffix(EANTables.setC[7] + "101"))
        XCTAssertThrowsError(try EAN8.encode("73513538"))
        XCTAssertThrowsError(try EAN8.encode("7351353"))
    }
}

final class Code39Tests: XCTestCase {
    func testTable() {
        XCTAssertEqual(Code39.patterns.count, 43)
        let all = Array(Code39.patterns.values) + [Code39.startStop]
        XCTAssertEqual(Set(all).count, 44, "every character pattern must be unique")
        for pattern in all {
            XCTAssertEqual(pattern.count, 9)
            XCTAssertEqual(pattern.filter { $0 == "w" }.count, 3, "\(pattern) must have exactly 3 wide elements")
        }
    }

    func testEncodeLength() throws {
        // Each character: 6 narrow + 3 wide (3 modules) = 15 modules, plus 1 gap between characters.
        let pattern = try Code39.encode("AB-12")
        XCTAssertEqual(pattern.modules.count, 7 * 15 + 6)
        XCTAssertEqual(pattern.modules.first, true)
        XCTAssertEqual(pattern.modules.last, true)
    }

    func testValueIsNotChanged() {
        XCTAssertThrowsError(try Code39.encode("abc")) { XCTAssertEqual($0 as? BarcodeError, .invalidCharacter("a")) }
        XCTAssertThrowsError(try Code39.encode("A*B")) { XCTAssertEqual($0 as? BarcodeError, .invalidCharacter("*")) }
        XCTAssertThrowsError(try Code39.encode(""))
        XCTAssertTrue(Code39.canEncode("CARD 0012-34.5/+%$"))
        XCTAssertFalse(Code39.canEncode("card"))
        XCTAssertFalse(Code39.canEncode(""))
    }
}

final class ITFTests: XCTestCase {
    func testTable() {
        XCTAssertEqual(Set(ITF.patterns).count, 10)
        for pattern in ITF.patterns {
            XCTAssertEqual(pattern.count, 5)
            XCTAssertEqual(pattern.filter { $0 == "w" }.count, 2)
        }
    }

    func testEncodeLength() throws {
        // Start 4 + per pair (2 digits × (3 narrow + 2 wide×3) = 18) + stop 5.
        XCTAssertEqual(try ITF.encode("1234").modules.count, 4 + 2 * 18 + 5)
        XCTAssertEqual(try ITF.encode("00").modules.count, 4 + 18 + 5)
    }

    func testRejections() {
        XCTAssertThrowsError(try ITF.encode("123")) { XCTAssertEqual($0 as? BarcodeError, .invalidLength(actual: 3)) }
        XCTAssertThrowsError(try ITF.encode(""))
        XCTAssertThrowsError(try ITF.encode("12A4"))
        XCTAssertNoThrow(try ITF.encodeITF14("10012345678902"))
        XCTAssertThrowsError(try ITF.encodeITF14("10012345678903"))
        XCTAssertThrowsError(try ITF.encodeITF14("1234"))
    }
}

final class Code39ExactnessTests: XCTestCase {
    func testLookAlikeCodePointIsNotEncodedAsALetter() {
        // U+212A KELVIN SIGN compares equal to "K" in Swift, but it is another code point.
        let kelvin = "\u{212A}"
        XCTAssertTrue(Code39.canEncode("K"))
        XCTAssertFalse(Code39.canEncode(kelvin))
        XCTAssertFalse(Code39.canEncode("A" + kelvin))
        XCTAssertThrowsError(try Code39.encode(kelvin))
        XCTAssertThrowsError(try Code39.encode("1\u{301}"))
        XCTAssertNoThrow(try Code39.encode("K-1"))
    }
}

// Code 128, UPC-E and Codabar. The bar tables are checked for the structural
// rules of each symbology here; that the tables are the right ones is shown
// by zbar decoding samples that use every entry (cwbarcode-dump in CI).

final class Code128Tests: XCTestCase {
    func testTableStructure() {
        XCTAssertEqual(Code128.patterns.count, 107)
        XCTAssertEqual(Set(Code128.patterns).count, 107)
        for (value, pattern) in Code128.patterns.enumerated() {
            let widths = pattern.utf8.map { Int($0) - 48 }
            XCTAssertTrue(widths.allSatisfy { (1...4).contains($0) }, "value \(value)")
            if value == Code128.stop {
                XCTAssertEqual(widths.count, 7)
                XCTAssertEqual(widths.reduce(0, +), 13)
            } else {
                XCTAssertEqual(widths.count, 6, "value \(value)")
                XCTAssertEqual(widths.reduce(0, +), 11, "value \(value)")
                // ISO/IEC 15417: the bars of a character total an even number of modules.
                XCTAssertEqual((widths[0] + widths[2] + widths[4]) % 2, 0, "value \(value)")
            }
        }
    }

    private func values(_ text: String, gs1: Bool = false) throws -> [Int] {
        try Code128.symbolValues((gs1 ? [.fnc1] : []) + Code128.units(of: text, gs1: gs1))
    }

    func testCodeSetChoice() throws {
        XCTAssertEqual(try values("AB"), [104, 33, 34])                       // start B
        XCTAssertEqual(try values("1234"), [105, 12, 34])                     // start C
        XCTAssertEqual(try values("12"), [105, 12])
        XCTAssertEqual(try values("1"), [104, 17])
        XCTAssertEqual(try values("123"), [105, 12, 100, 19])                 // as short as set B alone; C is preferred on a tie
        XCTAssertEqual(try values("A\u{1D}B"), [103, 33, 93, 34])             // start A
        XCTAssertEqual(try values("ab\u{1D}cd"), [104, 65, 66, 98, 93, 67, 68])   // shift for one control character
        XCTAssertEqual(try values("ab\u{01}\u{02}\u{03}"), [104, 65, 66, 101, 65, 66, 67])   // change to A
        XCTAssertEqual(try values("AB123456"), [104, 33, 34, 99, 12, 34, 56]) // change to C
        XCTAssertEqual(try values("123456A"), [105, 12, 34, 56, 100, 33])     // change to B
        XCTAssertEqual(try values("0012"), [105, 0, 12])                      // leading zeros are data
    }

    func testEveryASCIICharacterIsEncodable() throws {
        for code in UInt8(0)...127 {
            let text = String(Character(Unicode.Scalar(code)))
            let symbols = try values(text)
            XCTAssertEqual(symbols.count, 2)
            XCTAssertEqual(symbols[1], code < 32 ? Int(code) + 64 : Int(code) - 32)
            XCTAssertEqual(symbols[0], code < 32 ? 103 : 104)
        }
    }

    func testGS1() throws {
        XCTAssertEqual(try values("0112", gs1: true), [105, 102, 1, 12])
        XCTAssertEqual(try values("10AB\u{1D}21", gs1: true), [105, 102, 10, 100, 33, 34, 102, 18, 17])
        // Without GS1 mode the same byte is the control character GS, not FNC1.
        XCTAssertEqual(try values("\u{1D}"), [103, 93])
    }

    func testCheckCharacterAndLength() throws {
        // Start value, then each value times its position, modulo 103.
        XCTAssertEqual(Code128.checkValue([104, 33, 34]), (104 + 33 + 2 * 34) % 103)
        let pattern = try Code128.encode("1234")
        XCTAssertEqual(pattern.modules.count, 3 * 11 + 11 + 13)               // start, 2 data, check, stop
        XCTAssertEqual(pattern.modules.first, true)
        XCTAssertEqual(pattern.modules.last, true)
        XCTAssertEqual(pattern.quietZoneModules, 10)
        XCTAssertEqual(String(pattern.bitString.prefix(11)), "11010011100")  // start C: 2 1 1 2 3 2
        XCTAssertEqual(String(pattern.bitString.suffix(13)), "1100011101011") // stop: 2 3 3 1 1 1 2
    }

    func testRejections() {
        XCTAssertThrowsError(try Code128.encode("")) { XCTAssertEqual($0 as? BarcodeError, .invalidLength(actual: 0)) }
        XCTAssertThrowsError(try Code128.encodeGS1(""))
        XCTAssertThrowsError(try Code128.encode("é")) { XCTAssertEqual($0 as? BarcodeError, .invalidCharacter("é")) }
        XCTAssertThrowsError(try Code128.encode("12３4"))                      // full-width digit
    }
}

final class UPCETests: XCTestCase {
    func testExpansionToUPCA() throws {
        // Check digits computed by hand from the GS1 rule; the first two are the
        // examples commonly printed for UPC-E.
        XCTAssertEqual(try UPCE.upcA(for: "01234565"), "012345000065")
        XCTAssertEqual(try UPCE.upcA(for: "04252614"), "042100005264")
        XCTAssertEqual(try UPCE.upcA(for: "12345639"), "123400000569")
        XCTAssertEqual(try UPCE.upcA(for: "09876547"), "098760000057")
        XCTAssertEqual(try UPCE.upcA(for: "00000000"), "000000000000")
        for value in ["012345000065", "042100005264", "123400000569", "098760000057"] {
            XCTAssertTrue(GS1.hasValidCheckDigit(value))
        }
    }

    func testParityTableIsTheEAN13TableExchanged() {
        // Digit 0 is the exception: EAN-13 uses set A six times, which could not
        // be told apart from a right half, so UPC-E has its own row.
        XCTAssertEqual(UPCE.parityForNumberSystem0[0], "BBBAAA")
        XCTAssertEqual(Set(UPCE.parityForNumberSystem0).count, 10)
        for row in UPCE.parityForNumberSystem0 { XCTAssertEqual(row.filter { $0 == "A" }.count, 3) }
        for digit in 1..<10 {
            let exchanged = String(EANTables.leftParity[digit].map { $0 == "A" ? Character("B") : Character("A") })
            XCTAssertEqual(UPCE.parityForNumberSystem0[digit], exchanged)
        }
    }

    func testStructure() throws {
        let pattern = try UPCE.encode("01234565")
        XCTAssertEqual(pattern.modules.count, 51)
        XCTAssertEqual(String(pattern.bitString.prefix(3)), "101")
        XCTAssertEqual(String(pattern.bitString.suffix(6)), "010101")
        // Check digit 5, number system 0: B A A B B A.
        let bits = pattern.bitString
        let middle = (0..<6).map { index -> String in
            let start = bits.index(bits.startIndex, offsetBy: 3 + index * 7)
            return String(bits[start..<bits.index(start, offsetBy: 7)])
        }
        XCTAssertEqual(middle, [EANTables.setB[1], EANTables.setA[2], EANTables.setA[3],
                                EANTables.setB[4], EANTables.setB[5], EANTables.setA[6]])
        // Number system 1 exchanges the sets: check digit 9 gives A B B A B A.
        XCTAssertEqual(String(try UPCE.encode("12345639").bitString.dropFirst(3).prefix(7)), EANTables.setA[2])
    }

    func testRejections() {
        XCTAssertThrowsError(try UPCE.encode("01234566")) {
            XCTAssertEqual($0 as? BarcodeError, .wrongCheckDigit(expected: 5, actual: 6))
        }
        XCTAssertThrowsError(try UPCE.encode("21234565")) { XCTAssertEqual($0 as? BarcodeError, .invalidCharacter("2")) }
        XCTAssertThrowsError(try UPCE.encode("0123456")) { XCTAssertEqual($0 as? BarcodeError, .invalidLength(actual: 7)) }
        XCTAssertThrowsError(try UPCE.encode("0123456A"))
    }
}

final class CodabarTests: XCTestCase {
    func testTable() {
        XCTAssertEqual(Codabar.patterns.count, 20)
        XCTAssertEqual(Set(Codabar.patterns.values).count, 20)
        for (character, pattern) in Codabar.patterns {
            XCTAssertEqual(pattern.count, 7, "\(character)")
            let wide = pattern.filter { $0 == "w" }.count
            // Digits, - and $ have two wide elements; the others have three.
            XCTAssertEqual(wide, "0123456789-$".contains(character) ? 2 : 3, "\(character)")
        }
    }

    func testEncodeLength() throws {
        // Narrow elements are 1 module, wide ones 3, and one narrow space separates characters.
        let pattern = try Codabar.encode("A12B")
        let width: (Character) -> Int = { Codabar.patterns[$0]!.reduce(0) { $0 + ($1 == "w" ? 3 : 1) } }
        XCTAssertEqual(pattern.modules.count, width("A") + width("1") + width("2") + width("B") + 3)
        XCTAssertEqual(pattern.modules.first, true)
        XCTAssertEqual(pattern.modules.last, true)
    }

    func testRejections() {
        XCTAssertThrowsError(try Codabar.encode("1234"))                       // no start and stop
        XCTAssertThrowsError(try Codabar.encode("A1234"))                      // no stop
        XCTAssertThrowsError(try Codabar.encode("A12A34B"))                    // a letter inside
        XCTAssertThrowsError(try Codabar.encode("a1234b"))                     // lowercase is not changed to uppercase
        XCTAssertThrowsError(try Codabar.encode("A"))
        XCTAssertThrowsError(try Codabar.encode(""))
        XCTAssertThrowsError(try Codabar.encode("A12 34B"))
        XCTAssertNoThrow(try Codabar.encode("AB"))
    }
}

final class Code39ExtendedTests: XCTestCase {
    func testPairs() throws {
        // Spot values from the ISO/IEC 16388 Full ASCII table.
        XCTAssertEqual(try Code39.fullASCIIExpansion("a"), "+A")
        XCTAssertEqual(try Code39.fullASCIIExpansion("z"), "+Z")
        XCTAssertEqual(try Code39.fullASCIIExpansion("\u{00}"), "%U")
        XCTAssertEqual(try Code39.fullASCIIExpansion("\u{01}\u{1A}"), "$A$Z")
        XCTAssertEqual(try Code39.fullASCIIExpansion("\u{1B}\u{1F}"), "%A%E")
        XCTAssertEqual(try Code39.fullASCIIExpansion("!,"), "/A/L")
        XCTAssertEqual(try Code39.fullASCIIExpansion("/:"), "/O/Z")
        XCTAssertEqual(try Code39.fullASCIIExpansion(";?@"), "%F%J%V")
        XCTAssertEqual(try Code39.fullASCIIExpansion("[_`"), "%K%O%W")
        XCTAssertEqual(try Code39.fullASCIIExpansion("{~\u{7F}"), "%P%S%T")
        XCTAssertEqual(try Code39.fullASCIIExpansion("$%+"), "/D/E/K")           // literal $ % + need pairs
        XCTAssertEqual(try Code39.fullASCIIExpansion("AB-12. Z"), "AB-12. Z")   // plain Code 39 is unchanged
        XCTAssertEqual(try Code39.fullASCIIExpansion("Card-0012"), "C+A+R+D-0012")
    }

    func testEveryCharacterHasItsOwnDrawablePair() throws {
        var seen = Set<String>()
        for code in UInt8(0)...127 {
            let pair = Code39.fullASCIIPair(for: code)
            XCTAssertTrue(seen.insert(pair).inserted, "pair \(pair) is used twice")
            XCTAssertTrue(Code39.canEncode(pair), "\(code)")
            XCTAssertTrue(pair.count == 1 || "$%/+".contains(pair.first!), "\(code)")
            // A one-character pair is the character itself and is never one of $ % / +.
            if pair.count == 1 { XCTAssertEqual(pair.unicodeScalars.first?.value, UInt32(code)) }
        }
        XCTAssertEqual(try Code39.encodeFullASCII("a").modules, try Code39.encode("+A").modules)
    }

    func testFullASCIIRejections() {
        XCTAssertThrowsError(try Code39.encodeFullASCII(""))
        XCTAssertThrowsError(try Code39.encodeFullASCII("é")) { XCTAssertEqual($0 as? BarcodeError, .invalidCharacter("é")) }
    }

    func testMod43() throws {
        // C=12 O=24 D=13 E=14 3=3 9=9 → 75; 75 mod 43 = 32 → "W".
        XCTAssertEqual(try Code39.mod43CheckCharacter(forBody: "CODE39"), "W")
        // 1+2+3+4+5 = 15 → "F".
        XCTAssertEqual(try Code39.mod43CheckCharacter(forBody: "12345"), "F")
        XCTAssertEqual(try Code39.mod43CheckCharacter(forBody: "0"), "0")
        XCTAssertEqual(Code39.alphabet.count, 43)
        XCTAssertEqual(Set(Code39.alphabet), Set(Code39.patterns.keys))
        XCTAssertThrowsError(try Code39.mod43CheckCharacter(forBody: "abc"))
        XCTAssertThrowsError(try Code39.mod43CheckCharacter(forBody: ""))
    }
}
