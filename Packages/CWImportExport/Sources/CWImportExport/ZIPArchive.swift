// Kartka — CWImportExport. Minimal, hardened ZIP reader for .pkpass files.
//
// The archive is untrusted (T-15). This reader:
// - works only in memory and never writes a file or creates a path;
// - reads the central directory, and accepts only stored and deflated entries;
// - refuses encryption, ZIP64, multi-disk archives, symbolic links, duplicate
//   names, and names that are absolute or contain "..", "\" or control characters;
// - limits the number of entries, each entry's size, the total size and the
//   compression ratio before decompressing anything;
// - checks the size and CRC-32 of everything it returns.

import Foundation

public enum ZIPError: Error, Equatable, Sendable {
    case tooLarge(limit: Int)
    case notAZIPArchive
    case unsupported(String)
    case malformed(String)
    case tooManyEntries(limit: Int)
    case entryTooLarge(name: String, limit: Int)
    case totalTooLarge(limit: Int)
    case suspiciousCompressionRatio(name: String)
    case unsafeName
    case duplicateName(String)
    case noSuchEntry(String)
    case sizeMismatch(name: String)
    case checksumMismatch(name: String)
}

public struct ZIPLimits: Equatable, Sendable {
    public var maximumArchiveBytes: Int
    public var maximumEntries: Int
    public var maximumEntryBytes: Int
    public var maximumTotalBytes: Int
    /// Largest allowed uncompressed/compressed ratio for entries above 64 KiB.
    public var maximumRatio: Int

    public init(maximumArchiveBytes: Int = 10 * 1024 * 1024, maximumEntries: Int = 200,
                maximumEntryBytes: Int = 10 * 1024 * 1024, maximumTotalBytes: Int = 30 * 1024 * 1024,
                maximumRatio: Int = 100) {
        self.maximumArchiveBytes = maximumArchiveBytes
        self.maximumEntries = maximumEntries
        self.maximumEntryBytes = maximumEntryBytes
        self.maximumTotalBytes = maximumTotalBytes
        self.maximumRatio = maximumRatio
    }
}

public struct ZIPArchive: Sendable {
    public struct Entry: Equatable, Sendable {
        public let name: String
        public let uncompressedSize: Int
        let compressedSize: Int
        let method: Int
        let crc32: UInt32
        let localHeaderOffset: Int
    }

    /// File entries in archive order. Directory entries are not listed.
    public let entries: [Entry]
    private let bytes: [UInt8]

    public init(data: Data, limits: ZIPLimits = ZIPLimits()) throws {
        guard data.count <= limits.maximumArchiveBytes else { throw ZIPError.tooLarge(limit: limits.maximumArchiveBytes) }
        let bytes = Array(data)
        self.bytes = bytes

        // End of central directory: 22 bytes plus a comment of at most 65,535 bytes.
        guard bytes.count >= 22 else { throw ZIPError.notAZIPArchive }
        var end = -1
        var candidate = bytes.count - 22
        let lowest = max(0, bytes.count - 22 - 0xFFFF)
        while candidate >= lowest {
            if ZIPArchive.u32(bytes, candidate) == 0x0605_4B50,
               candidate + 22 + ZIPArchive.u16(bytes, candidate + 20) == bytes.count {
                end = candidate
                break
            }
            candidate -= 1
        }
        guard end >= 0 else { throw ZIPError.notAZIPArchive }

        let diskNumber = ZIPArchive.u16(bytes, end + 4)
        let directoryDisk = ZIPArchive.u16(bytes, end + 6)
        let entriesOnDisk = ZIPArchive.u16(bytes, end + 8)
        let entryCount = ZIPArchive.u16(bytes, end + 10)
        let directorySize = ZIPArchive.u32(bytes, end + 12)
        let directoryOffset = ZIPArchive.u32(bytes, end + 16)
        guard diskNumber == 0, directoryDisk == 0, entriesOnDisk == entryCount else {
            throw ZIPError.unsupported("multi-disk archive")
        }
        guard entryCount != 0xFFFF, directorySize != 0xFFFF_FFFF, directoryOffset != 0xFFFF_FFFF else {
            throw ZIPError.unsupported("ZIP64")
        }
        guard entryCount <= limits.maximumEntries else { throw ZIPError.tooManyEntries(limit: limits.maximumEntries) }
        guard directoryOffset + directorySize <= end else { throw ZIPError.malformed("central directory out of bounds") }

        var entries: [Entry] = []
        var names = Set<String>()
        var total = 0
        var offset = directoryOffset
        for _ in 0..<entryCount {
            guard offset + 46 <= end, ZIPArchive.u32(bytes, offset) == 0x0201_4B50 else {
                throw ZIPError.malformed("central directory entry")
            }
            let madeBy = ZIPArchive.u16(bytes, offset + 4)
            let flags = ZIPArchive.u16(bytes, offset + 8)
            let method = ZIPArchive.u16(bytes, offset + 10)
            let crc = UInt32(ZIPArchive.u32(bytes, offset + 16))
            let compressedSize = ZIPArchive.u32(bytes, offset + 20)
            let uncompressedSize = ZIPArchive.u32(bytes, offset + 24)
            let nameLength = ZIPArchive.u16(bytes, offset + 28)
            let extraLength = ZIPArchive.u16(bytes, offset + 30)
            let commentLength = ZIPArchive.u16(bytes, offset + 32)
            let externalAttributes = ZIPArchive.u32(bytes, offset + 38)
            let localOffset = ZIPArchive.u32(bytes, offset + 42)
            let nameStart = offset + 46
            guard nameStart + nameLength + extraLength + commentLength <= end else {
                throw ZIPError.malformed("central directory entry out of bounds")
            }
            offset = nameStart + nameLength + extraLength + commentLength

            guard let name = String(data: Data(bytes[nameStart..<nameStart + nameLength]), encoding: .utf8),
                  ZIPArchive.isSafe(name) else { throw ZIPError.unsafeName }
            guard flags & 0x0001 == 0 else { throw ZIPError.unsupported("encrypted entry") }
            guard compressedSize != 0xFFFF_FFFF, uncompressedSize != 0xFFFF_FFFF, localOffset != 0xFFFF_FFFF else {
                throw ZIPError.unsupported("ZIP64")
            }
            // Unix symbolic link (file type bits 0120000 in the upper half of the external attributes).
            if madeBy >> 8 == 3, (externalAttributes >> 16) & 0xF000 == 0xA000 {
                throw ZIPError.unsupported("symbolic link")
            }
            // iPhone storage treats "Pass.json" and "pass.json", and the two ways
            // of writing "é", as one name; so two such entries are one name twice.
            guard names.insert(name.precomposedStringWithCanonicalMapping.lowercased()).inserted else {
                throw ZIPError.duplicateName(name)
            }
            // A directory entry carries no data and is not listed.
            if name.hasSuffix("/") {
                guard uncompressedSize == 0 else { throw ZIPError.malformed("directory entry with data") }
                continue
            }
            guard method == 0 || method == 8 else { throw ZIPError.unsupported("compression method \(method)") }
            guard uncompressedSize <= limits.maximumEntryBytes else {
                throw ZIPError.entryTooLarge(name: name, limit: limits.maximumEntryBytes)
            }
            total += uncompressedSize
            guard total <= limits.maximumTotalBytes else { throw ZIPError.totalTooLarge(limit: limits.maximumTotalBytes) }
            if method == 0, compressedSize != uncompressedSize { throw ZIPError.sizeMismatch(name: name) }
            // Real DEFLATE output is never much larger than its input. A large
            // stream that claims to hold little is only work for the decoder.
            if method == 8, compressedSize > 2 * uncompressedSize + 64 {
                throw ZIPError.malformed("compressed size far above uncompressed size")
            }
            if uncompressedSize > 64 * 1024, uncompressedSize / max(compressedSize, 1) > limits.maximumRatio {
                throw ZIPError.suspiciousCompressionRatio(name: name)
            }
            entries.append(Entry(name: name, uncompressedSize: uncompressedSize, compressedSize: compressedSize,
                                 method: method, crc32: crc, localHeaderOffset: localOffset))
        }
        self.entries = entries
    }

    /// The uncompressed contents of one entry, with size and CRC-32 verified.
    public func contents(of name: String) throws -> Data {
        guard let entry = entries.first(where: { $0.name == name }) else { throw ZIPError.noSuchEntry(name) }
        let header = entry.localHeaderOffset
        guard header + 30 <= bytes.count, ZIPArchive.u32(bytes, header) == 0x0403_4B50 else {
            throw ZIPError.malformed("local header")
        }
        // The central directory was checked when the archive was opened. The
        // local header describes the same file a second time; a reader that
        // trusts it instead may extract something else. They must agree.
        let localFlags = ZIPArchive.u16(bytes, header + 6)
        let localNameLength = ZIPArchive.u16(bytes, header + 26)
        let differs = ZIPError.malformed("local header differs from the central directory")
        guard localFlags & 0x0001 == 0, ZIPArchive.u16(bytes, header + 8) == entry.method,
              header + 30 + localNameLength <= bytes.count,
              bytes[(header + 30)..<(header + 30 + localNameLength)].elementsEqual(entry.name.utf8) else { throw differs }
        // With a data descriptor (flag bit 3) the local sizes and checksum are
        // zero and follow the data instead; otherwise they repeat the directory.
        if localFlags & 0x0008 == 0 {
            guard UInt32(ZIPArchive.u32(bytes, header + 14)) == entry.crc32,
                  ZIPArchive.u32(bytes, header + 18) == entry.compressedSize,
                  ZIPArchive.u32(bytes, header + 22) == entry.uncompressedSize else { throw differs }
        }
        let start = header + 30 + localNameLength + ZIPArchive.u16(bytes, header + 28)
        guard start + entry.compressedSize <= bytes.count else { throw ZIPError.malformed("entry data out of bounds") }
        let compressed = bytes[start..<start + entry.compressedSize]

        let output: [UInt8]
        if entry.method == 0 {
            output = Array(compressed)
        } else {
            do {
                output = try Inflate.inflate(Array(compressed), maximumOutput: entry.uncompressedSize)
            } catch InflateError.outputTooLarge {
                // The data expands beyond the size the archive declared.
                throw ZIPError.sizeMismatch(name: name)
            } catch {
                throw ZIPError.malformed("compressed data of \(name)")
            }
        }
        guard output.count == entry.uncompressedSize else { throw ZIPError.sizeMismatch(name: name) }
        guard CRC32.checksum(output) == entry.crc32 else { throw ZIPError.checksumMismatch(name: name) }
        return Data(output)
    }

    // MARK: Helpers

    /// Relative path made of ordinary components only.
    static func isSafe(_ name: String) -> Bool {
        guard !name.isEmpty, name.utf8.count <= 255, !name.hasPrefix("/") else { return false }
        for scalar in name.unicodeScalars where scalar.value < 0x20 || scalar.value == 0x7F || scalar == "\\" || scalar == ":" {
            return false
        }
        var components = name.split(separator: "/", omittingEmptySubsequences: false).map(String.init)
        if components.last == "" { components.removeLast() }   // a directory name ends with "/"
        return !components.isEmpty && components.allSatisfy { $0 != "" && $0 != "." && $0 != ".." }
    }

    static func u16(_ bytes: [UInt8], _ offset: Int) -> Int {
        Int(bytes[offset]) | Int(bytes[offset + 1]) << 8
    }

    static func u32(_ bytes: [UInt8], _ offset: Int) -> Int {
        Int(bytes[offset]) | Int(bytes[offset + 1]) << 8 | Int(bytes[offset + 2]) << 16 | Int(bytes[offset + 3]) << 24
    }
}
