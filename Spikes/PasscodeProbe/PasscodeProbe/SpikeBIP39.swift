// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
// Minimal BIP-39 (English, 24 words <-> 256-bit entropy) so the spike exercises
// the real recovery input: 24 words -> 256-bit WRK. No seed derivation (PBKDF2)
// is used, matching ADR-008.
//
// Wordlist: bip-0039/english.txt from github.com/bitcoin/bips (MIT), bundled as
// bip39-english.txt and verified by SHA-256 before use. The app refuses to run
// any phrase operation if the hash differs.

import CryptoKit
import Foundation

enum BIP39Error: Error, CustomStringConvertible {
    case wordlistMissing
    case wordlistHashMismatch(String)
    case wordlistShape(Int)
    case wrongEntropyLength(Int)
    case wrongWordCount(Int)
    case unknownWord(position: Int)
    case badChecksum

    var description: String {
        switch self {
        case .wordlistMissing: return "wordlist resource missing from bundle"
        case .wordlistHashMismatch(let h): return "wordlist SHA-256 mismatch (\(h))"
        case .wordlistShape(let n): return "wordlist has \(n) words, expected 2048"
        case .wrongEntropyLength(let n): return "entropy is \(n) bytes, expected 32"
        case .wrongWordCount(let n): return "phrase has \(n) words, expected 24"
        // Only the position is reported; the word itself is never logged.
        case .unknownWord(let p): return "word \(p) is not a BIP-39 English word"
        case .badChecksum: return "checksum mismatch (typo in the phrase)"
        }
    }
}

struct BIP39 {
    /// SHA-256 of bitcoin/bips bip-0039/english.txt (2048 lines, LF endings).
    static let expectedWordlistSHA256 = "2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda"

    // Known-answer tests (all 8 official 256-bit vectors + NFKD) live in
    // SpikeSelfTests.swift / SpikeVectors.swift.

    let words: [String]
    private let indexByWord: [String: Int]

    init(words: [String]) {
        self.words = words
        var map: [String: Int] = [:]
        for (i, word) in words.enumerated() { map[word] = i }
        indexByWord = map
    }

    static func loadFromBundle() throws -> BIP39 {
        guard let url = Bundle.main.url(forResource: "bip39-english", withExtension: "txt") else {
            throw BIP39Error.wordlistMissing
        }
        let data = try Data(contentsOf: url)
        let hash = SpikeCrypto.sha256Hex(data)
        guard hash == expectedWordlistSHA256 else { throw BIP39Error.wordlistHashMismatch(hash) }
        let words = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
        guard words.count == 2048 else { throw BIP39Error.wordlistShape(words.count) }
        return BIP39(words: words)
    }

    func wordIndex(_ word: String) -> Int? { indexByWord[word] }

    func encode(_ entropy: Data) throws -> [String] {
        guard entropy.count == 32 else { throw BIP39Error.wrongEntropyLength(entropy.count) }
        let checksum = Data(SHA256.hash(data: entropy))[0]
        var bits: [Bool] = []
        bits.reserveCapacity(264)
        for byte in entropy + Data([checksum]) {
            for shift in (0..<8).reversed() { bits.append((byte >> UInt8(shift)) & 1 == 1) }
        }
        var out: [String] = []
        for w in 0..<24 {
            var value = 0
            for b in 0..<11 { value = (value << 1) | (bits[w * 11 + b] ? 1 : 0) }
            out.append(words[value])
        }
        return out
    }

    /// BIP-39 normalization: NFKD first (as the BIP specifies), then lowercase,
    /// then split on any whitespace (NFKD already maps U+00A0 and similar to U+0020).
    static func tokens(_ phrase: String) -> [String] {
        phrase.decomposedStringWithCompatibilityMapping
            .lowercased()
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
    }

    func decode(_ phrase: String) throws -> Data {
        let tokens = Self.tokens(phrase)
        guard tokens.count == 24 else { throw BIP39Error.wrongWordCount(tokens.count) }
        var bits: [Bool] = []
        bits.reserveCapacity(264)
        for (position, token) in tokens.enumerated() {
            guard let value = indexByWord[token] else { throw BIP39Error.unknownWord(position: position + 1) }
            for shift in (0..<11).reversed() { bits.append((value >> shift) & 1 == 1) }
        }
        var bytes = [UInt8](repeating: 0, count: 33)
        for (i, bit) in bits.enumerated() where bit {
            bytes[i / 8] |= UInt8(0x80 >> (i % 8))
        }
        let entropy = Data(bytes[0..<32])
        guard Data(SHA256.hash(data: entropy))[0] == bytes[32] else { throw BIP39Error.badChecksum }
        return entropy
    }
}
