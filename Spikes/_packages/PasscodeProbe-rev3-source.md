# PasscodeProbe revision 3: full source listing

Generated from the folder that matches `PasscodeProbe-rev3.SHA256SUMS` (verified before generation). Never compiled.

- ZIP SHA-256: `537cc5cc9fa330a1a3dad3340ede340d19964f37c74d282fc78e1b46a952e871`
- bip39-english.txt (2048 words) is not inlined; its SHA-256 is listed below.
- Change list and deviations: `Spikes/REVISION-3-CHANGE-LIST.md` §6.

## Per-file SHA-256

```
b7072f83f9b56f927c62ab4200dfd5c8cf262aaa747c666d0a6e37c650778342 *./PasscodeProbe.xcodeproj/project.pbxproj
a7d14f4000ea313f309e0b7ba23cd4ccd9edc6b2691c6b111f9ce0338ec6ba9d *./PasscodeProbe/ContentView.swift
6dfdccc6bc16d10c4293271a95b2be4bfa91a51a075a89b4e4dcc5a3b13aee86 *./PasscodeProbe/PasscodeProbeApp.swift
4fcffaaffdac29fa0556c1ae69872580ba687f4e2fc217ae9bf28e887154cdd8 *./PasscodeProbe/ProbeModel.swift
40ad4ebb99b2a2ca0f29b93e3689d43794c35bd585a0bfa9309ab142d7c2103c *./PasscodeProbe/SpikeBIP39.swift
2fc1cdcdc4af8c2f5004e3eb67d4faba757b60e71e13ebacba019740edcee3a4 *./PasscodeProbe/SpikeCrypto.swift
f6bc8a73011c9e1e15cf1cad17cd6105c993a8f08412b60eb1dd4f61d558fb7b *./PasscodeProbe/SpikeDatabase.swift
2f8ab2c8334e481c5774e1965d15eeb69b11828af5c375a15898088f63aed2a9 *./PasscodeProbe/SpikeKeychain.swift
2cd190a56c4bad54de46c3b63a09d7bf35af50bad397f3109779847a741c5739 *./PasscodeProbe/SpikeSelfTests.swift
8292fb81fbbd7d524a135329653484de0f3ef71edaf0a6e35c4de883ecd1e218 *./PasscodeProbe/SpikeSupport.swift
a2e839aa83f8c6e4058643c9c8eade12ad7df73d4850f908e386c48b25dc4fc9 *./PasscodeProbe/SpikeVectors.swift
433baf6b5d31151ae3fad94532751de73c73b9b6579c8234f73b0e2b3d4ed1e6 *./PasscodeProbe/SpikeWallet.swift
2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda *./PasscodeProbe/bip39-english.txt
cef58c97dadf0aa78d1ec7afa90d7992863eeacea11c1d2f54591acfffff6814 *./README.md
719e795c237f2aef38b12c71d56a75cc3c51d848e1dc94f7729cc4c291ddb43b *./RESULTS_TEMPLATE.md
```

## PasscodeProbe/SpikeBIP39.swift

SHA-256 `40ad4ebb99b2a2ca0f29b93e3689d43794c35bd585a0bfa9309ab142d7c2103c` · 110 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Minimal BIP-39 (English, 24 words <-> 256-bit entropy) so the spike exercises
     3	// the real recovery input: 24 words -> 256-bit WRK. No seed derivation (PBKDF2)
     4	// is used, matching ADR-008.
     5	//
     6	// Wordlist: bip-0039/english.txt from github.com/bitcoin/bips (MIT), bundled as
     7	// bip39-english.txt and verified by SHA-256 before use. The app refuses to run
     8	// any phrase operation if the hash differs.
     9	
    10	import CryptoKit
    11	import Foundation
    12	
    13	enum BIP39Error: Error, CustomStringConvertible {
    14	    case wordlistMissing
    15	    case wordlistHashMismatch(String)
    16	    case wordlistShape(Int)
    17	    case wrongEntropyLength(Int)
    18	    case wrongWordCount(Int)
    19	    case unknownWord(position: Int)
    20	    case badChecksum
    21	
    22	    var description: String {
    23	        switch self {
    24	        case .wordlistMissing: return "wordlist resource missing from bundle"
    25	        case .wordlistHashMismatch(let h): return "wordlist SHA-256 mismatch (\(h))"
    26	        case .wordlistShape(let n): return "wordlist has \(n) words, expected 2048"
    27	        case .wrongEntropyLength(let n): return "entropy is \(n) bytes, expected 32"
    28	        case .wrongWordCount(let n): return "phrase has \(n) words, expected 24"
    29	        // Only the position is reported; the word itself is never logged.
    30	        case .unknownWord(let p): return "word \(p) is not a BIP-39 English word"
    31	        case .badChecksum: return "checksum mismatch (typo in the phrase)"
    32	        }
    33	    }
    34	}
    35	
    36	struct BIP39 {
    37	    /// SHA-256 of bitcoin/bips bip-0039/english.txt (2048 lines, LF endings).
    38	    static let expectedWordlistSHA256 = "2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda"
    39	
    40	    // Known-answer tests (all 8 official 256-bit vectors + NFKD) live in
    41	    // SpikeSelfTests.swift / SpikeVectors.swift.
    42	
    43	    let words: [String]
    44	    private let indexByWord: [String: Int]
    45	
    46	    init(words: [String]) {
    47	        self.words = words
    48	        var map: [String: Int] = [:]
    49	        for (i, word) in words.enumerated() { map[word] = i }
    50	        indexByWord = map
    51	    }
    52	
    53	    static func loadFromBundle() throws -> BIP39 {
    54	        guard let url = Bundle.main.url(forResource: "bip39-english", withExtension: "txt") else {
    55	            throw BIP39Error.wordlistMissing
    56	        }
    57	        let data = try Data(contentsOf: url)
    58	        let hash = SpikeCrypto.sha256Hex(data)
    59	        guard hash == expectedWordlistSHA256 else { throw BIP39Error.wordlistHashMismatch(hash) }
    60	        let words = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    61	        guard words.count == 2048 else { throw BIP39Error.wordlistShape(words.count) }
    62	        return BIP39(words: words)
    63	    }
    64	
    65	    func wordIndex(_ word: String) -> Int? { indexByWord[word] }
    66	
    67	    func encode(_ entropy: Data) throws -> [String] {
    68	        guard entropy.count == 32 else { throw BIP39Error.wrongEntropyLength(entropy.count) }
    69	        let checksum = Data(SHA256.hash(data: entropy))[0]
    70	        var bits: [Bool] = []
    71	        bits.reserveCapacity(264)
    72	        for byte in entropy + Data([checksum]) {
    73	            for shift in (0..<8).reversed() { bits.append((byte >> UInt8(shift)) & 1 == 1) }
    74	        }
    75	        var out: [String] = []
    76	        for w in 0..<24 {
    77	            var value = 0
    78	            for b in 0..<11 { value = (value << 1) | (bits[w * 11 + b] ? 1 : 0) }
    79	            out.append(words[value])
    80	        }
    81	        return out
    82	    }
    83	
    84	    /// BIP-39 normalization: NFKD first (as the BIP specifies), then lowercase,
    85	    /// then split on any whitespace (NFKD already maps U+00A0 and similar to U+0020).
    86	    static func tokens(_ phrase: String) -> [String] {
    87	        phrase.decomposedStringWithCompatibilityMapping
    88	            .lowercased()
    89	            .split(whereSeparator: { $0.isWhitespace })
    90	            .map(String.init)
    91	    }
    92	
    93	    func decode(_ phrase: String) throws -> Data {
    94	        let tokens = Self.tokens(phrase)
    95	        guard tokens.count == 24 else { throw BIP39Error.wrongWordCount(tokens.count) }
    96	        var bits: [Bool] = []
    97	        bits.reserveCapacity(264)
    98	        for (position, token) in tokens.enumerated() {
    99	            guard let value = indexByWord[token] else { throw BIP39Error.unknownWord(position: position + 1) }
   100	            for shift in (0..<11).reversed() { bits.append((value >> shift) & 1 == 1) }
   101	        }
   102	        var bytes = [UInt8](repeating: 0, count: 33)
   103	        for (i, bit) in bits.enumerated() where bit {
   104	            bytes[i / 8] |= UInt8(0x80 >> (i % 8))
   105	        }
   106	        let entropy = Data(bytes[0..<32])
   107	        guard Data(SHA256.hash(data: entropy))[0] == bytes[32] else { throw BIP39Error.badChecksum }
   108	        return entropy
   109	    }
   110	}
```

## PasscodeProbe/SpikeCrypto.swift

SHA-256 `2fc1cdcdc4af8c2f5004e3eb67d4faba757b60e71e13ebacba019740edcee3a4` · 71 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Mirrors the *shape* of the accepted recovery model (a 256-bit root key ->
     3	// HKDF -> key-encryption key -> wrapped data key -> encrypted record) with
     4	// spike-only labels. It is not the production format. Every primitive here is
     5	// checked against published known-answer vectors at launch (SpikeSelfTests).
     6	
     7	import CryptoKit
     8	import Foundation
     9	import Security
    10	
    11	enum SpikeCrypto {
    12	    static let knownRecordPlaintext = Data("PasscodeProbe record v1 - test data only".utf8)
    13	    static let knownFilePlaintext = Data(repeating: 0xA5, count: 4096)
    14	
    15	    static func randomBytes(_ count: Int) throws -> Data {
    16	        var bytes = [UInt8](repeating: 0, count: count)
    17	        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
    18	        guard status == errSecSuccess else { throw SpikeError.random(status) }
    19	        return Data(bytes)
    20	    }
    21	
    22	    static func sha256Hex(_ data: Data) -> String {
    23	        Data(SHA256.hash(data: data)).hex
    24	    }
    25	
    26	    /// HKDF-SHA256 (RFC 5869). Output bytes exactly as derived.
    27	    static func hkdf(ikm: Data, salt: Data, info: Data, length: Int) -> Data {
    28	        let key = HKDF<SHA256>.deriveKey(
    29	            inputKeyMaterial: SymmetricKey(data: ikm), salt: salt, info: info, outputByteCount: length)
    30	        return key.withUnsafeBytes { Data($0) }
    31	    }
    32	
    33	    /// Public identifier of the test root key (spike label, not the product label).
    34	    static func rootID(testKey: Data, walletID: Data) -> Data {
    35	        hkdf(ikm: testKey, salt: walletID, info: Data("passcodeprobe/root-id".utf8), length: 16)
    36	    }
    37	
    38	    /// Key-encryption key for the test data key.
    39	    static func kek(testKey: Data, walletID: Data) -> SymmetricKey {
    40	        SymmetricKey(data: hkdf(ikm: testKey, salt: walletID, info: Data("passcodeprobe/dek-kek".utf8), length: 32))
    41	    }
    42	
    43	    static func aad(_ label: String, _ parts: Data...) -> Data {
    44	        var out = Data(label.utf8)
    45	        for part in parts { out.append(part) }
    46	        return out
    47	    }
    48	
    49	    /// AES-256-GCM with a random 96-bit nonce (CryptoKit default) and 128-bit tag.
    50	    /// Output: nonce || ciphertext || tag.
    51	    static func seal(_ plaintext: Data, key: SymmetricKey, aad: Data) throws -> Data {
    52	        let box = try AES.GCM.seal(plaintext, using: key, authenticating: aad)
    53	        guard let combined = box.combined else { throw SpikeError.sealFailed }
    54	        return combined
    55	    }
    56	
    57	    static func open(_ combined: Data, key: SymmetricKey, aad: Data) throws -> Data {
    58	        try AES.GCM.open(try AES.GCM.SealedBox(combined: combined), using: key, authenticating: aad)
    59	    }
    60	
    61	    /// Fixed-nonce variant used ONLY by the known-answer self-tests.
    62	    static func sealForTest(_ plaintext: Data, key: SymmetricKey, nonce: Data, aad: Data) throws -> (ciphertext: Data, tag: Data) {
    63	        let box = try AES.GCM.seal(plaintext, using: key, nonce: try AES.GCM.Nonce(data: nonce), authenticating: aad)
    64	        return (box.ciphertext, box.tag)
    65	    }
    66	
    67	    static func openForTest(ciphertext: Data, tag: Data, nonce: Data, key: SymmetricKey, aad: Data) throws -> Data {
    68	        let box = try AES.GCM.SealedBox(nonce: try AES.GCM.Nonce(data: nonce), ciphertext: ciphertext, tag: tag)
    69	        return try AES.GCM.open(box, using: key, authenticating: aad)
    70	    }
    71	}
```

## PasscodeProbe/SpikeSelfTests.swift

SHA-256 `2cd190a56c4bad54de46c3b63a09d7bf35af50bad397f3109779847a741c5739` · 145 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	//
     3	// Known-answer tests run at every launch. If ANY test fails, every experiment
     4	// button is disabled: results from an unverified implementation are not usable.
     5	// Vectors: SpikeVectors.swift (published sources, cross-checked in Node.js).
     6	// Passing here is the evidence that the *Swift* code is correct; the Node.js
     7	// cross-check only shows the vectors themselves are correct.
     8	
     9	import CryptoKit
    10	import Foundation
    11	
    12	struct SelfTestResult {
    13	    let name: String
    14	    let passed: Bool
    15	    let detail: String
    16	}
    17	
    18	enum SpikeSelfTests {
    19	    static func runAll(bip39: BIP39?) -> [SelfTestResult] {
    20	        bip39Tests(bip39) + hkdfTests() + gcmTests() + gcmNegativeTests() + spikeDerivationTests()
    21	    }
    22	
    23	    private static func h(_ hex: String) -> Data { Data(hex: hex) ?? Data([0xFF]) }
    24	
    25	    // MARK: BIP-39 (all 8 official 256-bit vectors + NFKD)
    26	
    27	    static func bip39Tests(_ bip39: BIP39?) -> [SelfTestResult] {
    28	        guard let bip39 else {
    29	            return [SelfTestResult(name: "BIP-39 wordlist", passed: false, detail: "wordlist unavailable or hash mismatch")]
    30	        }
    31	        var out: [SelfTestResult] = []
    32	        for (index, vector) in SpikeVectors.bip39.enumerated() {
    33	            let entropy = h(vector.entropyHex)
    34	            let encoded = (try? bip39.encode(entropy))?.joined(separator: " ")
    35	            let decoded = try? bip39.decode(vector.phrase)
    36	            let ok = encoded == vector.phrase && decoded == entropy
    37	            out.append(SelfTestResult(
    38	                name: "BIP-39 vector \(index + 1)/\(SpikeVectors.bip39.count) (\(vector.entropyHex.prefix(8))…)",
    39	                passed: ok, detail: "encode=\(encoded == vector.phrase) decode=\(decoded == entropy)"))
    40	        }
    41	        // NFKD: first word in full-width letters, words separated by no-break spaces.
    42	        let zero = SpikeVectors.bip39[0]
    43	        var tokens = zero.phrase.split(separator: " ").map(String.init)
    44	        tokens[0] = SpikeVectors.nfkdFullWidthAbandon
    45	        let decoded = try? bip39.decode(tokens.joined(separator: "\u{00A0}"))
    46	        out.append(SelfTestResult(name: "BIP-39 NFKD (full-width word, no-break spaces)",
    47	                                  passed: decoded == h(zero.entropyHex), detail: ""))
    48	        return out
    49	    }
    50	
    51	    // MARK: HKDF-SHA256 (RFC 5869 A.1-A.3)
    52	
    53	    static func hkdfTests() -> [SelfTestResult] {
    54	        SpikeVectors.hkdfRFC5869.map { v in
    55	            let okm = SpikeCrypto.hkdf(ikm: h(v.ikmHex), salt: h(v.saltHex), info: h(v.infoHex), length: v.length)
    56	            return SelfTestResult(name: "HKDF \(v.name)", passed: okm.hex == v.okmHex,
    57	                                  detail: "L=\(v.length) got=\(okm.hex.prefix(16))…")
    58	        }
    59	    }
    60	
    61	    // MARK: AES-256-GCM known answers (encrypt and decrypt)
    62	
    63	    static func gcmTests() -> [SelfTestResult] {
    64	        SpikeVectors.gcm.map { v in
    65	            let key = SymmetricKey(data: h(v.keyHex))
    66	            do {
    67	                let sealed = try SpikeCrypto.sealForTest(h(v.plaintextHex), key: key, nonce: h(v.nonceHex), aad: h(v.aadHex))
    68	                let opened = try SpikeCrypto.openForTest(ciphertext: h(v.ciphertextHex), tag: h(v.tagHex),
    69	                                                         nonce: h(v.nonceHex), key: key, aad: h(v.aadHex))
    70	                let ok = sealed.ciphertext.hex == v.ciphertextHex && sealed.tag.hex == v.tagHex && opened == h(v.plaintextHex)
    71	                return SelfTestResult(name: "AES-GCM \(v.name)", passed: ok,
    72	                                      detail: "ct=\(sealed.ciphertext.hex == v.ciphertextHex) tag=\(sealed.tag.hex == v.tagHex) open=\(opened == h(v.plaintextHex))")
    73	            } catch {
    74	                return SelfTestResult(name: "AES-GCM \(v.name)", passed: false, detail: "\(error)")
    75	            }
    76	        }
    77	    }
    78	
    79	    // MARK: AES-256-GCM must reject every modification
    80	
    81	    static func gcmNegativeTests() -> [SelfTestResult] {
    82	        // A NIST vector with non-empty plaintext and AAD.
    83	        guard let v = SpikeVectors.gcm.first(where: { !$0.plaintextHex.isEmpty && !$0.aadHex.isEmpty }) else {
    84	            return [SelfTestResult(name: "AES-GCM negative tests", passed: false, detail: "no suitable vector")]
    85	        }
    86	        let key = h(v.keyHex), nonce = h(v.nonceHex), aad = h(v.aadHex), ct = h(v.ciphertextHex), tag = h(v.tagHex)
    87	        func flipped(_ d: Data) -> Data { var c = d; c[c.startIndex] ^= 0x01; return c }
    88	
    89	        let cases: [(String, Data, Data, Data, Data, Data)] = [
    90	            ("modified ciphertext", key, nonce, aad, flipped(ct), tag),
    91	            ("modified tag", key, nonce, aad, ct, flipped(tag)),
    92	            ("modified nonce", key, flipped(nonce), aad, ct, tag),
    93	            ("modified AAD", key, nonce, flipped(aad), ct, tag),
    94	            ("wrong key", flipped(key), nonce, aad, ct, tag)
    95	        ]
    96	        var out: [SelfTestResult] = []
    97	        // Control: the unmodified vector must open.
    98	        let control = (try? SpikeCrypto.openForTest(ciphertext: ct, tag: tag, nonce: nonce,
    99	                                                    key: SymmetricKey(data: key), aad: aad)) != nil
   100	        out.append(SelfTestResult(name: "AES-GCM negative control (unmodified opens)", passed: control, detail: ""))
   101	        for (name, k, n, a, c, t) in cases {
   102	            var rejected = false
   103	            var detail = "opened (MUST NOT)"
   104	            do {
   105	                _ = try SpikeCrypto.openForTest(ciphertext: c, tag: t, nonce: n, key: SymmetricKey(data: k), aad: a)
   106	            } catch let error as CryptoKitError {
   107	                if case .authenticationFailure = error {
   108	                    rejected = true
   109	                    detail = "authenticationFailure"
   110	                } else {
   111	                    detail = "rejected with \(error), expected authenticationFailure"
   112	                }
   113	            } catch {
   114	                detail = "rejected with \(error), expected authenticationFailure"
   115	            }
   116	            out.append(SelfTestResult(name: "AES-GCM rejects \(name)", passed: rejected, detail: detail))
   117	        }
   118	        return out
   119	    }
   120	
   121	    // MARK: The spike's own derivations and AAD layout
   122	
   123	    static func spikeDerivationTests() -> [SelfTestResult] {
   124	        typealias S = SpikeVectors.Spike
   125	        let testKey = h(S.testKeyHex), walletID = h(S.walletIDHex)
   126	        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: walletID)
   127	        let kek = SpikeCrypto.kek(testKey: testKey, walletID: walletID)
   128	        let kekBytes = kek.withUnsafeBytes { Data($0) }
   129	        let aad = SpikeCrypto.aad("passcodeprobe/dek", walletID, rootID)
   130	        var out = [
   131	            SelfTestResult(name: "Spike root-id derivation", passed: rootID.hex == S.rootIDHex, detail: ""),
   132	            SelfTestResult(name: "Spike dek-kek derivation", passed: kekBytes.hex == S.kekHex, detail: ""),
   133	            SelfTestResult(name: "Spike DEK AAD layout", passed: aad.hex == S.dekAADHex, detail: "")
   134	        ]
   135	        do {
   136	            let sealed = try SpikeCrypto.sealForTest(h(S.dekHex), key: kek, nonce: h(S.nonceHex), aad: aad)
   137	            out.append(SelfTestResult(name: "Spike DEK wrap (fixed nonce)",
   138	                                      passed: sealed.ciphertext.hex == S.wrappedDEKCiphertextHex && sealed.tag.hex == S.wrappedDEKTagHex,
   139	                                      detail: ""))
   140	        } catch {
   141	            out.append(SelfTestResult(name: "Spike DEK wrap (fixed nonce)", passed: false, detail: "\(error)"))
   142	        }
   143	        return out
   144	    }
   145	}
```

## PasscodeProbe/SpikeVectors.swift

SHA-256 `a2e839aa83f8c6e4058643c9c8eade12ad7df73d4850f908e386c48b25dc4fc9` · 91 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// GENERATED from published sources by a Node.js script; every vector below was
     3	// reproduced independently with Node.js crypto before being written here.
     4	// Do not edit by hand. Sources:
     5	//   BIP-39: trezor/python-mnemonic vectors.json (all 8 English 256-bit vectors)
     6	//   HKDF:   RFC 5869 Appendix A.1-A.3 (SHA-256), rfc-editor.org text
     7	//   AES-GCM: McGrew-Viega GCM specification Test Cases 13-14;
     8	//            NIST CAVP gcmEncryptExtIV256.rsp (two entries with AAD)
     9	//   Spike:  this app's own HKDF labels and AAD layout, from fixed inputs
    10	
    11	import Foundation
    12	
    13	enum SpikeVectors {
    14	    struct BIP39Vector { let entropyHex: String; let phrase: String }
    15	    struct HKDFVector { let name: String; let ikmHex: String; let saltHex: String; let infoHex: String; let length: Int; let okmHex: String }
    16	    struct GCMVector { let name: String; let keyHex: String; let nonceHex: String; let plaintextHex: String; let aadHex: String; let ciphertextHex: String; let tagHex: String }
    17	
    18	    static let bip39: [BIP39Vector] = [
    19	        BIP39Vector(entropyHex: "0000000000000000000000000000000000000000000000000000000000000000",
    20	                    phrase: "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art"),
    21	        BIP39Vector(entropyHex: "7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f",
    22	                    phrase: "legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth title"),
    23	        BIP39Vector(entropyHex: "8080808080808080808080808080808080808080808080808080808080808080",
    24	                    phrase: "letter advice cage absurd amount doctor acoustic avoid letter advice cage absurd amount doctor acoustic avoid letter advice cage absurd amount doctor acoustic bless"),
    25	        BIP39Vector(entropyHex: "ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    26	                    phrase: "zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo vote"),
    27	        BIP39Vector(entropyHex: "68a79eaca2324873eacc50cb9c6eca8cc68ea5d936f98787c60c7ebc74e6ce7c",
    28	                    phrase: "hamster diagram private dutch cause delay private meat slide toddler razor book happy fancy gospel tennis maple dilemma loan word shrug inflict delay length"),
    29	        BIP39Vector(entropyHex: "9f6a2878b2520799a44ef18bc7df394e7061a224d2c33cd015b157d746869863",
    30	                    phrase: "panda eyebrow bullet gorilla call smoke muffin taste mesh discover soft ostrich alcohol speed nation flash devote level hobby quick inner drive ghost inside"),
    31	        BIP39Vector(entropyHex: "066dca1a2bb7e8a1db2832148ce9933eea0f3ac9548d793112d9a95c9407efad",
    32	                    phrase: "all hour make first leader extend hole alien behind guard gospel lava path output census museum junior mass reopen famous sing advance salt reform"),
    33	        BIP39Vector(entropyHex: "f585c11aec520db57dd353c69554b21a89b20fb0650966fa0a9d6f74fd989d8f",
    34	                    phrase: "void come effort suffer camp survey warrior heavy shoot primary clutch crush open amazing screen patrol group space point ten exist slush involve unfold")
    35	    ]
    36	
    37	    /// NFKD case: full-width "abandon" (U+FF41 U+FF42 U+FF41 U+FF4E U+FF44 U+FF4F U+FF4E) must normalize to "abandon".
    38	    static let nfkdFullWidthAbandon = "ａｂａｎｄｏｎ"
    39	
    40	    static let hkdfRFC5869: [HKDFVector] = [
    41	        HKDFVector(name: "RFC 5869 A.1", ikmHex: "0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b",
    42	                   saltHex: "000102030405060708090a0b0c",
    43	                   infoHex: "f0f1f2f3f4f5f6f7f8f9",
    44	                   length: 42, okmHex: "3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf34007208d5b887185865"),
    45	        HKDFVector(name: "RFC 5869 A.2", ikmHex: "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f202122232425262728292a2b2c2d2e2f303132333435363738393a3b3c3d3e3f404142434445464748494a4b4c4d4e4f",
    46	                   saltHex: "606162636465666768696a6b6c6d6e6f707172737475767778797a7b7c7d7e7f808182838485868788898a8b8c8d8e8f909192939495969798999a9b9c9d9e9fa0a1a2a3a4a5a6a7a8a9aaabacadaeaf",
    47	                   infoHex: "b0b1b2b3b4b5b6b7b8b9babbbcbdbebfc0c1c2c3c4c5c6c7c8c9cacbcccdcecfd0d1d2d3d4d5d6d7d8d9dadbdcdddedfe0e1e2e3e4e5e6e7e8e9eaebecedeeeff0f1f2f3f4f5f6f7f8f9fafbfcfdfeff",
    48	                   length: 82, okmHex: "b11e398dc80327a1c8e7f78c596a49344f012eda2d4efad8a050cc4c19afa97c59045a99cac7827271cb41c65e590e09da3275600c2f09b8367793a9aca3db71cc30c58179ec3e87c14c01d5c1f3434f1d87"),
    49	        HKDFVector(name: "RFC 5869 A.3", ikmHex: "0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b0b",
    50	                   saltHex: "",
    51	                   infoHex: "",
    52	                   length: 42, okmHex: "8da4e775a563c18f715f802a063c5a31b8a11f5c5ee1879ec3454e5f3c738d2d9d201395faa4b61a96c8")
    53	    ]
    54	
    55	    static let gcm: [GCMVector] = [
    56	        GCMVector(name: "McGrew-Viega GCM specification, Test Case 13",
    57	                  keyHex: "0000000000000000000000000000000000000000000000000000000000000000",
    58	                  nonceHex: "000000000000000000000000", plaintextHex: "",
    59	                  aadHex: "",
    60	                  ciphertextHex: "", tagHex: "530f8afbc74536b9a963b4f1c4cb738b"),
    61	        GCMVector(name: "McGrew-Viega GCM specification, Test Case 14",
    62	                  keyHex: "0000000000000000000000000000000000000000000000000000000000000000",
    63	                  nonceHex: "000000000000000000000000", plaintextHex: "00000000000000000000000000000000",
    64	                  aadHex: "",
    65	                  ciphertextHex: "cea7403d4d606b6e074ec5d3baf39d18", tagHex: "d0d1c8a799996bf0265b98b5d48ab919"),
    66	        GCMVector(name: "NIST CAVP gcmEncryptExtIV256.rsp, Keylen=256 IVlen=96 PTlen=128 AADlen=128 Taglen=128, Count = 0",
    67	                  keyHex: "92e11dcdaa866f5ce790fd24501f92509aacf4cb8b1339d50c9c1240935dd08b",
    68	                  nonceHex: "ac93a1a6145299bde902f21a", plaintextHex: "2d71bcfa914e4ac045b2aa60955fad24",
    69	                  aadHex: "1e0889016f67601c8ebea4943bc23ad6",
    70	                  ciphertextHex: "8995ae2e6df3dbf96fac7b7137bae67f", tagHex: "eca5aa77d51d4a0a14d9c51e1da474ab"),
    71	        GCMVector(name: "NIST CAVP gcmEncryptExtIV256.rsp, Keylen=256 IVlen=96 PTlen=408 AADlen=160 Taglen=128, Count = 0",
    72	                  keyHex: "24501ad384e473963d476edcfe08205237acfd49b5b8f33857f8114e863fec7f",
    73	                  nonceHex: "9ff18563b978ec281b3f2794", plaintextHex: "27f348f9cdc0c5bd5e66b1ccb63ad920ff2219d14e8d631b3872265cf117ee86757accb158bd9abb3868fdc0d0b074b5f01b2c",
    74	                  aadHex: "adb5ec720ccf9898500028bf34afccbcaca126ef",
    75	                  ciphertextHex: "eb7cb754c824e8d96f7c6d9b76c7d26fb874ffbf1d65c6f64a698d839b0b06145dae82057ad55994cf59ad7f67c0fa5e85fab8", tagHex: "bc95c532fecc594c36d1550286a7a3f0")
    76	    ]
    77	
    78	    /// Spike derivations from fixed inputs (Node.js crypto.hkdfSync / aes-256-gcm).
    79	    enum Spike {
    80	        static let testKeyHex = "000102030405060708090a0b0c0d0e0f101112131415161718191a1b1c1d1e1f"
    81	        static let walletIDHex = "a0a1a2a3a4a5a6a7a8a9aaabacadaeaf"
    82	        static let rootIDHex = "240aeb11d38f172af527df4e3aad3588"
    83	        static let kekHex = "e86a28a17365936127db3fd17ff8459ba32e1df88951cb97ebbe7da1029f1ed8"
    84	        static let dekHex = "404142434445464748494a4b4c4d4e4f505152535455565758595a5b5c5d5e5f"
    85	        static let nonceHex = "000102030405060708090a0b"
    86	        /// "passcodeprobe/dek" || walletID || rootID
    87	        static let dekAADHex = "70617373636f646570726f62652f64656ba0a1a2a3a4a5a6a7a8a9aaabacadaeaf240aeb11d38f172af527df4e3aad3588"
    88	        static let wrappedDEKCiphertextHex = "728ba1b9f6a76fe8d6b59c9ba3c41cbd7c597d3dc95b0bf92cbf736c3e02addf"
    89	        static let wrappedDEKTagHex = "2e848e7abce5869a30dd97f98fd34c30"
    90	    }
    91	}
```

## PasscodeProbe/SpikeWallet.swift

SHA-256 `433baf6b5d31151ae3fad94532751de73c73b9b6579c8234f73b0e2b3d4ed1e6` · 292 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	//
     3	// A test wallet copy built with the same hierarchy as ADR-008 (spike labels):
     4	//   24-word phrase -> 256-bit WRK -> HKDF(salt = walletID) -> KEK
     5	//   KEK -> AES-GCM unwrap of the random DEK -> AES-GCM decrypt of record + file
     6	// Recovery here makes NO Security-framework call (no Keychain, no Secure
     7	// Enclave); SpikeKeychain's call counter is checked around every attempt.
     8	
     9	import CryptoKit
    10	import Foundation
    11	
    12	struct WalletFiles {
    13	    let database: URL
    14	    let blob: URL
    15	
    16	    var wal: URL { URL(fileURLWithPath: database.path + "-wal") }
    17	    var shm: URL { URL(fileURLWithPath: database.path + "-shm") }
    18	    var journal: URL { URL(fileURLWithPath: database.path + "-journal") }
    19	    /// Files that carry wallet data. (-shm is SQLite's shared-memory index.)
    20	    var dataBearing: [URL] { [database, wal, blob] }
    21	    var allSQLiteFiles: [URL] { [database, wal, shm, journal] }
    22	}
    23	
    24	enum RecoveryOutcome: CustomStringConvertible {
    25	    case recovered
    26	    case failed(stage: String, reason: String)
    27	
    28	    var isRecovered: Bool {
    29	        if case .recovered = self { return true }
    30	        return false
    31	    }
    32	
    33	    var failedStage: String? {
    34	        if case .failed(let stage, _) = self { return stage }
    35	        return nil
    36	    }
    37	
    38	    var description: String {
    39	        switch self {
    40	        case .recovered: return "recovered (all checks passed)"
    41	        case .failed(let stage, let reason): return "failed at stage=\(stage): \(reason)"
    42	        }
    43	    }
    44	}
    45	
    46	enum SpikeWallet {
    47	    static let supportedRecoveryScheme: UInt8 = 1
    48	
    49	    /// Creates a wallet copy: SQLite (WAL, persistent WAL, Complete protection
    50	    /// via the SQLite open flag) + an encrypted file written with Complete protection.
    51	    @discardableResult
    52	    static func create(testKey: Data, walletID: Data, files: WalletFiles) throws -> Data {
    53	        var dek = try SpikeCrypto.randomBytes(32)
    54	        defer { dek.resetBytes(in: 0..<dek.count) }
    55	        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: walletID)
    56	        let kek = SpikeCrypto.kek(testKey: testKey, walletID: walletID)
    57	        let wrappedDEK = try SpikeCrypto.seal(dek, key: kek, aad: SpikeCrypto.aad("passcodeprobe/dek", walletID, rootID))
    58	        let dekKey = SymmetricKey(data: dek)
    59	        let recordCT = try SpikeCrypto.seal(SpikeCrypto.knownRecordPlaintext, key: dekKey,
    60	                                            aad: SpikeCrypto.aad("passcodeprobe/record", walletID))
    61	        let fileCT = try SpikeCrypto.seal(SpikeCrypto.knownFilePlaintext, key: dekKey,
    62	                                          aad: SpikeCrypto.aad("passcodeprobe/file", walletID))
    63	        do {
    64	            let db = try SpikeDatabase(path: files.database.path, create: true)
    65	            try db.exec("PRAGMA journal_mode=WAL;")
    66	            try db.exec("CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v BLOB NOT NULL);")
    67	            try db.exec("CREATE TABLE IF NOT EXISTS records(id INTEGER PRIMARY KEY, ct BLOB NOT NULL);")
    68	            try db.putMeta("recovery_scheme", Data([supportedRecoveryScheme]))
    69	            try db.putMeta("wallet_id", walletID)
    70	            try db.putMeta("root_id", rootID)
    71	            try db.putMeta("wrapped_dek", wrappedDEK)
    72	            try db.putRecord(id: 1, ciphertext: recordCT)
    73	        }
    74	        try fileCT.write(to: files.blob, options: [.completeFileProtection])
    75	        return rootID
    76	    }
    77	
    78	    /// Read-only. Never writes to the copy, never calls the Security framework,
    79	    /// and reports `.recovered` only if every check passes.
    80	    static func attemptRecovery(phrase: String, bip39: BIP39, files: WalletFiles) -> RecoveryOutcome {
    81	        var testKey: Data
    82	        do {
    83	            testKey = try bip39.decode(phrase)
    84	        } catch {
    85	            return .failed(stage: "phrase", reason: "\(error)")
    86	        }
    87	        defer { testKey.resetBytes(in: 0..<testKey.count) }
    88	        return attemptRecovery(testKey: testKey, files: files)
    89	    }
    90	
    91	    private struct Meta {
    92	        let scheme: Data
    93	        let walletID: Data
    94	        let rootID: Data
    95	        let wrappedDEK: Data
    96	    }
    97	
    98	    private static func readMeta(_ db: SpikeDatabase) -> Result<Meta, SpikeError> {
    99	        do {
   100	            guard let s = try db.meta("recovery_scheme"),
   101	                  let w = try db.meta("wallet_id"),
   102	                  let r = try db.meta("root_id"),
   103	                  let d = try db.meta("wrapped_dek") else {
   104	                return .failure(.mismatch("required meta rows missing"))
   105	            }
   106	            return .success(Meta(scheme: s, walletID: w, rootID: r, wrappedDEK: d))
   107	        } catch let error as SpikeError {
   108	            return .failure(error)
   109	        } catch {
   110	            return .failure(.mismatch("\(error)"))
   111	        }
   112	    }
   113	
   114	    static func attemptRecovery(testKey: Data, files: WalletFiles) -> RecoveryOutcome {
   115	        let db: SpikeDatabase
   116	        do {
   117	            db = try SpikeDatabase(path: files.database.path, create: false, readOnly: true)
   118	        } catch {
   119	            return .failed(stage: "database-open", reason: "\(error)")
   120	        }
   121	
   122	        let meta: Meta
   123	        switch readMeta(db) {
   124	        case .success(let m): meta = m
   125	        case .failure(let e): return .failed(stage: "database-read", reason: "\(e)")
   126	        }
   127	
   128	        // Scheme is checked before any key derivation.
   129	        guard meta.scheme == Data([supportedRecoveryScheme]) else {
   130	            return .failed(stage: "scheme", reason: "unsupported recovery_scheme \(meta.scheme.hex)")
   131	        }
   132	
   133	        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: meta.walletID)
   134	        guard rootID == meta.rootID else {
   135	            return .failed(stage: "root-id", reason: "phrase does not belong to this wallet copy")
   136	        }
   137	
   138	        let kek = SpikeCrypto.kek(testKey: testKey, walletID: meta.walletID)
   139	        var dek: Data
   140	        do {
   141	            dek = try SpikeCrypto.open(meta.wrappedDEK, key: kek,
   142	                                       aad: SpikeCrypto.aad("passcodeprobe/dek", meta.walletID, rootID))
   143	        } catch {
   144	            return .failed(stage: "dek-unwrap", reason: "AES-GCM authentication failed: \(error)")
   145	        }
   146	        defer { dek.resetBytes(in: 0..<dek.count) }
   147	        let dekKey = SymmetricKey(data: dek)
   148	
   149	        // Reading and decrypting are separate stages, so an unreadable file is
   150	        // never reported as an authentication failure.
   151	        let recordCT: Data
   152	        do {
   153	            guard let ct = try db.record(id: 1) else {
   154	                return .failed(stage: "record-read", reason: "record 1 missing")
   155	            }
   156	            recordCT = ct
   157	        } catch {
   158	            return .failed(stage: "record-read", reason: "\(error)")
   159	        }
   160	        do {
   161	            let record = try SpikeCrypto.open(recordCT, key: dekKey, aad: SpikeCrypto.aad("passcodeprobe/record", meta.walletID))
   162	            guard record == SpikeCrypto.knownRecordPlaintext else {
   163	                return .failed(stage: "record-decrypt", reason: "unexpected plaintext")
   164	            }
   165	        } catch {
   166	            return .failed(stage: "record-decrypt", reason: "AES-GCM authentication failed: \(error)")
   167	        }
   168	
   169	        let fileCT: Data
   170	        do {
   171	            fileCT = try Data(contentsOf: files.blob)
   172	        } catch {
   173	            let ns = error as NSError
   174	            return .failed(stage: "file-read", reason: "\(ns.domain)#\(ns.code)")
   175	        }
   176	        do {
   177	            let file = try SpikeCrypto.open(fileCT, key: dekKey, aad: SpikeCrypto.aad("passcodeprobe/file", meta.walletID))
   178	            guard file == SpikeCrypto.knownFilePlaintext else {
   179	                return .failed(stage: "file-decrypt", reason: "unexpected plaintext")
   180	            }
   181	        } catch {
   182	            return .failed(stage: "file-decrypt", reason: "AES-GCM authentication failed: \(error)")
   183	        }
   184	        return .recovered
   185	    }
   186	
   187	    /// DIAGNOSTIC ONLY (S-10 N1/N2). Skips the root_id comparison and tries to
   188	    /// unwrap the DEK with a wrong key, to show the rejection also holds at the
   189	    /// AES-GCM authentication layer. Never used by the recovery path.
   190	    /// The stored root_id is used in the AAD so that only the key differs.
   191	    static func diagnosticUnwrapIgnoringRootID(testKey: Data, files: WalletFiles) -> RecoveryOutcome {
   192	        let db: SpikeDatabase
   193	        do {
   194	            db = try SpikeDatabase(path: files.database.path, create: false, readOnly: true)
   195	        } catch {
   196	            return .failed(stage: "database-open", reason: "\(error)")
   197	        }
   198	        let meta: Meta
   199	        switch readMeta(db) {
   200	        case .success(let m): meta = m
   201	        case .failure(let e): return .failed(stage: "database-read", reason: "\(e)")
   202	        }
   203	        let kek = SpikeCrypto.kek(testKey: testKey, walletID: meta.walletID)
   204	        do {
   205	            var dek = try SpikeCrypto.open(meta.wrappedDEK, key: kek,
   206	                                           aad: SpikeCrypto.aad("passcodeprobe/dek", meta.walletID, meta.rootID))
   207	            dek.resetBytes(in: 0..<dek.count)
   208	            return .recovered
   209	        } catch let error as CryptoKitError {
   210	            if case .authenticationFailure = error {
   211	                return .failed(stage: "dek-unwrap-authentication", reason: "AES-GCM authenticationFailure")
   212	            }
   213	            return .failed(stage: "dek-unwrap-other", reason: "\(error)")
   214	        } catch {
   215	            return .failed(stage: "dek-unwrap-other", reason: "\(error)")
   216	        }
   217	    }
   218	
   219	    /// Non-secret identity of a copy, read-only.
   220	    static func identity(of files: WalletFiles) -> (walletID: Data, rootID: Data)? {
   221	        guard let db = try? SpikeDatabase(path: files.database.path, create: false, readOnly: true),
   222	              let walletID = try? db.meta("wallet_id"),
   223	              let rootID = try? db.meta("root_id") else { return nil }
   224	        return (walletID, rootID)
   225	    }
   226	
   227	    /// SHA-256 per data-bearing file, used to prove a copy was not modified.
   228	    static func fingerprint(_ files: WalletFiles) -> String {
   229	        files.dataBearing.map { url -> String in
   230	            guard let data = try? Data(contentsOf: url) else { return "\(url.lastPathComponent)=unreadable-or-absent" }
   231	            return "\(url.lastPathComponent)=\(SpikeCrypto.sha256Hex(data).prefix(16))"
   232	        }.joined(separator: ",")
   233	    }
   234	
   235	    // MARK: Staging copies and tampering (S-10)
   236	
   237	    /// Always starts from a clean destination: every SQLite file and the blob
   238	    /// are removed first, so no earlier tampering can leak into this copy.
   239	    static func copy(_ source: WalletFiles, to destination: WalletFiles) throws {
   240	        let fm = FileManager.default
   241	        for url in destination.allSQLiteFiles + [destination.blob] where fm.fileExists(atPath: url.path) {
   242	            try fm.removeItem(at: url)
   243	        }
   244	        let pairs = [(source.database, destination.database), (source.wal, destination.wal), (source.blob, destination.blob)]
   245	        for (from, to) in pairs where fm.fileExists(atPath: from.path) {
   246	            try fm.copyItem(at: from, to: to)
   247	        }
   248	    }
   249	
   250	    static func flipOneByte(_ data: Data, at offset: Int) -> Data {
   251	        var copy = data
   252	        let index = copy.startIndex + min(offset, copy.count - 1)
   253	        copy[index] ^= 0x01
   254	        return copy
   255	    }
   256	
   257	    /// Changes one byte inside the record ciphertext (after the 12-byte nonce).
   258	    static func tamperRecord(_ files: WalletFiles) throws {
   259	        let db = try SpikeDatabase(path: files.database.path, create: false)
   260	        guard let ct = try db.record(id: 1) else { throw SpikeError.mismatch("record 1 missing") }
   261	        try db.putRecord(id: 1, ciphertext: flipOneByte(ct, at: 20))
   262	    }
   263	
   264	    /// Changes one byte inside the wrapped DEK ciphertext.
   265	    static func tamperWrappedDEK(_ files: WalletFiles) throws {
   266	        let db = try SpikeDatabase(path: files.database.path, create: false)
   267	        guard let wrapped = try db.meta("wrapped_dek") else { throw SpikeError.mismatch("wrapped_dek missing") }
   268	        try db.putMeta("wrapped_dek", flipOneByte(wrapped, at: 20))
   269	    }
   270	
   271	    static func setRecoveryScheme(_ files: WalletFiles, to value: UInt8) throws {
   272	        let db = try SpikeDatabase(path: files.database.path, create: false)
   273	        try db.putMeta("recovery_scheme", Data([value]))
   274	    }
   275	
   276	    // MARK: D1 control databases (measurement control, no wallet data)
   277	
   278	    /// Creates databases holding only random bytes in the control directory,
   279	    /// which has NO explicit protection attribute. Both are opened with the
   280	    /// SQLite Complete-protection flag, so their -wal/-shm/-journal classes show
   281	    /// what the flag alone does. No explicit protection is ever set on them.
   282	    static func createControlDatabases() throws {
   283	        let wal = try SpikeDatabase(path: SpikeFiles.controlWALDatabaseURL.path, create: true)
   284	        try wal.exec("PRAGMA journal_mode=WAL;")
   285	        try wal.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
   286	        try wal.exec("INSERT INTO t(x) VALUES (randomblob(64));")
   287	        let rollback = try SpikeDatabase(path: SpikeFiles.controlRollbackDatabaseURL.path, create: true)
   288	        try rollback.exec("PRAGMA journal_mode=PERSIST;")
   289	        try rollback.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
   290	        try rollback.exec("INSERT INTO t(x) VALUES (randomblob(64));")
   291	    }
   292	}
```

## PasscodeProbe/SpikeKeychain.swift

SHA-256 `2f8ab2c8334e481c5774e1965d15eeb69b11828af5c375a15898088f63aed2a9` · 305 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Uses exactly the protection settings the product will use:
     3	//   Secure Enclave P-256 key: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly + [.privateKeyUsage, .userPresence]
     4	//   Device wrap (generic password): kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
     5	// The test root key is stored ONLY as an ECIES ciphertext under the SE key.
     6	// There is no fallback that stores it any other way.
     7	//
     8	// Every Security-framework call in the app goes through this file and
     9	// increments `calls`, so recovery can prove at runtime that it made none (K6).
    10	// The proof covers this app's code paths; a grep for "Sec" outside this file
    11	// (only SecRandomCopyBytes in SpikeCrypto, which is not Keychain/SE) completes it.
    12	
    13	import Foundation
    14	import LocalAuthentication
    15	import Security
    16	
    17	/// Thread-safe counter of Security-framework calls.
    18	final class SecurityCallCounter: @unchecked Sendable {
    19	    private let lock = NSLock()
    20	    private var count = 0
    21	
    22	    func increment() {
    23	        lock.lock()
    24	        count += 1
    25	        lock.unlock()
    26	    }
    27	
    28	    var value: Int {
    29	        lock.lock()
    30	        defer { lock.unlock() }
    31	        return count
    32	    }
    33	}
    34	
    35	/// Result of testing one Secure Enclave key generation (C4). Value types only.
    36	struct KeyUsabilityResult: Sendable {
    37	    let label: String
    38	    let referencesFound: Int
    39	    let referenceStatus: String
    40	    let keyRoundTrip: String
    41	    let keyUsable: Bool
    42	    let wrapResult: String
    43	    let walletCheck: String
    44	}
    45	
    46	enum SpikeKeychain {
    47	    static let service = "PasscodeProbe.deviceWrap"
    48	    static let algorithm: SecKeyAlgorithm = .eciesEncryptionCofactorVariableIVX963SHA256AESGCM
    49	    static let calls = SecurityCallCounter()
    50	
    51	    // MARK: Secure Enclave key
    52	
    53	    /// Deletes any existing key with this tag first (no duplicates), then creates one.
    54	    static func createSecureEnclaveKey(tag: String) throws -> SecKey {
    55	        deleteKey(tag: tag)
    56	        calls.increment()
    57	        var error: Unmanaged<CFError>?
    58	        guard let access = SecAccessControlCreateWithFlags(
    59	            kCFAllocatorDefault,
    60	            kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
    61	            [.privateKeyUsage, .userPresence],
    62	            &error) else {
    63	            throw cfError(error, "SecAccessControlCreateWithFlags")
    64	        }
    65	        let attributes: [String: Any] = [
    66	            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
    67	            kSecAttrKeySizeInBits as String: 256,
    68	            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
    69	            kSecPrivateKeyAttrs as String: [
    70	                kSecAttrIsPermanent as String: true,
    71	                kSecAttrApplicationTag as String: Data(tag.utf8),
    72	                kSecAttrAccessControl as String: access
    73	            ] as [String: Any]
    74	        ]
    75	        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
    76	            throw cfError(error, "SecKeyCreateRandomKey")
    77	        }
    78	        return key
    79	    }
    80	
    81	    /// Returns ALL private-key references with this tag, so duplicates are visible.
    82	    /// Returning a reference does not require authentication; using it does.
    83	    static func findPrivateKeys(tag: String, context: LAContext? = nil) -> (keys: [SecKey], status: OSStatus) {
    84	        calls.increment()
    85	        var query: [String: Any] = [
    86	            kSecClass as String: kSecClassKey,
    87	            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
    88	            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
    89	            kSecAttrApplicationTag as String: Data(tag.utf8),
    90	            kSecReturnRef as String: true,
    91	            kSecMatchLimit as String: kSecMatchLimitAll
    92	        ]
    93	        if let context { query[kSecUseAuthenticationContext as String] = context }
    94	        var item: CFTypeRef?
    95	        let status = SecItemCopyMatching(query as CFDictionary, &item)
    96	        guard status == errSecSuccess, let array = item as? [Any] else { return ([], status) }
    97	        return (array.map { $0 as! SecKey }, status)
    98	    }
    99	
   100	    static func publicKeyFingerprint(_ privateKey: SecKey) throws -> String {
   101	        calls.increment()
   102	        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
   103	            throw SpikeError.security("SecKeyCopyPublicKey", -1)
   104	        }
   105	        var error: Unmanaged<CFError>?
   106	        guard let rep = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
   107	            throw cfError(error, "SecKeyCopyExternalRepresentation")
   108	        }
   109	        return SpikeCrypto.sha256Hex(rep)
   110	    }
   111	
   112	    static func wrap(_ secret: Data, with privateKey: SecKey) throws -> Data {
   113	        calls.increment()
   114	        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
   115	            throw SpikeError.security("SecKeyCopyPublicKey", -1)
   116	        }
   117	        var error: Unmanaged<CFError>?
   118	        guard let ciphertext = SecKeyCreateEncryptedData(publicKey, algorithm, secret as CFData, &error) as Data? else {
   119	            throw cfError(error, "SecKeyCreateEncryptedData")
   120	        }
   121	        return ciphertext
   122	    }
   123	
   124	    static func unwrap(_ ciphertext: Data, with privateKey: SecKey) throws -> Data {
   125	        calls.increment()
   126	        var error: Unmanaged<CFError>?
   127	        guard let plaintext = SecKeyCreateDecryptedData(privateKey, algorithm, ciphertext as CFData, &error) as Data? else {
   128	            throw cfError(error, "SecKeyCreateDecryptedData")
   129	        }
   130	        return plaintext
   131	    }
   132	
   133	    /// Tests the private key ITSELF, independent of the wrap item: encrypt 32
   134	    /// random bytes with the public key and decrypt them with the private key.
   135	    static func roundTrip(_ privateKey: SecKey) -> (usable: Bool, detail: String) {
   136	        do {
   137	            let probe = try SpikeCrypto.randomBytes(32)
   138	            let ciphertext = try wrap(probe, with: privateKey)
   139	            let plaintext = try unwrap(ciphertext, with: privateKey)
   140	            return plaintext == probe ? (true, "round trip ok") : (false, "round trip MISMATCH")
   141	        } catch {
   142	            return (false, "\(error)")
   143	        }
   144	    }
   145	
   146	    /// C4 for one generation. Runs OFF the main actor (the decrypt may block on
   147	    /// a system prompt). Always tests the key even if authentication failed:
   148	    /// the failure code is itself the measurement.
   149	    static func evaluate(_ generation: Generation, context: LAContext?, expectedKeyHash: String) -> KeyUsabilityResult {
   150	        let (keys, status) = findPrivateKeys(tag: generation.keyTag, context: context)
   151	        guard let key = keys.first else {
   152	            return KeyUsabilityResult(label: generation.label, referencesFound: 0, referenceStatus: describe(status),
   153	                                      keyRoundTrip: "not attempted (no reference)", keyUsable: false,
   154	                                      wrapResult: "not attempted", walletCheck: "not attempted")
   155	        }
   156	        let trip = roundTrip(key)
   157	        var wrapResult = "not attempted"
   158	        var walletCheck = "not attempted"
   159	        let (wrapped, itemStatus) = readDeviceWrap(account: generation.itemAccount)
   160	        if let wrapped {
   161	            do {
   162	                var testKey = try unwrap(wrapped, with: key)
   163	                defer { testKey.resetBytes(in: 0..<testKey.count) }
   164	                wrapResult = "ECIES decrypt ok; keyMatchesSetup=\(SpikeCrypto.sha256Hex(testKey) == expectedKeyHash)"
   165	                walletCheck = SpikeWallet.attemptRecovery(testKey: testKey, files: SpikeFiles.wallet).description
   166	            } catch {
   167	                wrapResult = "ECIES decrypt failed: \(error)"
   168	            }
   169	        } else {
   170	            wrapResult = "wrap item not accessible: \(describe(itemStatus))"
   171	        }
   172	        return KeyUsabilityResult(label: generation.label, referencesFound: keys.count, referenceStatus: describe(status),
   173	                                  keyRoundTrip: trip.detail, keyUsable: trip.usable,
   174	                                  wrapResult: wrapResult, walletCheck: walletCheck)
   175	    }
   176	
   177	    // MARK: Device wrap item
   178	
   179	    /// Deletes any existing item for this account first (no duplicates), then adds.
   180	    static func storeDeviceWrap(_ data: Data, account: String) -> OSStatus {
   181	        _ = deleteDeviceWrap(account: account)
   182	        calls.increment()
   183	        let query: [String: Any] = [
   184	            kSecClass as String: kSecClassGenericPassword,
   185	            kSecAttrService as String: service,
   186	            kSecAttrAccount as String: account,
   187	            kSecAttrAccessible as String: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
   188	            kSecValueData as String: data
   189	        ]
   190	        return SecItemAdd(query as CFDictionary, nil)
   191	    }
   192	
   193	    /// Existence + accessibility class, without reading the secret bytes.
   194	    static func readDeviceWrapAttributes(account: String) -> (accessible: String?, status: OSStatus) {
   195	        calls.increment()
   196	        let query: [String: Any] = [
   197	            kSecClass as String: kSecClassGenericPassword,
   198	            kSecAttrService as String: service,
   199	            kSecAttrAccount as String: account,
   200	            kSecReturnAttributes as String: true,
   201	            kSecMatchLimit as String: kSecMatchLimitOne
   202	        ]
   203	        var item: CFTypeRef?
   204	        let status = SecItemCopyMatching(query as CFDictionary, &item)
   205	        let attributes = item as? [String: Any]
   206	        return (attributes?[kSecAttrAccessible as String] as? String, status)
   207	    }
   208	
   209	    static func readDeviceWrap(account: String) -> (Data?, OSStatus) {
   210	        calls.increment()
   211	        let query: [String: Any] = [
   212	            kSecClass as String: kSecClassGenericPassword,
   213	            kSecAttrService as String: service,
   214	            kSecAttrAccount as String: account,
   215	            kSecReturnData as String: true,
   216	            kSecMatchLimit as String: kSecMatchLimitOne
   217	        ]
   218	        var item: CFTypeRef?
   219	        let status = SecItemCopyMatching(query as CFDictionary, &item)
   220	        return (item as? Data, status)
   221	    }
   222	
   223	    // MARK: Counting and deletion
   224	
   225	    /// Number of SE key references and wrap items the system returns for the
   226	    /// given tags. "Returned" is what is measured; it is not proof of existence
   227	    /// or deletion.
   228	    static func countDeviceMaterial(keyTags: [String]) -> (keys: Int, items: Int) {
   229	        var keys = 0
   230	        for tag in keyTags { keys += findPrivateKeys(tag: tag).keys.count }
   231	        calls.increment()
   232	        let query: [String: Any] = [
   233	            kSecClass as String: kSecClassGenericPassword,
   234	            kSecAttrService as String: service,
   235	            kSecReturnAttributes as String: true,
   236	            kSecMatchLimit as String: kSecMatchLimitAll
   237	        ]
   238	        var item: CFTypeRef?
   239	        let status = SecItemCopyMatching(query as CFDictionary, &item)
   240	        let items = status == errSecSuccess ? ((item as? [Any])?.count ?? 0) : 0
   241	        return (keys, items)
   242	    }
   243	
   244	    @discardableResult
   245	    static func deleteKey(tag: String) -> OSStatus {
   246	        calls.increment()
   247	        let query: [String: Any] = [
   248	            kSecClass as String: kSecClassKey,
   249	            kSecAttrApplicationTag as String: Data(tag.utf8)
   250	        ]
   251	        return SecItemDelete(query as CFDictionary)
   252	    }
   253	
   254	    @discardableResult
   255	    static func deleteDeviceWrap(account: String) -> OSStatus {
   256	        calls.increment()
   257	        let query: [String: Any] = [
   258	            kSecClass as String: kSecClassGenericPassword,
   259	            kSecAttrService as String: service,
   260	            kSecAttrAccount as String: account
   261	        ]
   262	        return SecItemDelete(query as CFDictionary)
   263	    }
   264	
   265	    /// Deletes every key with the given tags and every wrap item; returns one
   266	    /// status line per delete (errSecItemNotFound is expected for unused tags).
   267	    static func deleteAll(keyTags: [String]) -> [String] {
   268	        var report: [String] = []
   269	        for tag in keyTags {
   270	            let status = deleteKey(tag: tag)
   271	            if status != errSecItemNotFound { report.append("key \(tag): \(describe(status))") }
   272	        }
   273	        calls.increment()
   274	        let itemQuery: [String: Any] = [
   275	            kSecClass as String: kSecClassGenericPassword,
   276	            kSecAttrService as String: service
   277	        ]
   278	        report.append("wrap items: \(describe(SecItemDelete(itemQuery as CFDictionary)))")
   279	        return report
   280	    }
   281	
   282	    /// Human-readable status. "Not returned" is deliberately NOT reported as
   283	    /// "deleted": a query can fail to return an item that still exists.
   284	    static func describe(_ status: OSStatus) -> String {
   285	        let label: String
   286	        switch status {
   287	        case errSecSuccess: label = "success"
   288	        case errSecItemNotFound: label = "itemNotFound: not returned (deleted OR not visible; not proof of deletion)"
   289	        case errSecInteractionNotAllowed: label = "interactionNotAllowed: exists but not accessible now"
   290	        case errSecAuthFailed: label = "authFailed"
   291	        case errSecUserCanceled: label = "userCanceled"
   292	        case errSecMissingEntitlement: label = "missingEntitlement"
   293	        case errSecDuplicateItem: label = "duplicateItem"
   294	        default: label = "other"
   295	        }
   296	        let message = (SecCopyErrorMessageString(status, nil) as String?) ?? "-"
   297	        return "OSStatus=\(status) \(label) [\(message)]"
   298	    }
   299	
   300	    static func cfError(_ error: Unmanaged<CFError>?, _ operation: String) -> SpikeError {
   301	        guard let cf = error?.takeRetainedValue() else { return .security(operation, -1) }
   302	        let ns = (cf as Error) as NSError
   303	        return .security("\(operation) \(ns.domain)", ns.code)
   304	    }
   305	}
```

## PasscodeProbe/SpikeDatabase.swift

SHA-256 `f6bc8a73011c9e1e15cf1cad17cd6105c993a8f08412b60eb1dd4f61d558fb7b` · 118 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Minimal wrapper over the system SQLite (libsqlite3). No third-party code.
     3	
     4	import Foundation
     5	import SQLite3
     6	
     7	/// Apple's SQLite open flag from <sqlite3.h>: create the database and its
     8	/// journal/WAL files with NSFileProtectionComplete. Defined here because the
     9	/// macro may not be imported into Swift.
    10	let spikeSQLiteOpenFileProtectionComplete: Int32 = 0x0010_0000
    11	/// SQLITE_FCNTL_PERSIST_WAL from <sqlite3.h>: keep -wal and -shm after the last
    12	/// connection closes, so their protection class can be inspected.
    13	let spikeSQLiteFcntlPersistWAL: Int32 = 10
    14	private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    15	
    16	final class SpikeDatabase {
    17	    private var db: OpaquePointer?
    18	
    19	    /// Read-write opens always use Complete file protection and persistent WAL;
    20	    /// `create` adds SQLITE_OPEN_CREATE. Read-only opens never write.
    21	    /// Every connection uses temp_store=MEMORY (no SQLite temp files on disk).
    22	    init(path: String, create: Bool, readOnly: Bool = false) throws {
    23	        var flags: Int32
    24	        if readOnly {
    25	            flags = SQLITE_OPEN_READONLY
    26	        } else {
    27	            flags = SQLITE_OPEN_READWRITE | spikeSQLiteOpenFileProtectionComplete
    28	            if create { flags |= SQLITE_OPEN_CREATE }
    29	        }
    30	        let rc = sqlite3_open_v2(path, &db, flags, nil)
    31	        guard rc == SQLITE_OK else {
    32	            let message = String(cString: sqlite3_errmsg(db))
    33	            sqlite3_close(db)
    34	            db = nil
    35	            throw SpikeError.sqlite("open", rc, message)
    36	        }
    37	        sqlite3_exec(db, "PRAGMA temp_store=MEMORY;", nil, nil, nil)
    38	        if !readOnly {
    39	            var one: Int32 = 1
    40	            sqlite3_file_control(db, "main", spikeSQLiteFcntlPersistWAL, &one)
    41	        }
    42	    }
    43	
    44	    deinit { sqlite3_close(db) }
    45	
    46	    func exec(_ sql: String) throws {
    47	        let rc = sqlite3_exec(db, sql, nil, nil, nil)
    48	        guard rc == SQLITE_OK else { throw SpikeError.sqlite("exec", rc, lastMessage) }
    49	    }
    50	
    51	    func putMeta(_ key: String, _ value: Data) throws {
    52	        let stmt = try prepare("INSERT OR REPLACE INTO meta(k, v) VALUES(?, ?);")
    53	        defer { sqlite3_finalize(stmt) }
    54	        sqlite3_bind_text(stmt, 1, key, -1, sqliteTransient)
    55	        bindBlob(stmt, 2, value)
    56	        try stepDone(stmt, "putMeta")
    57	    }
    58	
    59	    func meta(_ key: String) throws -> Data? {
    60	        let stmt = try prepare("SELECT v FROM meta WHERE k = ?;")
    61	        defer { sqlite3_finalize(stmt) }
    62	        sqlite3_bind_text(stmt, 1, key, -1, sqliteTransient)
    63	        return try stepBlob(stmt, "meta")
    64	    }
    65	
    66	    func putRecord(id: Int64, ciphertext: Data) throws {
    67	        let stmt = try prepare("INSERT OR REPLACE INTO records(id, ct) VALUES(?, ?);")
    68	        defer { sqlite3_finalize(stmt) }
    69	        sqlite3_bind_int64(stmt, 1, id)
    70	        bindBlob(stmt, 2, ciphertext)
    71	        try stepDone(stmt, "putRecord")
    72	    }
    73	
    74	    func record(id: Int64) throws -> Data? {
    75	        let stmt = try prepare("SELECT ct FROM records WHERE id = ?;")
    76	        defer { sqlite3_finalize(stmt) }
    77	        sqlite3_bind_int64(stmt, 1, id)
    78	        return try stepBlob(stmt, "record")
    79	    }
    80	
    81	    func recordCount() throws -> Int {
    82	        let stmt = try prepare("SELECT COUNT(*) FROM records;")
    83	        defer { sqlite3_finalize(stmt) }
    84	        let rc = sqlite3_step(stmt)
    85	        guard rc == SQLITE_ROW else { throw SpikeError.sqlite("count", rc, lastMessage) }
    86	        return Int(sqlite3_column_int64(stmt, 0))
    87	    }
    88	
    89	    // MARK: Helpers
    90	
    91	    private var lastMessage: String { String(cString: sqlite3_errmsg(db)) }
    92	
    93	    private func prepare(_ sql: String) throws -> OpaquePointer? {
    94	        var stmt: OpaquePointer?
    95	        let rc = sqlite3_prepare_v2(db, sql, -1, &stmt, nil)
    96	        guard rc == SQLITE_OK else { throw SpikeError.sqlite("prepare", rc, lastMessage) }
    97	        return stmt
    98	    }
    99	
   100	    private func bindBlob(_ stmt: OpaquePointer?, _ index: Int32, _ data: Data) {
   101	        _ = data.withUnsafeBytes { buffer in
   102	            sqlite3_bind_blob(stmt, index, buffer.baseAddress, Int32(buffer.count), sqliteTransient)
   103	        }
   104	    }
   105	
   106	    private func stepDone(_ stmt: OpaquePointer?, _ operation: String) throws {
   107	        let rc = sqlite3_step(stmt)
   108	        guard rc == SQLITE_DONE else { throw SpikeError.sqlite(operation, rc, lastMessage) }
   109	    }
   110	
   111	    private func stepBlob(_ stmt: OpaquePointer?, _ operation: String) throws -> Data? {
   112	        let rc = sqlite3_step(stmt)
   113	        if rc == SQLITE_DONE { return nil }
   114	        guard rc == SQLITE_ROW else { throw SpikeError.sqlite(operation, rc, lastMessage) }
   115	        guard let pointer = sqlite3_column_blob(stmt, 0) else { return Data() }
   116	        return Data(bytes: pointer, count: Int(sqlite3_column_bytes(stmt, 0)))
   117	    }
   118	}
```

## PasscodeProbe/SpikeSupport.swift

SHA-256 `8292fb81fbbd7d524a135329653484de0f3ef71edaf0a6e35c4de883ecd1e218` · 286 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Test data only. Contains no Card Wallet code and must not be copied into the product.
     3	
     4	import Foundation
     5	
     6	// MARK: - Errors
     7	
     8	enum SpikeError: Error, CustomStringConvertible {
     9	    case random(OSStatus)
    10	    case sealFailed
    11	    case keychain(String, OSStatus)
    12	    case security(String, Int)
    13	    case sqlite(String, Int32, String)
    14	    case invalidInput(String)
    15	    case mismatch(String)
    16	
    17	    var description: String {
    18	        switch self {
    19	        case .random(let s): return "SecRandomCopyBytes OSStatus=\(s)"
    20	        case .sealFailed: return "AES.GCM seal produced no combined box"
    21	        case .keychain(let op, let s): return "\(op) OSStatus=\(s)"
    22	        case .security(let op, let code): return "\(op) code=\(code)"
    23	        case .sqlite(let op, let rc, let msg): return "sqlite \(op) rc=\(rc) msg=\(msg)"
    24	        case .invalidInput(let m): return "invalid input: \(m)"
    25	        case .mismatch(let m): return "mismatch: \(m)"
    26	        }
    27	    }
    28	}
    29	
    30	// MARK: - Hex
    31	
    32	extension Data {
    33	    var hex: String { map { String(format: "%02x", $0) }.joined() }
    34	
    35	    /// Parses hex, ignoring spaces, newlines and dashes.
    36	    init?(hex: String) {
    37	        let clean = hex.lowercased().filter { !$0.isWhitespace && $0 != "-" }
    38	        guard clean.count % 2 == 0 else { return nil }
    39	        var out = Data(capacity: clean.count / 2)
    40	        var index = clean.startIndex
    41	        while index < clean.endIndex {
    42	            let next = clean.index(index, offsetBy: 2)
    43	            guard let byte = UInt8(clean[index..<next], radix: 16) else { return nil }
    44	            out.append(byte)
    45	            index = next
    46	        }
    47	        self = out
    48	    }
    49	}
    50	
    51	// MARK: - Files under test
    52	
    53	/// The files whose behavior is under test. All are created with
    54	/// NSFileProtectionComplete; the spike never uses a weaker class.
    55	enum SpikeFiles {
    56	    static var directory: URL {
    57	        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    58	            .appendingPathComponent("PasscodeProbe", isDirectory: true)
    59	    }
    60	    static var stagingDirectory: URL { directory.appendingPathComponent("Staging", isDirectory: true) }
    61	
    62	    /// The test wallet under test.
    63	    static var wallet: WalletFiles {
    64	        WalletFiles(database: directory.appendingPathComponent("probe.sqlite"),
    65	                    blob: directory.appendingPathComponent("probe.bin"))
    66	    }
    67	    /// Tampered copies for S-10 (deleted after each run).
    68	    static var stagingWallet: WalletFiles {
    69	        WalletFiles(database: stagingDirectory.appendingPathComponent("staging.sqlite"),
    70	                    blob: stagingDirectory.appendingPathComponent("staging.bin"))
    71	    }
    72	    /// A second, unrelated wallet for S-10 N2 (deleted after each run).
    73	    static var otherWallet: WalletFiles {
    74	        WalletFiles(database: stagingDirectory.appendingPathComponent("other.sqlite"),
    75	                    blob: stagingDirectory.appendingPathComponent("other.bin"))
    76	    }
    77	    /// A database in rollback-journal mode (journal_mode=PERSIST) so the
    78	    /// protection of a -journal file can be checked too.
    79	    static var rollbackDatabaseURL: URL { directory.appendingPathComponent("rollback.sqlite") }
    80	
    81	    /// D1 measurement control: a SIBLING directory (not inside `directory`, so
    82	    /// nothing is inherited from it) created WITHOUT an explicit protection
    83	    /// attribute. It holds only random test bytes, never wallet data.
    84	    static var controlDirectory: URL {
    85	        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    86	            .appendingPathComponent("PasscodeProbeControl", isDirectory: true)
    87	    }
    88	    static var controlWALDatabaseURL: URL { controlDirectory.appendingPathComponent("control-wal.sqlite") }
    89	    static var controlRollbackDatabaseURL: URL { controlDirectory.appendingPathComponent("control-rollback.sqlite") }
    90	    static var controlURLs: [URL] {
    91	        let w = controlWALDatabaseURL.path, r = controlRollbackDatabaseURL.path
    92	        return [controlWALDatabaseURL, URL(fileURLWithPath: w + "-wal"), URL(fileURLWithPath: w + "-shm"),
    93	                controlRollbackDatabaseURL, URL(fileURLWithPath: r + "-journal")]
    94	    }
    95	
    96	    /// Creates the control directory with NO protection attribute (app default).
    97	    /// Measurement control only; never used for wallet data.
    98	    static func createControlDirectory() throws {
    99	        try FileManager.default.createDirectory(at: controlDirectory, withIntermediateDirectories: true, attributes: nil)
   100	    }
   101	
   102	    static var directoriesUnderTest: [URL] { [directory, stagingDirectory, controlDirectory] }
   103	
   104	    /// Files checked individually; each is reported even when absent.
   105	    static var expectedURLs: [URL] {
   106	        [wallet.database, wallet.wal, wallet.shm,
   107	         URL(fileURLWithPath: wallet.database.path + "-journal"),
   108	         wallet.blob,
   109	         rollbackDatabaseURL,
   110	         URL(fileURLWithPath: rollbackDatabaseURL.path + "-journal")]
   111	    }
   112	
   113	    static func createDirectory(_ url: URL = directory) throws {
   114	        try FileManager.default.createDirectory(
   115	            at: url,
   116	            withIntermediateDirectories: true,
   117	            attributes: [.protectionKey: FileProtectionType.complete])
   118	    }
   119	
   120	    /// Sets Complete protection explicitly on every listed file that exists.
   121	    /// Only ever strengthens; never sets a weaker class.
   122	    static func applyCompleteProtection(to urls: [URL]) throws {
   123	        for url in urls where FileManager.default.fileExists(atPath: url.path) {
   124	            try FileManager.default.setAttributes(
   125	                [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
   126	        }
   127	    }
   128	
   129	    static func protection(of url: URL) -> String {
   130	        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
   131	              let protection = attrs[.protectionKey] as? FileProtectionType else { return "unknown" }
   132	        return protection.rawValue
   133	    }
   134	
   135	    /// Every regular file in the app's directories that SQLite or the app could
   136	    /// use: our directory (incl. staging), the control directory, tmp and Caches.
   137	    /// Capped per root; `truncatedRoots` names any root that hit the cap.
   138	    static func allFiles(limitPerRoot: Int = 100) -> (urls: [URL], truncatedRoots: [String]) {
   139	        var roots = [directory, controlDirectory, URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)]
   140	        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
   141	            roots.append(caches)
   142	        }
   143	        var out: [URL] = []
   144	        var truncated: [String] = []
   145	        for root in roots {
   146	            guard let enumerator = FileManager.default.enumerator(
   147	                at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
   148	            var count = 0
   149	            for case let url as URL in enumerator {
   150	                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
   151	                if count >= limitPerRoot {
   152	                    truncated.append(displayName(root))
   153	                    break
   154	                }
   155	                out.append(url)
   156	                count += 1
   157	            }
   158	        }
   159	        return (out, truncated)
   160	    }
   161	
   162	    /// True for files the app does not create (tmp/Caches system files); their
   163	    /// protection class is recorded but has no expectation.
   164	    static func isAppOwned(_ url: URL) -> Bool {
   165	        url.path.hasPrefix(directory.path) || url.path.hasPrefix(controlDirectory.path)
   166	    }
   167	
   168	    static func files(in directoryURL: URL) -> [URL] {
   169	        (try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil)) ?? []
   170	    }
   171	
   172	    static func displayName(_ url: URL) -> String {
   173	        url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
   174	    }
   175	
   176	    static func deleteStaging() {
   177	        try? FileManager.default.removeItem(at: stagingDirectory)
   178	    }
   179	
   180	    /// Deletes the wallet and control directories; returns what could not be deleted.
   181	    @discardableResult
   182	    static func deleteAll() -> [String] {
   183	        var failures: [String] = []
   184	        for dir in [directory, controlDirectory] where FileManager.default.fileExists(atPath: dir.path) {
   185	            do { try FileManager.default.removeItem(at: dir) } catch {
   186	                let ns = error as NSError
   187	                failures.append("\(displayName(dir)) \(ns.domain)#\(ns.code)")
   188	            }
   189	        }
   190	        return failures
   191	    }
   192	}
   193	
   194	// MARK: - Manifest (non-secret diagnostics)
   195	
   196	/// Where a Secure Enclave key generation came from. Labels are always based on
   197	/// this field, never on the generation number.
   198	enum GenerationOrigin: String, Codable {
   199	    /// Created by Setup: the original key.
   200	    case setup
   201	    /// Created by recovery re-enrolment: a NEW key, never the original.
   202	    case recreated
   203	}
   204	
   205	/// One Secure Enclave key + Keychain device wrap.
   206	struct Generation: Codable, Hashable {
   207	    var number: Int
   208	    var origin: GenerationOrigin
   209	    var keyTag: String
   210	    var itemAccount: String
   211	    /// SHA-256 of the SE public key; identifies whether a found key is the original.
   212	    var publicKeyFingerprint: String
   213	    var createdAt: String
   214	
   215	    var label: String {
   216	        switch origin {
   217	        case .setup: return "gen\(number) (original, from Setup)"
   218	        case .recreated: return "gen\(number) (RECREATED, not the original)"
   219	        }
   220	    }
   221	}
   222	
   223	/// Non-secret identifiers kept in UserDefaults so they survive even when the
   224	/// files under test are unreadable. Contains no key material: only a SHA-256
   225	/// of the random test key, which reveals nothing about it.
   226	struct Manifest: Codable {
   227	    var setupAt: String
   228	    var setupDevice: String
   229	    var walletIDHex: String
   230	    var rootIDHex: String
   231	    var testKeyHashHex: String
   232	    var generations: [Generation]
   233	    /// False when the manifest was rebuilt during recovery: the original key's
   234	    /// identity is then unknown and no generation may be called "original".
   235	    var originalKnown: Bool
   236	
   237	    private static let defaultsKey = "probe.manifest.v2"
   238	
   239	    static func load() -> Manifest? {
   240	        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
   241	        return try? JSONDecoder().decode(Manifest.self, from: data)
   242	    }
   243	
   244	    func save() {
   245	        if let data = try? JSONEncoder().encode(self) {
   246	            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
   247	        }
   248	    }
   249	
   250	    static func clear() { UserDefaults.standard.removeObject(forKey: defaultsKey) }
   251	}
   252	
   253	// MARK: - Log (result codes only)
   254	
   255	/// Diagnostic log persisted in UserDefaults so it survives relaunch and device
   256	/// restore. It must contain result codes, OSStatus/NSError codes and non-secret
   257	/// identifiers only — never key bytes, the test key, or plaintext.
   258	enum SpikeLog {
   259	    private static let defaultsKey = "probe.log.v1"
   260	    /// The first lines (setup history) are never dropped, so a restored device
   261	    /// can still show where its data came from (S-7/S-8 inconclusive check).
   262	    static let keptHeadLines = 200
   263	    static let maxLines = 10_000
   264	
   265	    static func load() -> [String] { UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [] }
   266	
   267	    /// Returns the lines actually kept.
   268	    @discardableResult
   269	    static func save(_ lines: [String]) -> [String] {
   270	        var kept = lines
   271	        if lines.count > maxLines {
   272	            let head = Array(lines.prefix(keptHeadLines))
   273	            let tail = Array(lines.suffix(maxLines - keptHeadLines - 1))
   274	            kept = head + ["\(timestamp()) | LOG | truncated | \(lines.count - head.count - tail.count) middle lines dropped"] + tail
   275	        }
   276	        UserDefaults.standard.set(kept, forKey: defaultsKey)
   277	        return kept
   278	    }
   279	    static func clear() { UserDefaults.standard.removeObject(forKey: defaultsKey) }
   280	
   281	    static func timestamp() -> String {
   282	        let formatter = ISO8601DateFormatter()
   283	        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
   284	        return formatter.string(from: Date())
   285	    }
   286	}
```

## PasscodeProbe/ProbeModel.swift

SHA-256 `4fcffaaffdac29fa0556c1ae69872580ba687f4e2fc217ae9bf28e887154cdd8` · 581 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code. Revision 3.
     2	//
     3	// Log step codes (docs/spikes/SPIKE-01-passcode-removal.md):
     4	//   KAT    known-answer self-tests (BIP-39, HKDF, AES-GCM, spike derivations);
     5	//          any failure disables every experiment
     6	//   P1-P2  passcode / biometrics / protected-data status
     7	//   B      file protection per file and per directory (wallet, staging, D1 control,
     8	//          tmp, Caches); B runs before P7
     9	//   P7     SQLite read-only open + query of the wallet under test
    10	//   C1     Keychain item: returned or not (not returned != deleted)
    11	//   C2     Keychain item: data accessible or not
    12	//   C3     Secure Enclave key reference(s): count, ORIGINAL / DIFFERENT / ERROR
    13	//   C4     per generation: references, key round trip (the key itself), wrap decrypt
    14	//   C5     a new Secure Enclave key can be generated (temporary key, deleted)
    15	//   R1     wallet recoverable from the 24-word phrase WITHOUT any device key
    16	//          (Security-framework call counter must not change)
    17	//   R2     new device key generated after recovery (always RECREATED)
    18	//   K6     recovery after deleting all device-bound material
    19	//   P9     locked probe, timed from iOS's lock notification
    20	//   S-10   negative recovery-integrity tests
    21	//
    22	// The 24-word test phrase is a real BIP-39 encoding of the random 256-bit test
    23	// root key (WRK). It is test data only and is never stored or logged.
    24	
    25	import CryptoKit
    26	import Foundation
    27	import LocalAuthentication
    28	import Observation
    29	import Security
    30	import UIKit
    31	
    32	@MainActor
    33	@Observable
    34	final class ProbeModel {
    35	    private(set) var lines: [String] = SpikeLog.load()
    36	    private(set) var manifest: Manifest? = Manifest.load()
    37	    /// True only when every known-answer test passed; gates all experiments.
    38	    private(set) var selfTestsPassed = false
    39	    private(set) var lockedProbeArmed = false
    40	    /// Shown once after Setup so the tester can write it on paper.
    41	    /// Never persisted, never logged; cleared when the sheet is dismissed.
    42	    var revealedPhrase: [String]?
    43	
    44	    @ObservationIgnored private var bip39: BIP39?
    45	    @ObservationIgnored private var started = false
    46	    @ObservationIgnored private var lockObserver: NSObjectProtocol?
    47	    @ObservationIgnored private var lockBackgroundTask = BackgroundTaskBox()
    48	
    49	    /// Generation tags that may exist; used for counting and cleanup.
    50	    private static let candidateTags = (1...20).map { "PasscodeProbe.se.gen\($0)" } + ["PasscodeProbe.se.creatability"]
    51	
    52	    // Nothing happens in init: launch work runs from the first scene's .task (F11).
    53	    init() {}
    54	
    55	    var exportText: String { lines.joined(separator: "\n") }
    56	    var experimentsEnabled: Bool { selfTestsPassed }
    57	
    58	    /// Called once from ContentView's `.task`.
    59	    func start() {
    60	        guard !started else { return }
    61	        started = true
    62	        log("LAUNCH", "info", deviceSummary() + " app=PasscodeProbe rev3")
    63	        loadWordlist()
    64	        runSelfTests()
    65	        quickProbe(trigger: "launch")
    66	    }
    67	
    68	    // MARK: - Logging
    69	
    70	    func log(_ step: String, _ result: String, _ detail: String = "") {
    71	        var line = "\(SpikeLog.timestamp()) | \(step) | \(result)"
    72	        if !detail.isEmpty { line += " | \(detail)" }
    73	        lines.append(line)
    74	        lines = SpikeLog.save(lines)
    75	    }
    76	
    77	    func clearLog() {
    78	        lines = []
    79	        SpikeLog.clear()
    80	    }
    81	
    82	    func deviceSummary() -> String {
    83	        var info = utsname()
    84	        uname(&info)
    85	        let machine = withUnsafeBytes(of: info.machine) { raw in
    86	            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    87	        }
    88	        return "model=\(machine) iOS=\(UIDevice.current.systemVersion)"
    89	    }
    90	
    91	    private func loadWordlist() {
    92	        do {
    93	            bip39 = try BIP39.loadFromBundle()
    94	            log("BIP39", "ok", "wordlist SHA-256 verified (2048 words)")
    95	        } catch {
    96	            bip39 = nil
    97	            log("BIP39", "unavailable", "\(error)")
    98	        }
    99	    }
   100	
   101	    private func runSelfTests() {
   102	        let results = SpikeSelfTests.runAll(bip39: bip39)
   103	        for result in results {
   104	            log("KAT \(result.name)", result.passed ? "pass" : "FAIL", result.detail)
   105	        }
   106	        let failed = results.filter { !$0.passed }.count
   107	        selfTestsPassed = failed == 0 && bip39 != nil
   108	        log("KAT summary", selfTestsPassed ? "ALL PASS" : "FAILED",
   109	            selfTestsPassed ? "\(results.count) known-answer tests passed; experiments enabled"
   110	                            : "\(failed)/\(results.count) failed; ALL experiments disabled")
   111	    }
   112	
   113	    private func requireSelfTests(_ step: String) -> Bool {
   114	        if !selfTestsPassed { log(step, "refused", "known-answer tests did not pass") }
   115	        return selfTestsPassed
   116	    }
   117	
   118	    private func passcodeStatus() -> (hasPasscode: Bool, detail: String) {
   119	        var error: NSError?
   120	        let hasPasscode = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
   121	        var bioError: NSError?
   122	        let biometrics = LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError)
   123	        let errText = error.map { "\($0.domain)#\($0.code)" } ?? "none"
   124	        let bioText = bioError.map { "\($0.domain)#\($0.code)" } ?? "none"
   125	        let detail = "deviceOwnerAuth=\(hasPasscode) err=\(errText) biometrics=\(biometrics) bioErr=\(bioText) " +
   126	            "protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)"
   127	        return (hasPasscode, detail)
   128	    }
   129	
   130	    // MARK: - S-1 Setup (transactional)
   131	
   132	    func setup() {
   133	        guard requireSelfTests("SETUP") else { return }
   134	        guard manifest == nil else {
   135	            log("SETUP", "refused", "already set up on this install; use Reset first")
   136	            return
   137	        }
   138	        guard let bip39 else { return }
   139	        let status = passcodeStatus()
   140	        guard status.hasPasscode else {
   141	            log("SETUP", "refused", "a device passcode is required (product rule SEC-011). \(status.detail)")
   142	            return
   143	        }
   144	        let leftovers = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
   145	        if leftovers.keys > 0 || leftovers.items > 0 {
   146	            log("SETUP", "refused", "device material from an earlier run is still returned (keys=\(leftovers.keys) items=\(leftovers.items)); use Reset first")
   147	            return
   148	        }
   149	        do {
   150	            let walletID = try SpikeCrypto.randomBytes(16)
   151	            var testKey = try SpikeCrypto.randomBytes(32)
   152	            defer { testKey.resetBytes(in: 0..<testKey.count) }
   153	            let phrase = try bip39.encode(testKey)
   154	
   155	            try SpikeFiles.createDirectory()
   156	            let rootID = try SpikeWallet.create(testKey: testKey, walletID: walletID, files: SpikeFiles.wallet)
   157	            try createRollbackJournalDatabase()
   158	            // D1 control: same SQLite flag, directory without explicit protection.
   159	            try SpikeFiles.createControlDirectory()
   160	            try SpikeWallet.createControlDatabases()
   161	            // What the SQLite open flag / write option produced, before any explicit set:
   162	            probeFiles(trigger: "setup, before explicit protection")
   163	            // Explicit Complete on the wallet files only (never on control files).
   164	            try SpikeFiles.applyCompleteProtection(to: SpikeFiles.expectedURLs)
   165	
   166	            let generation = try enrolDeviceKey(testKey: testKey, number: 1, origin: .setup)
   167	            let newManifest = Manifest(
   168	                setupAt: SpikeLog.timestamp(),
   169	                setupDevice: deviceSummary(),
   170	                walletIDHex: walletID.hex,
   171	                rootIDHex: rootID.hex,
   172	                testKeyHashHex: SpikeCrypto.sha256Hex(testKey),
   173	                generations: [generation],
   174	                originalKnown: true)
   175	            newManifest.save()
   176	            manifest = newManifest
   177	            revealedPhrase = phrase
   178	            log("SETUP", "ok", "walletID=\(walletID.hex) rootID=\(rootID.hex) recoveryScheme=1 \(generation.label) seFingerprint=\(generation.publicKeyFingerprint.prefix(16))")
   179	            probeFiles(trigger: "setup, after explicit protection")
   180	        } catch {
   181	            log("SETUP", "error", "\(error); cleaning up everything Setup created")
   182	            cleanUpAfterFailedSetup()
   183	        }
   184	    }
   185	
   186	    private func cleanUpAfterFailedSetup() {
   187	        for line in SpikeKeychain.deleteAll(keyTags: Self.candidateTags) { log("SETUP cleanup", "info", line) }
   188	        for failure in SpikeFiles.deleteAll() { log("SETUP cleanup", "FILE NOT DELETED", failure) }
   189	        Manifest.clear()
   190	        manifest = nil
   191	        revealedPhrase = nil
   192	        let remaining = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
   193	        log("SETUP cleanup", remaining.keys == 0 && remaining.items == 0 ? "clean" : "LEFTOVERS",
   194	            "keys returned=\(remaining.keys) items returned=\(remaining.items)")
   195	    }
   196	
   197	    private func createRollbackJournalDatabase() throws {
   198	        let db = try SpikeDatabase(path: SpikeFiles.rollbackDatabaseURL.path, create: true)
   199	        try db.exec("PRAGMA journal_mode=PERSIST;")
   200	        try db.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
   201	        try db.exec("INSERT INTO t(x) VALUES (randomblob(64));")
   202	    }
   203	
   204	    private func enrolDeviceKey(testKey: Data, number: Int, origin: GenerationOrigin) throws -> Generation {
   205	        let tag = "PasscodeProbe.se.gen\(number)"
   206	        let account = "wrap.gen\(number)"
   207	        let privateKey = try SpikeKeychain.createSecureEnclaveKey(tag: tag)
   208	        do {
   209	            let fingerprint = try SpikeKeychain.publicKeyFingerprint(privateKey)
   210	            let wrapped = try SpikeKeychain.wrap(testKey, with: privateKey)
   211	            let status = SpikeKeychain.storeDeviceWrap(wrapped, account: account)
   212	            guard status == errSecSuccess else { throw SpikeError.keychain("SecItemAdd \(account)", status) }
   213	            return Generation(number: number, origin: origin, keyTag: tag, itemAccount: account,
   214	                              publicKeyFingerprint: fingerprint, createdAt: SpikeLog.timestamp())
   215	        } catch {
   216	            SpikeKeychain.deleteKey(tag: tag)
   217	            SpikeKeychain.deleteDeviceWrap(account: account)
   218	            throw error
   219	        }
   220	    }
   221	
   222	    // MARK: - Quick probe (no authentication prompt)
   223	
   224	    func quickProbe(trigger: String) {
   225	        log("P1-P2 [\(trigger)]", "info", passcodeStatus().detail)
   226	        if let manifest {
   227	            log("MANIFEST", "present", "setupOn=[\(manifest.setupDevice)] originalKnown=\(manifest.originalKnown) generations=\(manifest.generations.map(\.label))")
   228	            for generation in manifest.generations { probeGenerationWithoutAuth(generation) }
   229	        } else {
   230	            log("MANIFEST", "absent", "no setup recorded for this install")
   231	        }
   232	        probeNewKeyCreation()
   233	        probeFiles(trigger: trigger)
   234	    }
   235	
   236	    private func probeGenerationWithoutAuth(_ generation: Generation) {
   237	        let id = generation.label
   238	
   239	        let attributes = SpikeKeychain.readDeviceWrapAttributes(account: generation.itemAccount)
   240	        log("C1 Keychain item returned? \(id)",
   241	            attributes.status == errSecSuccess ? "RETURNED" : "NOT RETURNED",
   242	            "\(SpikeKeychain.describe(attributes.status)) accessible=\(attributes.accessible ?? "-")")
   243	
   244	        let (data, dataStatus) = SpikeKeychain.readDeviceWrap(account: generation.itemAccount)
   245	        log("C2 Keychain item data accessible? \(id)",
   246	            data != nil ? "YES" : "NO",
   247	            "\(SpikeKeychain.describe(dataStatus)) bytes=\(data?.count ?? 0)")
   248	
   249	        let (keys, keyStatus) = SpikeKeychain.findPrivateKeys(tag: generation.keyTag)
   250	        guard !keys.isEmpty else {
   251	            log("C3 SE key reference \(id)", "NOT RETURNED", SpikeKeychain.describe(keyStatus))
   252	            return
   253	        }
   254	        let countNote = keys.count > 1 ? "WARNING \(keys.count) keys under one tag" : "1 key"
   255	        do {
   256	            let fingerprint = try SpikeKeychain.publicKeyFingerprint(keys[0])
   257	            let same = fingerprint == generation.publicKeyFingerprint
   258	            log("C3 SE key reference \(id)", same ? "SAME key as enrolled" : "DIFFERENT key under same tag",
   259	                "\(countNote); fingerprint=\(fingerprint.prefix(16)) enrolled=\(generation.publicKeyFingerprint.prefix(16)); a returned reference does not prove the key is usable (see C4)")
   260	        } catch {
   261	            log("C3 SE key reference \(id)", "ERROR", "\(countNote); fingerprint could not be computed: \(error)")
   262	        }
   263	    }
   264	
   265	    private func probeNewKeyCreation() {
   266	        let tag = "PasscodeProbe.se.creatability"
   267	        do {
   268	            _ = try SpikeKeychain.createSecureEnclaveKey(tag: tag)
   269	            let deleted = SpikeKeychain.deleteKey(tag: tag)
   270	            log("C5 new SE key can be generated?", "YES", "temporary key with the product ACL created; delete \(SpikeKeychain.describe(deleted))")
   271	        } catch {
   272	            log("C5 new SE key can be generated?", "NO", "\(error)")
   273	        }
   274	    }
   275	
   276	    /// B scan first (directories, expected files, every file), then P7 read-only.
   277	    func probeFiles(trigger: String) {
   278	        let fm = FileManager.default
   279	        for dir in SpikeFiles.directoriesUnderTest where fm.fileExists(atPath: dir.path) {
   280	            log("B dir \(SpikeFiles.displayName(dir)) [\(trigger)]", "info", "protection=\(SpikeFiles.protection(of: dir))")
   281	        }
   282	        for url in SpikeFiles.expectedURLs + SpikeFiles.controlURLs where !fm.fileExists(atPath: url.path) {
   283	            log("B \(url.lastPathComponent) [\(trigger)]", "absent")
   284	        }
   285	        let scan = SpikeFiles.allFiles()
   286	        for url in scan.urls {
   287	            let owner = SpikeFiles.isAppOwned(url) ? "" : " (system file, record only)"
   288	            let name = SpikeFiles.displayName(url) + owner
   289	            let protection = SpikeFiles.protection(of: url)
   290	            do {
   291	                let data = try Data(contentsOf: url)
   292	                log("B \(name) [\(trigger)]", "readable", "bytes=\(data.count) protection=\(protection)")
   293	            } catch {
   294	                let ns = error as NSError
   295	                log("B \(name) [\(trigger)]", "UNREADABLE", "\(ns.domain)#\(ns.code) protection=\(protection)")
   296	            }
   297	        }
   298	        for root in scan.truncatedRoots {
   299	            log("B scan [\(trigger)]", "TRUNCATED", "\(root) has more files than the scan limit")
   300	        }
   301	        guard fm.fileExists(atPath: SpikeFiles.wallet.database.path) else { return }
   302	        do {
   303	            let db = try SpikeDatabase(path: SpikeFiles.wallet.database.path, create: false, readOnly: true)
   304	            let count = try db.recordCount()
   305	            log("P7 sqlite read-only [\(trigger)]", "ok", "records=\(count)")
   306	        } catch {
   307	            log("P7 sqlite read-only [\(trigger)]", "error", "\(error)")
   308	        }
   309	    }
   310	
   311	    // MARK: - Full probe: C4 per generation, off the main actor
   312	
   313	    func fullProbe() async {
   314	        guard requireSelfTests("C4") else { return }
   315	        guard let manifest else {
   316	            log("C4", "skipped", "no manifest")
   317	            return
   318	        }
   319	        let context = LAContext()
   320	        var authenticated = false
   321	        do {
   322	            _ = try await context.evaluatePolicy(.deviceOwnerAuthentication,
   323	                                                 localizedReason: "Unlock the PasscodeProbe test key")
   324	            authenticated = true
   325	            log("C4 device authentication", "ok")
   326	        } catch {
   327	            let ns = error as NSError
   328	            log("C4 device authentication", "FAILED", "\(ns.domain)#\(ns.code); keys are still tested below (the failure is the measurement)")
   329	        }
   330	        let generations = manifest.generations
   331	        let expectedHash = manifest.testKeyHashHex
   332	        let usedContext = authenticated ? context : nil
   333	        let results = await Task.detached(priority: .userInitiated) { () -> [KeyUsabilityResult] in
   334	            generations.map { SpikeKeychain.evaluate($0, context: usedContext, expectedKeyHash: expectedHash) }
   335	        }.value
   336	        for result in results {
   337	            log("C4 private key usable? \(result.label)", result.keyUsable ? "YES" : "NO",
   338	                "references=\(result.referencesFound) (\(result.referenceStatus)); key round trip: \(result.keyRoundTrip); wrap: \(result.wrapResult); wallet: \(result.walletCheck)")
   339	        }
   340	    }
   341	
   342	    // MARK: - S-5 Recovery from the phrase, then re-enrolment
   343	
   344	    func recover(phrase: String) {
   345	        guard requireSelfTests("R1"), let bip39 else { return }
   346	        let before = SpikeKeychain.calls.value
   347	        let outcome = SpikeWallet.attemptRecovery(phrase: phrase, bip39: bip39, files: SpikeFiles.wallet)
   348	        let securityCalls = SpikeKeychain.calls.value - before
   349	        log("R1 wallet recoverable without original device key?", outcome.isRecovered ? "YES" : "NO",
   350	            "\(outcome); Security-framework calls during recovery=\(securityCalls) (must be 0)")
   351	        guard outcome.isRecovered else {
   352	            log("R2 new device key generated?", "NOT ATTEMPTED", "recovery failed; nothing was changed")
   353	            return
   354	        }
   355	        let status = passcodeStatus()
   356	        guard status.hasPasscode else {
   357	            log("R2 new device key generated?", "NOT ATTEMPTED", "no device passcode; set one first. \(status.detail)")
   358	            return
   359	        }
   360	        do {
   361	            var testKey = try bip39.decode(phrase)
   362	            defer { testKey.resetBytes(in: 0..<testKey.count) }
   363	            if manifest == nil {
   364	                let identity = SpikeWallet.identity(of: SpikeFiles.wallet)
   365	                manifest = Manifest(setupAt: "unknown (rebuilt during recovery)", setupDevice: "unknown",
   366	                                    walletIDHex: identity?.walletID.hex ?? "-", rootIDHex: identity?.rootID.hex ?? "-",
   367	                                    testKeyHashHex: SpikeCrypto.sha256Hex(testKey), generations: [],
   368	                                    originalKnown: false)
   369	                log("MANIFEST", "rebuilt", "the original key's identity is unknown on this install")
   370	            }
   371	            let next = (manifest?.generations.map(\.number).max() ?? 0) + 1
   372	            let generation = try enrolDeviceKey(testKey: testKey, number: next, origin: .recreated)
   373	            manifest?.generations.append(generation)
   374	            manifest?.save()
   375	            let original = manifest?.generations.first(where: { $0.origin == .setup })
   376	                .map { String($0.publicKeyFingerprint.prefix(16)) } ?? "unknown (no Setup generation on this install)"
   377	            log("R2 new device key generated?", "YES: \(generation.label)",
   378	                "new fingerprint=\(generation.publicKeyFingerprint.prefix(16)) original fingerprint=\(original)")
   379	        } catch {
   380	            log("R2 new device key generated?", "NO", "\(error)")
   381	        }
   382	    }
   383	
   384	    // MARK: - K6 Recovery with all device-bound material deleted
   385	
   386	    func recoverAfterDeletingDeviceMaterial(phrase: String) {
   387	        guard requireSelfTests("K6"), let bip39 else { return }
   388	        for line in SpikeKeychain.deleteAll(keyTags: Self.candidateTags) { log("K6 delete", "info", line) }
   389	        let remaining = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
   390	        log("K6 device material returned after delete", remaining.keys == 0 && remaining.items == 0 ? "none" : "STILL RETURNED",
   391	            "keys=\(remaining.keys) items=\(remaining.items)")
   392	        let before = SpikeKeychain.calls.value
   393	        let outcome = SpikeWallet.attemptRecovery(phrase: phrase, bip39: bip39, files: SpikeFiles.wallet)
   394	        let securityCalls = SpikeKeychain.calls.value - before
   395	        log("K6 R1 recoverable with no device key present?", outcome.isRecovered ? "YES" : "NO",
   396	            "\(outcome); Security-framework calls during recovery=\(securityCalls) (must be 0). Use Recover to enrol a new key.")
   397	    }
   398	
   399	    // MARK: - S-10 Negative recovery-integrity tests
   400	
   401	    func runNegativeTests(correctPhrase: String) {
   402	        guard requireSelfTests("S-10"), let bip39 else { return }
   403	        let wallet = SpikeFiles.wallet
   404	
   405	        // Baselines are taken BEFORE anything opens the wallet (F9).
   406	        let fingerprintBefore = SpikeWallet.fingerprint(wallet)
   407	        let materialBefore = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
   408	        let callsBefore = SpikeKeychain.calls.value
   409	
   410	        let control = SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: wallet)
   411	        guard control.isRecovered else {
   412	            log("S-10 positive control", "ABORTED", "the entered phrase does not open the wallet (\(control)); enter the correct phrase")
   413	            return
   414	        }
   415	        log("S-10 positive control", "ok", "the correct phrase opens the wallet")
   416	
   417	        var results: [Bool] = []
   418	        var anyRecovered = false
   419	
   420	        func expect(_ name: String, _ outcome: RecoveryOutcome, stage: String) {
   421	            if outcome.isRecovered { anyRecovered = true }
   422	            let ok = !outcome.isRecovered && outcome.failedStage == stage
   423	            results.append(ok)
   424	            log("S-10 \(name)", ok ? "FAILED SAFELY (expected)" : "UNEXPECTED", "expected failure at stage=\(stage); got: \(outcome)")
   425	        }
   426	
   427	        do {
   428	            SpikeFiles.deleteStaging()
   429	            try SpikeFiles.createDirectory(SpikeFiles.stagingDirectory)
   430	            let correctTokens = BIP39.tokens(correctPhrase)
   431	
   432	            // N1: a valid 24-word phrase that is not this wallet's.
   433	            var randomKey = try SpikeCrypto.randomBytes(32)
   434	            defer { randomKey.resetBytes(in: 0..<randomKey.count) }
   435	            let randomPhrase = try bip39.encode(randomKey).joined(separator: " ")
   436	            expect("N1 valid but incorrect phrase (normal path)",
   437	                   SpikeWallet.attemptRecovery(phrase: randomPhrase, bip39: bip39, files: wallet), stage: "root-id")
   438	            expect("N1 diagnostic: wrong key at AES-GCM layer",
   439	                   SpikeWallet.diagnosticUnwrapIgnoringRootID(testKey: randomKey, files: wallet), stage: "dek-unwrap-authentication")
   440	
   441	            // N2: the phrase of another, real wallet (and vice versa).
   442	            var otherKey = try SpikeCrypto.randomBytes(32)
   443	            defer { otherKey.resetBytes(in: 0..<otherKey.count) }
   444	            try SpikeWallet.create(testKey: otherKey, walletID: try SpikeCrypto.randomBytes(16), files: SpikeFiles.otherWallet)
   445	            let otherPhrase = try bip39.encode(otherKey).joined(separator: " ")
   446	            let otherControl = SpikeWallet.attemptRecovery(phrase: otherPhrase, bip39: bip39, files: SpikeFiles.otherWallet)
   447	            log("S-10 N2 control", otherControl.isRecovered ? "ok" : "UNEXPECTED", "the other wallet opens with its own phrase: \(otherControl)")
   448	            expect("N2 phrase of another wallet (normal path)",
   449	                   SpikeWallet.attemptRecovery(phrase: otherPhrase, bip39: bip39, files: wallet), stage: "root-id")
   450	            expect("N2 diagnostic: other wallet's key at AES-GCM layer",
   451	                   SpikeWallet.diagnosticUnwrapIgnoringRootID(testKey: otherKey, files: wallet), stage: "dek-unwrap-authentication")
   452	            expect("N2b this phrase on the other wallet",
   453	                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.otherWallet), stage: "root-id")
   454	
   455	            // N3: one byte changed in the encrypted record (fresh staging copy).
   456	            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
   457	            logStagingProtection("after copy, before explicit protection")
   458	            try SpikeFiles.applyCompleteProtection(to: SpikeFiles.files(in: SpikeFiles.stagingDirectory))
   459	            logStagingProtection("after explicit protection")
   460	            try SpikeWallet.tamperRecord(SpikeFiles.stagingWallet)
   461	            expect("N3 one byte changed in encrypted record",
   462	                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "record-decrypt")
   463	
   464	            // N4: one byte changed in the wrapped DEK (fresh staging copy).
   465	            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
   466	            try SpikeWallet.tamperWrappedDEK(SpikeFiles.stagingWallet)
   467	            expect("N4 one byte changed in wrapped DEK",
   468	                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "dek-unwrap")
   469	
   470	            // N5: unsupported recovery-scheme version (fresh staging copy).
   471	            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
   472	            try SpikeWallet.setRecoveryScheme(SpikeFiles.stagingWallet, to: 99)
   473	            expect("N5 unsupported recovery scheme",
   474	                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "scheme")
   475	
   476	            // N6: typo that breaks the checksum (flip the lowest index bit of word 24 = a checksum bit).
   477	            if correctTokens.count == 24, let last = bip39.wordIndex(correctTokens[23]) {
   478	                var tokens = correctTokens
   479	                tokens[23] = bip39.words[last ^ 1]
   480	                expect("N6 checksum typo",
   481	                       SpikeWallet.attemptRecovery(phrase: tokens.joined(separator: " "), bip39: bip39, files: wallet), stage: "phrase")
   482	            }
   483	
   484	            // N7: a word that is not in the BIP-39 list.
   485	            if correctTokens.count == 24 {
   486	                var tokens = correctTokens
   487	                tokens[4] = "notaword"
   488	                expect("N7 unknown word",
   489	                       SpikeWallet.attemptRecovery(phrase: tokens.joined(separator: " "), bip39: bip39, files: wallet), stage: "phrase")
   490	            }
   491	        } catch {
   492	            log("S-10", "error", "\(error)")
   493	        }
   494	
   495	        let securityCalls = SpikeKeychain.calls.value - callsBefore
   496	        logStagingProtection("before cleanup")
   497	        SpikeFiles.deleteStaging()
   498	
   499	        let unchanged = SpikeWallet.fingerprint(wallet) == fingerprintBefore
   500	        let materialAfter = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
   501	        let noKeyCreated = materialAfter.keys == materialBefore.keys && materialAfter.items == materialBefore.items
   502	        let passed = results.filter { $0 }.count
   503	        let allSafe = !results.isEmpty && passed == results.count && !anyRecovered && unchanged && noKeyCreated && securityCalls == 0
   504	        log("S-10 summary", allSafe ? "ALL FAILED SAFELY" : "CHECK THE LINES ABOVE",
   505	            "\(passed)/\(results.count) failed at the expected stage; any reported as recovered=\(anyRecovered); wallet files unchanged=\(unchanged); device material unchanged=\(noKeyCreated) (keys \(materialBefore.keys)→\(materialAfter.keys), items \(materialBefore.items)→\(materialAfter.items)); Security-framework calls during the checks=\(securityCalls) (must be 0)")
   506	    }
   507	
   508	    private func logStagingProtection(_ when: String) {
   509	        log("B dir Staging [\(when)]", "info", "protection=\(SpikeFiles.protection(of: SpikeFiles.stagingDirectory))")
   510	        for url in SpikeFiles.files(in: SpikeFiles.stagingDirectory) {
   511	            log("B staging \(url.lastPathComponent) [\(when)]", "info", "protection=\(SpikeFiles.protection(of: url))")
   512	        }
   513	    }
   514	
   515	    // MARK: - S-9 Locked probe, timed from iOS's lock notification (F1)
   516	
   517	    /// Apple discards the Complete class key about 10 s after the device locks.
   518	    /// The probe therefore waits for protectedDataWillBecomeUnavailable, then
   519	    /// probes 15 s later (inside the ~30 s background allowance) and logs the
   520	    /// exact delay.
   521	    func armLockedProbe() {
   522	        guard lockObserver == nil else { return }
   523	        lockedProbeArmed = true
   524	        log("P9", "armed", "lock the device now and leave it locked for at least 60 s")
   525	        lockObserver = NotificationCenter.default.addObserver(
   526	            forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main
   527	        ) { [weak self] _ in
   528	            MainActor.assumeIsolated { self?.lockNotificationReceived() }
   529	        }
   530	    }
   531	
   532	    private func lockNotificationReceived() {
   533	        if let observer = lockObserver { NotificationCenter.default.removeObserver(observer) }
   534	        lockObserver = nil
   535	        let lockedAt = Date()
   536	        log("P9 lock notification", "received", "protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)")
   537	        let box = BackgroundTaskBox()
   538	        lockBackgroundTask = box
   539	        box.id = UIApplication.shared.beginBackgroundTask(withName: "PasscodeProbe.locked") {
   540	            box.end()
   541	        }
   542	        Task { @MainActor in
   543	            try? await Task.sleep(nanoseconds: 15 * 1_000_000_000)
   544	            let elapsed = String(format: "%.1f", Date().timeIntervalSince(lockedAt))
   545	            self.log("P9 locked probe", "running", "\(elapsed) s after lock notification; protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)")
   546	            self.probeFiles(trigger: "locked +\(elapsed)s")
   547	            self.lockedProbeArmed = false
   548	            box.end()
   549	        }
   550	    }
   551	
   552	    // MARK: - Reset (verified)
   553	
   554	    func reset() {
   555	        for line in SpikeKeychain.deleteAll(keyTags: Self.candidateTags + (manifest?.generations.map(\.keyTag) ?? [])) {
   556	            log("RESET keychain", "info", line)
   557	        }
   558	        let fileFailures = SpikeFiles.deleteAll()
   559	        for failure in fileFailures { log("RESET files", "NOT DELETED", failure) }
   560	        Manifest.clear()
   561	        manifest = nil
   562	        revealedPhrase = nil
   563	        let remaining = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
   564	        let clean = remaining.keys == 0 && remaining.items == 0 && fileFailures.isEmpty
   565	        log("RESET", clean ? "verified clean" : "INCOMPLETE",
   566	            "keys returned=\(remaining.keys) items returned=\(remaining.items) file failures=\(fileFailures.count); log kept")
   567	    }
   568	}
   569	
   570	/// Holds a background-task identifier; main-actor isolated, so it is safe to
   571	/// share between the expiration handler and the delayed task.
   572	@MainActor
   573	final class BackgroundTaskBox {
   574	    var id: UIBackgroundTaskIdentifier = .invalid
   575	
   576	    func end() {
   577	        guard id != .invalid else { return }
   578	        UIApplication.shared.endBackgroundTask(id)
   579	        id = .invalid
   580	    }
   581	}
```

## PasscodeProbe/ContentView.swift

SHA-256 `a7d14f4000ea313f309e0b7ba23cd4ccd9edc6b2691c6b111f9ce0338ec6ba9d` · 285 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code. Revision 3.
     2	
     3	import Combine
     4	import SwiftUI
     5	import UIKit
     6	
     7	struct ContentView: View {
     8	    var model: ProbeModel
     9	    @State private var sheet: PhraseSheet?
    10	    @State private var phraseInput = ""
    11	    @State private var confirmReset = false
    12	    @Environment(\.scenePhase) private var scenePhase
    13	
    14	    enum PhraseSheet: String, Identifiable {
    15	        case recover, recoverK6, negative
    16	        var id: String { rawValue }
    17	    }
    18	
    19	    private var revealBinding: Binding<Bool> {
    20	        Binding(
    21	            get: { model.revealedPhrase != nil },
    22	            set: { if !$0 { model.revealedPhrase = nil } })
    23	    }
    24	
    25	    var body: some View {
    26	        NavigationStack {
    27	            List {
    28	                Section("Status") {
    29	                    if let manifest = model.manifest {
    30	                        LabeledContent("Set up", value: manifest.setupAt)
    31	                        LabeledContent("On device", value: manifest.setupDevice)
    32	                        LabeledContent("Key generations",
    33	                                       value: manifest.generations.map(\.label).joined(separator: ", "))
    34	                    } else {
    35	                        Text("Not set up on this install")
    36	                    }
    37	                    if !model.experimentsEnabled {
    38	                        Text("Known-answer self-tests have not passed: all experiments are disabled. See the KAT lines in the log.")
    39	                            .font(.footnote)
    40	                            .foregroundStyle(.red)
    41	                    }
    42	                    Text("TEST DATA ONLY. Never enter a real recovery phrase, real information or passwords.")
    43	                        .font(.footnote)
    44	                        .foregroundStyle(.secondary)
    45	                }
    46	
    47	                Section("Actions") {
    48	                    Group {
    49	                        Button("Setup (test wallet, 24-word test phrase, SE key)") { model.setup() }
    50	                        Button("Quick probe (no Face ID)") { model.quickProbe(trigger: "manual") }
    51	                        Button("Full probe (asks Face ID / passcode)") {
    52	                            Task { await model.fullProbe() }
    53	                        }
    54	                        Button("Recover with test phrase…") { sheet = .recover }
    55	                        Button("K6: delete device keys, then recover…") { sheet = .recoverK6 }
    56	                        Button("S-10 negative recovery tests…") { sheet = .negative }
    57	                        Button(model.lockedProbeArmed ? "Locked probe armed: lock the device" : "Arm locked probe (S-1/S-9)") {
    58	                            model.armLockedProbe()
    59	                        }
    60	                        .disabled(model.lockedProbeArmed)
    61	                    }
    62	                    .disabled(!model.experimentsEnabled)
    63	                    ShareLink("Export log", item: model.exportText)
    64	                    Button("Clear log") { model.clearLog() }
    65	                    Button("Reset everything", role: .destructive) { confirmReset = true }
    66	                }
    67	
    68	                Section("Log (newest first)") {
    69	                    ForEach(Array(model.lines.reversed().enumerated()), id: \.offset) { _, line in
    70	                        Text(line)
    71	                            .font(.system(.caption2, design: .monospaced))
    72	                            .textSelection(.enabled)
    73	                    }
    74	                }
    75	            }
    76	            .navigationTitle("PasscodeProbe")
    77	            .task { model.start() }
    78	            .sheet(isPresented: revealBinding) {
    79	                RevealPhraseView(words: model.revealedPhrase ?? []) {
    80	                    model.revealedPhrase = nil
    81	                }
    82	                .privacyCovered()
    83	            }
    84	            .sheet(item: $sheet, onDismiss: { phraseInput = "" }) { which in
    85	                PhraseEntryView(
    86	                    title: title(for: which),
    87	                    explanation: explanation(for: which),
    88	                    actionTitle: which == .negative ? "Run" : "Recover",
    89	                    input: $phraseInput,
    90	                    onAction: {
    91	                        let phrase = phraseInput
    92	                        phraseInput = ""
    93	                        sheet = nil
    94	                        switch which {
    95	                        case .recover: model.recover(phrase: phrase)
    96	                        case .recoverK6: model.recoverAfterDeletingDeviceMaterial(phrase: phrase)
    97	                        case .negative: model.runNegativeTests(correctPhrase: phrase)
    98	                        }
    99	                    },
   100	                    onCancel: {
   101	                        phraseInput = ""
   102	                        sheet = nil
   103	                    })
   104	                .privacyCovered()
   105	            }
   106	            .confirmationDialog("Delete all test keys, Keychain items and files?",
   107	                                isPresented: $confirmReset, titleVisibility: .visible) {
   108	                Button("Reset", role: .destructive) { model.reset() }
   109	            }
   110	            .onChange(of: scenePhase) { _, phase in
   111	                // Clear any typed phrase as soon as the app leaves the foreground.
   112	                if phase != .active { phraseInput = "" }
   113	            }
   114	        }
   115	    }
   116	
   117	    private func title(for sheet: PhraseSheet) -> String {
   118	        switch sheet {
   119	        case .recover: return "Recover"
   120	        case .recoverK6: return "K6 recovery"
   121	        case .negative: return "S-10 negative tests"
   122	        }
   123	    }
   124	
   125	    private func explanation(for sheet: PhraseSheet) -> String {
   126	        switch sheet {
   127	        case .recover:
   128	            return "Opens the wallet with this phrase alone, without any device key (R1). Only if that succeeds and a passcode is set does it create a NEW Secure Enclave key (R2). A new key is never the original one."
   129	        case .recoverK6:
   130	            return "First DELETES every PasscodeProbe Secure Enclave key and Keychain item, then opens the wallet with this phrase alone. Proves recovery needs no device-bound material. Afterwards use Recover to enrol a new key."
   131	        case .negative:
   132	            return "Enter the CORRECT test phrase. It is the positive control and is used to prove that wrong phrases and tampered copies fail. Tampering happens only on temporary copies."
   133	        }
   134	    }
   135	}
   136	
   137	// MARK: - Privacy cover for phrase screens (F10)
   138	
   139	/// Hides the content whenever the scene is not active (so the app-switcher
   140	/// snapshot shows the cover) or the screen is being captured or mirrored.
   141	struct PrivacyCover: ViewModifier {
   142	    @Environment(\.scenePhase) private var scenePhase
   143	    @State private var captured = false
   144	    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()
   145	
   146	    func body(content: Content) -> some View {
   147	        let covered = scenePhase != .active || captured
   148	        content
   149	            .opacity(covered ? 0 : 1)
   150	            .overlay {
   151	                if covered {
   152	                    VStack(spacing: 8) {
   153	                        Image(systemName: "eye.slash")
   154	                        Text(captured ? "Hidden while the screen is captured" : "Hidden")
   155	                    }
   156	                    .font(.headline)
   157	                    .frame(maxWidth: .infinity, maxHeight: .infinity)
   158	                    .background(Color(.systemBackground))
   159	                }
   160	            }
   161	            .onReceive(timer) { _ in captured = Self.isScreenCaptured() }
   162	    }
   163	
   164	    static func isScreenCaptured() -> Bool {
   165	        for case let scene as UIWindowScene in UIApplication.shared.connectedScenes
   166	        where scene.traitCollection.sceneCaptureState == .active {
   167	            return true
   168	        }
   169	        return false
   170	    }
   171	}
   172	
   173	extension View {
   174	    func privacyCovered() -> some View { modifier(PrivacyCover()) }
   175	}
   176	
   177	/// Shows the 24-word TEST phrase once so the tester can write it on paper.
   178	/// Not selectable or copyable; not stored anywhere.
   179	struct RevealPhraseView: View {
   180	    let words: [String]
   181	    let onDone: () -> Void
   182	
   183	    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
   184	
   185	    var body: some View {
   186	        NavigationStack {
   187	            VStack(alignment: .leading, spacing: 16) {
   188	                Text("Write these 24 TEST words on paper. They are shown once, are not stored, and are needed for S-5, K6, S-7, S-8 and S-10.")
   189	                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
   190	                    ForEach(Array(words.enumerated()), id: \.offset) { index, word in
   191	                        Text("\(index + 1). \(word)")
   192	                            .font(.system(.body, design: .monospaced))
   193	                    }
   194	                }
   195	                Text("Test data only. Never use this phrase for anything else.")
   196	                    .font(.footnote)
   197	                    .foregroundStyle(.secondary)
   198	                Spacer()
   199	                Button("I have written it down", action: onDone)
   200	                    .buttonStyle(.borderedProminent)
   201	            }
   202	            .padding()
   203	            .navigationTitle("Test phrase")
   204	        }
   205	        .interactiveDismissDisabled()
   206	    }
   207	}
   208	
   209	struct PhraseEntryView: View {
   210	    let title: String
   211	    let explanation: String
   212	    let actionTitle: String
   213	    @Binding var input: String
   214	    let onAction: () -> Void
   215	    let onCancel: () -> Void
   216	
   217	    var body: some View {
   218	        NavigationStack {
   219	            Form {
   220	                Section("24 words, separated by spaces (paste is disabled)") {
   221	                    PhraseTextView(text: $input)
   222	                        .frame(minHeight: 120)
   223	                }
   224	                Section {
   225	                    Text(explanation).font(.footnote)
   226	                }
   227	            }
   228	            .navigationTitle(title)
   229	            .toolbar {
   230	                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
   231	                ToolbarItem(placement: .confirmationAction) { Button(actionTitle, action: onAction) }
   232	            }
   233	        }
   234	    }
   235	}
   236	
   237	// MARK: - Phrase input without paste, autocorrect, suggestions or smart punctuation
   238	
   239	/// UITextView that refuses paste (and other pasteboard actions) so the phrase
   240	/// never passes through the pasteboard. Limitation: Swift String / UIKit text
   241	/// storage cannot be guaranteed to be wiped from memory; the spike minimizes
   242	/// lifetime (cleared on submit, cancel and backgrounding) but does not claim zeroization.
   243	final class NoPasteTextView: UITextView {
   244	    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
   245	        let blocked: [Selector] = [
   246	            #selector(UIResponderStandardEditActions.paste(_:)),
   247	            #selector(UIResponderStandardEditActions.copy(_:)),
   248	            #selector(UIResponderStandardEditActions.cut(_:))
   249	        ]
   250	        if blocked.contains(action) { return false }
   251	        return super.canPerformAction(action, withSender: sender)
   252	    }
   253	}
   254	
   255	struct PhraseTextView: UIViewRepresentable {
   256	    @Binding var text: String
   257	
   258	    func makeUIView(context: Context) -> NoPasteTextView {
   259	        let view = NoPasteTextView()
   260	        view.font = .monospacedSystemFont(ofSize: 17, weight: .regular)
   261	        view.autocorrectionType = .no
   262	        view.autocapitalizationType = .none
   263	        view.spellCheckingType = .no
   264	        view.smartQuotesType = .no
   265	        view.smartDashesType = .no
   266	        view.smartInsertDeleteType = .no
   267	        view.inlinePredictionType = .no
   268	        view.keyboardType = .asciiCapable
   269	        view.textContentType = nil
   270	        view.delegate = context.coordinator
   271	        return view
   272	    }
   273	
   274	    func updateUIView(_ uiView: NoPasteTextView, context: Context) {
   275	        if uiView.text != text { uiView.text = text }
   276	    }
   277	
   278	    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }
   279	
   280	    final class Coordinator: NSObject, UITextViewDelegate {
   281	        var text: Binding<String>
   282	        init(text: Binding<String>) { self.text = text }
   283	        func textViewDidChange(_ textView: UITextView) { text.wrappedValue = textView.text }
   284	    }
   285	}
```

## PasscodeProbe/PasscodeProbeApp.swift

SHA-256 `6dfdccc6bc16d10c4293271a95b2be4bfa91a51a075a89b4e4dcc5a3b13aee86` · 14 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	
     3	import SwiftUI
     4	
     5	@main
     6	struct PasscodeProbeApp: App {
     7	    @State private var model = ProbeModel()
     8	
     9	    var body: some Scene {
    10	        WindowGroup {
    11	            ContentView(model: model)
    12	        }
    13	    }
    14	}
```

## PasscodeProbe.xcodeproj/project.pbxproj

SHA-256 `b7072f83f9b56f927c62ab4200dfd5c8cf262aaa747c666d0a6e37c650778342` · 286 lines

```text
     1	// !$*UTF8*$!
     2	{
     3		archiveVersion = 1;
     4		classes = {
     5		};
     6		objectVersion = 56;
     7		objects = {
     8	
     9	/* Begin PBXBuildFile section */
    10			0B0000000000000000000001 /* PasscodeProbeApp.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000001 /* PasscodeProbeApp.swift */; };
    11			0B0000000000000000000002 /* ContentView.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000002 /* ContentView.swift */; };
    12			0B0000000000000000000003 /* ProbeModel.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000003 /* ProbeModel.swift */; };
    13			0B0000000000000000000004 /* SpikeCrypto.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000004 /* SpikeCrypto.swift */; };
    14			0B0000000000000000000005 /* SpikeKeychain.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000005 /* SpikeKeychain.swift */; };
    15			0B0000000000000000000006 /* SpikeDatabase.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000006 /* SpikeDatabase.swift */; };
    16			0B0000000000000000000007 /* SpikeSupport.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000007 /* SpikeSupport.swift */; };
    17			0B0000000000000000000008 /* SpikeBIP39.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000008 /* SpikeBIP39.swift */; };
    18			0B0000000000000000000009 /* SpikeWallet.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000009 /* SpikeWallet.swift */; };
    19			0B0000000000000000000011 /* SpikeSelfTests.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000011 /* SpikeSelfTests.swift */; };
    20			0B0000000000000000000012 /* SpikeVectors.swift in Sources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000012 /* SpikeVectors.swift */; };
    21			0B0000000000000000000010 /* bip39-english.txt in Resources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000010 /* bip39-english.txt */; };
    22	/* End PBXBuildFile section */
    23	
    24	/* Begin PBXFileReference section */
    25			0C0000000000000000000001 /* PasscodeProbeApp.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = PasscodeProbeApp.swift; sourceTree = "<group>"; };
    26			0C0000000000000000000002 /* ContentView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ContentView.swift; sourceTree = "<group>"; };
    27			0C0000000000000000000003 /* ProbeModel.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ProbeModel.swift; sourceTree = "<group>"; };
    28			0C0000000000000000000004 /* SpikeCrypto.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeCrypto.swift; sourceTree = "<group>"; };
    29			0C0000000000000000000005 /* SpikeKeychain.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeKeychain.swift; sourceTree = "<group>"; };
    30			0C0000000000000000000006 /* SpikeDatabase.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeDatabase.swift; sourceTree = "<group>"; };
    31			0C0000000000000000000007 /* SpikeSupport.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeSupport.swift; sourceTree = "<group>"; };
    32			0C0000000000000000000008 /* SpikeBIP39.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeBIP39.swift; sourceTree = "<group>"; };
    33			0C0000000000000000000009 /* SpikeWallet.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeWallet.swift; sourceTree = "<group>"; };
    34			0C0000000000000000000011 /* SpikeSelfTests.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeSelfTests.swift; sourceTree = "<group>"; };
    35			0C0000000000000000000012 /* SpikeVectors.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeVectors.swift; sourceTree = "<group>"; };
    36			0C0000000000000000000010 /* bip39-english.txt */ = {isa = PBXFileReference; lastKnownFileType = text; path = "bip39-english.txt"; sourceTree = "<group>"; };
    37			0C0000000000000000000020 /* PasscodeProbe.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = PasscodeProbe.app; sourceTree = BUILT_PRODUCTS_DIR; };
    38	/* End PBXFileReference section */
    39	
    40	/* Begin PBXFrameworksBuildPhase section */
    41			0D0000000000000000000001 /* Frameworks */ = {
    42				isa = PBXFrameworksBuildPhase;
    43				buildActionMask = 2147483647;
    44				files = (
    45				);
    46				runOnlyForDeploymentPostprocessing = 0;
    47			};
    48	/* End PBXFrameworksBuildPhase section */
    49	
    50	/* Begin PBXGroup section */
    51			0E0000000000000000000001 = {
    52				isa = PBXGroup;
    53				children = (
    54					0E0000000000000000000002 /* PasscodeProbe */,
    55					0E0000000000000000000003 /* Products */,
    56				);
    57				sourceTree = "<group>";
    58			};
    59			0E0000000000000000000002 /* PasscodeProbe */ = {
    60				isa = PBXGroup;
    61				children = (
    62					0C0000000000000000000001 /* PasscodeProbeApp.swift */,
    63					0C0000000000000000000002 /* ContentView.swift */,
    64					0C0000000000000000000003 /* ProbeModel.swift */,
    65					0C0000000000000000000004 /* SpikeCrypto.swift */,
    66					0C0000000000000000000005 /* SpikeKeychain.swift */,
    67					0C0000000000000000000006 /* SpikeDatabase.swift */,
    68					0C0000000000000000000007 /* SpikeSupport.swift */,
    69					0C0000000000000000000008 /* SpikeBIP39.swift */,
    70					0C0000000000000000000009 /* SpikeWallet.swift */,
    71					0C0000000000000000000011 /* SpikeSelfTests.swift */,
    72					0C0000000000000000000012 /* SpikeVectors.swift */,
    73					0C0000000000000000000010 /* bip39-english.txt */,
    74				);
    75				path = PasscodeProbe;
    76				sourceTree = "<group>";
    77			};
    78			0E0000000000000000000003 /* Products */ = {
    79				isa = PBXGroup;
    80				children = (
    81					0C0000000000000000000020 /* PasscodeProbe.app */,
    82				);
    83				name = Products;
    84				sourceTree = "<group>";
    85			};
    86	/* End PBXGroup section */
    87	
    88	/* Begin PBXNativeTarget section */
    89			0F0000000000000000000001 /* PasscodeProbe */ = {
    90				isa = PBXNativeTarget;
    91				buildConfigurationList = 1A0000000000000000000002 /* Build configuration list for PBXNativeTarget "PasscodeProbe" */;
    92				buildPhases = (
    93					0D0000000000000000000002 /* Sources */,
    94					0D0000000000000000000001 /* Frameworks */,
    95					0D0000000000000000000003 /* Resources */,
    96				);
    97				buildRules = (
    98				);
    99				dependencies = (
   100				);
   101				name = PasscodeProbe;
   102				productName = PasscodeProbe;
   103				productReference = 0C0000000000000000000020 /* PasscodeProbe.app */;
   104				productType = "com.apple.product-type.application";
   105			};
   106	/* End PBXNativeTarget section */
   107	
   108	/* Begin PBXProject section */
   109			0A0000000000000000000001 /* Project object */ = {
   110				isa = PBXProject;
   111				attributes = {
   112					BuildIndependentTargetsInParallel = 1;
   113					LastSwiftUpdateCheck = 1600;
   114					LastUpgradeCheck = 1600;
   115					TargetAttributes = {
   116						0F0000000000000000000001 = {
   117							CreatedOnToolsVersion = 16.0;
   118						};
   119					};
   120				};
   121				buildConfigurationList = 1A0000000000000000000001 /* Build configuration list for PBXProject "PasscodeProbe" */;
   122				compatibilityVersion = "Xcode 14.0";
   123				developmentRegion = en;
   124				hasScannedForEncodings = 0;
   125				knownRegions = (
   126					en,
   127					Base,
   128				);
   129				mainGroup = 0E0000000000000000000001;
   130				productRefGroup = 0E0000000000000000000003 /* Products */;
   131				projectDirPath = "";
   132				projectRoot = "";
   133				targets = (
   134					0F0000000000000000000001 /* PasscodeProbe */,
   135				);
   136			};
   137	/* End PBXProject section */
   138	
   139	/* Begin PBXResourcesBuildPhase section */
   140			0D0000000000000000000003 /* Resources */ = {
   141				isa = PBXResourcesBuildPhase;
   142				buildActionMask = 2147483647;
   143				files = (
   144					0B0000000000000000000010 /* bip39-english.txt in Resources */,
   145				);
   146				runOnlyForDeploymentPostprocessing = 0;
   147			};
   148	/* End PBXResourcesBuildPhase section */
   149	
   150	/* Begin PBXSourcesBuildPhase section */
   151			0D0000000000000000000002 /* Sources */ = {
   152				isa = PBXSourcesBuildPhase;
   153				buildActionMask = 2147483647;
   154				files = (
   155					0B0000000000000000000001 /* PasscodeProbeApp.swift in Sources */,
   156					0B0000000000000000000002 /* ContentView.swift in Sources */,
   157					0B0000000000000000000003 /* ProbeModel.swift in Sources */,
   158					0B0000000000000000000004 /* SpikeCrypto.swift in Sources */,
   159					0B0000000000000000000005 /* SpikeKeychain.swift in Sources */,
   160					0B0000000000000000000006 /* SpikeDatabase.swift in Sources */,
   161					0B0000000000000000000007 /* SpikeSupport.swift in Sources */,
   162					0B0000000000000000000008 /* SpikeBIP39.swift in Sources */,
   163					0B0000000000000000000009 /* SpikeWallet.swift in Sources */,
   164					0B0000000000000000000011 /* SpikeSelfTests.swift in Sources */,
   165					0B0000000000000000000012 /* SpikeVectors.swift in Sources */,
   166				);
   167				runOnlyForDeploymentPostprocessing = 0;
   168			};
   169	/* End PBXSourcesBuildPhase section */
   170	
   171	/* Begin XCBuildConfiguration section */
   172			1B0000000000000000000001 /* Debug */ = {
   173				isa = XCBuildConfiguration;
   174				buildSettings = {
   175					ALWAYS_SEARCH_USER_PATHS = NO;
   176					CLANG_ENABLE_MODULES = YES;
   177					CLANG_ENABLE_OBJC_ARC = YES;
   178					COPY_PHASE_STRIP = NO;
   179					DEBUG_INFORMATION_FORMAT = dwarf;
   180					ENABLE_STRICT_OBJC_MSGSEND = YES;
   181					ENABLE_TESTABILITY = YES;
   182					GCC_OPTIMIZATION_LEVEL = 0;
   183					IPHONEOS_DEPLOYMENT_TARGET = 18.0;
   184					ONLY_ACTIVE_ARCH = YES;
   185					SDKROOT = iphoneos;
   186					SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
   187					SWIFT_OPTIMIZATION_LEVEL = "-Onone";
   188				};
   189				name = Debug;
   190			};
   191			1B0000000000000000000002 /* Release */ = {
   192				isa = XCBuildConfiguration;
   193				buildSettings = {
   194					ALWAYS_SEARCH_USER_PATHS = NO;
   195					CLANG_ENABLE_MODULES = YES;
   196					CLANG_ENABLE_OBJC_ARC = YES;
   197					COPY_PHASE_STRIP = NO;
   198					DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
   199					ENABLE_NS_ASSERTIONS = NO;
   200					ENABLE_STRICT_OBJC_MSGSEND = YES;
   201					IPHONEOS_DEPLOYMENT_TARGET = 18.0;
   202					SDKROOT = iphoneos;
   203					SWIFT_COMPILATION_MODE = wholemodule;
   204					VALIDATE_PRODUCT = YES;
   205				};
   206				name = Release;
   207			};
   208			1B0000000000000000000003 /* Debug */ = {
   209				isa = XCBuildConfiguration;
   210				buildSettings = {
   211					CODE_SIGN_STYLE = Automatic;
   212					CURRENT_PROJECT_VERSION = 1;
   213					DEVELOPMENT_TEAM = "";
   214					GENERATE_INFOPLIST_FILE = YES;
   215					INFOPLIST_KEY_CFBundleDisplayName = PasscodeProbe;
   216					INFOPLIST_KEY_NSFaceIDUsageDescription = "PasscodeProbe uses Face ID to unlock a test key in the Secure Enclave.";
   217					INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
   218					INFOPLIST_KEY_UILaunchScreen_Generation = YES;
   219					INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
   220					LD_RUNPATH_SEARCH_PATHS = (
   221						"$(inherited)",
   222						"@executable_path/Frameworks",
   223					);
   224					MARKETING_VERSION = 1.0;
   225					PRODUCT_BUNDLE_IDENTIFIER = dev.spike.passcodeprobe;
   226					PRODUCT_NAME = "$(TARGET_NAME)";
   227					SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
   228					SUPPORTS_MACCATALYST = NO;
   229					SWIFT_EMIT_LOC_STRINGS = NO;
   230					SWIFT_VERSION = 5.0;
   231					TARGETED_DEVICE_FAMILY = 1;
   232				};
   233				name = Debug;
   234			};
   235			1B0000000000000000000004 /* Release */ = {
   236				isa = XCBuildConfiguration;
   237				buildSettings = {
   238					CODE_SIGN_STYLE = Automatic;
   239					CURRENT_PROJECT_VERSION = 1;
   240					DEVELOPMENT_TEAM = "";
   241					GENERATE_INFOPLIST_FILE = YES;
   242					INFOPLIST_KEY_CFBundleDisplayName = PasscodeProbe;
   243					INFOPLIST_KEY_NSFaceIDUsageDescription = "PasscodeProbe uses Face ID to unlock a test key in the Secure Enclave.";
   244					INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
   245					INFOPLIST_KEY_UILaunchScreen_Generation = YES;
   246					INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
   247					LD_RUNPATH_SEARCH_PATHS = (
   248						"$(inherited)",
   249						"@executable_path/Frameworks",
   250					);
   251					MARKETING_VERSION = 1.0;
   252					PRODUCT_BUNDLE_IDENTIFIER = dev.spike.passcodeprobe;
   253					PRODUCT_NAME = "$(TARGET_NAME)";
   254					SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
   255					SUPPORTS_MACCATALYST = NO;
   256					SWIFT_EMIT_LOC_STRINGS = NO;
   257					SWIFT_VERSION = 5.0;
   258					TARGETED_DEVICE_FAMILY = 1;
   259				};
   260				name = Release;
   261			};
   262	/* End XCBuildConfiguration section */
   263	
   264	/* Begin XCConfigurationList section */
   265			1A0000000000000000000001 /* Build configuration list for PBXProject "PasscodeProbe" */ = {
   266				isa = XCConfigurationList;
   267				buildConfigurations = (
   268					1B0000000000000000000001 /* Debug */,
   269					1B0000000000000000000002 /* Release */,
   270				);
   271				defaultConfigurationIsVisible = 0;
   272				defaultConfigurationName = Release;
   273			};
   274			1A0000000000000000000002 /* Build configuration list for PBXNativeTarget "PasscodeProbe" */ = {
   275				isa = XCConfigurationList;
   276				buildConfigurations = (
   277					1B0000000000000000000003 /* Debug */,
   278					1B0000000000000000000004 /* Release */,
   279				);
   280				defaultConfigurationIsVisible = 0;
   281				defaultConfigurationName = Release;
   282			};
   283	/* End XCConfigurationList section */
   284		};
   285		rootObject = 0A0000000000000000000001 /* Project object */;
   286	}
```

## README.md

SHA-256 `cef58c97dadf0aa78d1ec7afa90d7992863eeacea11c1d2f54591acfffff6814`

````text
# PasscodeProbe: SPIKE-01 test app (revision 3)

A throwaway iPhone app that checks the platform assumptions behind ADR-008 (the Card Wallet recovery model) on real devices.
- Protocol and decision mapping: [`docs/spikes/SPIKE-01-passcode-removal.md`](../../docs/spikes/SPIKE-01-passcode-removal.md).
- Record results in [`RESULTS_TEMPLATE.md`](RESULTS_TEMPLATE.md).
- Changes since revision 2: [`../REVISION-3-CHANGE-LIST.md`](../REVISION-3-CHANGE-LIST.md), section 6.

> **Status: source written on Windows, never compiled.**
> - Checks so far are structural only: project references resolve and brackets balance.
> - Every embedded known-answer vector was reproduced independently with Node.js crypto. That shows the **vectors** are right. Whether the **Swift** code is right is shown only when the app's launch self-tests pass on a device.
> - No test has passed.

## Approval status (owner, 2026-11-07)

| Item | Decision |
|---|---|
| SPIKE-01 architecture | Approved |
| Revision 3 change list | Approved, D1 option (a) |
| Mac compilation | Pending |
| Physical-device testing | Pending (after compilation and review) |
| Recovery architecture (ADR-008) | Approved, subject to platform validation |
| Production crypto implementation | **Not approved** |

## Isolation boundaries

- Standalone SwiftUI app. Bundle ID `dev.spike.passcodeprobe`, unrelated to Card Wallet. No Card Wallet code and no third-party code.
- **Test data only:** a random 256-bit test root key and its **24-word BIP-39 test phrase**, a random data key, one encrypted record, one 4 KiB encrypted file, and random bytes in the D1 control databases.
- **Same protection as the product, never weakened:**
  - The wallet database and its WAL, SHM and journal files, the rollback-mode database, the encrypted file and the staging copies use `NSFileProtectionComplete`: the SQLite open flag first, then set explicitly.
  - Secure Enclave key: `WhenPasscodeSetThisDeviceOnly` + `[.privateKeyUsage, .userPresence]`.
  - Device wrap: an ECIES ciphertext in a `WhenPasscodeSetThisDeviceOnly` Keychain item. No other copy of the key or phrase exists.
- **D1 measurement control (owner-approved):** two databases containing only random bytes, in a sibling folder `PasscodeProbeControl/` created **without** an explicit protection attribute. They are opened with the same SQLite protection flag and never given an explicit protection class. Their `-wal`/`-shm`/`-journal` classes show what the SQLite flag alone does. No wallet data is ever stored there.
- **What the log contains:** result codes, OSStatus/NSError codes, SHA-256 fingerprints and non-secret IDs. It never contains key bytes, phrase words or plaintext; for a mistyped word only its position is logged. The first 200 lines are always kept.

## Requirements

| Item | Requirement | Record the exact value |
|---|---|---|
| Mac | macOS supported by the Xcode below | macOS version + build |
| Xcode | **26.0 or later** (iOS 26 SDK, ARCHITECTURE F-01) | Xcode version + build |
| Deployment target | iOS 18.0 | — |
| iPhone A | Ideally an A12 device (XS / XR) on **iOS 18.x** | Model, model identifier (LAUNCH line), iOS version + build |
| iPhone B | A recent iPhone on **iOS 26 or 27** | Same |
| Apple ID | A free personal team works for everything except possibly S-7/S-8 (profiles expire after 7 days) | Team type |
| Data | **Both phones must hold no data you need** | — |
| Simulator | **Not valid** (no Secure Enclave) | — |

## Build

1. Unzip `PasscodeProbe-rev3.zip`.
   - Verify the ZIP: `shasum -a 256 PasscodeProbe-rev3.zip` must equal the value in `PasscodeProbe-rev3.zip.sha256`.
   - Verify the files: run `shasum -a 256 -c PasscodeProbe-rev3.SHA256SUMS` inside the folder.
2. Open `PasscodeProbe.xcodeproj` → target **PasscodeProbe** → *Signing & Capabilities* → choose your **Team**. If the bundle ID is taken, use another one without "cardwallet" and record it.
3. On each iPhone, turn on *Settings → Privacy & Security → Developer Mode*. Then choose the iPhone as the destination and press **Run**.
4. **If the build fails:**
   - Fix only compile errors.
   - **Never** change protection classes, access-control flags, algorithms, HKDF labels, `SpikeVectors.swift` (generated) or `bip39-english.txt`.
   - Record every change under "Build fixes".
5. **Launch gate.** The log must show every `KAT … | pass` line and `KAT summary | ALL PASS`. If any KAT fails, all experiment buttons stay disabled. Record the failing lines and **stop**: the Swift implementation is not trustworthy.

## App controls

| Button | Does | Log codes |
|---|---|---|
| Setup | Requires a passcode, and refuses if device material from an earlier run is still returned. Creates the test wallet (scheme 1, WAL), the rollback-mode database, the D1 control databases and SE key generation 1 (origin: setup). Logs file protection before and after the explicit set. Shows the **24-word test phrase once**. If anything fails, everything Setup created is removed and the cleanup is verified | `SETUP`, `B`, `P7` |
| Quick probe | No prompt. Reports:<br>• P1-P2 status;<br>• for each generation: C1 item returned?, C2 data accessible?, C3 key references (how many; SAME / DIFFERENT / ERROR);<br>• C5 can a new key be generated?;<br>• B for each folder and file (system files in tmp/Caches marked "record only");<br>• then P7 (read-only) | as listed |
| Full probe | Asks for Face ID or the passcode, and still tests the keys if that fails. For each generation, off the main thread, C4 reports: references found, the **key's own round trip** (encrypt/decrypt 32 random bytes), the wrap decrypt, and the wallet check | `C4` |
| Recover with test phrase… | R1: opens the wallet from the phrase alone, logging the Security-framework call count during recovery (must be 0). R2: only if R1 succeeded and a passcode exists, enrols a **RECREATED** key | `R1`, `R2` |
| K6: delete device keys, then recover… | Deletes every PasscodeProbe SE key and Keychain item, confirms none is returned, then runs R1 (call count must be 0). Use Recover afterwards to enrol a new key | `K6` |
| S-10 negative recovery tests… | Takes baselines first (file fingerprints, device-material counts, call count). Then a positive control and N1–N7, including the AES-GCM diagnostics for N1/N2 | `S-10` |
| Arm locked probe | Waits for iOS's protected-data-will-become-unavailable notification, then probes 15 s later and logs the exact delay | `P9`, `B`, `P7` |
| Export log / Clear log / Reset everything | Reset logs each delete's status and verifies that nothing remains | `RESET` |

**Phrase entry:** paste, copy and cut are disabled, and so are autocorrect, spelling, smart punctuation and inline prediction. The text is cleared on submit, on cancel and when the app leaves the foreground. Phrase screens are covered in the app switcher and while the screen is captured. Limitation: Swift and UIKit text storage can't be guaranteed to be wiped from memory.

## Test procedure

Run on **each** phone unless stated, and **export the log after every case**. A result that differs from the expectation is a finding to record.

| Case | Steps | Expected |
|---|---|---|
| **Launch** | Fresh install, open | All `KAT … pass`, `KAT summary ALL PASS` |
| **S-1 Baseline** | Setup (write the 24 words) → Quick probe → Full probe → Arm locked probe → lock → wait 60 s → unlock | C1 RETURNED `accessible=akpu`; C2 YES; C3 SAME, 1 key; C4 setup generation YES (round trip ok, wrap ok, wallet recovered); C5 YES. B: wallet files `NSFileProtectionComplete` after the explicit set; record the "before explicit" and **D1 control** classes as observed. P9: ≥ 10 s after the lock notification, wallet files `UNREADABLE`, `protectedDataAvailable=false` |
| **S-2 Database after passcode removal** | Turn the passcode off (turn off Stolen Device Protection first if required) → force-quit → open → Quick probe | **Unknown (F-24a).** Record every B line and P7 |
| **S-3 Keychain after passcode removal** | Same run: C1, C2 | F-22: not accessible. Record C1 and C2 **separately**; "NOT RETURNED" is not proof of deletion |
| **S-4 SE key after removal, then a new passcode** | Same run: C3, C5, then Full probe (authentication will fail; C4 still runs). Set a **new** passcode → force-quit → open → Quick probe → Full probe | C4 setup generation: round trip NO before **and** after the new passcode. C5 NO without a passcode, YES after |
| **S-5 Recovery without the original device key** | With the new passcode: Recover → force-quit → open → Quick probe → Full probe | If S-2 was readable: R1 YES with 0 Security calls; R2 creates a RECREATED key whose fingerprint differs from the original; after relaunch C4 RECREATED YES and original NO. If S-2 was unreadable: R1 NO at `database-open`/`record-read`/`file-read`, and R2 NOT ATTEMPTED |
| **K6 Keychain independence** | After S-5 (or S-1): K6 → enter the phrase | Device material returned = none; K6 R1 YES with 0 Security calls |
| **S-6 Face ID enrolment change** | Reset → Setup → *Reset Face ID*, enrol again → Full probe | C4 setup generation YES |
| **S-7 Encrypted backup → another phone** | A: Reset → Setup (write the new phrase) → Quick probe → back up A (Finder, *Encrypt local backup* on; separately iCloud). B: erase → restore → reinstall the app (caveat) → open → Quick probe → Full probe → Recover → Full probe | C1–C4: no usable device-bound material on B. B lines: **unknown (F-24b)**. R1 YES only if the files are restored and readable |
| **S-8 Same phone, erase and restore** | A: Erase All Content and Settings → restore from the S-7 Finder backup → reinstall → same probes as S-7 | As S-7. Record separately |
| **S-9 Locked during probe** | Arm locked probe → lock → wait 60 s → unlock | As S-1's P9, no crash |
| **S-10 Negative recovery integrity** | After S-1 or S-5: S-10 → correct phrase → Run | See below |

### S-10 expected results

| Check | Must fail at |
|---|---|
| Positive control (correct phrase) | — must be `recovered` |
| N1 valid but incorrect phrase (normal path) | `root-id` |
| N1 diagnostic: wrong key at the AES-GCM layer | `dek-unwrap-authentication` (CryptoKit `authenticationFailure`) |
| N2 control (other wallet, its own phrase) | — must be `recovered` |
| N2 phrase of another wallet (normal path) | `root-id` |
| N2 diagnostic: other wallet's key at the AES-GCM layer | `dek-unwrap-authentication` |
| N2b this phrase on the other wallet | `root-id` |
| N3 one byte changed in the encrypted record | `record-decrypt` |
| N4 one byte changed in the wrapped DEK | `dek-unwrap` |
| N5 unsupported recovery scheme | `scheme` (before any key derivation) |
| N6 checksum typo | `phrase` |
| N7 unknown word | `phrase` |
| Summary | `ALL FAILED SAFELY`: none recovered; wallet files unchanged; device material unchanged; Security calls = 0 |

The diagnostics are a separate function used only by S-10. The normal recovery path is unchanged.

### Caveat for S-7 / S-8 (development builds)

A restore reinstalls apps from the App Store, and a development build is not there.
- **Procedure:** after the restore and before opening anything, install the same build (same bundle ID and team) from Xcode.
- **If phone A's history is missing** (the first log lines don't show A's LAUNCH/SETUP, and the B lines show the files absent), record **Inconclusive: dev-install limitation**. That is neither a successful nor a failed recovery result. Repeat with a TestFlight internal build.

## After testing

- Fill in `RESULTS-<date>.md` from the template and attach the logs.
- Update F-22…F-24 in `docs/ARCHITECTURE.md` §25 and apply the consequences in the SPIKE-01 protocol.
- Reset the app and delete it from both phones.
````

## RESULTS_TEMPLATE.md

SHA-256 `719e795c237f2aef38b12c71d56a75cc3c51d848e1dc94f7729cc4c291ddb43b`

````text
# SPIKE-01 results: <YYYY-MM-DD> (PasscodeProbe revision 3)

> Copy this file to `RESULTS-<date>.md` before filling it in.
>
> **Rules**
> - A verdict is based only on the device log lines pasted here. "It compiles" or "the app runs" is never a verdict.
> - Every case starts as **Not run**.
> - **Inconclusive** is neither passed nor failed, and it never counts as a recovery result.
> - An inaccessible or "not returned" Keychain item is **not** evidence that the item was deleted.
> - A recreated Secure Enclave key is **not** a recovered original key.

## 1. Environment

| Item | Value |
|---|---|
| Tester | |
| Date(s) | |
| macOS version + build | |
| Xcode version + build | |
| Signing team type | Personal (free) / Paid individual / Organization |
| Bundle ID used | `dev.spike.passcodeprobe` / other: |
| ZIP SHA-256 equals `PasscodeProbe-rev3.zip.sha256` | yes / no |
| Files verified with `PasscodeProbe-rev3.SHA256SUMS` | yes / no |
| Build fixes (file, line, change). Must not touch protection classes, ACL flags, algorithms, HKDF labels, `SpikeVectors.swift` or the wordlist | none / list |

## 1a. Launch known-answer tests (per device). Any FAIL: stop, the spike is not trustworthy

| Group | Expected | Device A (pass / FAIL + detail) | Device B |
|---|---|---|---|
| BIP39 wordlist line | `ok`, SHA-256 verified | | |
| BIP-39 vectors 1–8 + NFKD | 9 × pass | | |
| HKDF RFC 5869 A.1–A.3 | 3 × pass | | |
| AES-GCM McGrew–Viega 13–14, NIST × 2 | 4 × pass | | |
| AES-GCM negative control + 5 rejections (ciphertext, tag, nonce, AAD, wrong key) | 6 × pass, each `authenticationFailure` | | |
| Spike root-id, dek-kek, AAD layout, DEK wrap | 4 × pass | | |
| `KAT summary` | `ALL PASS` | | |

## 2. Devices

| Label | Model | Model identifier (LAUNCH line) | iOS version + build | Passcode type | Face ID / Touch ID | Stolen Device Protection |
|---|---|---|---|---|---|---|
| A | | | | | | on / off |
| B | | | | | | |

## 3. Backups and restores (S-7 and S-8 are separate)

| ID | Case | Source | Backup type | Encrypted? | Backup date/time | Tool / OS details | Restored to | Restore procedure (exact steps) | App reinstalled how, before first launch | History from source visible after restore? |
|---|---|---|---|---|---|---|---|---|---|---|
| BK-1 | S-7 | A | Finder | yes | | macOS | B | | Xcode same ID + team / TestFlight / none | yes / no |
| BK-2 | S-7 | A | iCloud | yes | | iCloud | B | | | |
| BK-1 | S-8 | A | Finder | yes | | macOS | A (after erase) | | | |

## 4. Results per case

Verdicts: **Confirmed** (matches expected) · **Refuted** (contradicts expected) · **Observed** (no prior expectation, F-24) · **Inconclusive** (state why) · **Not run**.

| Case | Device | Expected | Observed (paste log lines) | Verdict | Consequence (§6) |
|---|---|---|---|---|---|
| Launch KAT | A, B | all pass (§1a) | (use §1a) | Not run | |
| S-1 Baseline | A | see README | | Not run | |
| S-1 Baseline | B | see README | | Not run | |
| S-2 Database after passcode removal | A | Unknown (F-24a) | | Not run | |
| S-2 Database after passcode removal | B | Unknown (F-24a) | | Not run | |
| S-3 Keychain after passcode removal | A, B | Not accessible (F-22) | (use §5.2) | Not run | |
| S-4 SE key after removal / new passcode | A, B | setup generation round trip NO before and after | (use §5.2) | Not run | |
| S-5 Recovery without original device key | A, B | R1 YES (0 Security calls) if S-2 readable; R2 RECREATED | (use §5.3) | Not run | |
| K6 Keychain independence | A, B | no device material returned; R1 YES, 0 Security calls | (use §5.3) | Not run | |
| S-6 Face ID enrolment change | A or B | C4 setup generation YES | | Not run | |
| S-7 Encrypted backup → other device | A → B (BK-1) | no usable device-bound material on B; files unknown (F-24b) | | Not run | |
| S-7 Encrypted backup → other device | A → B (BK-2) | same | | Not run | |
| S-8 Same device erase + restore | A (BK-1) | same as S-7 | | Not run | |
| S-9 Locked during probe | A, B | ≥ 10 s after lock notification: wallet files unreadable, no crash | | Not run | |
| S-10 Negative recovery integrity | A | all fail safely (§5.4) | (use §5.4) | Not run | |
| S-10 Negative recovery integrity | B | same | (use §5.4) | Not run | |

## 5. Detailed observations

### 5.1 File protection (B lines): one row per file per state

States: setup before explicit · setup after explicit · after passcode removal · after restore · locked (+ seconds after lock notification).

| Device | State | Folder / file | Exists? | Protection | Readable? | Error code |
|---|---|---|---|---|---|---|
| | | dir PasscodeProbe (wallet) | | | | |
| | | dir PasscodeProbe/Staging | | | | |
| | | dir PasscodeProbeControl (D1, no explicit attribute) | | | | |
| | | probe.sqlite | | | | |
| | | probe.sqlite-wal | | | | |
| | | probe.sqlite-shm | | | | |
| | | probe.sqlite-journal | | | | |
| | | rollback.sqlite | | | | |
| | | rollback.sqlite-journal | | | | |
| | | probe.bin | | | | |
| | | D1 control-wal.sqlite / -wal / -shm (SQLite flag only) | | | | |
| | | D1 control-rollback.sqlite / -journal (SQLite flag only) | | | | |
| | | Staging/* (S-10: after copy, after explicit) | | | | |
| | | tmp/*, Caches/* (system files: record only) | | | | |

### 5.2 Keychain and Secure Enclave: one row per generation per state

| Device | State | Generation label (origin) | C1 item returned? (+OSStatus) | C2 item data accessible? (+OSStatus) | C3 references (count; SAME / DIFFERENT / ERROR / not returned) | C4 key round trip (the key itself) | C4 wrap decrypt | C5 new key can be generated? |
|---|---|---|---|---|---|---|---|---|
| | baseline | gen1 (original, from Setup) | | | | | | |
| | passcode removed | gen1 (original) | | | | | | |
| | new passcode set | gen1 (original) | | | | | | |
| | after recovery | gen1 (original) | | | | | | |
| | after recovery | gen2 (RECREATED) | | | | | | |
| | after restore (S-7/S-8) | gen1 (original) | | | | | | |

### 5.3 Recovery: one row per attempt

| Device | State | Kind (R1 / K6) | Recoverable without original device key? | Stage/reason if NO | Security calls during recovery (must be 0) | R2 new key generated? | New fingerprint ≠ original? |
|---|---|---|---|---|---|---|---|
| | | | | | | | |

### 5.4 S-10: one row per check

| Device | Check | Expected | Observed | Failed safely? |
|---|---|---|---|---|
| | Positive control | recovered | | — |
| | N1 valid but incorrect phrase (normal path) | root-id | | |
| | N1 diagnostic: wrong key at AES-GCM layer | dek-unwrap-authentication | | |
| | N2 control (other wallet, own phrase) | recovered | | — |
| | N2 phrase of another wallet (normal path) | root-id | | |
| | N2 diagnostic: other wallet's key at AES-GCM layer | dek-unwrap-authentication | | |
| | N2b this phrase on the other wallet | root-id | | |
| | N3 one byte of encrypted record | record-decrypt | | |
| | N4 one byte of wrapped DEK | dek-unwrap | | |
| | N5 unsupported recovery scheme | scheme | | |
| | N6 checksum typo | phrase | | |
| | N7 unknown word | phrase | | |
| | Summary: none recovered / wallet files unchanged / device material unchanged / Security calls = 0 | true / true / true / 0 | | |

## 6. Outcome → architectural decision

Tick what applies. The rules come from `docs/spikes/SPIKE-01-passcode-removal.md`.

| Outcome | Applies? | Decision |
|---|---|---|
| Any launch KAT failed | ☐ | **Stop.** Fix the Swift implementation; no device result is usable |
| S-2: database and all auxiliary files readable after passcode removal | ☐ | R-2 stays. F-24a → Verified |
| S-2: any database file **not** readable | ☐ | R-2 fallback: original-device recovery requires a `.cwbackup` **and** the phrase. Update SECURITY §6.5/§14, onboarding copy, TEST_PLAN 5.3; raise RISK-05. **No weakening of file protection** |
| D1: control `-wal`/`-shm`/`-journal` are Complete with the SQLite flag alone | ☐ | The flag is sufficient for SQLite auxiliary files; the product still sets protection explicitly (defense in depth) |
| D1: any control auxiliary file **not** Complete | ☐ | The product must set protection explicitly on that file type (and on its directory), and test it (record which) |
| Staging copies not Complete before the explicit set | ☐ | The product's restore staging must set protection explicitly after every copy |
| S-3/S-4: device-bound material unusable after removal, not revived by a new passcode | ☐ | Matches design. F-22 stays Verified; F-23 → Verified for app SE keys |
| S-3/S-4: anything still usable | ☐ | Not relied upon; design unchanged; record as a fact |
| S-5 and K6: R1 YES with 0 Security calls; R2 RECREATED with a new fingerprint | ☐ | R-2/R-3 feasible without device material. The product always re-enrols and never expects the original key |
| S-7 / S-8: files restored and readable; no device-bound material usable | ☐ | R-3 stays. F-24b → Verified (per backup type) |
| S-7 / S-8: files missing or unreadable | ☐ | R-3 falls back to R-4; re-assess OQ-06. F-24b → Refuted |
| S-7 / S-8: any SE key or Keychain item usable on another device | ☐ | Contradicts F-22/F-23. **Stop:** review ADR-008 |
| S-7 / S-8 Inconclusive (dev install) | ☐ | Not a recovery result. Repeat with TestFlight |
| S-10: everything failed safely | ☐ | The recovery-integrity model holds; N1–N7 (with the diagnostics) become automated tests in the crypto package |
| S-10: any check recovered, failed at the wrong stage, changed the wallet or device material, or made Security calls | ☐ | **Stop:** fix before any production work |

## 7. Documentation updates

| File | Section | Change | Done |
|---|---|---|---|
| docs/ARCHITECTURE.md | §25 F-22, F-23, F-24 | Status + evidence | ☐ |
| docs/SECURITY.md | §5, §6.4, §6.5, §14 | Only if an outcome requires it (incl. D1 result) | ☐ |
| docs/spikes/SPIKE-01-passcode-removal.md | Status, Results | Link this file | ☐ |
| docs/TEST_PLAN.md | 5.3, 5.4 | Only if an outcome requires it | ☐ |

## 8. Attached logs

Exported logs, one per device per case group, named `S-<n>-<device>-<date>.txt`.
````
