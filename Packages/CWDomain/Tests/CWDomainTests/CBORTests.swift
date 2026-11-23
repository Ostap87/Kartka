import XCTest
@testable import CWDomain

final class CBORTests: XCTestCase {
    private func hex(_ text: String) -> Data {
        var out = Data()
        var index = text.startIndex
        while index < text.endIndex {
            let next = text.index(index, offsetBy: 2)
            out.append(UInt8(text[index..<next], radix: 16)!)
            index = next
        }
        return out
    }

    private func hexString(_ data: Data) -> String {
        data.map { byte in
            let text = String(byte, radix: 16)
            return text.count == 1 ? "0" + text : text
        }.joined()
    }

    // MARK: Published vectors (RFC 8949 Appendix A)

    func testAppendixASupportedItemsRoundTrip() throws {
        XCTAssertEqual(CBORAppendixA.supported.count, 36)
        for vector in CBORAppendixA.supported {
            let value = try CBOR.decode(hex(vector))
            XCTAssertEqual(hexString(try CBOR.encode(value)), vector, "re-encoding \(vector)")
        }
    }

    func testAppendixAUnsupportedItemsAreRefused() {
        XCTAssertEqual(CBORAppendixA.unsupported.count, 46)
        for vector in CBORAppendixA.unsupported {
            XCTAssertThrowsError(try CBOR.decode(hex(vector)), "must refuse \(vector)")
        }
    }

    func testKnownValues() throws {
        // Values and encodings as listed in RFC 8949 Appendix A.
        XCTAssertEqual(try CBOR.decode(hex("1903e8")), .unsigned(1000))
        XCTAssertEqual(try CBOR.decode(hex("3903e7")), .int(-1000))
        XCTAssertEqual(try CBOR.decode(hex("3903e7")).int64, -1000)
        XCTAssertEqual(try CBOR.decode(hex("1bffffffffffffffff")), .unsigned(UInt64.max))
        XCTAssertNil(try CBOR.decode(hex("1bffffffffffffffff")).int64)
        XCTAssertEqual(try CBOR.decode(hex("6449455446")), .text("IETF"))
        XCTAssertEqual(try CBOR.decode(hex("62c3bc")), .text("ü"))
        XCTAssertEqual(try CBOR.decode(hex("4401020304")), .bytes(Data([1, 2, 3, 4])))
        XCTAssertEqual(try CBOR.decode(hex("83010203")), .array([.unsigned(1), .unsigned(2), .unsigned(3)]))
        XCTAssertEqual(try CBOR.decode(hex("a201020304")),
                       .map([CBORPair(.unsigned(1), .unsigned(2)), CBORPair(.unsigned(3), .unsigned(4))]))
        XCTAssertEqual(hexString(try CBOR.encode(.bool(true))), "f5")
        XCTAssertEqual(hexString(try CBOR.encode(.int(-1))), "20")
        XCTAssertEqual(CBORValue.int(Int64.min).int64, Int64.min)
        XCTAssertEqual(CBORValue.int(Int64.max).int64, Int64.max)
    }

    // MARK: Canonical form

    func testEncoderSortsMapKeysBytewise() throws {
        // Keys given out of order: 10, "a", 1, "aa", 100 → canonical order is by encoded bytes:
        // 01, 0a, 1864, 6161, 626161.
        let map = CBORValue.map([
            CBORPair(.unsigned(10), .bool(true)),
            CBORPair(.text("a"), .bool(true)),
            CBORPair(.unsigned(1), .bool(true)),
            CBORPair(.text("aa"), .bool(true)),
            CBORPair(.unsigned(100), .bool(true))
        ])
        XCTAssertEqual(hexString(try CBOR.encode(map)), "a501f50af51864f56161f5626161f5")
    }

    func testEncoderRefusesDuplicateKeys() {
        let map = CBORValue.map([CBORPair(.unsigned(1), .bool(true)), CBORPair(.unsigned(1), .bool(false))])
        XCTAssertThrowsError(try CBOR.encode(map)) { XCTAssertEqual($0 as? CBORError, .duplicateKey) }
    }

    func testDecoderRefusesNonCanonicalInput() {
        // 0 encoded with one extra byte, 255 in two bytes, 1 in eight bytes.
        for bad in ["1800", "1817", "1900ff", "1a0000ffff", "1b00000000ffffffff", "1b0000000000000001"] {
            XCTAssertThrowsError(try CBOR.decode(hex(bad)), bad) { XCTAssertEqual($0 as? CBORError, .nonCanonical) }
        }
        // String length not in shortest form.
        XCTAssertThrowsError(try CBOR.decode(hex("780161"))) { XCTAssertEqual($0 as? CBORError, .nonCanonical) }
        // Map keys out of order, and a duplicate key.
        XCTAssertThrowsError(try CBOR.decode(hex("a203040102"))) { XCTAssertEqual($0 as? CBORError, .unsortedOrDuplicateKey) }
        XCTAssertThrowsError(try CBOR.decode(hex("a201020103"))) { XCTAssertEqual($0 as? CBORError, .unsortedOrDuplicateKey) }
    }

    // MARK: Hostile input

    func testTruncatedAndTrailing() {
        XCTAssertThrowsError(try CBOR.decode(Data())) { XCTAssertEqual($0 as? CBORError, .truncated) }
        XCTAssertThrowsError(try CBOR.decode(hex("19"))) { XCTAssertEqual($0 as? CBORError, .truncated) }
        XCTAssertThrowsError(try CBOR.decode(hex("62c3"))) { XCTAssertEqual($0 as? CBORError, .truncated) }
        XCTAssertThrowsError(try CBOR.decode(hex("8301"))) { XCTAssertEqual($0 as? CBORError, .truncated) }
        XCTAssertThrowsError(try CBOR.decode(hex("0000"))) { XCTAssertEqual($0 as? CBORError, .trailingBytes) }
    }

    func testHugeDeclaredLengthsDoNotAllocate() {
        // A byte string, an array and a map that each claim 2^32 or more elements.
        XCTAssertThrowsError(try CBOR.decode(hex("5b0000000100000000"))) { XCTAssertEqual($0 as? CBORError, .truncated) }
        XCTAssertThrowsError(try CBOR.decode(hex("9b0000000100000000"))) { XCTAssertEqual($0 as? CBORError, .truncated) }
        XCTAssertThrowsError(try CBOR.decode(hex("bb0000000100000000"))) { XCTAssertEqual($0 as? CBORError, .truncated) }
    }

    func testInvalidUTF8() {
        XCTAssertThrowsError(try CBOR.decode(hex("62c328"))) { XCTAssertEqual($0 as? CBORError, .invalidUTF8) }
    }

    func testDepthLimit() throws {
        // 17 nested arrays are allowed (depth 0…16); 18 are not.
        func nested(_ levels: Int) -> Data {
            Data([UInt8](repeating: 0x81, count: levels - 1) + [0x80])
        }
        XCTAssertNoThrow(try CBOR.decode(nested(17)))
        XCTAssertThrowsError(try CBOR.decode(nested(18))) { XCTAssertEqual($0 as? CBORError, .depthExceeded) }
        var value = CBORValue.array([])
        for _ in 0..<17 { value = .array([value]) }
        XCTAssertThrowsError(try CBOR.encode(value)) { XCTAssertEqual($0 as? CBORError, .depthExceeded) }
    }

    func testSizeLimit() {
        let big = Data([0x5A, 0x00, 0x10, 0x00, 0x00]) + Data(count: 1 << 20)
        XCTAssertThrowsError(try CBOR.decode(big)) { XCTAssertEqual($0 as? CBORError, .tooLarge) }
    }

    func testRoundTripOfARecordLikeMap() throws {
        let record = CBORValue.map([
            CBORPair(.unsigned(1), .unsigned(3)),
            CBORPair(.unsigned(2), .text("Сільпо")),
            CBORPair(.unsigned(30), .text("0012 3456")),
            CBORPair(.unsigned(7), .bool(false)),
            CBORPair(.unsigned(6), .array([.bytes(Data(repeating: 0xAB, count: 16))])),
            CBORPair(.unsigned(34), .map([CBORPair(.unsigned(1), .text("150.50")), CBORPair(.unsigned(2), .text("UAH"))]))
        ])
        let encoded = try CBOR.encode(record)
        let decoded = try CBOR.decode(encoded)
        // Deterministic: encoding the decoded value gives the same bytes.
        XCTAssertEqual(try CBOR.encode(decoded), encoded)
        guard case .map(let pairs) = decoded else { return XCTFail("expected a map") }
        XCTAssertEqual(pairs.map(\.key), [.unsigned(1), .unsigned(2), .unsigned(6), .unsigned(7), .unsigned(30), .unsigned(34)])
    }
}
