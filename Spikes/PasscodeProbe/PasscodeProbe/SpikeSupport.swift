// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
// Test data only. Contains no Card Wallet code and must not be copied into the product.

import Foundation

// MARK: - Errors

enum SpikeError: Error, CustomStringConvertible {
    case random(OSStatus)
    case sealFailed
    case keychain(String, OSStatus)
    case security(String, Int)
    case sqlite(String, Int32, String)
    case invalidInput(String)
    case mismatch(String)

    var description: String {
        switch self {
        case .random(let s): return "SecRandomCopyBytes OSStatus=\(s)"
        case .sealFailed: return "AES.GCM seal produced no combined box"
        case .keychain(let op, let s): return "\(op) OSStatus=\(s)"
        case .security(let op, let code): return "\(op) code=\(code)"
        case .sqlite(let op, let rc, let msg): return "sqlite \(op) rc=\(rc) msg=\(msg)"
        case .invalidInput(let m): return "invalid input: \(m)"
        case .mismatch(let m): return "mismatch: \(m)"
        }
    }
}

// MARK: - Hex

extension Data {
    var hex: String { map { String(format: "%02x", $0) }.joined() }

    /// Parses hex, ignoring spaces, newlines and dashes.
    init?(hex: String) {
        let clean = hex.lowercased().filter { !$0.isWhitespace && $0 != "-" }
        guard clean.count % 2 == 0 else { return nil }
        var out = Data(capacity: clean.count / 2)
        var index = clean.startIndex
        while index < clean.endIndex {
            let next = clean.index(index, offsetBy: 2)
            guard let byte = UInt8(clean[index..<next], radix: 16) else { return nil }
            out.append(byte)
            index = next
        }
        self = out
    }
}

// MARK: - Files under test

/// The files whose behavior is under test. All are created with
/// NSFileProtectionComplete; the spike never uses a weaker class.
enum SpikeFiles {
    static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PasscodeProbe", isDirectory: true)
    }
    static var stagingDirectory: URL { directory.appendingPathComponent("Staging", isDirectory: true) }

    /// The test wallet under test.
    static var wallet: WalletFiles {
        WalletFiles(database: directory.appendingPathComponent("probe.sqlite"),
                    blob: directory.appendingPathComponent("probe.bin"))
    }
    /// Tampered copies for S-10 (deleted after each run).
    static var stagingWallet: WalletFiles {
        WalletFiles(database: stagingDirectory.appendingPathComponent("staging.sqlite"),
                    blob: stagingDirectory.appendingPathComponent("staging.bin"))
    }
    /// A second, unrelated wallet for S-10 N2 (deleted after each run).
    static var otherWallet: WalletFiles {
        WalletFiles(database: stagingDirectory.appendingPathComponent("other.sqlite"),
                    blob: stagingDirectory.appendingPathComponent("other.bin"))
    }
    /// A database in rollback-journal mode (journal_mode=PERSIST) so the
    /// protection of a -journal file can be checked too.
    static var rollbackDatabaseURL: URL { directory.appendingPathComponent("rollback.sqlite") }

    /// D1 measurement control: a SIBLING directory (not inside `directory`, so
    /// nothing is inherited from it) created WITHOUT an explicit protection
    /// attribute. It holds only random test bytes, never wallet data.
    static var controlDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("PasscodeProbeControl", isDirectory: true)
    }
    static var controlWALDatabaseURL: URL { controlDirectory.appendingPathComponent("control-wal.sqlite") }
    static var controlRollbackDatabaseURL: URL { controlDirectory.appendingPathComponent("control-rollback.sqlite") }
    static var controlURLs: [URL] {
        let w = controlWALDatabaseURL.path, r = controlRollbackDatabaseURL.path
        return [controlWALDatabaseURL, URL(fileURLWithPath: w + "-wal"), URL(fileURLWithPath: w + "-shm"),
                controlRollbackDatabaseURL, URL(fileURLWithPath: r + "-journal")]
    }

    /// Creates the control directory with NO protection attribute (app default).
    /// Measurement control only; never used for wallet data.
    static func createControlDirectory() throws {
        try FileManager.default.createDirectory(at: controlDirectory, withIntermediateDirectories: true, attributes: nil)
    }

    static var directoriesUnderTest: [URL] { [directory, stagingDirectory, controlDirectory] }

    /// Files checked individually; each is reported even when absent.
    static var expectedURLs: [URL] {
        [wallet.database, wallet.wal, wallet.shm,
         URL(fileURLWithPath: wallet.database.path + "-journal"),
         wallet.blob,
         rollbackDatabaseURL,
         URL(fileURLWithPath: rollbackDatabaseURL.path + "-journal")]
    }

    static func createDirectory(_ url: URL = directory) throws {
        try FileManager.default.createDirectory(
            at: url,
            withIntermediateDirectories: true,
            attributes: [.protectionKey: FileProtectionType.complete])
    }

    /// Sets Complete protection explicitly on every listed file that exists.
    /// Only ever strengthens; never sets a weaker class.
    static func applyCompleteProtection(to urls: [URL]) throws {
        for url in urls where FileManager.default.fileExists(atPath: url.path) {
            try FileManager.default.setAttributes(
                [.protectionKey: FileProtectionType.complete], ofItemAtPath: url.path)
        }
    }

    static func protection(of url: URL) -> String {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let protection = attrs[.protectionKey] as? FileProtectionType else { return "unknown" }
        return protection.rawValue
    }

    /// Every regular file in the app's directories that SQLite or the app could
    /// use: our directory (incl. staging), the control directory, tmp and Caches.
    /// Capped per root; `truncatedRoots` names any root that hit the cap.
    static func allFiles(limitPerRoot: Int = 100) -> (urls: [URL], truncatedRoots: [String]) {
        var roots = [directory, controlDirectory, URL(fileURLWithPath: NSTemporaryDirectory(), isDirectory: true)]
        if let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first {
            roots.append(caches)
        }
        var out: [URL] = []
        var truncated: [String] = []
        for root in roots {
            guard let enumerator = FileManager.default.enumerator(
                at: root, includingPropertiesForKeys: [.isRegularFileKey]) else { continue }
            var count = 0
            for case let url as URL in enumerator {
                guard (try? url.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) == true else { continue }
                if count >= limitPerRoot {
                    truncated.append(displayName(root))
                    break
                }
                out.append(url)
                count += 1
            }
        }
        return (out, truncated)
    }

    /// True for files the app does not create (tmp/Caches system files); their
    /// protection class is recorded but has no expectation.
    static func isAppOwned(_ url: URL) -> Bool {
        url.path.hasPrefix(directory.path) || url.path.hasPrefix(controlDirectory.path)
    }

    static func files(in directoryURL: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at: directoryURL, includingPropertiesForKeys: nil)) ?? []
    }

    static func displayName(_ url: URL) -> String {
        url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")
    }

    static func deleteStaging() {
        try? FileManager.default.removeItem(at: stagingDirectory)
    }

    /// Deletes the wallet and control directories; returns what could not be deleted.
    @discardableResult
    static func deleteAll() -> [String] {
        var failures: [String] = []
        for dir in [directory, controlDirectory] where FileManager.default.fileExists(atPath: dir.path) {
            do { try FileManager.default.removeItem(at: dir) } catch {
                let ns = error as NSError
                failures.append("\(displayName(dir)) \(ns.domain)#\(ns.code)")
            }
        }
        return failures
    }
}

// MARK: - Manifest (non-secret diagnostics)

/// Where a Secure Enclave key generation came from. Labels are always based on
/// this field, never on the generation number.
enum GenerationOrigin: String, Codable {
    /// Created by Setup: the original key.
    case setup
    /// Created by recovery re-enrolment: a NEW key, never the original.
    case recreated
}

/// One Secure Enclave key + Keychain device wrap.
struct Generation: Codable, Hashable {
    var number: Int
    var origin: GenerationOrigin
    var keyTag: String
    var itemAccount: String
    /// SHA-256 of the SE public key; identifies whether a found key is the original.
    var publicKeyFingerprint: String
    var createdAt: String

    var label: String {
        switch origin {
        case .setup: return "gen\(number) (original, from Setup)"
        case .recreated: return "gen\(number) (RECREATED, not the original)"
        }
    }
}

/// Non-secret identifiers kept in UserDefaults so they survive even when the
/// files under test are unreadable. Contains no key material: only a SHA-256
/// of the random test key, which reveals nothing about it.
struct Manifest: Codable {
    var setupAt: String
    var setupDevice: String
    var walletIDHex: String
    var rootIDHex: String
    var testKeyHashHex: String
    var generations: [Generation]
    /// False when the manifest was rebuilt during recovery: the original key's
    /// identity is then unknown and no generation may be called "original".
    var originalKnown: Bool

    private static let defaultsKey = "probe.manifest.v2"

    static func load() -> Manifest? {
        guard let data = UserDefaults.standard.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(Manifest.self, from: data)
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: Self.defaultsKey)
        }
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: defaultsKey) }
}

// MARK: - Log (result codes only)

/// Diagnostic log persisted in UserDefaults so it survives relaunch and device
/// restore. It must contain result codes, OSStatus/NSError codes and non-secret
/// identifiers only — never key bytes, the test key, or plaintext.
enum SpikeLog {
    private static let defaultsKey = "probe.log.v1"
    /// The first lines (setup history) are never dropped, so a restored device
    /// can still show where its data came from (S-7/S-8 inconclusive check).
    static let keptHeadLines = 200
    static let maxLines = 10_000
    private static let truncationMarker = "| LOG | truncated |"

    static func load() -> [String] { UserDefaults.standard.stringArray(forKey: defaultsKey) ?? [] }

    /// Returns the lines actually kept.
    @discardableResult
    static func save(_ lines: [String]) -> [String] {
        var kept = lines
        if lines.count > maxLines {
            let head = Array(lines.prefix(keptHeadLines))
            // Drop earlier truncation markers so exactly one marker remains.
            let rest = lines.dropFirst(keptHeadLines).filter { !$0.contains(truncationMarker) }
            let tail = Array(rest.suffix(maxLines - keptHeadLines - 1))
            kept = head + ["\(timestamp()) \(truncationMarker) older middle lines were dropped (the first \(keptHeadLines) and the newest lines are kept)"] + tail
        }
        UserDefaults.standard.set(kept, forKey: defaultsKey)
        return kept
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: defaultsKey) }

    static func timestamp() -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: Date())
    }
}
