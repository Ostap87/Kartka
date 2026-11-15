# PasscodeProbe revision 2: full source listing

Frozen baseline for review. Generated from the folder that matches `PasscodeProbe-rev2.SHA256SUMS` (verified before generation).

- ZIP SHA-256: `34769b322a8da245bcc7621d29423cffc1435215c88e8017d02e28cbbd0c4fdf`
- Never compiled. bip39-english.txt (2048 words) is not inlined; its SHA-256 is listed below.

## Per-file SHA-256

```
1ec0f4112e1aa4342f06ac798a2c463ee2579b8b8005a0cee28ae94fbaf200d9 *./PasscodeProbe.xcodeproj/project.pbxproj
649f1c8166035ae046bfcc5403f16b673b2d0bb7f4046e98c9dfc64a80c41346 *./PasscodeProbe/ContentView.swift
6dfdccc6bc16d10c4293271a95b2be4bfa91a51a075a89b4e4dcc5a3b13aee86 *./PasscodeProbe/PasscodeProbeApp.swift
c58f5550cf26156adc6a5a43e04a717d5e646663d5abbfe81c70542ddee08dd3 *./PasscodeProbe/ProbeModel.swift
aac210b303d580a80be01d06f582f2e6b33e7e25a6a3cd73eccf25f55a78b890 *./PasscodeProbe/SpikeBIP39.swift
6ee896246e86c208a4723b812fd9ee78926280d9265e3305c8a0798cc8df5376 *./PasscodeProbe/SpikeCrypto.swift
f6bc8a73011c9e1e15cf1cad17cd6105c993a8f08412b60eb1dd4f61d558fb7b *./PasscodeProbe/SpikeDatabase.swift
9f01e54c42ac06c660a6b4b429b4a874cc76b3cac174bd67ae816f9ed0fefbc3 *./PasscodeProbe/SpikeKeychain.swift
935684e6787cf25a02e73f74a2cd749e2c51f3c5f3acfe2bb08d81d7641d9d08 *./PasscodeProbe/SpikeSupport.swift
5872a6120674f46c19fd48b6ddd524e7b5b266f97a04908400e4ca4f02b08f7e *./PasscodeProbe/SpikeWallet.swift
2f5eed53a4727b4bf8880d8f3f199efc90e58503646d9ff8eff3a2ed3b24dbda *./PasscodeProbe/bip39-english.txt
e30afdb5f885ba88486bd02cdf12c23a6db808b985e602cff6026ab5d8211929 *./README.md
9c5e1c11144bc2e5c7913667715b1bfbabc58ac987e87897c278cb210acd90a1 *./RESULTS_TEMPLATE.md
```

## PasscodeProbe/SpikeBIP39.swift

SHA-256 `aac210b303d580a80be01d06f582f2e6b33e7e25a6a3cd73eccf25f55a78b890` · 128 lines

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
    40	    /// Official 256-bit English vectors (trezor/python-mnemonic vectors.json).
    41	    static let vectors: [(entropyHex: String, phrase: String)] = [
    42	        ("0000000000000000000000000000000000000000000000000000000000000000",
    43	         "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon art"),
    44	        ("7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f7f",
    45	         "legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth useful legal winner thank year wave sausage worth title"),
    46	        ("8080808080808080808080808080808080808080808080808080808080808080",
    47	         "letter advice cage absurd amount doctor acoustic avoid letter advice cage absurd amount doctor acoustic avoid letter advice cage absurd amount doctor acoustic bless"),
    48	        ("ffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffffff",
    49	         "zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo zoo vote")
    50	    ]
    51	
    52	    let words: [String]
    53	    private let indexByWord: [String: Int]
    54	
    55	    init(words: [String]) {
    56	        self.words = words
    57	        var map: [String: Int] = [:]
    58	        for (i, word) in words.enumerated() { map[word] = i }
    59	        indexByWord = map
    60	    }
    61	
    62	    static func loadFromBundle() throws -> BIP39 {
    63	        guard let url = Bundle.main.url(forResource: "bip39-english", withExtension: "txt") else {
    64	            throw BIP39Error.wordlistMissing
    65	        }
    66	        let data = try Data(contentsOf: url)
    67	        let hash = SpikeCrypto.sha256Hex(data)
    68	        guard hash == expectedWordlistSHA256 else { throw BIP39Error.wordlistHashMismatch(hash) }
    69	        let words = String(decoding: data, as: UTF8.self).split(separator: "\n").map(String.init)
    70	        guard words.count == 2048 else { throw BIP39Error.wordlistShape(words.count) }
    71	        return BIP39(words: words)
    72	    }
    73	
    74	    /// Runs the official vectors in both directions.
    75	    func selfTest() -> (passed: Bool, detail: String) {
    76	        for vector in Self.vectors {
    77	            guard let entropy = Data(hex: vector.entropyHex),
    78	                  let encoded = try? encode(entropy),
    79	                  encoded.joined(separator: " ") == vector.phrase,
    80	                  let decoded = try? decode(vector.phrase),
    81	                  decoded == entropy else {
    82	                return (false, "vector \(vector.entropyHex.prefix(8)) failed")
    83	            }
    84	        }
    85	        return (true, "\(Self.vectors.count)/\(Self.vectors.count) official 256-bit vectors pass")
    86	    }
    87	
    88	    func wordIndex(_ word: String) -> Int? { indexByWord[word] }
    89	
    90	    func encode(_ entropy: Data) throws -> [String] {
    91	        guard entropy.count == 32 else { throw BIP39Error.wrongEntropyLength(entropy.count) }
    92	        let checksum = Data(SHA256.hash(data: entropy))[0]
    93	        var bits: [Bool] = []
    94	        bits.reserveCapacity(264)
    95	        for byte in entropy + Data([checksum]) {
    96	            for shift in (0..<8).reversed() { bits.append((byte >> UInt8(shift)) & 1 == 1) }
    97	        }
    98	        var out: [String] = []
    99	        for w in 0..<24 {
   100	            var value = 0
   101	            for b in 0..<11 { value = (value << 1) | (bits[w * 11 + b] ? 1 : 0) }
   102	            out.append(words[value])
   103	        }
   104	        return out
   105	    }
   106	
   107	    static func tokens(_ phrase: String) -> [String] {
   108	        phrase.lowercased().split(whereSeparator: { $0.isWhitespace }).map(String.init)
   109	    }
   110	
   111	    func decode(_ phrase: String) throws -> Data {
   112	        let tokens = Self.tokens(phrase)
   113	        guard tokens.count == 24 else { throw BIP39Error.wrongWordCount(tokens.count) }
   114	        var bits: [Bool] = []
   115	        bits.reserveCapacity(264)
   116	        for (position, token) in tokens.enumerated() {
   117	            guard let value = indexByWord[token] else { throw BIP39Error.unknownWord(position: position + 1) }
   118	            for shift in (0..<11).reversed() { bits.append((value >> shift) & 1 == 1) }
   119	        }
   120	        var bytes = [UInt8](repeating: 0, count: 33)
   121	        for (i, bit) in bits.enumerated() where bit {
   122	            bytes[i / 8] |= UInt8(0x80 >> (i % 8))
   123	        }
   124	        let entropy = Data(bytes[0..<32])
   125	        guard Data(SHA256.hash(data: entropy))[0] == bytes[32] else { throw BIP39Error.badChecksum }
   126	        return entropy
   127	    }
   128	}
```

## PasscodeProbe/SpikeCrypto.swift

SHA-256 `6ee896246e86c208a4723b812fd9ee78926280d9265e3305c8a0798cc8df5376` · 61 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Mirrors the *shape* of the accepted recovery model (a 256-bit root key ->
     3	// HKDF -> key-encryption key -> wrapped data key -> encrypted record) with
     4	// spike-only labels, so the experiment answers "can the root key alone open the
     5	// database without the original device key?". It is not the production format.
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
    26	    /// Public identifier of the test root key (spike label, not the product label).
    27	    static func rootID(testKey: Data, walletID: Data) -> Data {
    28	        let derived = HKDF<SHA256>.deriveKey(
    29	            inputKeyMaterial: SymmetricKey(data: testKey),
    30	            salt: walletID,
    31	            info: Data("passcodeprobe/root-id".utf8),
    32	            outputByteCount: 16)
    33	        return derived.withUnsafeBytes { Data($0) }
    34	    }
    35	
    36	    /// Key-encryption key for the test data key.
    37	    static func kek(testKey: Data, walletID: Data) -> SymmetricKey {
    38	        HKDF<SHA256>.deriveKey(
    39	            inputKeyMaterial: SymmetricKey(data: testKey),
    40	            salt: walletID,
    41	            info: Data("passcodeprobe/dek-kek".utf8),
    42	            outputByteCount: 32)
    43	    }
    44	
    45	    static func aad(_ label: String, _ parts: Data...) -> Data {
    46	        var out = Data(label.utf8)
    47	        for part in parts { out.append(part) }
    48	        return out
    49	    }
    50	
    51	    /// AES-256-GCM, random 96-bit nonce (CryptoKit default), 128-bit tag.
    52	    static func seal(_ plaintext: Data, key: SymmetricKey, aad: Data) throws -> Data {
    53	        let box = try AES.GCM.seal(plaintext, using: key, authenticating: aad)
    54	        guard let combined = box.combined else { throw SpikeError.sealFailed }
    55	        return combined
    56	    }
    57	
    58	    static func open(_ combined: Data, key: SymmetricKey, aad: Data) throws -> Data {
    59	        try AES.GCM.open(try AES.GCM.SealedBox(combined: combined), using: key, authenticating: aad)
    60	    }
    61	}
```

## PasscodeProbe/SpikeWallet.swift

SHA-256 `5872a6120674f46c19fd48b6ddd524e7b5b266f97a04908400e4ca4f02b08f7e` · 213 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	//
     3	// A test wallet copy built with the same hierarchy as ADR-008 (spike labels):
     4	//   24-word phrase -> 256-bit WRK -> HKDF(salt = walletID) -> KEK
     5	//   KEK -> AES-GCM unwrap of the random DEK -> AES-GCM decrypt of record + file
     6	// Recovery here never touches the Secure Enclave or the Keychain.
     7	
     8	import CryptoKit
     9	import Foundation
    10	
    11	struct WalletFiles {
    12	    let database: URL
    13	    let blob: URL
    14	
    15	    var wal: URL { URL(fileURLWithPath: database.path + "-wal") }
    16	    var shm: URL { URL(fileURLWithPath: database.path + "-shm") }
    17	    /// Files that carry wallet data. (-shm is SQLite's shared-memory index and
    18	    /// changes on open, so it is excluded from the "unchanged" fingerprint.)
    19	    var dataBearing: [URL] { [database, wal, blob] }
    20	}
    21	
    22	enum RecoveryOutcome: CustomStringConvertible {
    23	    case recovered
    24	    case failed(stage: String, reason: String)
    25	
    26	    var isRecovered: Bool {
    27	        if case .recovered = self { return true }
    28	        return false
    29	    }
    30	
    31	    var failedStage: String? {
    32	        if case .failed(let stage, _) = self { return stage }
    33	        return nil
    34	    }
    35	
    36	    var description: String {
    37	        switch self {
    38	        case .recovered: return "recovered (all checks passed)"
    39	        case .failed(let stage, let reason): return "failed at stage=\(stage): \(reason)"
    40	        }
    41	    }
    42	}
    43	
    44	enum SpikeWallet {
    45	    static let supportedRecoveryScheme: UInt8 = 1
    46	
    47	    /// Creates a wallet copy: SQLite (WAL, persistent WAL, Complete protection
    48	    /// via the SQLite open flag) + an encrypted file written with Complete protection.
    49	    @discardableResult
    50	    static func create(testKey: Data, walletID: Data, files: WalletFiles) throws -> Data {
    51	        var dek = try SpikeCrypto.randomBytes(32)
    52	        defer { dek.resetBytes(in: 0..<dek.count) }
    53	        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: walletID)
    54	        let kek = SpikeCrypto.kek(testKey: testKey, walletID: walletID)
    55	        let wrappedDEK = try SpikeCrypto.seal(dek, key: kek, aad: SpikeCrypto.aad("passcodeprobe/dek", walletID, rootID))
    56	        let dekKey = SymmetricKey(data: dek)
    57	        let recordCT = try SpikeCrypto.seal(SpikeCrypto.knownRecordPlaintext, key: dekKey,
    58	                                            aad: SpikeCrypto.aad("passcodeprobe/record", walletID))
    59	        let fileCT = try SpikeCrypto.seal(SpikeCrypto.knownFilePlaintext, key: dekKey,
    60	                                          aad: SpikeCrypto.aad("passcodeprobe/file", walletID))
    61	        do {
    62	            let db = try SpikeDatabase(path: files.database.path, create: true)
    63	            try db.exec("PRAGMA journal_mode=WAL;")
    64	            try db.exec("CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v BLOB NOT NULL);")
    65	            try db.exec("CREATE TABLE IF NOT EXISTS records(id INTEGER PRIMARY KEY, ct BLOB NOT NULL);")
    66	            try db.putMeta("recovery_scheme", Data([supportedRecoveryScheme]))
    67	            try db.putMeta("wallet_id", walletID)
    68	            try db.putMeta("root_id", rootID)
    69	            try db.putMeta("wrapped_dek", wrappedDEK)
    70	            try db.putRecord(id: 1, ciphertext: recordCT)
    71	        }
    72	        try fileCT.write(to: files.blob, options: [.completeFileProtection])
    73	        return rootID
    74	    }
    75	
    76	    /// Read-only. Never writes to the copy, never touches the Secure Enclave or
    77	    /// Keychain, and reports `.recovered` only if every check passes.
    78	    static func attemptRecovery(phrase: String, bip39: BIP39, files: WalletFiles) -> RecoveryOutcome {
    79	        var testKey: Data
    80	        do {
    81	            testKey = try bip39.decode(phrase)
    82	        } catch {
    83	            return .failed(stage: "phrase", reason: "\(error)")
    84	        }
    85	        defer { testKey.resetBytes(in: 0..<testKey.count) }
    86	        return attemptRecovery(testKey: testKey, files: files)
    87	    }
    88	
    89	    static func attemptRecovery(testKey: Data, files: WalletFiles) -> RecoveryOutcome {
    90	        let db: SpikeDatabase
    91	        do {
    92	            db = try SpikeDatabase(path: files.database.path, create: false, readOnly: true)
    93	        } catch {
    94	            return .failed(stage: "database-open", reason: "\(error)")
    95	        }
    96	
    97	        let scheme: Data
    98	        let walletID: Data
    99	        let storedRootID: Data
   100	        let wrappedDEK: Data
   101	        do {
   102	            guard let s = try db.meta("recovery_scheme"),
   103	                  let w = try db.meta("wallet_id"),
   104	                  let r = try db.meta("root_id"),
   105	                  let d = try db.meta("wrapped_dek") else {
   106	                return .failed(stage: "database-read", reason: "required meta rows missing")
   107	            }
   108	            scheme = s
   109	            walletID = w
   110	            storedRootID = r
   111	            wrappedDEK = d
   112	        } catch {
   113	            return .failed(stage: "database-read", reason: "\(error)")
   114	        }
   115	
   116	        // Scheme is checked before any key derivation.
   117	        guard scheme == Data([supportedRecoveryScheme]) else {
   118	            return .failed(stage: "scheme", reason: "unsupported recovery_scheme \(scheme.hex)")
   119	        }
   120	
   121	        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: walletID)
   122	        guard rootID == storedRootID else {
   123	            return .failed(stage: "root-id", reason: "phrase does not belong to this wallet copy")
   124	        }
   125	
   126	        let kek = SpikeCrypto.kek(testKey: testKey, walletID: walletID)
   127	        var dek: Data
   128	        do {
   129	            dek = try SpikeCrypto.open(wrappedDEK, key: kek, aad: SpikeCrypto.aad("passcodeprobe/dek", walletID, rootID))
   130	        } catch {
   131	            return .failed(stage: "dek-unwrap", reason: "authentication failed")
   132	        }
   133	        defer { dek.resetBytes(in: 0..<dek.count) }
   134	        let dekKey = SymmetricKey(data: dek)
   135	
   136	        do {
   137	            guard let recordCT = try db.record(id: 1) else {
   138	                return .failed(stage: "database-read", reason: "record 1 missing")
   139	            }
   140	            let record = try SpikeCrypto.open(recordCT, key: dekKey, aad: SpikeCrypto.aad("passcodeprobe/record", walletID))
   141	            guard record == SpikeCrypto.knownRecordPlaintext else {
   142	                return .failed(stage: "record-decrypt", reason: "unexpected plaintext")
   143	            }
   144	        } catch {
   145	            return .failed(stage: "record-decrypt", reason: "authentication failed")
   146	        }
   147	
   148	        do {
   149	            let fileCT = try Data(contentsOf: files.blob)
   150	            let file = try SpikeCrypto.open(fileCT, key: dekKey, aad: SpikeCrypto.aad("passcodeprobe/file", walletID))
   151	            guard file == SpikeCrypto.knownFilePlaintext else {
   152	                return .failed(stage: "file-decrypt", reason: "unexpected plaintext")
   153	            }
   154	        } catch {
   155	            return .failed(stage: "file-decrypt", reason: "\(error)")
   156	        }
   157	        return .recovered
   158	    }
   159	
   160	    /// Non-secret identity of a copy, read-only.
   161	    static func identity(of files: WalletFiles) -> (walletID: Data, rootID: Data)? {
   162	        guard let db = try? SpikeDatabase(path: files.database.path, create: false, readOnly: true),
   163	              let walletID = try? db.meta("wallet_id"),
   164	              let rootID = try? db.meta("root_id") else { return nil }
   165	        return (walletID, rootID)
   166	    }
   167	
   168	    /// SHA-256 per data-bearing file, used to prove a copy was not modified.
   169	    static func fingerprint(_ files: WalletFiles) -> String {
   170	        files.dataBearing.map { url -> String in
   171	            guard let data = try? Data(contentsOf: url) else { return "\(url.lastPathComponent)=unreadable-or-absent" }
   172	            return "\(url.lastPathComponent)=\(SpikeCrypto.sha256Hex(data).prefix(16))"
   173	        }.joined(separator: ",")
   174	    }
   175	
   176	    // MARK: Staging copies and tampering (S-10)
   177	
   178	    static func copy(_ source: WalletFiles, to destination: WalletFiles) throws {
   179	        let fm = FileManager.default
   180	        let pairs = [(source.database, destination.database), (source.wal, destination.wal), (source.blob, destination.blob)]
   181	        for (from, to) in pairs where fm.fileExists(atPath: from.path) {
   182	            if fm.fileExists(atPath: to.path) { try fm.removeItem(at: to) }
   183	            try fm.copyItem(at: from, to: to)
   184	        }
   185	        if fm.fileExists(atPath: destination.shm.path) { try fm.removeItem(at: destination.shm) }
   186	    }
   187	
   188	    static func flipOneByte(_ data: Data, at offset: Int) -> Data {
   189	        var copy = data
   190	        let index = copy.startIndex + min(offset, copy.count - 1)
   191	        copy[index] ^= 0x01
   192	        return copy
   193	    }
   194	
   195	    /// Changes one byte inside the record ciphertext (after the 12-byte nonce).
   196	    static func tamperRecord(_ files: WalletFiles) throws {
   197	        let db = try SpikeDatabase(path: files.database.path, create: false)
   198	        guard let ct = try db.record(id: 1) else { throw SpikeError.mismatch("record 1 missing") }
   199	        try db.putRecord(id: 1, ciphertext: flipOneByte(ct, at: 20))
   200	    }
   201	
   202	    /// Changes one byte inside the wrapped DEK ciphertext.
   203	    static func tamperWrappedDEK(_ files: WalletFiles) throws {
   204	        let db = try SpikeDatabase(path: files.database.path, create: false)
   205	        guard let wrapped = try db.meta("wrapped_dek") else { throw SpikeError.mismatch("wrapped_dek missing") }
   206	        try db.putMeta("wrapped_dek", flipOneByte(wrapped, at: 20))
   207	    }
   208	
   209	    static func setRecoveryScheme(_ files: WalletFiles, to value: UInt8) throws {
   210	        let db = try SpikeDatabase(path: files.database.path, create: false)
   211	        try db.putMeta("recovery_scheme", Data([value]))
   212	    }
   213	}
```

## PasscodeProbe/SpikeKeychain.swift

SHA-256 `9f01e54c42ac06c660a6b4b429b4a874cc76b3cac174bd67ae816f9ed0fefbc3` · 176 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	// Uses exactly the protection settings the product will use:
     3	//   Secure Enclave P-256 key: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly + [.privateKeyUsage, .userPresence]
     4	//   Device wrap (generic password): kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
     5	// The test root key is stored ONLY as an ECIES ciphertext under the SE key.
     6	// There is no fallback that stores it any other way.
     7	
     8	import Foundation
     9	import LocalAuthentication
    10	import Security
    11	
    12	enum SpikeKeychain {
    13	    static let service = "PasscodeProbe.deviceWrap"
    14	    static let algorithm: SecKeyAlgorithm = .eciesEncryptionCofactorVariableIVX963SHA256AESGCM
    15	
    16	    // MARK: Secure Enclave key
    17	
    18	    static func createSecureEnclaveKey(tag: String) throws -> SecKey {
    19	        var error: Unmanaged<CFError>?
    20	        guard let access = SecAccessControlCreateWithFlags(
    21	            kCFAllocatorDefault,
    22	            kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
    23	            [.privateKeyUsage, .userPresence],
    24	            &error) else {
    25	            throw cfError(error, "SecAccessControlCreateWithFlags")
    26	        }
    27	        let attributes: [String: Any] = [
    28	            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
    29	            kSecAttrKeySizeInBits as String: 256,
    30	            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
    31	            kSecPrivateKeyAttrs as String: [
    32	                kSecAttrIsPermanent as String: true,
    33	                kSecAttrApplicationTag as String: Data(tag.utf8),
    34	                kSecAttrAccessControl as String: access
    35	            ] as [String: Any]
    36	        ]
    37	        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
    38	            throw cfError(error, "SecKeyCreateRandomKey")
    39	        }
    40	        return key
    41	    }
    42	
    43	    /// Looks up the SE private key reference by tag. Returning a reference does
    44	    /// not require authentication; using it for decryption does.
    45	    static func findPrivateKey(tag: String, context: LAContext? = nil) -> (SecKey?, OSStatus) {
    46	        var query: [String: Any] = [
    47	            kSecClass as String: kSecClassKey,
    48	            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
    49	            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
    50	            kSecAttrApplicationTag as String: Data(tag.utf8),
    51	            kSecReturnRef as String: true
    52	        ]
    53	        if let context { query[kSecUseAuthenticationContext as String] = context }
    54	        var item: CFTypeRef?
    55	        let status = SecItemCopyMatching(query as CFDictionary, &item)
    56	        guard status == errSecSuccess, let item else { return (nil, status) }
    57	        return ((item as! SecKey), status)
    58	    }
    59	
    60	    static func publicKeyFingerprint(_ privateKey: SecKey) throws -> String {
    61	        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
    62	            throw SpikeError.security("SecKeyCopyPublicKey", -1)
    63	        }
    64	        var error: Unmanaged<CFError>?
    65	        guard let rep = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
    66	            throw cfError(error, "SecKeyCopyExternalRepresentation")
    67	        }
    68	        return SpikeCrypto.sha256Hex(rep)
    69	    }
    70	
    71	    static func wrap(_ secret: Data, with privateKey: SecKey) throws -> Data {
    72	        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
    73	            throw SpikeError.security("SecKeyCopyPublicKey", -1)
    74	        }
    75	        var error: Unmanaged<CFError>?
    76	        guard let ciphertext = SecKeyCreateEncryptedData(publicKey, algorithm, secret as CFData, &error) as Data? else {
    77	            throw cfError(error, "SecKeyCreateEncryptedData")
    78	        }
    79	        return ciphertext
    80	    }
    81	
    82	    static func unwrap(_ ciphertext: Data, with privateKey: SecKey) throws -> Data {
    83	        var error: Unmanaged<CFError>?
    84	        guard let plaintext = SecKeyCreateDecryptedData(privateKey, algorithm, ciphertext as CFData, &error) as Data? else {
    85	            throw cfError(error, "SecKeyCreateDecryptedData")
    86	        }
    87	        return plaintext
    88	    }
    89	
    90	    // MARK: Device wrap item
    91	
    92	    static func storeDeviceWrap(_ data: Data, account: String) -> OSStatus {
    93	        let query: [String: Any] = [
    94	            kSecClass as String: kSecClassGenericPassword,
    95	            kSecAttrService as String: service,
    96	            kSecAttrAccount as String: account,
    97	            kSecAttrAccessible as String: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
    98	            kSecValueData as String: data
    99	        ]
   100	        return SecItemAdd(query as CFDictionary, nil)
   101	    }
   102	
   103	    /// Existence + accessibility class, without reading the secret bytes.
   104	    static func readDeviceWrapAttributes(account: String) -> (accessible: String?, status: OSStatus) {
   105	        let query: [String: Any] = [
   106	            kSecClass as String: kSecClassGenericPassword,
   107	            kSecAttrService as String: service,
   108	            kSecAttrAccount as String: account,
   109	            kSecReturnAttributes as String: true,
   110	            kSecMatchLimit as String: kSecMatchLimitOne
   111	        ]
   112	        var item: CFTypeRef?
   113	        let status = SecItemCopyMatching(query as CFDictionary, &item)
   114	        let attributes = item as? [String: Any]
   115	        return (attributes?[kSecAttrAccessible as String] as? String, status)
   116	    }
   117	
   118	    static func readDeviceWrap(account: String) -> (Data?, OSStatus) {
   119	        let query: [String: Any] = [
   120	            kSecClass as String: kSecClassGenericPassword,
   121	            kSecAttrService as String: service,
   122	            kSecAttrAccount as String: account,
   123	            kSecReturnData as String: true,
   124	            kSecMatchLimit as String: kSecMatchLimitOne
   125	        ]
   126	        var item: CFTypeRef?
   127	        let status = SecItemCopyMatching(query as CFDictionary, &item)
   128	        return (item as? Data, status)
   129	    }
   130	
   131	    static func deleteAll(keyTags: [String]) {
   132	        for tag in keyTags {
   133	            let keyQuery: [String: Any] = [
   134	                kSecClass as String: kSecClassKey,
   135	                kSecAttrApplicationTag as String: Data(tag.utf8)
   136	            ]
   137	            SecItemDelete(keyQuery as CFDictionary)
   138	        }
   139	        let itemQuery: [String: Any] = [
   140	            kSecClass as String: kSecClassGenericPassword,
   141	            kSecAttrService as String: service
   142	        ]
   143	        SecItemDelete(itemQuery as CFDictionary)
   144	    }
   145	
   146	    static func deleteKey(tag: String) {
   147	        let query: [String: Any] = [
   148	            kSecClass as String: kSecClassKey,
   149	            kSecAttrApplicationTag as String: Data(tag.utf8)
   150	        ]
   151	        SecItemDelete(query as CFDictionary)
   152	    }
   153	
   154	    /// Human-readable status. "Not returned" is deliberately NOT reported as
   155	    /// "deleted": a query can fail to return an item that still exists.
   156	    static func describe(_ status: OSStatus) -> String {
   157	        let label: String
   158	        switch status {
   159	        case errSecSuccess: label = "success"
   160	        case errSecItemNotFound: label = "itemNotFound: not returned (deleted OR not visible; not proof of deletion)"
   161	        case errSecInteractionNotAllowed: label = "interactionNotAllowed: exists but not accessible now"
   162	        case errSecAuthFailed: label = "authFailed"
   163	        case errSecUserCanceled: label = "userCanceled"
   164	        case errSecMissingEntitlement: label = "missingEntitlement"
   165	        default: label = "other"
   166	        }
   167	        let message = (SecCopyErrorMessageString(status, nil) as String?) ?? "-"
   168	        return "OSStatus=\(status) \(label) [\(message)]"
   169	    }
   170	
   171	    static func cfError(_ error: Unmanaged<CFError>?, _ operation: String) -> SpikeError {
   172	        guard let cf = error?.takeRetainedValue() else { return .security(operation, -1) }
   173	        let ns = (cf as Error) as NSError
   174	        return .security("\(operation) \(ns.domain)", ns.code)
   175	    }
   176	}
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

SHA-256 `935684e6787cf25a02e73f74a2cd749e2c51f3c5f3acfe2bb08d81d7641d9d08` · 211 lines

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
    81	    /// Files checked individually; each is reported even when absent.
    82	    static var expectedURLs: [URL] {
    83	        [wallet.database, wallet.wal, wallet.shm,
    84	         URL(fileURLWithPath: wallet.database.path + "-journal"),
    85	         wallet.blob,
    86	         rollbackDatabaseURL,
    87	         URL(fileURLWithPath: rollbackDatabaseURL.path + "-journal")]
    88	    }
    89	
    90	    static func createDirectory(_ url: URL = directory) throws {
    91	        try FileManager.default.createDirectory(
    92	            at: url,
    93	            withIntermediateDirectories: true,
    94	            attributes: [.protectionKey: FileProtectionType.complete])
    95	    }
    96	
    97	    /// Sets Complete protection explicitly on every listed file that exists.
    98	    /// Only ever strengthens; never sets a weaker class.
    99	    static func applyCompleteProtection(to urls: [URL]) throws {
   100	        for url in urls where FileManager.default.fileExists(atPath: url.path) {
   101	            try FileManager.default.setAttributes(
   102	                [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
   103	        }
   104	    }
   105	
   106	    static func protection(of url: URL) -> String {
   107	        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
   108	              let protection = attrs[.protectionKey] as? FileProtectionType else { return "unknown" }
   109	        return protection.rawValue
   110	    }
   111	
   112	    /// Every regular file in the app's directories that SQLite or the app could
   113	    /// use: our directory (incl. staging), tmp and Caches. Capped per root.
   114	    static func allFiles(limitPerRoot: Int = 50) -> [URL] {
   115	        var roots = [directory, URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)]
   116	        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
   117	            roots.append(caches)
   118	        }
   119	        var out: [URL] = []
   120	        for root in roots {
   121	            guard let enumerator = FileManager.default.enumerator(
   122	                at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
   123	            var count = 0
   124	            for case let url as URL in enumerator {
   125	                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
   126	                out.append(url)
   127	                count += 1
   128	                if count >= limitPerRoot { break }
   129	            }
   130	        }
   131	        return out
   132	    }
   133	
   134	    static func files(in directoryURL: URL) -> [URL] {
   135	        (try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil)) ?? []
   136	    }
   137	
   138	    static func displayName(_ url: URL) -> String {
   139	        url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
   140	    }
   141	
   142	    static func deleteStaging() {
   143	        try? FileManager.default.removeItem(at: stagingDirectory)
   144	    }
   145	
   146	    static func deleteAll() {
   147	        try? FileManager.default.removeItem(at: directory)
   148	    }
   149	}
   150	
   151	// MARK: - Manifest (non-secret diagnostics)
   152	
   153	/// One Secure Enclave key + Keychain device wrap. A new generation is a
   154	/// RECREATED key, never the original one.
   155	struct Generation: Codable, Hashable {
   156	    var number: Int
   157	    var keyTag: String
   158	    var itemAccount: String
   159	    /// SHA-256 of the SE public key; identifies whether a found key is the original.
   160	    var publicKeyFingerprint: String
   161	    var createdAt: String
   162	}
   163	
   164	/// Non-secret identifiers kept in UserDefaults so they survive even when the
   165	/// files under test are unreadable. Contains no key material: only a SHA-256
   166	/// of the random test key, which reveals nothing about it.
   167	struct Manifest: Codable {
   168	    var setupAt: String
   169	    var setupDevice: String
   170	    var walletIDHex: String
   171	    var rootIDHex: String
   172	    var testKeyHashHex: String
   173	    var generations: [Generation]
   174	
   175	    private static let defaultsKey = "probe.manifest.v1"
   176	
   177	    static func load() -> Manifest? {
   178	        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
   179	        return try? JSONDecoder().decode(Manifest.self, from: data)
   180	    }
   181	
   182	    func save() {
   183	        if let data = try? JSONEncoder().encode(self) {
   184	            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
   185	        }
   186	    }
   187	
   188	    static func clear() { UserDefaults.standard.removeObject(forKey: defaultsKey) }
   189	}
   190	
   191	// MARK: - Log (result codes only)
   192	
   193	/// Diagnostic log persisted in UserDefaults so it survives relaunch and device
   194	/// restore. It must contain result codes, OSStatus/NSError codes and non-secret
   195	/// identifiers only — never key bytes, the test key, or plaintext.
   196	enum SpikeLog {
   197	    private static let defaultsKey = "probe.log.v1"
   198	    private static let maxLines = 2000
   199	
   200	    static func load() -> [String] { UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [] }
   201	    static func save(_ lines: [String]) {
   202	        UserDefaults.standard.set(Array(lines.suffix(maxLines)), forKey: defaultsKey)
   203	    }
   204	    static func clear() { UserDefaults.standard.removeObject(forKey: defaultsKey) }
   205	
   206	    static func timestamp() -> String {
   207	        let formatter = ISO8601DateFormatter()
   208	        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
   209	        return formatter.string(from: Date())
   210	    }
   211	}
```

## PasscodeProbe/ProbeModel.swift

SHA-256 `c58f5550cf26156adc6a5a43e04a717d5e646663d5abbfe81c70542ddee08dd3` · 466 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	//
     3	// Log step codes (docs/spikes/SPIKE-01-passcode-removal.md):
     4	//   P1-P2  passcode / biometrics / protected-data status
     5	//   B      file protection per file (main DB, -wal, -shm, -journal, rollback DB
     6	//          and its -journal, encrypted file, staging copies, tmp, Caches)
     7	//   P7     SQLite open + query
     8	//   C1     Keychain item: returned or not (not returned != deleted)
     9	//   C2     Keychain item: data accessible or not
    10	//   C3     Secure Enclave key reference: ORIGINAL / DIFFERENT / not returned
    11	//   C4     private key of a generation usable (full probe; gen1 = original key)
    12	//   C5     a new Secure Enclave key can be generated (temporary key, deleted)
    13	//   R1     wallet recoverable from the 24-word phrase WITHOUT any device key
    14	//   R2     new device key generated after recovery (RECREATED, never "recovered")
    15	//   P9     delayed probe while the device is locked
    16	//   S-10   negative recovery-integrity tests
    17	//
    18	// The 24-word test phrase is a real BIP-39 encoding of the random 256-bit test
    19	// root key (WRK). It is test data only and is never stored or logged.
    20	
    21	import CryptoKit
    22	import Foundation
    23	import LocalAuthentication
    24	import Observation
    25	import Security
    26	import UIKit
    27	
    28	@MainActor
    29	@Observable
    30	final class ProbeModel {
    31	    private(set) var lines: [String] = SpikeLog.load()
    32	    private(set) var manifest: Manifest? = Manifest.load()
    33	    /// Shown once after Setup so the tester can write it on paper.
    34	    /// Never persisted, never logged; cleared when the sheet is dismissed.
    35	    var revealedPhrase: [String]?
    36	    private var bip39: BIP39?
    37	
    38	    init() {
    39	        log("LAUNCH", "info", deviceSummary())
    40	        loadWordlist()
    41	        quickProbe(trigger: "launch")
    42	    }
    43	
    44	    var exportText: String { lines.joined(separator: "\n") }
    45	    var phraseFeaturesAvailable: Bool { bip39 != nil }
    46	
    47	    // MARK: - Logging
    48	
    49	    func log(_ step: String, _ result: String, _ detail: String = "") {
    50	        var line = "\(SpikeLog.timestamp()) | \(step) | \(result)"
    51	        if !detail.isEmpty { line += " | \(detail)" }
    52	        lines.append(line)
    53	        SpikeLog.save(lines)
    54	    }
    55	
    56	    func clearLog() {
    57	        lines = []
    58	        SpikeLog.clear()
    59	    }
    60	
    61	    func deviceSummary() -> String {
    62	        var info = utsname()
    63	        uname(&info)
    64	        let machine = withUnsafeBytes(of: info.machine) { raw in
    65	            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
    66	        }
    67	        return "model=\(machine) iOS=\(UIDevice.current.systemVersion)"
    68	    }
    69	
    70	    private func loadWordlist() {
    71	        do {
    72	            let loaded = try BIP39.loadFromBundle()
    73	            let test = loaded.selfTest()
    74	            if test.passed {
    75	                bip39 = loaded
    76	                log("BIP39", "ok", "wordlist SHA-256 verified; \(test.detail)")
    77	            } else {
    78	                log("BIP39", "SELF-TEST FAILED", "\(test.detail); phrase features disabled")
    79	            }
    80	        } catch {
    81	            log("BIP39", "unavailable", "\(error); phrase features disabled")
    82	        }
    83	    }
    84	
    85	    private func passcodeStatus() -> (hasPasscode: Bool, detail: String) {
    86	        var error: NSError?
    87	        let hasPasscode = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
    88	        var bioError: NSError?
    89	        let biometrics = LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError)
    90	        let errText = error.map { "\($0.domain)#\($0.code)" } ?? "none"
    91	        let bioText = bioError.map { "\($0.domain)#\($0.code)" } ?? "none"
    92	        let detail = "deviceOwnerAuth=\(hasPasscode) err=\(errText) biometrics=\(biometrics) bioErr=\(bioText) " +
    93	            "protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)"
    94	        return (hasPasscode, detail)
    95	    }
    96	
    97	    // MARK: - S-1 Setup
    98	
    99	    func setup() {
   100	        guard manifest == nil else {
   101	            log("SETUP", "refused", "already set up on this install; use Reset first")
   102	            return
   103	        }
   104	        guard let bip39 else {
   105	            log("SETUP", "refused", "BIP-39 wordlist unavailable")
   106	            return
   107	        }
   108	        let status = passcodeStatus()
   109	        guard status.hasPasscode else {
   110	            log("SETUP", "refused", "a device passcode is required (product rule SEC-011). \(status.detail)")
   111	            return
   112	        }
   113	        do {
   114	            let walletID = try SpikeCrypto.randomBytes(16)
   115	            var testKey = try SpikeCrypto.randomBytes(32)
   116	            defer { testKey.resetBytes(in: 0..<testKey.count) }
   117	            let phrase = try bip39.encode(testKey)
   118	
   119	            try SpikeFiles.createDirectory()
   120	            let rootID = try SpikeWallet.create(testKey: testKey, walletID: walletID, files: SpikeFiles.wallet)
   121	            try createRollbackJournalDatabase()
   122	            // Record what the SQLite open flag / write option alone produced...
   123	            probeFiles(trigger: "setup, before explicit protection")
   124	            // ...then set Complete explicitly (only ever strengthens).
   125	            try SpikeFiles.applyCompleteProtection(to: SpikeFiles.expectedURLs)
   126	
   127	            let generation = try enrolDeviceKey(testKey: testKey, number: 1)
   128	            let newManifest = Manifest(
   129	                setupAt: SpikeLog.timestamp(),
   130	                setupDevice: deviceSummary(),
   131	                walletIDHex: walletID.hex,
   132	                rootIDHex: rootID.hex,
   133	                testKeyHashHex: SpikeCrypto.sha256Hex(testKey),
   134	                generations: [generation])
   135	            newManifest.save()
   136	            manifest = newManifest
   137	            revealedPhrase = phrase
   138	            log("SETUP", "ok", "walletID=\(walletID.hex) rootID=\(rootID.hex) recoveryScheme=1 gen1 seFingerprint=\(generation.publicKeyFingerprint.prefix(16))")
   139	            probeFiles(trigger: "setup, after explicit protection")
   140	        } catch {
   141	            log("SETUP", "error", "\(error)")
   142	        }
   143	    }
   144	
   145	    private func createRollbackJournalDatabase() throws {
   146	        let db = try SpikeDatabase(path: SpikeFiles.rollbackDatabaseURL.path, create: true)
   147	        try db.exec("PRAGMA journal_mode=PERSIST;")
   148	        try db.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
   149	        try db.exec("INSERT INTO t(x) VALUES (randomblob(64));")
   150	    }
   151	
   152	    private func enrolDeviceKey(testKey: Data, number: Int) throws -> Generation {
   153	        let tag = "PasscodeProbe.se.gen\(number)"
   154	        let account = "wrap.gen\(number)"
   155	        let privateKey = try SpikeKeychain.createSecureEnclaveKey(tag: tag)
   156	        let fingerprint = try SpikeKeychain.publicKeyFingerprint(privateKey)
   157	        let wrapped = try SpikeKeychain.wrap(testKey, with: privateKey)
   158	        let status = SpikeKeychain.storeDeviceWrap(wrapped, account: account)
   159	        guard status == errSecSuccess else { throw SpikeError.keychain("SecItemAdd \(account)", status) }
   160	        return Generation(number: number, keyTag: tag, itemAccount: account,
   161	                          publicKeyFingerprint: fingerprint, createdAt: SpikeLog.timestamp())
   162	    }
   163	
   164	    // MARK: - Quick probe (no authentication prompt)
   165	
   166	    func quickProbe(trigger: String) {
   167	        log("P1-P2 [\(trigger)]", "info", passcodeStatus().detail)
   168	        if let manifest {
   169	            log("MANIFEST", "present", "setupOn=[\(manifest.setupDevice)] generations=\(manifest.generations.map(\.number))")
   170	            for generation in manifest.generations { probeGenerationWithoutAuth(generation) }
   171	        } else {
   172	            log("MANIFEST", "absent", "no setup recorded for this install")
   173	        }
   174	        probeNewKeyCreation()
   175	        probeFiles(trigger: trigger)
   176	    }
   177	
   178	    private func probeGenerationWithoutAuth(_ generation: Generation) {
   179	        let id = "gen\(generation.number)\(generation.number == 1 ? " (original)" : " (recreated)")"
   180	
   181	        let attributes = SpikeKeychain.readDeviceWrapAttributes(account: generation.itemAccount)
   182	        log("C1 Keychain item returned? \(id)",
   183	            attributes.status == errSecSuccess ? "RETURNED" : "NOT RETURNED",
   184	            "\(SpikeKeychain.describe(attributes.status)) accessible=\(attributes.accessible ?? "-")")
   185	
   186	        let (data, dataStatus) = SpikeKeychain.readDeviceWrap(account: generation.itemAccount)
   187	        log("C2 Keychain item data accessible? \(id)",
   188	            data != nil ? "YES" : "NO",
   189	            "\(SpikeKeychain.describe(dataStatus)) bytes=\(data?.count ?? 0)")
   190	
   191	        let (key, keyStatus) = SpikeKeychain.findPrivateKey(tag: generation.keyTag)
   192	        if let key {
   193	            let fingerprint = (try? SpikeKeychain.publicKeyFingerprint(key)) ?? "error"
   194	            let same = fingerprint == generation.publicKeyFingerprint
   195	            log("C3 SE key reference \(id)", same ? "ORIGINAL key returned" : "DIFFERENT key under same tag",
   196	                "fingerprint=\(fingerprint.prefix(16)) expected=\(generation.publicKeyFingerprint.prefix(16)); a returned reference does not prove the key is usable (see C4)")
   197	        } else {
   198	            log("C3 SE key reference \(id)", "NOT RETURNED", SpikeKeychain.describe(keyStatus))
   199	        }
   200	    }
   201	
   202	    private func probeNewKeyCreation() {
   203	        let tag = "PasscodeProbe.se.creatability"
   204	        SpikeKeychain.deleteKey(tag: tag)
   205	        do {
   206	            _ = try SpikeKeychain.createSecureEnclaveKey(tag: tag)
   207	            SpikeKeychain.deleteKey(tag: tag)
   208	            log("C5 new SE key can be generated?", "YES", "temporary key with the product ACL created and deleted")
   209	        } catch {
   210	            log("C5 new SE key can be generated?", "NO", "\(error)")
   211	        }
   212	    }
   213	
   214	    func probeFiles(trigger: String) {
   215	        let fm = FileManager.default
   216	        for url in SpikeFiles.expectedURLs where !fm.fileExists(atPath: url.path) {
   217	            log("B \(url.lastPathComponent) [\(trigger)]", "absent")
   218	        }
   219	        for url in SpikeFiles.allFiles() {
   220	            let name = SpikeFiles.displayName(url)
   221	            let protection = SpikeFiles.protection(of: url)
   222	            do {
   223	                let data = try Data(contentsOf: url)
   224	                log("B \(name) [\(trigger)]", "readable", "bytes=\(data.count) protection=\(protection)")
   225	            } catch {
   226	                let ns = error as NSError
   227	                log("B \(name) [\(trigger)]", "UNREADABLE", "\(ns.domain)#\(ns.code) protection=\(protection)")
   228	            }
   229	        }
   230	        guard fm.fileExists(atPath: SpikeFiles.wallet.database.path) else { return }
   231	        do {
   232	            let db = try SpikeDatabase(path: SpikeFiles.wallet.database.path, create: false)
   233	            let count = try db.recordCount()
   234	            log("P7 sqlite [\(trigger)]", "ok", "records=\(count)")
   235	        } catch {
   236	            log("P7 sqlite [\(trigger)]", "error", "\(error)")
   237	        }
   238	    }
   239	
   240	    // MARK: - Full probe: is each generation's private key usable?
   241	
   242	    func fullProbe() async {
   243	        guard let manifest else {
   244	            log("C4", "skipped", "no manifest")
   245	            return
   246	        }
   247	        let context = LAContext()
   248	        do {
   249	            _ = try await context.evaluatePolicy(.deviceOwnerAuthentication,
   250	                                                 localizedReason: "Unlock the PasscodeProbe test key")
   251	            log("C4 device authentication", "ok")
   252	        } catch {
   253	            let ns = error as NSError
   254	            log("C4 device authentication", "failed", "\(ns.domain)#\(ns.code)")
   255	            return
   256	        }
   257	        for generation in manifest.generations {
   258	            let step = "C4 private key usable? gen\(generation.number)\(generation.number == 1 ? " (original)" : " (recreated)")"
   259	            let (key, keyStatus) = SpikeKeychain.findPrivateKey(tag: generation.keyTag, context: context)
   260	            guard let key else {
   261	                log(step, "NO", "key reference not returned: \(SpikeKeychain.describe(keyStatus))")
   262	                continue
   263	            }
   264	            let (wrapped, itemStatus) = SpikeKeychain.readDeviceWrap(account: generation.itemAccount)
   265	            guard let wrapped else {
   266	                log(step, "UNKNOWN", "device wrap not accessible, nothing to decrypt: \(SpikeKeychain.describe(itemStatus))")
   267	                continue
   268	            }
   269	            do {
   270	                var testKey = try SpikeKeychain.unwrap(wrapped, with: key)
   271	                defer { testKey.resetBytes(in: 0..<testKey.count) }
   272	                let matches = SpikeCrypto.sha256Hex(testKey) == manifest.testKeyHashHex
   273	                let outcome = SpikeWallet.attemptRecovery(testKey: testKey, files: SpikeFiles.wallet)
   274	                log(step, "YES", "ECIES decrypt ok; keyMatchesSetup=\(matches); wallet check: \(outcome)")
   275	            } catch {
   276	                log(step, "NO", "\(error)")
   277	            }
   278	        }
   279	    }
   280	
   281	    // MARK: - S-5 Recovery from the phrase, then re-enrolment
   282	
   283	    func recover(phrase: String) {
   284	        guard let bip39 else {
   285	            log("R1", "skipped", "BIP-39 wordlist unavailable")
   286	            return
   287	        }
   288	        let outcome = SpikeWallet.attemptRecovery(phrase: phrase, bip39: bip39, files: SpikeFiles.wallet)
   289	        log("R1 wallet recoverable without original device key?", outcome.isRecovered ? "YES" : "NO", outcome.description)
   290	        guard outcome.isRecovered else {
   291	            log("R2 new device key generated?", "NOT ATTEMPTED", "recovery failed; nothing was changed")
   292	            return
   293	        }
   294	        let status = passcodeStatus()
   295	        guard status.hasPasscode else {
   296	            log("R2 new device key generated?", "NOT ATTEMPTED", "no device passcode; set one first. \(status.detail)")
   297	            return
   298	        }
   299	        do {
   300	            var testKey = try bip39.decode(phrase)
   301	            defer { testKey.resetBytes(in: 0..<testKey.count) }
   302	            if manifest == nil {
   303	                let identity = SpikeWallet.identity(of: SpikeFiles.wallet)
   304	                manifest = Manifest(setupAt: "unknown (rebuilt during recovery)", setupDevice: "unknown",
   305	                                    walletIDHex: identity?.walletID.hex ?? "-", rootIDHex: identity?.rootID.hex ?? "-",
   306	                                    testKeyHashHex: SpikeCrypto.sha256Hex(testKey), generations: [])
   307	            }
   308	            let next = (manifest?.generations.map(\.number).max() ?? 0) + 1
   309	            let generation = try enrolDeviceKey(testKey: testKey, number: next)
   310	            manifest?.generations.append(generation)
   311	            manifest?.save()
   312	            let original = manifest?.generations.first.map { String($0.publicKeyFingerprint.prefix(16)) } ?? "unknown"
   313	            log("R2 new device key generated?", "YES: RECREATED gen\(next) (this is NOT the original key)",
   314	                "new fingerprint=\(generation.publicKeyFingerprint.prefix(16)) original gen1 fingerprint=\(original)")
   315	        } catch {
   316	            log("R2 new device key generated?", "NO", "\(error)")
   317	        }
   318	    }
   319	
   320	    // MARK: - S-10 Negative recovery-integrity tests
   321	
   322	    func runNegativeTests(correctPhrase: String) {
   323	        guard let bip39 else {
   324	            log("S-10", "skipped", "BIP-39 wordlist unavailable")
   325	            return
   326	        }
   327	        let wallet = SpikeFiles.wallet
   328	        let control = SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: wallet)
   329	        guard control.isRecovered else {
   330	            log("S-10 positive control", "ABORTED", "the entered phrase does not open the wallet (\(control)); enter the correct phrase")
   331	            return
   332	        }
   333	        log("S-10 positive control", "ok", "the correct phrase opens the wallet")
   334	
   335	        let fingerprintBefore = SpikeWallet.fingerprint(wallet)
   336	        let generationsBefore = manifest?.generations.count ?? 0
   337	        var results: [Bool] = []
   338	
   339	        func expectFailure(_ name: String, _ outcome: RecoveryOutcome, stage: String) {
   340	            let ok = !outcome.isRecovered && outcome.failedStage == stage
   341	            results.append(ok)
   342	            log("S-10 \(name)", ok ? "FAILED SAFELY (expected)" : "UNEXPECTED", "expected failure at stage=\(stage); got: \(outcome)")
   343	        }
   344	
   345	        do {
   346	            SpikeFiles.deleteStaging()
   347	            try SpikeFiles.createDirectory(SpikeFiles.stagingDirectory)
   348	            let correctTokens = BIP39.tokens(correctPhrase)
   349	
   350	            // N1: a valid 24-word phrase that is not this wallet's.
   351	            let randomPhrase = try bip39.encode(try SpikeCrypto.randomBytes(32)).joined(separator: " ")
   352	            expectFailure("N1 valid but incorrect phrase",
   353	                          SpikeWallet.attemptRecovery(phrase: randomPhrase, bip39: bip39, files: wallet), stage: "root-id")
   354	
   355	            // N2: the phrase of another, real wallet (and vice versa).
   356	            var otherKey = try SpikeCrypto.randomBytes(32)
   357	            defer { otherKey.resetBytes(in: 0..<otherKey.count) }
   358	            try SpikeWallet.create(testKey: otherKey, walletID: try SpikeCrypto.randomBytes(16), files: SpikeFiles.otherWallet)
   359	            let otherPhrase = try bip39.encode(otherKey).joined(separator: " ")
   360	            let otherControl = SpikeWallet.attemptRecovery(phrase: otherPhrase, bip39: bip39, files: SpikeFiles.otherWallet)
   361	            log("S-10 N2 control", otherControl.isRecovered ? "ok" : "UNEXPECTED", "the other wallet opens with its own phrase: \(otherControl)")
   362	            expectFailure("N2 phrase of another wallet",
   363	                          SpikeWallet.attemptRecovery(phrase: otherPhrase, bip39: bip39, files: wallet), stage: "root-id")
   364	            expectFailure("N2b this phrase on the other wallet",
   365	                          SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.otherWallet), stage: "root-id")
   366	
   367	            // N3: one byte changed in the encrypted record (staging copy).
   368	            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
   369	            logStagingProtection("after copy, before explicit protection")
   370	            try SpikeFiles.applyCompleteProtection(to: SpikeFiles.files(in: SpikeFiles.stagingDirectory))
   371	            logStagingProtection("after explicit protection")
   372	            try SpikeWallet.tamperRecord(SpikeFiles.stagingWallet)
   373	            expectFailure("N3 one byte changed in encrypted record",
   374	                          SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "record-decrypt")
   375	
   376	            // N4: one byte changed in the wrapped DEK (fresh staging copy).
   377	            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
   378	            try SpikeWallet.tamperWrappedDEK(SpikeFiles.stagingWallet)
   379	            expectFailure("N4 one byte changed in wrapped DEK",
   380	                          SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "dek-unwrap")
   381	
   382	            // N5: unsupported recovery-scheme version (fresh staging copy).
   383	            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
   384	            try SpikeWallet.setRecoveryScheme(SpikeFiles.stagingWallet, to: 99)
   385	            expectFailure("N5 unsupported recovery scheme",
   386	                          SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "scheme")
   387	
   388	            // N6: typo that breaks the checksum (flip the lowest index bit of word 24 = a checksum bit).
   389	            if correctTokens.count == 24, let last = bip39.wordIndex(correctTokens[23]) {
   390	                var tokens = correctTokens
   391	                tokens[23] = bip39.words[last ^ 1]
   392	                expectFailure("N6 checksum typo",
   393	                              SpikeWallet.attemptRecovery(phrase: tokens.joined(separator: " "), bip39: bip39, files: wallet), stage: "phrase")
   394	            }
   395	
   396	            // N7: a word that is not in the BIP-39 list.
   397	            if correctTokens.count == 24 {
   398	                var tokens = correctTokens
   399	                tokens[4] = "notaword"
   400	                expectFailure("N7 unknown word",
   401	                              SpikeWallet.attemptRecovery(phrase: tokens.joined(separator: " "), bip39: bip39, files: wallet), stage: "phrase")
   402	            }
   403	        } catch {
   404	            log("S-10", "error", "\(error)")
   405	        }
   406	
   407	        logStagingProtection("before cleanup")
   408	        SpikeFiles.deleteStaging()
   409	
   410	        let unchanged = SpikeWallet.fingerprint(wallet) == fingerprintBefore
   411	        let noKeyCreated = (manifest?.generations.count ?? 0) == generationsBefore
   412	        let passed = results.filter { $0 }.count
   413	        let allSafe = passed == results.count && !results.isEmpty && unchanged && noKeyCreated
   414	        log("S-10 summary", allSafe ? "ALL FAILED SAFELY" : "CHECK THE LINES ABOVE",
   415	            "\(passed)/\(results.count) failed at the expected stage; nothing reported as recovered=\(passed == results.count); wallet files unchanged=\(unchanged); no device key created=\(noKeyCreated)")
   416	    }
   417	
   418	    private func logStagingProtection(_ when: String) {
   419	        for url in SpikeFiles.files(in: SpikeFiles.stagingDirectory) {
   420	            log("B staging \(url.lastPathComponent) [\(when)]", "info", "protection=\(SpikeFiles.protection(of: url))")
   421	        }
   422	    }
   423	
   424	    // MARK: - S-9 Delayed probe while locked
   425	
   426	    func delayedProbe(seconds: UInt64 = 10) {
   427	        log("P9 delayed", "scheduled", "lock the device now; probe runs in \(seconds) s")
   428	        let box = BackgroundTaskBox()
   429	        box.id = UIApplication.shared.beginBackgroundTask(withName: "PasscodeProbe.delayed") {
   430	            box.end()
   431	        }
   432	        Task { @MainActor in
   433	            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
   434	            self.log("P9 delayed", "running", "protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)")
   435	            self.probeFiles(trigger: "delayed")
   436	            box.end()
   437	        }
   438	    }
   439	
   440	    // MARK: - Reset
   441	
   442	    func reset() {
   443	        var tags = manifest?.generations.map(\.keyTag) ?? []
   444	        tags += (1...20).map { "PasscodeProbe.se.gen\($0)" }
   445	        tags.append("PasscodeProbe.se.creatability")
   446	        SpikeKeychain.deleteAll(keyTags: tags)
   447	        SpikeFiles.deleteAll()
   448	        Manifest.clear()
   449	        manifest = nil
   450	        revealedPhrase = nil
   451	        log("RESET", "ok", "SE keys, Keychain items, files and manifest deleted; log kept")
   452	    }
   453	}
   454	
   455	/// Holds a background-task identifier; main-actor isolated, so it is safe to
   456	/// share between the expiration handler and the delayed task.
   457	@MainActor
   458	final class BackgroundTaskBox {
   459	    var id: UIBackgroundTaskIdentifier = .invalid
   460	
   461	    func end() {
   462	        guard id != .invalid else { return }
   463	        UIApplication.shared.endBackgroundTask(id)
   464	        id = .invalid
   465	    }
   466	}
```

## PasscodeProbe/ContentView.swift

SHA-256 `649f1c8166035ae046bfcc5403f16b673b2d0bb7f4046e98c9dfc64a80c41346` · 172 lines

```swift
     1	// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
     2	
     3	import SwiftUI
     4	
     5	struct ContentView: View {
     6	    var model: ProbeModel
     7	    @State private var showRecover = false
     8	    @State private var showNegative = false
     9	    @State private var phraseInput = ""
    10	    @State private var confirmReset = false
    11	
    12	    private var revealBinding: Binding<Bool> {
    13	        Binding(
    14	            get: { model.revealedPhrase != nil },
    15	            set: { if !$0 { model.revealedPhrase = nil } })
    16	    }
    17	
    18	    var body: some View {
    19	        NavigationStack {
    20	            List {
    21	                Section("Status") {
    22	                    if let manifest = model.manifest {
    23	                        LabeledContent("Set up", value: manifest.setupAt)
    24	                        LabeledContent("On device", value: manifest.setupDevice)
    25	                        LabeledContent("Key generations",
    26	                                       value: manifest.generations.map { "gen\($0.number)" }.joined(separator: ", "))
    27	                    } else {
    28	                        Text("Not set up on this install")
    29	                    }
    30	                    if !model.phraseFeaturesAvailable {
    31	                        Text("BIP-39 wordlist failed verification: Setup, Recover and S-10 are disabled. See the BIP39 log line.")
    32	                            .font(.footnote)
    33	                            .foregroundStyle(.red)
    34	                    }
    35	                    Text("TEST DATA ONLY. Never enter a real recovery phrase, real information or passwords.")
    36	                        .font(.footnote)
    37	                        .foregroundStyle(.secondary)
    38	                }
    39	
    40	                Section("Actions") {
    41	                    Button("Setup (test wallet, 24-word test phrase, SE key)") { model.setup() }
    42	                        .disabled(!model.phraseFeaturesAvailable)
    43	                    Button("Quick probe (no Face ID)") { model.quickProbe(trigger: "manual") }
    44	                    Button("Full probe (asks Face ID / passcode)") {
    45	                        Task { await model.fullProbe() }
    46	                    }
    47	                    Button("Recover with test phrase…") { showRecover = true }
    48	                        .disabled(!model.phraseFeaturesAvailable)
    49	                    Button("S-10 negative recovery tests…") { showNegative = true }
    50	                        .disabled(!model.phraseFeaturesAvailable)
    51	                    Button("Delayed probe in 10 s (lock the device)") { model.delayedProbe() }
    52	                    ShareLink("Export log", item: model.exportText)
    53	                    Button("Clear log") { model.clearLog() }
    54	                    Button("Reset everything", role: .destructive) { confirmReset = true }
    55	                }
    56	
    57	                Section("Log (newest first)") {
    58	                    ForEach(Array(model.lines.reversed().enumerated()), id: \.offset) { _, line in
    59	                        Text(line)
    60	                            .font(.system(.caption2, design: .monospaced))
    61	                            .textSelection(.enabled)
    62	                    }
    63	                }
    64	            }
    65	            .navigationTitle("PasscodeProbe")
    66	            .sheet(isPresented: revealBinding) {
    67	                RevealPhraseView(words: model.revealedPhrase ?? []) {
    68	                    model.revealedPhrase = nil
    69	                }
    70	            }
    71	            .sheet(isPresented: $showRecover) {
    72	                PhraseEntryView(
    73	                    title: "Recover",
    74	                    explanation: "Recovery first opens the wallet with this phrase alone, without any device key. Only if that succeeds and a passcode is set does it create a NEW Secure Enclave key. A new key is never the original one.",
    75	                    actionTitle: "Recover",
    76	                    input: $phraseInput,
    77	                    onAction: {
    78	                        model.recover(phrase: phraseInput)
    79	                        phraseInput = ""
    80	                        showRecover = false
    81	                    },
    82	                    onCancel: {
    83	                        phraseInput = ""
    84	                        showRecover = false
    85	                    })
    86	            }
    87	            .sheet(isPresented: $showNegative) {
    88	                PhraseEntryView(
    89	                    title: "S-10 negative tests",
    90	                    explanation: "Enter the CORRECT test phrase. It is used as a positive control and to prove that tampered copies fail. The tests run on temporary copies; the wallet under test is never modified.",
    91	                    actionTitle: "Run",
    92	                    input: $phraseInput,
    93	                    onAction: {
    94	                        model.runNegativeTests(correctPhrase: phraseInput)
    95	                        phraseInput = ""
    96	                        showNegative = false
    97	                    },
    98	                    onCancel: {
    99	                        phraseInput = ""
   100	                        showNegative = false
   101	                    })
   102	            }
   103	            .confirmationDialog("Delete all test keys, Keychain items and files?",
   104	                                isPresented: $confirmReset, titleVisibility: .visible) {
   105	                Button("Reset", role: .destructive) { model.reset() }
   106	            }
   107	        }
   108	    }
   109	}
   110	
   111	/// Shows the 24-word TEST phrase once so the tester can write it on paper.
   112	/// Not selectable or copyable; not stored anywhere.
   113	struct RevealPhraseView: View {
   114	    let words: [String]
   115	    let onDone: () -> Void
   116	
   117	    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]
   118	
   119	    var body: some View {
   120	        NavigationStack {
   121	            VStack(alignment: .leading, spacing: 16) {
   122	                Text("Write these 24 TEST words on paper. They are shown once, are not stored, and are needed for S-5, S-7, S-8 and S-10.")
   123	                LazyVGrid(columns: columns, alignment: .leading, spacing: 8) {
   124	                    ForEach(Array(words.enumerated()), id: \.offset) { index, word in
   125	                        Text("\(index + 1). \(word)")
   126	                            .font(.system(.body, design: .monospaced))
   127	                    }
   128	                }
   129	                Text("Test data only. Never use this phrase for anything else.")
   130	                    .font(.footnote)
   131	                    .foregroundStyle(.secondary)
   132	                Spacer()
   133	                Button("I have written it down", action: onDone)
   134	                    .buttonStyle(.borderedProminent)
   135	            }
   136	            .padding()
   137	            .navigationTitle("Test phrase")
   138	        }
   139	        .interactiveDismissDisabled()
   140	    }
   141	}
   142	
   143	struct PhraseEntryView: View {
   144	    let title: String
   145	    let explanation: String
   146	    let actionTitle: String
   147	    @Binding var input: String
   148	    let onAction: () -> Void
   149	    let onCancel: () -> Void
   150	
   151	    var body: some View {
   152	        NavigationStack {
   153	            Form {
   154	                Section("24 words, separated by spaces") {
   155	                    TextField("word1 word2 …", text: $input, axis: .vertical)
   156	                        .font(.system(.body, design: .monospaced))
   157	                        .textInputAutocapitalization(.never)
   158	                        .autocorrectionDisabled(true)
   159	                        .keyboardType(.asciiCapable)
   160	                }
   161	                Section {
   162	                    Text(explanation).font(.footnote)
   163	                }
   164	            }
   165	            .navigationTitle(title)
   166	            .toolbar {
   167	                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: onCancel) }
   168	                ToolbarItem(placement: .confirmationAction) { Button(actionTitle, action: onAction) }
   169	            }
   170	        }
   171	    }
   172	}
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

SHA-256 `1ec0f4112e1aa4342f06ac798a2c463ee2579b8b8005a0cee28ae94fbaf200d9` · 278 lines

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
    19			0B0000000000000000000010 /* bip39-english.txt in Resources */ = {isa = PBXBuildFile; fileRef = 0C0000000000000000000010 /* bip39-english.txt */; };
    20	/* End PBXBuildFile section */
    21	
    22	/* Begin PBXFileReference section */
    23			0C0000000000000000000001 /* PasscodeProbeApp.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = PasscodeProbeApp.swift; sourceTree = "<group>"; };
    24			0C0000000000000000000002 /* ContentView.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ContentView.swift; sourceTree = "<group>"; };
    25			0C0000000000000000000003 /* ProbeModel.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = ProbeModel.swift; sourceTree = "<group>"; };
    26			0C0000000000000000000004 /* SpikeCrypto.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeCrypto.swift; sourceTree = "<group>"; };
    27			0C0000000000000000000005 /* SpikeKeychain.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeKeychain.swift; sourceTree = "<group>"; };
    28			0C0000000000000000000006 /* SpikeDatabase.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeDatabase.swift; sourceTree = "<group>"; };
    29			0C0000000000000000000007 /* SpikeSupport.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeSupport.swift; sourceTree = "<group>"; };
    30			0C0000000000000000000008 /* SpikeBIP39.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeBIP39.swift; sourceTree = "<group>"; };
    31			0C0000000000000000000009 /* SpikeWallet.swift */ = {isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = SpikeWallet.swift; sourceTree = "<group>"; };
    32			0C0000000000000000000010 /* bip39-english.txt */ = {isa = PBXFileReference; lastKnownFileType = text; path = "bip39-english.txt"; sourceTree = "<group>"; };
    33			0C0000000000000000000020 /* PasscodeProbe.app */ = {isa = PBXFileReference; explicitFileType = wrapper.application; includeInIndex = 0; path = PasscodeProbe.app; sourceTree = BUILT_PRODUCTS_DIR; };
    34	/* End PBXFileReference section */
    35	
    36	/* Begin PBXFrameworksBuildPhase section */
    37			0D0000000000000000000001 /* Frameworks */ = {
    38				isa = PBXFrameworksBuildPhase;
    39				buildActionMask = 2147483647;
    40				files = (
    41				);
    42				runOnlyForDeploymentPostprocessing = 0;
    43			};
    44	/* End PBXFrameworksBuildPhase section */
    45	
    46	/* Begin PBXGroup section */
    47			0E0000000000000000000001 = {
    48				isa = PBXGroup;
    49				children = (
    50					0E0000000000000000000002 /* PasscodeProbe */,
    51					0E0000000000000000000003 /* Products */,
    52				);
    53				sourceTree = "<group>";
    54			};
    55			0E0000000000000000000002 /* PasscodeProbe */ = {
    56				isa = PBXGroup;
    57				children = (
    58					0C0000000000000000000001 /* PasscodeProbeApp.swift */,
    59					0C0000000000000000000002 /* ContentView.swift */,
    60					0C0000000000000000000003 /* ProbeModel.swift */,
    61					0C0000000000000000000004 /* SpikeCrypto.swift */,
    62					0C0000000000000000000005 /* SpikeKeychain.swift */,
    63					0C0000000000000000000006 /* SpikeDatabase.swift */,
    64					0C0000000000000000000007 /* SpikeSupport.swift */,
    65					0C0000000000000000000008 /* SpikeBIP39.swift */,
    66					0C0000000000000000000009 /* SpikeWallet.swift */,
    67					0C0000000000000000000010 /* bip39-english.txt */,
    68				);
    69				path = PasscodeProbe;
    70				sourceTree = "<group>";
    71			};
    72			0E0000000000000000000003 /* Products */ = {
    73				isa = PBXGroup;
    74				children = (
    75					0C0000000000000000000020 /* PasscodeProbe.app */,
    76				);
    77				name = Products;
    78				sourceTree = "<group>";
    79			};
    80	/* End PBXGroup section */
    81	
    82	/* Begin PBXNativeTarget section */
    83			0F0000000000000000000001 /* PasscodeProbe */ = {
    84				isa = PBXNativeTarget;
    85				buildConfigurationList = 1A0000000000000000000002 /* Build configuration list for PBXNativeTarget "PasscodeProbe" */;
    86				buildPhases = (
    87					0D0000000000000000000002 /* Sources */,
    88					0D0000000000000000000001 /* Frameworks */,
    89					0D0000000000000000000003 /* Resources */,
    90				);
    91				buildRules = (
    92				);
    93				dependencies = (
    94				);
    95				name = PasscodeProbe;
    96				productName = PasscodeProbe;
    97				productReference = 0C0000000000000000000020 /* PasscodeProbe.app */;
    98				productType = "com.apple.product-type.application";
    99			};
   100	/* End PBXNativeTarget section */
   101	
   102	/* Begin PBXProject section */
   103			0A0000000000000000000001 /* Project object */ = {
   104				isa = PBXProject;
   105				attributes = {
   106					BuildIndependentTargetsInParallel = 1;
   107					LastSwiftUpdateCheck = 1600;
   108					LastUpgradeCheck = 1600;
   109					TargetAttributes = {
   110						0F0000000000000000000001 = {
   111							CreatedOnToolsVersion = 16.0;
   112						};
   113					};
   114				};
   115				buildConfigurationList = 1A0000000000000000000001 /* Build configuration list for PBXProject "PasscodeProbe" */;
   116				compatibilityVersion = "Xcode 14.0";
   117				developmentRegion = en;
   118				hasScannedForEncodings = 0;
   119				knownRegions = (
   120					en,
   121					Base,
   122				);
   123				mainGroup = 0E0000000000000000000001;
   124				productRefGroup = 0E0000000000000000000003 /* Products */;
   125				projectDirPath = "";
   126				projectRoot = "";
   127				targets = (
   128					0F0000000000000000000001 /* PasscodeProbe */,
   129				);
   130			};
   131	/* End PBXProject section */
   132	
   133	/* Begin PBXResourcesBuildPhase section */
   134			0D0000000000000000000003 /* Resources */ = {
   135				isa = PBXResourcesBuildPhase;
   136				buildActionMask = 2147483647;
   137				files = (
   138					0B0000000000000000000010 /* bip39-english.txt in Resources */,
   139				);
   140				runOnlyForDeploymentPostprocessing = 0;
   141			};
   142	/* End PBXResourcesBuildPhase section */
   143	
   144	/* Begin PBXSourcesBuildPhase section */
   145			0D0000000000000000000002 /* Sources */ = {
   146				isa = PBXSourcesBuildPhase;
   147				buildActionMask = 2147483647;
   148				files = (
   149					0B0000000000000000000001 /* PasscodeProbeApp.swift in Sources */,
   150					0B0000000000000000000002 /* ContentView.swift in Sources */,
   151					0B0000000000000000000003 /* ProbeModel.swift in Sources */,
   152					0B0000000000000000000004 /* SpikeCrypto.swift in Sources */,
   153					0B0000000000000000000005 /* SpikeKeychain.swift in Sources */,
   154					0B0000000000000000000006 /* SpikeDatabase.swift in Sources */,
   155					0B0000000000000000000007 /* SpikeSupport.swift in Sources */,
   156					0B0000000000000000000008 /* SpikeBIP39.swift in Sources */,
   157					0B0000000000000000000009 /* SpikeWallet.swift in Sources */,
   158				);
   159				runOnlyForDeploymentPostprocessing = 0;
   160			};
   161	/* End PBXSourcesBuildPhase section */
   162	
   163	/* Begin XCBuildConfiguration section */
   164			1B0000000000000000000001 /* Debug */ = {
   165				isa = XCBuildConfiguration;
   166				buildSettings = {
   167					ALWAYS_SEARCH_USER_PATHS = NO;
   168					CLANG_ENABLE_MODULES = YES;
   169					CLANG_ENABLE_OBJC_ARC = YES;
   170					COPY_PHASE_STRIP = NO;
   171					DEBUG_INFORMATION_FORMAT = dwarf;
   172					ENABLE_STRICT_OBJC_MSGSEND = YES;
   173					ENABLE_TESTABILITY = YES;
   174					GCC_OPTIMIZATION_LEVEL = 0;
   175					IPHONEOS_DEPLOYMENT_TARGET = 18.0;
   176					ONLY_ACTIVE_ARCH = YES;
   177					SDKROOT = iphoneos;
   178					SWIFT_ACTIVE_COMPILATION_CONDITIONS = "DEBUG $(inherited)";
   179					SWIFT_OPTIMIZATION_LEVEL = "-Onone";
   180				};
   181				name = Debug;
   182			};
   183			1B0000000000000000000002 /* Release */ = {
   184				isa = XCBuildConfiguration;
   185				buildSettings = {
   186					ALWAYS_SEARCH_USER_PATHS = NO;
   187					CLANG_ENABLE_MODULES = YES;
   188					CLANG_ENABLE_OBJC_ARC = YES;
   189					COPY_PHASE_STRIP = NO;
   190					DEBUG_INFORMATION_FORMAT = "dwarf-with-dsym";
   191					ENABLE_NS_ASSERTIONS = NO;
   192					ENABLE_STRICT_OBJC_MSGSEND = YES;
   193					IPHONEOS_DEPLOYMENT_TARGET = 18.0;
   194					SDKROOT = iphoneos;
   195					SWIFT_COMPILATION_MODE = wholemodule;
   196					VALIDATE_PRODUCT = YES;
   197				};
   198				name = Release;
   199			};
   200			1B0000000000000000000003 /* Debug */ = {
   201				isa = XCBuildConfiguration;
   202				buildSettings = {
   203					CODE_SIGN_STYLE = Automatic;
   204					CURRENT_PROJECT_VERSION = 1;
   205					DEVELOPMENT_TEAM = "";
   206					GENERATE_INFOPLIST_FILE = YES;
   207					INFOPLIST_KEY_CFBundleDisplayName = PasscodeProbe;
   208					INFOPLIST_KEY_NSFaceIDUsageDescription = "PasscodeProbe uses Face ID to unlock a test key in the Secure Enclave.";
   209					INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
   210					INFOPLIST_KEY_UILaunchScreen_Generation = YES;
   211					INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
   212					LD_RUNPATH_SEARCH_PATHS = (
   213						"$(inherited)",
   214						"@executable_path/Frameworks",
   215					);
   216					MARKETING_VERSION = 1.0;
   217					PRODUCT_BUNDLE_IDENTIFIER = dev.spike.passcodeprobe;
   218					PRODUCT_NAME = "$(TARGET_NAME)";
   219					SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
   220					SUPPORTS_MACCATALYST = NO;
   221					SWIFT_EMIT_LOC_STRINGS = NO;
   222					SWIFT_VERSION = 5.0;
   223					TARGETED_DEVICE_FAMILY = 1;
   224				};
   225				name = Debug;
   226			};
   227			1B0000000000000000000004 /* Release */ = {
   228				isa = XCBuildConfiguration;
   229				buildSettings = {
   230					CODE_SIGN_STYLE = Automatic;
   231					CURRENT_PROJECT_VERSION = 1;
   232					DEVELOPMENT_TEAM = "";
   233					GENERATE_INFOPLIST_FILE = YES;
   234					INFOPLIST_KEY_CFBundleDisplayName = PasscodeProbe;
   235					INFOPLIST_KEY_NSFaceIDUsageDescription = "PasscodeProbe uses Face ID to unlock a test key in the Secure Enclave.";
   236					INFOPLIST_KEY_UIApplicationSceneManifest_Generation = YES;
   237					INFOPLIST_KEY_UILaunchScreen_Generation = YES;
   238					INFOPLIST_KEY_UISupportedInterfaceOrientations = UIInterfaceOrientationPortrait;
   239					LD_RUNPATH_SEARCH_PATHS = (
   240						"$(inherited)",
   241						"@executable_path/Frameworks",
   242					);
   243					MARKETING_VERSION = 1.0;
   244					PRODUCT_BUNDLE_IDENTIFIER = dev.spike.passcodeprobe;
   245					PRODUCT_NAME = "$(TARGET_NAME)";
   246					SUPPORTED_PLATFORMS = "iphoneos iphonesimulator";
   247					SUPPORTS_MACCATALYST = NO;
   248					SWIFT_EMIT_LOC_STRINGS = NO;
   249					SWIFT_VERSION = 5.0;
   250					TARGETED_DEVICE_FAMILY = 1;
   251				};
   252				name = Release;
   253			};
   254	/* End XCBuildConfiguration section */
   255	
   256	/* Begin XCConfigurationList section */
   257			1A0000000000000000000001 /* Build configuration list for PBXProject "PasscodeProbe" */ = {
   258				isa = XCConfigurationList;
   259				buildConfigurations = (
   260					1B0000000000000000000001 /* Debug */,
   261					1B0000000000000000000002 /* Release */,
   262				);
   263				defaultConfigurationIsVisible = 0;
   264				defaultConfigurationName = Release;
   265			};
   266			1A0000000000000000000002 /* Build configuration list for PBXNativeTarget "PasscodeProbe" */ = {
   267				isa = XCConfigurationList;
   268				buildConfigurations = (
   269					1B0000000000000000000003 /* Debug */,
   270					1B0000000000000000000004 /* Release */,
   271				);
   272				defaultConfigurationIsVisible = 0;
   273				defaultConfigurationName = Release;
   274			};
   275	/* End XCConfigurationList section */
   276		};
   277		rootObject = 0A0000000000000000000001 /* Project object */;
   278	}
```

## README.md

SHA-256 `e30afdb5f885ba88486bd02cdf12c23a6db808b985e602cff6026ab5d8211929` (rendered as plain text)

````text
# PasscodeProbe: SPIKE-01 test app (revision 2)

A throwaway iPhone app that checks the platform assumptions behind ADR-008 (the Card Wallet recovery model) on real devices. Protocol and decision mapping: [`docs/spikes/SPIKE-01-passcode-removal.md`](../../docs/spikes/SPIKE-01-passcode-removal.md). Record results in [`RESULTS_TEMPLATE.md`](RESULTS_TEMPLATE.md).

> **Status: source written on Windows, never compiled.**
> - Checks so far are structural only: Xcode project references resolve, and brackets balance.
> - The bundled BIP-39 wordlist and its four test vectors were verified with a Node.js script on Windows. The Swift BIP-39 code itself has not run.
> - No test has passed. A test counts as passed only when a filled-in results file shows the observed device log.

## Approval status (owner, 2026-11-07)

| Item | Decision |
|---|---|
| SPIKE-01 architecture | Approved |
| Source generation | Approved |
| Mac compilation | Pending |
| Physical-device testing | Pending |
| Recovery architecture (ADR-008) | Approved, subject to platform validation |
| Production crypto implementation | **Not approved** |

## Isolation boundaries

- Standalone SwiftUI app. Bundle ID `dev.spike.passcodeprobe`, not related to Card Wallet.
- No Card Wallet code and no third-party code. Only Apple frameworks (SwiftUI, Security, LocalAuthentication, CryptoKit, system SQLite) plus one data file: the official BIP-39 English wordlist.
- **Test data only**:
  - a random 256-bit test root key (WRK) and its real **24-word BIP-39 test phrase**;
  - a random test data key;
  - one encrypted test record and one 4 KiB encrypted test file.

  Never enter a real recovery phrase or real information.
- **Same protection settings as the product, never weakened:**
  - Database: `NSFileProtectionComplete` through the SQLite open flag, then set again explicitly. The same applies to the WAL, SHM and journal files, the rollback-mode database and the staging copies.
  - Secure Enclave key: `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` + `[.privateKeyUsage, .userPresence]`.
  - Device wrap: an ECIES ciphertext in a `WhenPasscodeSetThisDeviceOnly` Keychain item. **No other copy of the test root key or phrase is stored.** The phrase is shown once at Setup; write it on paper.
- **What the log contains:** result codes, OSStatus/NSError codes, SHA-256 fingerprints and non-secret IDs. It never holds key bytes, words of the phrase, or plaintext. For a mistyped word, only its position is logged. The log and a non-secret manifest live in `UserDefaults`, so they survive relaunch and restore.

## What revision 2 changed (owner review A–D and the negative test)

| Owner item | Change |
|---|---|
| **A. Real key hierarchy** | Recovery input is now the **24-word BIP-39 phrase**: 24 words → 256-bit WRK → HKDF(salt = walletID) → KEK → AES-GCM unwrap of the DEK → decrypt record and file. It is checked against the official wordlist (SHA-256 `2f5eed53…dbda`) and 4 official 256-bit vectors at launch. Recovery is read-only and never touches the Secure Enclave or the Keychain. The recovery scheme (`1`) is stored in the database and checked first |
| **B. Every SQLite file** | Each file is checked separately: main DB, `-wal`, `-shm` (kept with persistent WAL), `-journal`, a second DB in rollback-journal mode (`journal_mode=PERSIST`) and its `-journal`, the encrypted file, the S-10 staging copies (before and after explicit protection), and every file found in `tmp/` and `Caches/`. Missing expected files are reported as `absent`. Protection is logged both before and after the explicit set, so the effect of the SQLite flag alone is visible. `temp_store=MEMORY` on every connection |
| **C. Keychain / SE recorded separately** | C1 item returned? · C2 item data accessible? · C3 SE key reference ORIGINAL/DIFFERENT/not returned · C4 private key usable (gen1 = original) · C5 can a new SE key be generated? · R1 wallet recoverable without the original device key? · R2 new device key generated (always labelled **RECREATED, not the original**). "Not returned" is logged as "deleted **or** not visible; not proof of deletion" |
| **D. Restore cases** | S-7 and S-8 are separate cases with their own backup records in the template. An inconclusive development-build restore is recorded as **Inconclusive**, never as passed or failed |
| **Negative test** | New case **S-10** (below): 7 failure checks plus positive controls, run on temporary copies; the wallet under test is fingerprinted before and after |

## Requirements

| Item | Requirement | Record the exact value |
|---|---|---|
| Mac | macOS supported by the Xcode below | macOS version + build |
| Xcode | **26.0 or later** (iOS 26 SDK; ARCHITECTURE F-01). The spike is never uploaded | Xcode version + build (Xcode → About) |
| Deployment target | iOS 18.0 (set in the project) | — |
| iPhone A | Ideally an A12 device (XS / XR) on **iOS 18.x**, otherwise any iPhone on iOS 18.x | Model, model identifier (LAUNCH log line), iOS version + build |
| iPhone B | A recent iPhone on **iOS 26 or 27** | Same |
| Apple ID | A free personal team works for S-1…S-6, S-9, S-10 (profiles expire after 7 days). S-7/S-8 may need TestFlight (paid); see the caveat | Team type |
| Data | **Both phones must hold no data you need**: S-2 turns the passcode off, and S-7/S-8 erase and restore | — |
| Simulator | **Not valid** for any case (no Secure Enclave) | — |

## Build

1. Copy `Spikes/PasscodeProbe/` to the Mac (or unzip `PasscodeProbe-rev2.zip`). Verify the files with `shasum -a 256 -c PasscodeProbe-rev2.SHA256SUMS`, run from inside the folder.
2. Open `PasscodeProbe.xcodeproj`. Target **PasscodeProbe** → *Signing & Capabilities* → choose your **Team**. If the bundle ID is taken, use another one **not** containing "cardwallet" and record it.
3. On each iPhone, turn on *Settings → Privacy & Security → Developer Mode*.
4. Choose the iPhone as the destination and press **Run**. Trust the developer certificate if asked.
5. **If the build fails:**
   - Fix only compile errors.
   - **Do not** change protection classes, access-control flags, the ECIES algorithm, the HKDF labels, the "no other copy of the key" rule, or `bip39-english.txt`.
   - Never weaken a setting to make something compile or work.
   - List every change in the results file ("Build fixes").
6. On first launch the log must show `BIP39 | ok | wordlist SHA-256 verified; 4/4 official 256-bit vectors pass`. If it doesn't, stop: the phrase tests are invalid.

## App controls

| Button | Does | Log codes |
|---|---|---|
| Setup | Requires a passcode. Creates the test wallet (recovery scheme 1, WAL), a rollback-mode database and Secure Enclave key generation 1. Logs file protection before and after the explicit set. Shows the **24-word test phrase once**: write it down | `SETUP`, `B`, `P7` |
| Quick probe | No prompt. Logs passcode/biometrics/protected-data status, C1, C2, C3 for every generation, C5, every file's protection and readability, and SQLite access | `P1-P2`, `C1`–`C3`, `C5`, `B`, `P7` |
| Full probe | Asks Face ID / passcode. C4 for every generation: ECIES decrypt with that key, compare with the Setup key, open the wallet | `C4` |
| Recover with test phrase… | R1: opens the wallet from the phrase alone (no device key). R2: only if R1 succeeded and a passcode exists, creates a **new** SE key generation | `R1`, `R2` |
| S-10 negative recovery tests… | Asks for the **correct** phrase (positive control), then runs N1–N7 on temporary copies | `S-10` |
| Delayed probe in 10 s | Lock the phone right after tapping | `P9`, `B`, `P7` |
| Export log | Share sheet with the full log (AirDrop to the Mac) | — |
| Reset everything | Deletes SE keys, Keychain items, files and manifest. Keeps the log | `RESET` |

## Test procedure

Run on **each** phone unless stated, and **export the log after every case**. Expectations come from Apple's documentation (ARCHITECTURE F-22, F-23) or are marked *unknown* (F-24). A result that differs from the expectation is a finding to record, not something to explain away.

| Case | Steps | Expected |
|---|---|---|
| **S-1 Baseline** | Fresh install → check the BIP39 line → Setup (write the 24 words) → Quick probe → Full probe → Delayed probe, lock immediately, wait 15 s, unlock | C1 RETURNED `accessible=akpu`; C2 YES; C3 ORIGINAL; C4 gen1 YES, `keyMatchesSetup=true`, wallet check recovered; C5 YES; B: every existing file `protection=NSFileProtectionComplete` (record which files the SQLite flag alone protected); P9: files `UNREADABLE`, `protectedDataAvailable=false` |
| **S-2 Database after passcode removal** | After S-1: turn the passcode off (turn off Stolen Device Protection first if iOS requires it) → force-quit → open → Quick probe | **Unknown (F-24a).** Record every B line (main DB, -wal, -shm, -journal, rollback DB, file) and P7 |
| **S-3 Keychain after passcode removal** | Same run: C1 and C2 lines | F-22: not accessible. Record C1 and C2 **separately**; "NOT RETURNED" is not proof of deletion |
| **S-4 SE key after removal, then a new passcode** | Same run: C3, C5. Set a **new** passcode → force-quit → open → Quick probe → Full probe | gen1 C4 = NO both before and after the new passcode; C5 NO without a passcode, YES after. If gen1 C4 is ever YES after removal, that is a major finding |
| **S-5 Recovery without the original device key** | With the new passcode: Recover with test phrase → force-quit → open → Quick probe → Full probe | If S-2 was readable: R1 YES, then R2 `RECREATED gen2` with a fingerprint different from gen1; after relaunch C4 gen2 YES, gen1 NO. If S-2 was unreadable: R1 NO (database-open/read), R2 NOT ATTEMPTED |
| **S-6 Face ID enrolment change** | Reset → Setup → *Reset Face ID* and enrol again → Full probe | C4 gen1 YES (`.userPresence` survives biometric changes) |
| **S-7 Encrypted backup → another phone** | Phone A: Reset → Setup (write the new phrase) → Quick probe. Back up A (Finder with *Encrypt local backup* on; separately iCloud if available). Phone B: erase → restore from that backup → reinstall the app (caveat) → open → Quick probe → Full probe → Recover → Full probe | C1–C4: no usable device-bound material on B (F-22/F-23). B lines: **unknown (F-24b)**. R1 YES only if the files are restored and readable |
| **S-8 Same phone, erase and restore** | Phone A: *Erase All Content and Settings* → restore from the S-7 **Finder** backup → reinstall the app (caveat) → same probes as S-7 | Same as S-7. Record separately from S-7 |
| **S-9 Locked during probe** | Delayed probe → lock within 5 s → wait 15 s → unlock → read the log | P9: files `UNREADABLE`, `protectedDataAvailable=false`, no crash |
| **S-10 Negative recovery integrity** | After S-1 (or S-5) on each phone: S-10 negative recovery tests → enter the correct phrase → Run | Positive control ok, N2 control ok. Then each of N1–N7 is `FAILED SAFELY (expected)` at its stage: N1 root-id, N2 root-id, N2b root-id, N3 record-decrypt, N4 dek-unwrap, N5 scheme, N6 phrase, N7 phrase. Summary `ALL FAILED SAFELY`, `wallet files unchanged=true`, `no device key created=true` |

### What S-10 covers

| Check | How |
|---|---|
| N1 valid but incorrect 24-word phrase | Random 256-bit key encoded as a valid phrase |
| N2 / N2b phrase of another wallet | A second complete wallet is created in staging; its phrase is tried on this wallet and this phrase on it. Its own phrase must open it (control) |
| N3 one byte of the encrypted database changed | Staging copy; one byte flipped inside the record ciphertext |
| N4 one byte of a wrapped DEK changed | Fresh staging copy; one byte flipped inside the wrapped DEK |
| N5 unsupported recovery scheme | Fresh staging copy; `recovery_scheme` = 99; must be rejected **before** any key derivation |
| N6 checksum typo | Lowest bit of the last word's index flipped (a checksum bit) |
| N7 unknown word | Word 5 replaced with a non-list word |
| No modification / no partial success | Recovery opens databases read-only. The wallet's data-bearing files are fingerprinted (SHA-256) before and after. No outcome may be "recovered" and no device key may be created. Staging is deleted afterwards |

Raw byte flips in the SQLite page structure are not part of S-10. They belong to the production fuzzing tests (TEST_PLAN 5.4).

### Caveat for S-7 / S-8 (development builds)

A device restore reinstalls apps from the App Store, and a development-signed app is not there. Whether iOS keeps the restored data container until the same bundle ID is reinstalled from Xcode is **not verified**.
- **Procedure:** after the restore and before opening anything, install the same build (same bundle ID and team) from Xcode, then open it.
- **If phone A's history is missing:** the LAUNCH line shows no earlier log and the B lines show the files absent. Record the case as **Inconclusive: dev-install limitation**. That is neither a successful nor a failed recovery test. Repeat with a TestFlight internal build before concluding anything about F-24b.

## After testing

- Copy `RESULTS_TEMPLATE.md` to `RESULTS-<date>.md`, fill it in and attach the exported logs.
- Update F-22…F-24 in `docs/ARCHITECTURE.md` §25 and apply the consequences in `docs/spikes/SPIKE-01-passcode-removal.md`.
- Reset the app and delete it from both phones.
````

## RESULTS_TEMPLATE.md

SHA-256 `9c5e1c11144bc2e5c7913667715b1bfbabc58ac987e87897c278cb210acd90a1` (rendered as plain text)

````text
# SPIKE-01 results: <YYYY-MM-DD> (PasscodeProbe revision 2)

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
| Package verified with `PasscodeProbe-rev2.SHA256SUMS` | yes / no |
| BIP39 launch line | `ok … 4/4 official 256-bit vectors pass` / other: |
| Build fixes (file, line, change). Must not touch protection classes, ACL flags, algorithms, HKDF labels or the wordlist | none / list |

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
| S-1 Baseline | A | see README | | Not run | |
| S-1 Baseline | B | see README | | Not run | |
| S-2 Database after passcode removal | A | Unknown (F-24a) | | Not run | |
| S-2 Database after passcode removal | B | Unknown (F-24a) | | Not run | |
| S-3 Keychain after passcode removal | A, B | Not accessible (F-22) | (use §5) | Not run | |
| S-4 SE key after removal / new passcode | A, B | gen1 unusable before and after | (use §5) | Not run | |
| S-5 Recovery without original device key | A, B | R1 YES if S-2 readable; R2 RECREATED | (use §5) | Not run | |
| S-6 Face ID enrolment change | A or B | C4 gen1 YES | | Not run | |
| S-7 Encrypted backup → other device | A → B (BK-1) | no device-bound material on B; files unknown (F-24b) | | Not run | |
| S-7 Encrypted backup → other device | A → B (BK-2) | same | | Not run | |
| S-8 Same device erase + restore | A (BK-1) | same as S-7 | | Not run | |
| S-9 Locked during probe | A, B | files unreadable, no crash | | Not run | |
| S-10 Negative recovery integrity | A | all fail safely; wallet unchanged | (use §5.4) | Not run | |
| S-10 Negative recovery integrity | B | same | (use §5.4) | Not run | |

## 5. Detailed observations

### 5.1 File protection (B lines): one row per file per state

| Device | State (setup before/after explicit · after passcode removal · after restore · locked) | File | Exists? | Protection | Readable? | Error code |
|---|---|---|---|---|---|---|
| | | probe.sqlite | | | | |
| | | probe.sqlite-wal | | | | |
| | | probe.sqlite-shm | | | | |
| | | probe.sqlite-journal | | | | |
| | | rollback.sqlite | | | | |
| | | rollback.sqlite-journal | | | | |
| | | probe.bin | | | | |
| | | Staging/* (S-10, after copy and after explicit) | | | | |
| | | tmp/*, Caches/* (list any) | | | | |

### 5.2 Keychain and Secure Enclave: one row per generation per state

| Device | State | Gen | C1 item returned? (+OSStatus) | C2 item data accessible? (+OSStatus) | C3 SE reference (ORIGINAL / DIFFERENT / not returned) | C4 private key usable? | C5 new key can be generated? |
|---|---|---|---|---|---|---|---|
| | baseline | 1 | | | | | |
| | passcode removed | 1 | | | | | |
| | new passcode set | 1 | | | | | |
| | after recovery | 1 | | | | | |
| | after recovery | 2 | | | | | |
| | after restore (S-7/S-8) | 1 | | | | | |

### 5.3 Recovery: one row per attempt

| Device | State | R1 wallet recoverable without original device key? | R1 stage/reason if NO | R2 new device key generated? | New fingerprint ≠ gen1? |
|---|---|---|---|---|---|
| | | | | | |

### 5.4 S-10: one row per check

| Device | Check | Expected stage | Observed | Failed safely? |
|---|---|---|---|---|
| | Positive control | recovered | | — |
| | N1 valid but incorrect phrase | root-id | | |
| | N2 control (other wallet, own phrase) | recovered | | — |
| | N2 phrase of another wallet | root-id | | |
| | N2b this phrase on the other wallet | root-id | | |
| | N3 one byte of encrypted record | record-decrypt | | |
| | N4 one byte of wrapped DEK | dek-unwrap | | |
| | N5 unsupported recovery scheme | scheme | | |
| | N6 checksum typo | phrase | | |
| | N7 unknown word | phrase | | |
| | Summary: wallet files unchanged / no device key created | true / true | | |

## 6. Outcome → architectural decision

Tick what applies. The rules come from `docs/spikes/SPIKE-01-passcode-removal.md`.

| Outcome | Applies? | Decision |
|---|---|---|
| S-2: database and all auxiliary files readable after passcode removal | ☐ | R-2 stays. F-24a → Verified |
| S-2: any database file **not** readable | ☐ | R-2 fallback: original-device recovery requires a `.cwbackup` **and** the phrase. Update SECURITY §6.5/§14, onboarding copy, TEST_PLAN 5.3; raise RISK-05. **No weakening of file protection** |
| B: an auxiliary file (-wal/-shm/-journal/staging/tmp) was **not** Complete before the explicit set | ☐ | The product must set protection explicitly on that file type and test it (record which) |
| S-3/S-4: device-bound material unusable after removal, not revived by a new passcode | ☐ | Matches design. F-22 stays Verified; F-23 → Verified for app SE keys |
| S-3/S-4: anything still usable | ☐ | Not relied upon; design unchanged; record as a fact |
| S-5: R1 YES and R2 RECREATED with a new fingerprint | ☐ | R-2/R-3 feasible. The product always re-enrols and never expects the original key |
| S-7 / S-8: files restored and readable; no device-bound material usable | ☐ | R-3 stays. F-24b → Verified (per backup type) |
| S-7 / S-8: files missing or unreadable | ☐ | R-3 falls back to R-4; re-assess OQ-06. F-24b → Refuted |
| S-7 / S-8: any SE key or Keychain item usable on another device | ☐ | Contradicts F-22/F-23. **Stop:** review ADR-008 |
| S-7 / S-8 Inconclusive (dev install) | ☐ | Not a recovery result. Repeat with TestFlight |
| S-10: everything failed safely, wallet unchanged | ☐ | Recovery-integrity model holds; N1–N7 become automated tests in the crypto package |
| S-10: any check recovered, failed at the wrong stage, or changed the wallet | ☐ | **Stop:** fix the design or spike before production work |

## 7. Documentation updates

| File | Section | Change | Done |
|---|---|---|---|
| docs/ARCHITECTURE.md | §25 F-22, F-23, F-24 | Status + evidence | ☐ |
| docs/SECURITY.md | §6.4, §6.5, §14 | Only if an outcome requires it | ☐ |
| docs/spikes/SPIKE-01-passcode-removal.md | Status, Results | Link this file | ☐ |
| docs/TEST_PLAN.md | 5.3, 5.4 | Only if an outcome requires it | ☐ |

## 8. Attached logs

Exported logs, one per device per case group, named `S-<n>-<device>-<date>.txt`.
````
