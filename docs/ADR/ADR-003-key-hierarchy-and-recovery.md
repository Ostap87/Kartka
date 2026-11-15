# ADR-003 — Key hierarchy and recovery

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0). **Partly superseded by [ADR-008](ADR-008-recovery-model.md)** (accepted 2026-11-07): the phrase encodes WRK itself; the recovery KEK and the recovery-wrapped WRK are removed; recovery paths and rotation are redefined. A1, the BIP-39 encoding and the DEK layer stand.
- **Related:** ARCHITECTURE §8–§10, SECURITY §6, §8, OQ-02, OQ-03, OQ-04, OQ-19, ADR-008

## Context

Data keys must be available only to the device owner, survive device loss via a user-held secret, support rotation, and never be escrowed by a server. CryptoKit provides AES-GCM, HKDF, Secure Enclave P-256, X25519, HPKE (iOS 17+) but no PBKDF2/Argon2 or mnemonic support [F-10].

## Problem

How are keys generated, protected on device, recovered on a new device, and rotated — and how is "authentication" tied to actual key availability?

## Alternatives

**Device protection**
- A1. Secure Enclave P-256 key (`.privateKeyUsage + .userPresence`) ECIES-wrapping the root key. ✔
- A2. Random key in Keychain with `SecAccessControl(.userPresence)` — also hardware-gated by the Keychain, but the key material enters app memory on every read; SE key never does.
- A3. LocalAuthentication boolean + key in Keychain without ACL — rejected (bypassable; prompt §7.5).

**Recovery secret**
- B1. BIP-39 English mnemonic as *encoding* of 256-bit random entropy; HKDF-SHA-256 to derive the recovery KEK. ✔
- B2. Full BIP-39 seed derivation (PBKDF2-HMAC-SHA512, 2048 iterations) — designed for HD crypto wallets and low-entropy passphrases; adds cost without security for machine-generated 256-bit entropy.
- B3. User password + Argon2id — weaker (human-chosen), requires libsodium/WASM.
- B4. Printable recovery key (Base32 groups) — simpler encoding but no wordlist error resilience, worse transcription.

**Hierarchy**
- C1. Random WRK wrapped separately by device key and recovery KEK; DEKs wrapped by WRK. ✔
- C2. WRK derived directly from recovery entropy — phrase replacement would require full re-encryption.

## Decision

A1 + B1 + C1. 24-word phrase (256-bit), decided in OQ-02 on 2026-11-07. Re-display of the phrase allowed (OQ-04, decided 2026-11-07). No escrow, no server recovery. **Per ADR-008 (accepted 2026-11-07)**, B1's KDF step and C1's recovery wrap are replaced: the phrase is the BIP-39 encoding of WRK itself and is reconstructed for display; nothing recovery-related is stored. Note: C2's rejection reason ("phrase replacement would require full re-encryption") does not hold, because data is encrypted under DEKs, not WRK; ADR-008 relies on this.

## Rationale

- Unlock is a cryptographic operation inside the Secure Enclave after biometric/passcode verification by the SE itself.
- Separating WRK from both wrapping keys makes phrase replacement and device replacement cheap re-wraps.
- BIP-39 is a documented, MIT-licensed standard [F-18] with checksum and a well-known wordlist; using it only as an encoding keeps the KDF web-compatible (HKDF in WebCrypto).
- 256-bit entropy makes offline brute force of backups infeasible (T-10).

## Consequences

- (+) Hardware-bound unlock; cheap rotations; documented, re-implementable recovery.
- (−) Not interoperable with crypto-wallet tooling (intentional; documented to avoid user confusion: "this is not a cryptocurrency seed").
- (−) Device passcode required (SE ACL); removing the passcode deletes the device wrap ⇒ recovery phrase needed (recovery paths: SECURITY §6.5).
- (−) Simulator has no Secure Enclave ⇒ software key store behind the same protocol, compiled only in Debug/UITest.
- (−) Users can lose both phrase and device ⇒ permanent loss (accepted RR-4; strong onboarding messaging).
