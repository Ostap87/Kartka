// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
// Mirrors the *shape* of the accepted recovery model (a 256-bit root key ->
// HKDF -> key-encryption key -> wrapped data key -> encrypted record) with
// spike-only labels. It is not the production format. Every primitive here is
// checked against published known-answer vectors at launch (SpikeSelfTests).

import CryptoKit
import Foundation
import Security

enum SpikeCrypto {
    static let knownRecordPlaintext = Data("PasscodeProbe record v1 - test data only".utf8)
    static let knownFilePlaintext = Data(repeating: 0xA5, count: 4096)

    static func randomBytes(_ count: Int) throws -> Data {
        var bytes = [UInt8](repeating: 0, count: count)
        let status = SecRandomCopyBytes(kSecRandomDefault, count, &bytes)
        guard status == errSecSuccess else { throw SpikeError.random(status) }
        return Data(bytes)
    }

    static func sha256Hex(_ data: Data) -> String {
        Data(SHA256.hash(data: data)).hex
    }

    /// HKDF-SHA256 (RFC 5869). Output bytes exactly as derived.
    static func hkdf(ikm: Data, salt: Data, info: Data, length: Int) -> Data {
        let key = HKDF<SHA256>.deriveKey(
            inputKeyMaterial: SymmetricKey(data: ikm), salt: salt, info: info, outputByteCount: length)
        return key.withUnsafeBytes { Data($0) }
    }

    /// Public identifier of the test root key (spike label, not the product label).
    static func rootID(testKey: Data, walletID: Data) -> Data {
        hkdf(ikm: testKey, salt: walletID, info: Data("passcodeprobe/root-id".utf8), length: 16)
    }

    /// Key-encryption key for the test data key.
    static func kek(testKey: Data, walletID: Data) -> SymmetricKey {
        SymmetricKey(data: hkdf(ikm: testKey, salt: walletID, info: Data("passcodeprobe/dek-kek".utf8), length: 32))
    }

    static func aad(_ label: String, _ parts: Data...) -> Data {
        var out = Data(label.utf8)
        for part in parts { out.append(part) }
        return out
    }

    /// AES-256-GCM with a random 96-bit nonce (CryptoKit default) and 128-bit tag.
    /// Output: nonce || ciphertext || tag.
    static func seal(_ plaintext: Data, key: SymmetricKey, aad: Data) throws -> Data {
        let box = try AES.GCM.seal(plaintext, using: key, authenticating: aad)
        guard let combined = box.combined else { throw SpikeError.sealFailed }
        return combined
    }

    static func open(_ combined: Data, key: SymmetricKey, aad: Data) throws -> Data {
        try AES.GCM.open(try AES.GCM.SealedBox(combined: combined), using: key, authenticating: aad)
    }

    /// Fixed-nonce variant used ONLY by the known-answer self-tests.
    static func sealForTest(_ plaintext: Data, key: SymmetricKey, nonce: Data, aad: Data) throws -> (ciphertext: Data, tag: Data) {
        let box = try AES.GCM.seal(plaintext, using: key, nonce: try AES.GCM.Nonce(data: nonce), authenticating: aad)
        return (box.ciphertext, box.tag)
    }

    static func openForTest(ciphertext: Data, tag: Data, nonce: Data, key: SymmetricKey, aad: Data) throws -> Data {
        let box = try AES.GCM.SealedBox(nonce: try AES.GCM.Nonce(data: nonce), ciphertext: ciphertext, tag: tag)
        return try AES.GCM.open(box, using: key, authenticating: aad)
    }
}
