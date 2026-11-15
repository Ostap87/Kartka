// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
// Uses exactly the protection settings the product will use:
//   Secure Enclave P-256 key: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly + [.privateKeyUsage, .userPresence]
//   Device wrap (generic password): kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly
// The test root key is stored ONLY as an ECIES ciphertext under the SE key.
// There is no fallback that stores it any other way.
//
// Every Security-framework call in the app goes through this file and
// increments `calls`, so recovery can prove at runtime that it made none (K6).
// The proof covers this app's code paths; a grep for "Sec" outside this file
// (only SecRandomCopyBytes in SpikeCrypto, which is not Keychain/SE) completes it.

import Foundation
import LocalAuthentication
import Security

/// Thread-safe counter of Security-framework calls.
final class SecurityCallCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0

    func increment() {
        lock.lock()
        count += 1
        lock.unlock()
    }

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return count
    }
}

/// Result of testing one Secure Enclave key generation (C4). Value types only.
struct KeyUsabilityResult: Sendable {
    let label: String
    let referencesFound: Int
    let referenceStatus: String
    let keyRoundTrip: String
    let keyUsable: Bool
    let wrapResult: String
    let walletCheck: String
}

enum SpikeKeychain {
    static let service = "PasscodeProbe.deviceWrap"
    static let algorithm: SecKeyAlgorithm = .eciesEncryptionCofactorVariableIVX963SHA256AESGCM
    static let calls = SecurityCallCounter()

    // MARK: Secure Enclave key

    /// Deletes any existing key with this tag first (no duplicates), then creates one.
    static func createSecureEnclaveKey(tag: String) throws -> SecKey {
        deleteKey(tag: tag)
        calls.increment()
        var error: Unmanaged<CFError>?
        guard let access = SecAccessControlCreateWithFlags(
            kCFAllocatorDefault,
            kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
            [.privateKeyUsage, .userPresence],
            &error) else {
            throw cfError(error, "SecAccessControlCreateWithFlags")
        }
        let attributes: [String: Any] = [
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeySizeInBits as String: 256,
            kSecAttrTokenID as String: kSecAttrTokenIDSecureEnclave,
            kSecPrivateKeyAttrs as String: [
                kSecAttrIsPermanent as String: true,
                kSecAttrApplicationTag as String: Data(tag.utf8),
                kSecAttrAccessControl as String: access
            ] as [String: Any]
        ]
        guard let key = SecKeyCreateRandomKey(attributes as CFDictionary, &error) else {
            throw cfError(error, "SecKeyCreateRandomKey")
        }
        return key
    }

    /// Returns ALL private-key references with this tag, so duplicates are visible.
    /// Returning a reference does not require authentication; using it does.
    static func findPrivateKeys(tag: String, context: LAContext? = nil) -> (keys: [SecKey], status: OSStatus) {
        calls.increment()
        var query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrKeyType as String: kSecAttrKeyTypeECSECPrimeRandom,
            kSecAttrKeyClass as String: kSecAttrKeyClassPrivate,
            kSecAttrApplicationTag as String: Data(tag.utf8),
            kSecReturnRef as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        if let context { query[kSecUseAuthenticationContext as String] = context }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecSuccess, let array = item as? [Any], !array.isEmpty {
            return (array.map { $0 as! SecKey }, status)
        }
        // Fallback: if the "all matches" query returns nothing, ask for a single
        // match, in case a match-all query skips access-controlled keys.
        calls.increment()
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var single: CFTypeRef?
        let singleStatus = SecItemCopyMatching(query as CFDictionary, &single)
        if singleStatus == errSecSuccess, let single {
            return ([single as! SecKey], singleStatus)
        }
        return ([], status == errSecSuccess ? singleStatus : status)
    }

    static func publicKeyFingerprint(_ privateKey: SecKey) throws -> String {
        calls.increment()
        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
            throw SpikeError.security("SecKeyCopyPublicKey", -1)
        }
        var error: Unmanaged<CFError>?
        guard let rep = SecKeyCopyExternalRepresentation(publicKey, &error) as Data? else {
            throw cfError(error, "SecKeyCopyExternalRepresentation")
        }
        return SpikeCrypto.sha256Hex(rep)
    }

    static func wrap(_ secret: Data, with privateKey: SecKey) throws -> Data {
        calls.increment()
        guard let publicKey = SecKeyCopyPublicKey(privateKey) else {
            throw SpikeError.security("SecKeyCopyPublicKey", -1)
        }
        var error: Unmanaged<CFError>?
        guard let ciphertext = SecKeyCreateEncryptedData(publicKey, algorithm, secret as CFData, &error) as Data? else {
            throw cfError(error, "SecKeyCreateEncryptedData")
        }
        return ciphertext
    }

    static func unwrap(_ ciphertext: Data, with privateKey: SecKey) throws -> Data {
        calls.increment()
        var error: Unmanaged<CFError>?
        guard let plaintext = SecKeyCreateDecryptedData(privateKey, algorithm, ciphertext as CFData, &error) as Data? else {
            throw cfError(error, "SecKeyCreateDecryptedData")
        }
        return plaintext
    }

    /// Tests the private key ITSELF, independent of the wrap item: encrypt 32
    /// random bytes with the public key and decrypt them with the private key.
    static func roundTrip(_ privateKey: SecKey) -> (usable: Bool, detail: String) {
        do {
            let probe = try SpikeCrypto.randomBytes(32)
            let ciphertext = try wrap(probe, with: privateKey)
            let plaintext = try unwrap(ciphertext, with: privateKey)
            return plaintext == probe ? (true, "round trip ok") : (false, "round trip MISMATCH")
        } catch {
            return (false, "\(error)")
        }
    }

    /// C4 for one generation. Runs OFF the main actor (the decrypt may block on
    /// a system prompt). Always tests the key even if authentication failed:
    /// the failure code is itself the measurement.
    static func evaluate(_ generation: Generation, context: LAContext?, expectedKeyHash: String) -> KeyUsabilityResult {
        let (keys, status) = findPrivateKeys(tag: generation.keyTag, context: context)
        guard let key = keys.first else {
            return KeyUsabilityResult(label: generation.label, referencesFound: 0, referenceStatus: describe(status),
                                      keyRoundTrip: "not attempted (no reference)", keyUsable: false,
                                      wrapResult: "not attempted", walletCheck: "not attempted")
        }
        let trip = roundTrip(key)
        var wrapResult = "not attempted"
        var walletCheck = "not attempted"
        let (wrapped, itemStatus) = readDeviceWrap(account: generation.itemAccount)
        if let wrapped {
            do {
                var testKey = try unwrap(wrapped, with: key)
                defer { testKey.resetBytes(in: 0..<testKey.count) }
                wrapResult = "ECIES decrypt ok; keyMatchesSetup=\(SpikeCrypto.sha256Hex(testKey) == expectedKeyHash)"
                walletCheck = SpikeWallet.attemptRecovery(testKey: testKey, files: SpikeFiles.wallet).description
            } catch {
                wrapResult = "ECIES decrypt failed: \(error)"
            }
        } else {
            wrapResult = "wrap item not accessible: \(describe(itemStatus))"
        }
        return KeyUsabilityResult(label: generation.label, referencesFound: keys.count, referenceStatus: describe(status),
                                  keyRoundTrip: trip.detail, keyUsable: trip.usable,
                                  wrapResult: wrapResult, walletCheck: walletCheck)
    }

    // MARK: Device wrap item

    /// Deletes any existing item for this account first (no duplicates), then adds.
    static func storeDeviceWrap(_ data: Data, account: String) -> OSStatus {
        _ = deleteDeviceWrap(account: account)
        calls.increment()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessible as String: kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
            kSecValueData as String: data
        ]
        return SecItemAdd(query as CFDictionary, nil)
    }

    /// Existence + accessibility class, without reading the secret bytes.
    static func readDeviceWrapAttributes(account: String) -> (accessible: String?, status: OSStatus) {
        calls.increment()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        let attributes = item as? [String: Any]
        return (attributes?[kSecAttrAccessible as String] as? String, status)
    }

    static func readDeviceWrap(account: String) -> (Data?, OSStatus) {
        calls.increment()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        return (item as? Data, status)
    }

    // MARK: Counting and deletion

    /// Number of SE key references and wrap items the system returns for the
    /// given tags. "Returned" is what is measured; it is not proof of existence
    /// or deletion.
    static func countDeviceMaterial(keyTags: [String]) -> (keys: Int, items: Int) {
        var keys = 0
        for tag in keyTags { keys += findPrivateKeys(tag: tag).keys.count }
        calls.increment()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecReturnAttributes as String: true,
            kSecMatchLimit as String: kSecMatchLimitAll
        ]
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        let items = status == errSecSuccess ? ((item as? [Any])?.count ?? 0) : 0
        return (keys, items)
    }

    @discardableResult
    static func deleteKey(tag: String) -> OSStatus {
        calls.increment()
        let query: [String: Any] = [
            kSecClass as String: kSecClassKey,
            kSecAttrApplicationTag as String: Data(tag.utf8)
        ]
        return SecItemDelete(query as CFDictionary)
    }

    @discardableResult
    static func deleteDeviceWrap(account: String) -> OSStatus {
        calls.increment()
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        return SecItemDelete(query as CFDictionary)
    }

    /// Deletes every key with the given tags and every wrap item; returns one
    /// status line per delete (errSecItemNotFound is expected for unused tags).
    static func deleteAll(keyTags: [String]) -> [String] {
        var report: [String] = []
        for tag in keyTags {
            let status = deleteKey(tag: tag)
            if status != errSecItemNotFound { report.append("key \(tag): \(describe(status))") }
        }
        calls.increment()
        let itemQuery: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service
        ]
        report.append("wrap items: \(describe(SecItemDelete(itemQuery as CFDictionary)))")
        return report
    }

    /// Human-readable status. "Not returned" is deliberately NOT reported as
    /// "deleted": a query can fail to return an item that still exists.
    static func describe(_ status: OSStatus) -> String {
        let label: String
        switch status {
        case errSecSuccess: label = "success"
        case errSecItemNotFound: label = "itemNotFound: not returned (deleted OR not visible; not proof of deletion)"
        case errSecInteractionNotAllowed: label = "interactionNotAllowed: exists but not accessible now"
        case errSecAuthFailed: label = "authFailed"
        case errSecUserCanceled: label = "userCanceled"
        case errSecMissingEntitlement: label = "missingEntitlement"
        case errSecDuplicateItem: label = "duplicateItem"
        default: label = "other"
        }
        let message = (SecCopyErrorMessageString(status, nil) as String?) ?? "-"
        return "OSStatus=\(status) \(label) [\(message)]"
    }

    static func cfError(_ error: Unmanaged<CFError>?, _ operation: String) -> SpikeError {
        guard let cf = error?.takeRetainedValue() else { return .security(operation, -1) }
        let ns = (cf as Error) as NSError
        return .security("\(operation) \(ns.domain)", ns.code)
    }
}
