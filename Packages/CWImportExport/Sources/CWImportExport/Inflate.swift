// Kartka — CWImportExport. DEFLATE decompression (RFC 1951) and CRC-32, pure
// Swift, for reading .pkpass (ZIP) files.
//
// Input is untrusted (T-15). The decoder never produces more than
// `maximumOutput` bytes, checks every length and distance, and rejects
// malformed Huffman tables. It is slow and simple on purpose: passes are small.
// Tests compare it with zlib output for stored, fixed and dynamic blocks.

public enum InflateError: Error, Equatable, Sendable {
    case truncated
    case invalidBlockType
    case storedLengthMismatch
    case invalidHuffmanTable
    case invalidSymbol
    case distanceTooFar
    case outputTooLarge(limit: Int)
}

public enum Inflate {
    private static let lengthBase = [3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31,
                                     35, 43, 51, 59, 67, 83, 99, 115, 131, 163, 195, 227, 258]
    private static let lengthExtra = [0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2,
                                      3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0]
    private static let distanceBase = [1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193,
                                       257, 385, 513, 769, 1025, 1537, 2049, 3073, 4097, 6145,
                                       8193, 12289, 16385, 24577]
    private static let distanceExtra = [0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6,
                                        7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13]
    private static let codeLengthOrder = [16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15]

    // The fixed tables are built once. Building them for every block would let
    // a stream of millions of empty fixed blocks cost far more than its size.
    private static let fixedLiteral: Huffman? = {
        var lengths = [Int](repeating: 8, count: 288)
        for symbol in 144..<256 { lengths[symbol] = 9 }
        for symbol in 256..<280 { lengths[symbol] = 7 }
        return try? Huffman(lengths: lengths, allowIncomplete: false)
    }()
    // 32 five-bit codes make the fixed distance code complete; 30 and 31 are
    // never valid and are rejected when decoded.
    private static let fixedDistance: Huffman? = try? Huffman(lengths: [Int](repeating: 5, count: 32), allowIncomplete: false)

    /// Decompresses a raw DEFLATE stream (no zlib or gzip wrapper).
    public static func inflate(_ input: [UInt8], maximumOutput: Int) throws -> [UInt8] {
        var reader = BitReader(bytes: input)
        var output: [UInt8] = []
        var isLast = false
        while !isLast {
            isLast = try reader.bits(1) == 1
            switch try reader.bits(2) {
            case 0:
                try stored(&reader, &output, maximumOutput)
            case 1:
                guard let literal = fixedLiteral, let distance = fixedDistance else {
                    throw InflateError.invalidHuffmanTable
                }
                try codes(&reader, &output, literal, distance, maximumOutput)
            case 2:
                let tables = try dynamicTables(&reader)
                try codes(&reader, &output, tables.literal, tables.distance, maximumOutput)
            default:
                throw InflateError.invalidBlockType
            }
        }
        return output
    }

    private static func stored(_ reader: inout BitReader, _ output: inout [UInt8], _ maximumOutput: Int) throws {
        reader.alignToByte()
        let length = try reader.bits(16)
        let complement = try reader.bits(16)
        guard length == (~complement & 0xFFFF) else { throw InflateError.storedLengthMismatch }
        guard output.count + length <= maximumOutput else { throw InflateError.outputTooLarge(limit: maximumOutput) }
        output.append(contentsOf: try reader.take(length))
    }

    private static func dynamicTables(_ reader: inout BitReader) throws -> (literal: Huffman, distance: Huffman) {
        let literalCount = try reader.bits(5) + 257
        let distanceCount = try reader.bits(5) + 1
        let codeLengthCount = try reader.bits(4) + 4
        guard literalCount <= 286, distanceCount <= 30 else { throw InflateError.invalidHuffmanTable }

        var codeLengths = [Int](repeating: 0, count: 19)
        for index in 0..<codeLengthCount { codeLengths[codeLengthOrder[index]] = try reader.bits(3) }
        let codeLengthTable = try Huffman(lengths: codeLengths, allowIncomplete: false)

        var lengths = [Int](repeating: 0, count: literalCount + distanceCount)
        var index = 0
        while index < lengths.count {
            let symbol = try codeLengthTable.decode(&reader)
            if symbol < 16 {
                lengths[index] = symbol
                index += 1
                continue
            }
            var value = 0
            var repeatCount = 0
            switch symbol {
            case 16:
                guard index > 0 else { throw InflateError.invalidHuffmanTable }
                value = lengths[index - 1]
                repeatCount = 3 + (try reader.bits(2))
            case 17:
                repeatCount = 3 + (try reader.bits(3))
            default:
                repeatCount = 11 + (try reader.bits(7))
            }
            guard index + repeatCount <= lengths.count else { throw InflateError.invalidHuffmanTable }
            for _ in 0..<repeatCount {
                lengths[index] = value
                index += 1
            }
        }
        // The end-of-block symbol must have a code.
        guard lengths[256] != 0 else { throw InflateError.invalidHuffmanTable }
        let literal = try Huffman(lengths: Array(lengths[0..<literalCount]), allowIncomplete: true)
        let distance = try Huffman(lengths: Array(lengths[literalCount...]), allowIncomplete: true)
        return (literal, distance)
    }

    private static func codes(_ reader: inout BitReader, _ output: inout [UInt8], _ literal: Huffman, _ distance: Huffman,
                              _ maximumOutput: Int) throws {
        while true {
            let symbol = try literal.decode(&reader)
            if symbol < 256 {
                guard output.count < maximumOutput else { throw InflateError.outputTooLarge(limit: maximumOutput) }
                output.append(UInt8(symbol))
            } else if symbol == 256 {
                return
            } else {
                let lengthIndex = symbol - 257
                guard lengthIndex < 29 else { throw InflateError.invalidSymbol }
                let length = lengthBase[lengthIndex] + (try reader.bits(lengthExtra[lengthIndex]))
                let distanceSymbol = try distance.decode(&reader)
                guard distanceSymbol < 30 else { throw InflateError.invalidSymbol }
                let offset = distanceBase[distanceSymbol] + (try reader.bits(distanceExtra[distanceSymbol]))
                guard offset <= output.count else { throw InflateError.distanceTooFar }
                guard output.count + length <= maximumOutput else { throw InflateError.outputTooLarge(limit: maximumOutput) }
                // Byte by byte: the source and destination ranges may overlap.
                for _ in 0..<length { output.append(output[output.count - offset]) }
            }
        }
    }

    struct BitReader {
        let bytes: [UInt8]
        var position = 0
        var bitBuffer = 0
        var bitCount = 0

        init(bytes: [UInt8]) { self.bytes = bytes }

        /// Reads `count` bits (0…16), least significant bit first.
        mutating func bits(_ count: Int) throws -> Int {
            while bitCount < count {
                guard position < bytes.count else { throw InflateError.truncated }
                bitBuffer |= Int(bytes[position]) << bitCount
                position += 1
                bitCount += 8
            }
            let value = bitBuffer & ((1 << count) - 1)
            bitBuffer >>= count
            bitCount -= count
            return value
        }

        mutating func alignToByte() {
            bitBuffer = 0
            bitCount = 0
        }

        mutating func take(_ count: Int) throws -> ArraySlice<UInt8> {
            guard count <= bytes.count - position else { throw InflateError.truncated }
            defer { position += count }
            return bytes[position..<position + count]
        }
    }

    /// Canonical Huffman decoding table (RFC 1951 §3.2.2).
    struct Huffman {
        var counts = [Int](repeating: 0, count: 16)
        var symbols: [Int]

        init(lengths: [Int], allowIncomplete: Bool) throws {
            symbols = [Int](repeating: 0, count: lengths.count)
            for length in lengths {
                guard length >= 0, length <= 15 else { throw InflateError.invalidHuffmanTable }
                counts[length] += 1
            }
            // Check that the lengths describe a valid prefix code.
            var left = 1
            for length in 1...15 {
                left <<= 1
                left -= counts[length]
                guard left >= 0 else { throw InflateError.invalidHuffmanTable }   // over-subscribed
            }
            if left > 0 {
                // Incomplete: allowed only where RFC 1951 permits a single code
                // (or, for distances, no codes at all when a block has no matches).
                let used = lengths.count - counts[0]
                guard allowIncomplete, used <= 1 else { throw InflateError.invalidHuffmanTable }
            }
            var offsets = [Int](repeating: 0, count: 16)
            for length in 1..<15 { offsets[length + 1] = offsets[length] + counts[length] }
            for (symbol, length) in lengths.enumerated() where length != 0 {
                symbols[offsets[length]] = symbol
                offsets[length] += 1
            }
        }

        func decode(_ reader: inout BitReader) throws -> Int {
            var code = 0
            var first = 0
            var index = 0
            for length in 1...15 {
                code |= try reader.bits(1)
                let count = counts[length]
                if code - count < first { return symbols[index + (code - first)] }
                index += count
                first += count
                first <<= 1
                code <<= 1
            }
            throw InflateError.invalidSymbol
        }
    }
}

public enum CRC32 {
    private static let table: [UInt32] = (0..<256).map { index -> UInt32 in
        var value = UInt32(index)
        for _ in 0..<8 { value = (value & 1) == 1 ? (0xEDB8_8320 ^ (value >> 1)) : (value >> 1) }
        return value
    }

    /// CRC-32 as used by ZIP, gzip and PNG (polynomial 0xEDB88320).
    public static func checksum<Bytes: Sequence>(_ bytes: Bytes) -> UInt32 where Bytes.Element == UInt8 {
        var crc: UInt32 = 0xFFFF_FFFF
        for byte in bytes { crc = table[Int((crc ^ UInt32(byte)) & 0xFF)] ^ (crc >> 8) }
        return crc ^ 0xFFFF_FFFF
    }
}
