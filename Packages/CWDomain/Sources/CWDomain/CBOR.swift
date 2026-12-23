// Kartka — CWDomain. Canonical CBOR subset (RFC 8949 §4.2.1, "deterministic
// encoding") used for stored records (DATA_MODEL §7) and key structures.
//
// Supported: unsigned and negative integers, byte strings, text strings,
// arrays, maps, true and false.
// Deliberately NOT supported: floats, tags, null/undefined, other simple
// values and indefinite lengths. Money is a decimal string, never a float.
//
// The decoder is strict: it accepts only what the encoder would produce
// (shortest-form lengths, map keys in bytewise order, no duplicates, no
// trailing bytes) and is bounded in depth and size (T-15).

import Foundation

public struct CBORPair: Equatable, Sendable {
    public var key: CBORValue
    public var value: CBORValue

    public init(_ key: CBORValue, _ value: CBORValue) {
        self.key = key
        self.value = value
    }
}

public indirect enum CBORValue: Equatable, Sendable {
    case unsigned(UInt64)
    /// The integer −1 − n (so `.negative(0)` is −1), as CBOR major type 1 stores it.
    case negative(UInt64)
    case bytes(Data)
    case text(String)
    case array([CBORValue])
    /// Pairs in any order; the encoder sorts them canonically.
    case map([CBORPair])
    case bool(Bool)

    /// Convenience for signed integers.
    public static func int(_ value: Int64) -> CBORValue {
        value >= 0 ? .unsigned(UInt64(value)) : .negative(UInt64(-(value + 1)))
    }

    /// The value as Int64, if it is an integer in range.
    public var int64: Int64? {
        switch self {
        case .unsigned(let n): return n <= UInt64(Int64.max) ? Int64(n) : nil
        case .negative(let n): return n <= UInt64(Int64.max) ? -1 - Int64(n) : nil
        default: return nil
        }
    }
}

public enum CBORError: Error, Equatable, Sendable {
    case truncated
    case trailingBytes
    /// A length or integer was not in its shortest form.
    case nonCanonical
    /// Map keys were not in strictly ascending bytewise order (includes duplicates).
    case unsortedOrDuplicateKey
    case duplicateKey
    case unsupportedType
    case invalidUTF8
    case depthExceeded
    case tooLarge
}

public enum CBOR {
    public static let maximumDepth = 16
    public static let maximumInputBytes = 1 << 20

    // MARK: Encode

    public static func encode(_ value: CBORValue) throws -> Data {
        var out: [UInt8] = []
        try append(value, to: &out, depth: 0)
        // The reader refuses anything larger, so it must never be written.
        guard out.count <= maximumInputBytes else { throw CBORError.tooLarge }
        return Data(out)
    }

    private static func appendHead(major: UInt8, argument: UInt64, to out: inout [UInt8]) {
        let top = major << 5
        switch argument {
        case 0..<24:
            out.append(top | UInt8(argument))
        case 24...0xFF:
            out.append(top | 24)
            out.append(UInt8(argument))
        case 0x100...0xFFFF:
            out.append(top | 25)
            out.append(UInt8(argument >> 8)); out.append(UInt8(argument & 0xFF))
        case 0x1_0000...0xFFFF_FFFF:
            out.append(top | 26)
            for shift in stride(from: 24, through: 0, by: -8) { out.append(UInt8((argument >> UInt64(shift)) & 0xFF)) }
        default:
            out.append(top | 27)
            for shift in stride(from: 56, through: 0, by: -8) { out.append(UInt8((argument >> UInt64(shift)) & 0xFF)) }
        }
    }

    private static func append(_ value: CBORValue, to out: inout [UInt8], depth: Int) throws {
        guard depth <= maximumDepth else { throw CBORError.depthExceeded }
        switch value {
        case .unsigned(let n):
            appendHead(major: 0, argument: n, to: &out)
        case .negative(let n):
            appendHead(major: 1, argument: n, to: &out)
        case .bytes(let data):
            appendHead(major: 2, argument: UInt64(data.count), to: &out)
            out.append(contentsOf: data)
        case .text(let text):
            let utf8 = Array(text.utf8)
            appendHead(major: 3, argument: UInt64(utf8.count), to: &out)
            out.append(contentsOf: utf8)
        case .array(let items):
            appendHead(major: 4, argument: UInt64(items.count), to: &out)
            for item in items { try append(item, to: &out, depth: depth + 1) }
        case .map(let pairs):
            var encoded: [(key: [UInt8], value: [UInt8])] = []
            encoded.reserveCapacity(pairs.count)
            for pair in pairs {
                var key: [UInt8] = []
                var item: [UInt8] = []
                try append(pair.key, to: &key, depth: depth + 1)
                try append(pair.value, to: &item, depth: depth + 1)
                encoded.append((key, item))
            }
            // RFC 8949 §4.2.1: sort by the bytewise lexicographic order of the encoded keys.
            encoded.sort { $0.key.lexicographicallyPrecedes($1.key) }
            for index in encoded.indices.dropFirst() where encoded[index].key == encoded[index - 1].key {
                throw CBORError.duplicateKey
            }
            appendHead(major: 5, argument: UInt64(encoded.count), to: &out)
            for entry in encoded {
                out.append(contentsOf: entry.key)
                out.append(contentsOf: entry.value)
            }
        case .bool(let flag):
            out.append(flag ? 0xF5 : 0xF4)
        }
    }

    // MARK: Decode

    /// Decodes exactly one canonical item that fills the whole input.
    public static func decode(_ data: Data) throws -> CBORValue {
        guard data.count <= maximumInputBytes else { throw CBORError.tooLarge }
        var reader = Reader(bytes: Array(data))
        let value = try reader.readValue(depth: 0)
        guard reader.offset == reader.bytes.count else { throw CBORError.trailingBytes }
        return value
    }

    struct Reader {
        let bytes: [UInt8]
        var offset = 0

        var remaining: Int { bytes.count - offset }

        mutating func readByte() throws -> UInt8 {
            guard offset < bytes.count else { throw CBORError.truncated }
            defer { offset += 1 }
            return bytes[offset]
        }

        mutating func readBigEndian(_ count: Int) throws -> UInt64 {
            guard remaining >= count else { throw CBORError.truncated }
            var value: UInt64 = 0
            for _ in 0..<count { value = (value << 8) | UInt64(try readByte()) }
            return value
        }

        /// Reads the argument for additional information 0…27, enforcing the shortest form.
        mutating func readArgument(_ info: UInt8) throws -> UInt64 {
            switch info {
            case 0..<24:
                return UInt64(info)
            case 24:
                let value = try readBigEndian(1)
                guard value >= 24 else { throw CBORError.nonCanonical }
                return value
            case 25:
                let value = try readBigEndian(2)
                guard value > 0xFF else { throw CBORError.nonCanonical }
                return value
            case 26:
                let value = try readBigEndian(4)
                guard value > 0xFFFF else { throw CBORError.nonCanonical }
                return value
            case 27:
                let value = try readBigEndian(8)
                guard value > 0xFFFF_FFFF else { throw CBORError.nonCanonical }
                return value
            default:
                // 28…30 are reserved; 31 is an indefinite length.
                throw CBORError.unsupportedType
            }
        }

        /// A length that must fit in the bytes that are left (checked before any allocation).
        mutating func readLength(_ info: UInt8) throws -> Int {
            let argument = try readArgument(info)
            guard argument <= UInt64(remaining) else { throw CBORError.truncated }
            return Int(argument)
        }

        mutating func readValue(depth: Int) throws -> CBORValue {
            guard depth <= CBOR.maximumDepth else { throw CBORError.depthExceeded }
            let initial = try readByte()
            let major = initial >> 5
            let info = initial & 0x1F
            switch major {
            case 0:
                return .unsigned(try readArgument(info))
            case 1:
                return .negative(try readArgument(info))
            case 2:
                let length = try readLength(info)
                defer { offset += length }
                return .bytes(Data(bytes[offset..<offset + length]))
            case 3:
                let length = try readLength(info)
                defer { offset += length }
                guard let text = String(data: Data(bytes[offset..<offset + length]), encoding: .utf8) else {
                    throw CBORError.invalidUTF8
                }
                return .text(text)
            case 4:
                // Every item needs at least one byte, so the count cannot exceed what is left.
                let count = try readLength(info)
                var items: [CBORValue] = []
                items.reserveCapacity(min(count, 1024))
                for _ in 0..<count { items.append(try readValue(depth: depth + 1)) }
                return .array(items)
            case 5:
                let argument = try readArgument(info)
                guard argument <= UInt64(remaining / 2) else { throw CBORError.truncated }
                var pairs: [CBORPair] = []
                pairs.reserveCapacity(min(Int(argument), 1024))
                var previousKey: ArraySlice<UInt8>?
                for _ in 0..<Int(argument) {
                    let keyStart = offset
                    let key = try readValue(depth: depth + 1)
                    let keyBytes = bytes[keyStart..<offset]
                    if let previousKey, !previousKey.lexicographicallyPrecedes(keyBytes) {
                        throw CBORError.unsortedOrDuplicateKey
                    }
                    previousKey = keyBytes
                    pairs.append(CBORPair(key, try readValue(depth: depth + 1)))
                }
                return .map(pairs)
            case 7:
                switch info {
                case 20: return .bool(false)
                case 21: return .bool(true)
                default: throw CBORError.unsupportedType
                }
            default:
                // Major type 6 (tags).
                throw CBORError.unsupportedType
            }
        }
    }
}
