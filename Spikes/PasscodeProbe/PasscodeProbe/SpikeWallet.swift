// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
//
// A test wallet copy built with the same hierarchy as ADR-008 (spike labels):
//   24-word phrase -> 256-bit WRK -> HKDF(salt = walletID) -> KEK
//   KEK -> AES-GCM unwrap of the random DEK -> AES-GCM decrypt of record + file
// Recovery here makes NO Security-framework call (no Keychain, no Secure
// Enclave); SpikeKeychain's call counter is checked around every attempt.

import CryptoKit
import Foundation

struct WalletFiles {
    let database: URL
    let blob: URL

    var wal: URL { URL(fileURLWithPath: database.path + "-wal") }
    var shm: URL { URL(fileURLWithPath: database.path + "-shm") }
    var journal: URL { URL(fileURLWithPath: database.path + "-journal") }
    /// Files that carry wallet data. (-shm is SQLite's shared-memory index.)
    var dataBearing: [URL] { [database, wal, blob] }
    var allSQLiteFiles: [URL] { [database, wal, shm, journal] }
}

enum RecoveryOutcome: CustomStringConvertible {
    case recovered
    case failed(stage: String, reason: String)

    var isRecovered: Bool {
        if case .recovered = self { return true }
        return false
    }

    var failedStage: String? {
        if case .failed(let stage, _) = self { return stage }
        return nil
    }

    var description: String {
        switch self {
        case .recovered: return "recovered (all checks passed)"
        case .failed(let stage, let reason): return "failed at stage=\(stage): \(reason)"
        }
    }
}

enum SpikeWallet {
    static let supportedRecoveryScheme: UInt8 = 1

    /// Creates a wallet copy: SQLite (WAL, persistent WAL, Complete protection
    /// via the SQLite open flag) + an encrypted file written with Complete protection.
    @discardableResult
    static func create(testKey: Data, walletID: Data, files: WalletFiles) throws -> Data {
        var dek = try SpikeCrypto.randomBytes(32)
        defer { dek.resetBytes(in: 0..<dek.count) }
        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: walletID)
        let kek = SpikeCrypto.kek(testKey: testKey, walletID: walletID)
        let wrappedDEK = try SpikeCrypto.seal(dek, key: kek, aad: SpikeCrypto.aad("passcodeprobe/dek", walletID, rootID))
        let dekKey = SymmetricKey(data: dek)
        let recordCT = try SpikeCrypto.seal(SpikeCrypto.knownRecordPlaintext, key: dekKey,
                                            aad: SpikeCrypto.aad("passcodeprobe/record", walletID))
        let fileCT = try SpikeCrypto.seal(SpikeCrypto.knownFilePlaintext, key: dekKey,
                                          aad: SpikeCrypto.aad("passcodeprobe/file", walletID))
        do {
            let db = try SpikeDatabase(path: files.database.path, create: true)
            try db.exec("PRAGMA journal_mode=WAL;")
            try db.exec("CREATE TABLE IF NOT EXISTS meta(k TEXT PRIMARY KEY, v BLOB NOT NULL);")
            try db.exec("CREATE TABLE IF NOT EXISTS records(id INTEGER PRIMARY KEY, ct BLOB NOT NULL);")
            try db.putMeta("recovery_scheme", Data([supportedRecoveryScheme]))
            try db.putMeta("wallet_id", walletID)
            try db.putMeta("root_id", rootID)
            try db.putMeta("wrapped_dek", wrappedDEK)
            try db.putRecord(id: 1, ciphertext: recordCT)
        }
        try fileCT.write(to: files.blob, options: [.completeFileProtection])
        return rootID
    }

    /// Read-only. Never writes to the copy, never calls the Security framework,
    /// and reports `.recovered` only if every check passes.
    static func attemptRecovery(phrase: String, bip39: BIP39, files: WalletFiles) -> RecoveryOutcome {
        var testKey: Data
        do {
            testKey = try bip39.decode(phrase)
        } catch {
            return .failed(stage: "phrase", reason: "\(error)")
        }
        defer { testKey.resetBytes(in: 0..<testKey.count) }
        return attemptRecovery(testKey: testKey, files: files)
    }

    private struct Meta {
        let scheme: Data
        let walletID: Data
        let rootID: Data
        let wrappedDEK: Data
    }

    private static func readMeta(_ db: SpikeDatabase) -> Result<Meta, SpikeError> {
        do {
            guard let s = try db.meta("recovery_scheme"),
                  let w = try db.meta("wallet_id"),
                  let r = try db.meta("root_id"),
                  let d = try db.meta("wrapped_dek") else {
                return .failure(.mismatch("required meta rows missing"))
            }
            return .success(Meta(scheme: s, walletID: w, rootID: r, wrappedDEK: d))
        } catch let error as SpikeError {
            return .failure(error)
        } catch {
            return .failure(.mismatch("\(error)"))
        }
    }

    static func attemptRecovery(testKey: Data, files: WalletFiles) -> RecoveryOutcome {
        let db: SpikeDatabase
        do {
            db = try SpikeDatabase(path: files.database.path, create: false, readOnly: true)
        } catch {
            return .failed(stage: "database-open", reason: "\(error)")
        }

        let meta: Meta
        switch readMeta(db) {
        case .success(let m): meta = m
        case .failure(let e): return .failed(stage: "database-read", reason: "\(e)")
        }

        // Scheme is checked before any key derivation.
        guard meta.scheme == Data([supportedRecoveryScheme]) else {
            return .failed(stage: "scheme", reason: "unsupported recovery_scheme \(meta.scheme.hex)")
        }

        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: meta.walletID)
        guard rootID == meta.rootID else {
            return .failed(stage: "root-id", reason: "phrase does not belong to this wallet copy")
        }

        let kek = SpikeCrypto.kek(testKey: testKey, walletID: meta.walletID)
        var dek: Data
        do {
            dek = try SpikeCrypto.open(meta.wrappedDEK, key: kek,
                                       aad: SpikeCrypto.aad("passcodeprobe/dek", meta.walletID, rootID))
        } catch {
            return .failed(stage: "dek-unwrap", reason: "AES-GCM authentication failed: \(error)")
        }
        defer { dek.resetBytes(in: 0..<dek.count) }
        let dekKey = SymmetricKey(data: dek)

        // Reading and decrypting are separate stages, so an unreadable file is
        // never reported as an authentication failure.
        let recordCT: Data
        do {
            guard let ct = try db.record(id: 1) else {
                return .failed(stage: "record-read", reason: "record 1 missing")
            }
            recordCT = ct
        } catch {
            return .failed(stage: "record-read", reason: "\(error)")
        }
        do {
            let record = try SpikeCrypto.open(recordCT, key: dekKey, aad: SpikeCrypto.aad("passcodeprobe/record", meta.walletID))
            guard record == SpikeCrypto.knownRecordPlaintext else {
                return .failed(stage: "record-decrypt", reason: "unexpected plaintext")
            }
        } catch {
            return .failed(stage: "record-decrypt", reason: "AES-GCM authentication failed: \(error)")
        }

        let fileCT: Data
        do {
            fileCT = try Data(contentsOf: files.blob)
        } catch {
            let ns = error as NSError
            return .failed(stage: "file-read", reason: "\(ns.domain)#\(ns.code)")
        }
        do {
            let file = try SpikeCrypto.open(fileCT, key: dekKey, aad: SpikeCrypto.aad("passcodeprobe/file", meta.walletID))
            guard file == SpikeCrypto.knownFilePlaintext else {
                return .failed(stage: "file-decrypt", reason: "unexpected plaintext")
            }
        } catch {
            return .failed(stage: "file-decrypt", reason: "AES-GCM authentication failed: \(error)")
        }
        return .recovered
    }

    /// DIAGNOSTIC ONLY (S-10 N1/N2). Skips the root_id comparison and tries to
    /// unwrap the DEK with a wrong key, to show the rejection also holds at the
    /// AES-GCM authentication layer. Never used by the recovery path.
    /// The stored root_id is used in the AAD so that only the key differs.
    static func diagnosticUnwrapIgnoringRootID(testKey: Data, files: WalletFiles) -> RecoveryOutcome {
        let db: SpikeDatabase
        do {
            db = try SpikeDatabase(path: files.database.path, create: false, readOnly: true)
        } catch {
            return .failed(stage: "database-open", reason: "\(error)")
        }
        let meta: Meta
        switch readMeta(db) {
        case .success(let m): meta = m
        case .failure(let e): return .failed(stage: "database-read", reason: "\(e)")
        }
        let kek = SpikeCrypto.kek(testKey: testKey, walletID: meta.walletID)
        do {
            var dek = try SpikeCrypto.open(meta.wrappedDEK, key: kek,
                                           aad: SpikeCrypto.aad("passcodeprobe/dek", meta.walletID, meta.rootID))
            dek.resetBytes(in: 0..<dek.count)
            return .recovered
        } catch let error as CryptoKitError {
            if case .authenticationFailure = error {
                return .failed(stage: "dek-unwrap-authentication", reason: "AES-GCM authenticationFailure")
            }
            return .failed(stage: "dek-unwrap-other", reason: "\(error)")
        } catch {
            return .failed(stage: "dek-unwrap-other", reason: "\(error)")
        }
    }

    /// Non-secret identity of a copy, read-only.
    static func identity(of files: WalletFiles) -> (walletID: Data, rootID: Data)? {
        guard let db = try? SpikeDatabase(path: files.database.path, create: false, readOnly: true),
              let walletID = try? db.meta("wallet_id"),
              let rootID = try? db.meta("root_id") else { return nil }
        return (walletID, rootID)
    }

    /// SHA-256 per data-bearing file, used to prove a copy was not modified.
    static func fingerprint(_ files: WalletFiles) -> String {
        files.dataBearing.map { url -> String in
            guard let data = try? Data(contentsOf: url) else { return "\(url.lastPathComponent)=unreadable-or-absent" }
            return "\(url.lastPathComponent)=\(SpikeCrypto.sha256Hex(data).prefix(16))"
        }.joined(separator: ",")
    }

    // MARK: Staging copies and tampering (S-10)

    /// Always starts from a clean destination: every SQLite file and the blob
    /// are removed first, so no earlier tampering can leak into this copy.
    static func copy(_ source: WalletFiles, to destination: WalletFiles) throws {
        let fm = FileManager.default
        for url in destination.allSQLiteFiles + [destination.blob] where fm.fileExists(atPath: url.path) {
            try fm.removeItem(at: url)
        }
        let pairs = [(source.database, destination.database), (source.wal, destination.wal), (source.blob, destination.blob)]
        for (from, to) in pairs where fm.fileExists(atPath: from.path) {
            try fm.copyItem(at: from, to: to)
        }
    }

    static func flipOneByte(_ data: Data, at offset: Int) -> Data {
        var copy = data
        let index = copy.startIndex + min(offset, copy.count - 1)
        copy[index] ^= 0x01
        return copy
    }

    /// Changes one byte inside the record ciphertext (after the 12-byte nonce).
    static func tamperRecord(_ files: WalletFiles) throws {
        let db = try SpikeDatabase(path: files.database.path, create: false)
        guard let ct = try db.record(id: 1) else { throw SpikeError.mismatch("record 1 missing") }
        try db.putRecord(id: 1, ciphertext: flipOneByte(ct, at: 20))
    }

    /// Changes one byte inside the wrapped DEK ciphertext.
    static func tamperWrappedDEK(_ files: WalletFiles) throws {
        let db = try SpikeDatabase(path: files.database.path, create: false)
        guard let wrapped = try db.meta("wrapped_dek") else { throw SpikeError.mismatch("wrapped_dek missing") }
        try db.putMeta("wrapped_dek", flipOneByte(wrapped, at: 20))
    }

    static func setRecoveryScheme(_ files: WalletFiles, to value: UInt8) throws {
        let db = try SpikeDatabase(path: files.database.path, create: false)
        try db.putMeta("recovery_scheme", Data([value]))
    }

    // MARK: D1 control databases (measurement control, no wallet data)

    /// Creates databases holding only random bytes in the control directory,
    /// which has NO explicit protection attribute. Both are opened with the
    /// SQLite Complete-protection flag, so their -wal/-shm/-journal classes show
    /// what the flag alone does. No explicit protection is ever set on them.
    static func createControlDatabases() throws {
        let wal = try SpikeDatabase(path: SpikeFiles.controlWALDatabaseURL.path, create: true)
        try wal.exec("PRAGMA journal_mode=WAL;")
        try wal.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
        try wal.exec("INSERT INTO t(x) VALUES (randomblob(64));")
        let rollback = try SpikeDatabase(path: SpikeFiles.controlRollbackDatabaseURL.path, create: true)
        try rollback.exec("PRAGMA journal_mode=PERSIST;")
        try rollback.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
        try rollback.exec("INSERT INTO t(x) VALUES (randomblob(64));")
    }
}
