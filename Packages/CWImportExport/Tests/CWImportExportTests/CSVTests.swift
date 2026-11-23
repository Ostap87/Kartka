import XCTest
@testable import CWImportExport

final class CSVReadTests: XCTestCase {
    func testPlainRows() throws {
        XCTAssertEqual(try CSV.parse("a,b,c\r\n1,2,3\r\n"), [["a", "b", "c"], ["1", "2", "3"]])
        XCTAssertEqual(try CSV.parse("a,b\n1,2"), [["a", "b"], ["1", "2"]])
        XCTAssertEqual(try CSV.parse("a,b\r1,2\r"), [["a", "b"], ["1", "2"]])
        XCTAssertEqual(try CSV.parse(""), [])
    }

    func testEmptyFieldsAndBlankLines() throws {
        XCTAssertEqual(try CSV.parse("a,,c\n,,\n"), [["a", "", "c"], ["", "", ""]])
        XCTAssertEqual(try CSV.parse("a,"), [["a", ""]])
        XCTAssertEqual(try CSV.parse("a\n\nb\n"), [["a"], [""], ["b"]])
        XCTAssertEqual(try CSV.parse("\"\""), [[""]])
    }

    func testQuotedFields() throws {
        let text = "name,note\r\n\"Сільпо, Київ\",\"рядок 1\r\nрядок 2\"\r\n\"say \"\"hi\"\"\",x\r\n"
        XCTAssertEqual(try CSV.parse(text), [["name", "note"], ["Сільпо, Київ", "рядок 1\r\nрядок 2"], ["say \"hi\"", "x"]])
    }

    func testValuesAreNotInterpreted() throws {
        // Leading zeros, spaces and formula-like text come back exactly as written.
        XCTAssertEqual(try CSV.parse("0012345, 12 ,=1+1,+380501234567"), [["0012345", " 12 ", "=1+1", "+380501234567"]])
        // A quote inside an unquoted field is text.
        XCTAssertEqual(try CSV.parse("5\" disk,b"), [["5\" disk", "b"]])
    }

    func testOtherDelimitersAndBOM() throws {
        XCTAssertEqual(try CSV.parse("a;b;\"c;d\"\n", delimiter: ";"), [["a", "b", "c;d"]])
        XCTAssertEqual(try CSV.parse("a\tb\n", delimiter: "\t"), [["a", "b"]])
        XCTAssertEqual(try CSV.parse("\u{FEFF}a,b\n"), [["a", "b"]])
    }

    func testMalformedQuotes() {
        XCTAssertThrowsError(try CSV.parse("a,\"open\nb,c")) { XCTAssertEqual($0 as? CSVError, .unterminatedQuote(row: 1)) }
        XCTAssertThrowsError(try CSV.parse("x\n\"a\"b,c")) { XCTAssertEqual($0 as? CSVError, .textAfterClosingQuote(row: 2)) }
    }

    func testLimits() {
        let limits = CSVLimits(maximumBytes: 64, maximumRows: 2, maximumColumns: 3, maximumFieldCharacters: 5)
        XCTAssertThrowsError(try CSV.parse(String(repeating: "a,", count: 40), limits: limits)) {
            XCTAssertEqual($0 as? CSVError, .tooLarge(limit: 64))
        }
        XCTAssertThrowsError(try CSV.parse("1\n2\n3\n", limits: limits)) { XCTAssertEqual($0 as? CSVError, .tooManyRows(limit: 2)) }
        XCTAssertThrowsError(try CSV.parse("a,b,c,d\n", limits: limits)) { XCTAssertEqual($0 as? CSVError, .tooManyColumns(row: 1, limit: 3)) }
        XCTAssertThrowsError(try CSV.parse("ok\nabcdef\n", limits: limits)) { XCTAssertEqual($0 as? CSVError, .fieldTooLong(row: 2, limit: 5)) }
        XCTAssertNoThrow(try CSV.parse("abcde,b,c\n1,2,3\n", limits: limits))
    }
}

final class CSVWriteTests: XCTestCase {
    func testQuotingRules() {
        let rows = [["a", "b,c", "say \"hi\"", "line1\nline2", " padded "]]
        XCTAssertEqual(CSV.write(rows, neutralizeFormulas: false),
                       "a,\"b,c\",\"say \"\"hi\"\"\",\"line1\nline2\",\" padded \"\r\n")
    }

    func testRoundTripWithoutNeutralizing() throws {
        let rows = [["Організація", "Номер", "Нотатка"],
                    ["Сільпо, Київ", "0012 3456", "рядок 1\nрядок 2"],
                    ["АТБ", "-15", "=SUM(A1)"],
                    ["", "\"", " "]]
        XCTAssertEqual(try CSV.parse(CSV.write(rows, neutralizeFormulas: false)), rows)
        XCTAssertEqual(try CSV.parse(CSV.write(rows, delimiter: ";", neutralizeFormulas: false), delimiter: ";"), rows)
    }

    func testFormulaNeutralizing() throws {
        let rows = [["=1+1", "+380501234567", "-5", "@user", "\tx", "plain", "a=b"]]
        let text = CSV.write(rows)
        XCTAssertEqual(try CSV.parse(text), [["'=1+1", "'+380501234567", "'-5", "'@user", "'\tx", "plain", "a=b"]])
    }
}
