// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code.
//
// Known-answer tests run at every launch. If ANY test fails, every experiment
// button is disabled: results from an unverified implementation are not usable.
// Vectors: SpikeVectors.swift (published sources, cross-checked in Node.js).
// Passing here is the evidence that the *Swift* code is correct; the Node.js
// cross-check only shows the vectors themselves are correct.

import CryptoKit
import Foundation

struct SelfTestResult {
    let name: String
    let passed: Bool
    let detail: String
}

enum SpikeSelfTests {
    /// 8 BIP-39 + 1 NFKD + 3 HKDF + 6 AES-GCM + 1 control + 5 rejections + 4 spike = 28.
    /// The launch gate fails if the number of executed tests differs.
    static let expectedCount = 28

    static func runAll(bip39: BIP39?) -> [SelfTestResult] {
        bip39Tests(bip39) + hkdfTests() + gcmTests() + gcmNegativeTests() + spikeDerivationTests()
    }

    private static func h(_ hex: String) -> Data { Data(hex: hex) ?? Data([0xFF]) }

    // MARK: BIP-39 (all 8 official 256-bit vectors + NFKD)

    static func bip39Tests(_ bip39: BIP39?) -> [SelfTestResult] {
        guard let bip39 else {
            return [SelfTestResult(name: "BIP-39 wordlist", passed: false, detail: "wordlist unavailable or hash mismatch")]
        }
        var out: [SelfTestResult] = []
        for (index, vector) in SpikeVectors.bip39.enumerated() {
            let entropy = h(vector.entropyHex)
            let encoded = (try? bip39.encode(entropy))?.joined(separator: " ")
            let decoded = try? bip39.decode(vector.phrase)
            let ok = encoded == vector.phrase && decoded == entropy
            out.append(SelfTestResult(
                name: "BIP-39 vector \(index + 1)/\(SpikeVectors.bip39.count) (\(vector.entropyHex.prefix(8))…)",
                passed: ok, detail: "encode=\(encoded == vector.phrase) decode=\(decoded == entropy)"))
        }
        // NFKD: first word in full-width letters, words separated by no-break spaces.
        let zero = SpikeVectors.bip39[0]
        var tokens = zero.phrase.split(separator: " ").map(String.init)
        tokens[0] = SpikeVectors.nfkdFullWidthAbandon
        let decoded = try? bip39.decode(tokens.joined(separator: "\u{00A0}"))
        out.append(SelfTestResult(name: "BIP-39 NFKD (full-width word, no-break spaces)",
                                  passed: decoded == h(zero.entropyHex), detail: ""))
        return out
    }

    // MARK: HKDF-SHA256 (RFC 5869 A.1-A.3)

    static func hkdfTests() -> [SelfTestResult] {
        SpikeVectors.hkdfRFC5869.map { v in
            let okm = SpikeCrypto.hkdf(ikm: h(v.ikmHex), salt: h(v.saltHex), info: h(v.infoHex), length: v.length)
            return SelfTestResult(name: "HKDF \(v.name)", passed: okm.hex == v.okmHex,
                                  detail: "L=\(v.length) got=\(okm.hex.prefix(16))…")
        }
    }

    // MARK: AES-256-GCM known answers (encrypt and decrypt)

    static func gcmTests() -> [SelfTestResult] {
        SpikeVectors.gcm.map { v in
            let key = SymmetricKey(data: h(v.keyHex))
            do {
                let sealed = try SpikeCrypto.sealForTest(h(v.plaintextHex), key: key, nonce: h(v.nonceHex), aad: h(v.aadHex))
                let opened = try SpikeCrypto.openForTest(ciphertext: h(v.ciphertextHex), tag: h(v.tagHex),
                                                         nonce: h(v.nonceHex), key: key, aad: h(v.aadHex))
                let ok = sealed.ciphertext.hex == v.ciphertextHex && sealed.tag.hex == v.tagHex && opened == h(v.plaintextHex)
                return SelfTestResult(name: "AES-GCM \(v.name)", passed: ok,
                                      detail: "ct=\(sealed.ciphertext.hex == v.ciphertextHex) tag=\(sealed.tag.hex == v.tagHex) open=\(opened == h(v.plaintextHex))")
            } catch {
                return SelfTestResult(name: "AES-GCM \(v.name)", passed: false, detail: "\(error)")
            }
        }
    }

    // MARK: AES-256-GCM must reject every modification

    static func gcmNegativeTests() -> [SelfTestResult] {
        // A NIST vector with non-empty plaintext and AAD.
        guard let v = SpikeVectors.gcm.first(where: { !$0.plaintextHex.isEmpty && !$0.aadHex.isEmpty }) else {
            return [SelfTestResult(name: "AES-GCM negative tests", passed: false, detail: "no suitable vector")]
        }
        let key = h(v.keyHex), nonce = h(v.nonceHex), aad = h(v.aadHex), ct = h(v.ciphertextHex), tag = h(v.tagHex)
        func flipped(_ d: Data) -> Data { var c = d; c[c.startIndex] ^= 0x01; return c }

        let cases: [(String, Data, Data, Data, Data, Data)] = [
            ("modified ciphertext", key, nonce, aad, flipped(ct), tag),
            ("modified tag", key, nonce, aad, ct, flipped(tag)),
            ("modified nonce", key, flipped(nonce), aad, ct, tag),
            ("modified AAD", key, nonce, flipped(aad), ct, tag),
            ("wrong key", flipped(key), nonce, aad, ct, tag)
        ]
        var out: [SelfTestResult] = []
        // Control: the unmodified vector must open.
        let control = (try? SpikeCrypto.openForTest(ciphertext: ct, tag: tag, nonce: nonce,
                                                    key: SymmetricKey(data: key), aad: aad)) != nil
        out.append(SelfTestResult(name: "AES-GCM negative control (unmodified opens)", passed: control, detail: ""))
        for (name, k, n, a, c, t) in cases {
            var rejected = false
            var detail = "opened (MUST NOT)"
            do {
                _ = try SpikeCrypto.openForTest(ciphertext: c, tag: t, nonce: n, key: SymmetricKey(data: k), aad: a)
            } catch let error as CryptoKitError {
                if case .authenticationFailure = error {
                    rejected = true
                    detail = "authenticationFailure"
                } else {
                    detail = "rejected with \(error), expected authenticationFailure"
                }
            } catch {
                detail = "rejected with \(error), expected authenticationFailure"
            }
            out.append(SelfTestResult(name: "AES-GCM rejects \(name)", passed: rejected, detail: detail))
        }
        return out
    }

    // MARK: The spike's own derivations and AAD layout

    static func spikeDerivationTests() -> [SelfTestResult] {
        typealias S = SpikeVectors.Spike
        let testKey = h(S.testKeyHex), walletID = h(S.walletIDHex)
        let rootID = SpikeCrypto.rootID(testKey: testKey, walletID: walletID)
        let kek = SpikeCrypto.kek(testKey: testKey, walletID: walletID)
        let kekBytes = kek.withUnsafeBytes { Data($0) }
        let aad = SpikeCrypto.aad("passcodeprobe/dek", walletID, rootID)
        var out = [
            SelfTestResult(name: "Spike root-id derivation", passed: rootID.hex == S.rootIDHex, detail: ""),
            SelfTestResult(name: "Spike dek-kek derivation", passed: kekBytes.hex == S.kekHex, detail: ""),
            SelfTestResult(name: "Spike DEK AAD layout", passed: aad.hex == S.dekAADHex, detail: "")
        ]
        do {
            let sealed = try SpikeCrypto.sealForTest(h(S.dekHex), key: kek, nonce: h(S.nonceHex), aad: aad)
            out.append(SelfTestResult(name: "Spike DEK wrap (fixed nonce)",
                                      passed: sealed.ciphertext.hex == S.wrappedDEKCiphertextHex && sealed.tag.hex == S.wrappedDEKTagHex,
                                      detail: ""))
        } catch {
            out.append(SelfTestResult(name: "Spike DEK wrap (fixed nonce)", passed: false, detail: "\(error)"))
        }
        return out
    }
}
