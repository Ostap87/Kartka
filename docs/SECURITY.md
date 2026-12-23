# Kartka — Security Architecture

| | |
|---|---|
| Document | SECURITY.md |
| Version | 1.0 (Stage 0 baseline) |
| Date | 2026-11-07 |
| Status | **Approved 2026-11-07** (Stage 0 + ADR-008). Normative. External security review before 1.0 (OQ-23); recovery implementation gated by SPIKE-01 |
| Related | [ARCHITECTURE.md §7–§10](ARCHITECTURE.md), [THREAT_MODEL.md](THREAT_MODEL.md), [ADR-002](ADR/ADR-002-local-encryption.md), [ADR-003](ADR/ADR-003-key-hierarchy-and-recovery.md) |

This document is **normative** for all cryptographic formats. An independent implementation (e.g. the Stage 6 web app) must be possible from this document alone. Any change to a byte layout, label or parameter requires a new format version and an ADR.

---

## 1. Security objectives

| ID | Objective |
|---|---|
| SO-1 | **Confidentiality at rest:** wallet data on the device, in backups, exports and (R2) cloud storage is unreadable without keys the user controls. |
| SO-2 | **Integrity:** any modification, truncation, reordering or substitution of stored or backed-up data is detected before use. |
| SO-3 | **No trusted server:** no party other than the user's devices ever holds plaintext or decryption keys. No escrow. |
| SO-4 | **Local access control:** opening the wallet requires the device owner (biometry or passcode), enforced by hardware, not by app logic. |
| SO-5 | **Recoverability:** a user with the recovery phrase and any copy of the wallet database (this device, an iPhone device backup, or a `.cwbackup` file) can open the wallet on any supported device. The phrase alone, with no copy of the database, recovers nothing (§6.5). |
| SO-6 | **Minimal exposure:** sensitive values never appear in logs, notifications, Spotlight, app switcher snapshots, or network traffic. |
| SO-7 | **Privacy:** no tracking, analytics or third-party data collection. |

Engineering target: **OWASP MAS testing profile MAS-L2** (the MASVS v2 successor of "Level 2") plus **MAS-P** (privacy) for MASVS v2.1 controls [ARCHITECTURE F-17]. **Not** a certification claim. MAS-R (resilience/anti-tampering) is explicitly not targeted (§11).

## 2. Security boundaries

```mermaid
flowchart LR
    subgraph TB1["TB-1 Secure Enclave"]
        DK[Device private key]
    end
    subgraph TB2["TB-2 App process (unlocked)"]
        KM[Keys in memory] --- PT[Plaintext model + index]
    end
    subgraph TB3["TB-3 App container on disk (Data Protection: Complete)"]
        DB[(Ciphertext DB)] --- AT[(Ciphertext files)]
    end
    subgraph TB4["TB-4 Keychain (WhenPasscodeSetThisDeviceOnly)"]
        WD[WRK wrapped by device key]
    end
    subgraph TB5["TB-5 Outside the device"]
        BK[Backups / exports / cloud] 
    end
    DK -- "ECIES unwrap after user presence" --> KM
    WD --> KM
    KM -- "AEAD seal/open" --> DB
    KM -- "AEAD seal" --> BK
```

- Only TB-1 and TB-2 ever hold key material; only TB-2 holds plaintext.
- TB-3/TB-4/TB-5 are assumed readable by an attacker in the threat model; confidentiality and integrity must hold regardless.

## 3. Cryptographic algorithms and parameters

| Use | Algorithm | Parameters | Implementation |
|---|---|---|---|
| Record & key encryption | AES-256-GCM | 96-bit random nonce, 128-bit tag | CryptoKit `AES.GCM` |
| File/backup encryption | AES-256-GCM in STREAM segmentation (§4.3) | 64 KiB segments | CryptoKit + framing |
| Key derivation from high-entropy secrets | HKDF-SHA-256 (RFC 5869) | 32-byte output; labels in §3.1 | CryptoKit `HKDF<SHA256>` |
| Password-based key derivation (export passwords only) | PBKDF2-HMAC-SHA-256 | **600,000** iterations (OWASP), 16-byte random salt, 32-byte output; iteration count stored per file | CommonCrypto `CCKeyDerivationPBKDF` |
| Device key | NIST P-256 in Secure Enclave | `kSecAttrTokenIDSecureEnclave`, ACL §8.1 | Security framework |
| Device wrapping of WRK | ECIES `eciesEncryptionCofactorVariableIVX963SHA256AESGCM` | Apple-defined format, device-local only | `SecKeyCreateEncryptedData` |
| Header MAC (backup) | HMAC-SHA-256 | 32-byte key from HKDF | CryptoKit `HMAC<SHA256>` |
| Integrity digests (manifests) | SHA-256 | — | CryptoKit |
| Mnemonic encoding | BIP-39 English wordlist (MIT) | Encodes the 256-bit WRK directly (§6.2): 8-bit checksum, 24 words; BIP-39 seed derivation **not** used | In-house |
| Future: pairing / groups | X25519, HPKE (RFC 9180, DHKEM-X25519-HKDF-SHA256, HKDF-SHA256, AES-256-GCM), Ed25519 | — | CryptoKit (`HPKE` iOS 17+) |
| Randomness | OS CSPRNG | — | `SecRandomCopyBytes`, `SymmetricKey(size:)` |

Not used: custom ciphers, ECB/CBC without MAC, SHA-1 (except where Apple's pkpass format mandates it for manifests), MD5, `arc4random` for keys, `Double` for money.

### 3.1 Domain-separation labels (HKDF `info`)

All labels are ASCII, prefixed `cw/v1/`. A label is never reused for a different purpose. HKDF is RFC 5869 with SHA-256; output length L = 32 bytes unless stated. **WRK is never used directly as a cipher or MAC key**; every use goes through one of these labels.

| Label | IKM | Salt | Output use |
|---|---|---|---|
| `cw/v1/root-id` | WRK | walletID (16 bytes) | 16-byte root identifier (`root_id`), §6.2 |
| `cw/v1/dek-kek` | WRK | walletID | Key-encryption key for DEKs (`KEK_dek`) |
| `cw/v1/backup-key` | WRK | backupID (16 bytes) | Backup payload key |
| `cw/v1/backup-mac` | WRK | backupID | Backup header MAC key |
| `cw/v1/file-key` | DEK (attachments) | 32-byte random file salt | Per-file STREAM key |
| `cw/v1/export-key-mac` | export key | exportID | Export header MAC key |
| `cw/v1/pairing` (R2) | X25519 shared secret | transcript hash | Pairing channel key |

## 4. Envelope formats

### 4.1 Record envelope `CWE1` (single-shot)

```
offset size  field
0      3     magic       = 0x43 0x57 0x45 ("CWE")
3      1     version     = 0x01
4      1     alg         = 0x01 (AES-256-GCM)
5      16    key_id      (DEK: random 128-bit ID; KEK_dek: root_id, §6.2)
21     12    nonce       (random)
33     n     ciphertext
33+n   16    tag
```

- **AAD** = bytes `[0, 33)` (the header) ‖ `context`, where `context` is supplied by the caller and **not stored**:

| Object | context (binary concatenation) |
|---|---|
| Item part | `"cw/v1/item"` ‖ walletID(16) ‖ itemID(16) ‖ part(1: 0x01 header, 0x02 body, 0x03 secrets) ‖ schema_v(u16 BE) |
| Receipt part, contact card part (added 2026-12-23 with the single `records` table, DATA_MODEL §8) | `"cw/v1/receipt"` or `"cw/v1/contact"` ‖ walletID(16) ‖ recordID(16) ‖ part(1) ‖ schema_v(u16 BE) — same layout as an item part, different label |
| Category / tag | `"cw/v1/cat"` or `"cw/v1/tag"` ‖ walletID ‖ id ‖ schema_v |
| Wrapped DEK (sealed with `KEK_dek`) | `"cw/v1/dek"` ‖ walletID ‖ key_id(of wrapped DEK) ‖ purpose(1) ‖ key_version(u32 BE) ‖ root_id(16) ‖ root_generation(u32 BE) |
| Attachment metadata | `"cw/v1/att-meta"` ‖ walletID ‖ attachmentID |
| Attachment content (CWS1 stream, §4.3) | `"cw/v1/att"` ‖ walletID ‖ attachmentID — added 2026-12-23: the table had no context for the content stream; this is the value used in `TestVectors/crypto-v1.json` |

Effect: moving a ciphertext to another row, item, part, wallet, or presenting it as a different schema version fails authentication.

- **Plaintext** = canonical CBOR (RFC 8949 §4.2.1 deterministic encoding) of the record part, followed by **padding** (§5.3).

### 4.2 Wrapped key structure (CBOR map, canonical)

```
{ 1: 1,                       ; struct version
  2: "A256GCM",               ; wrap alg
  3: kdf_id,                  ; "none" | "hkdf-sha256" | "pbkdf2-sha256"
  4: kdf_params,              ; map with unsigned keys, see below; absent when kdf_id is "none"
  5: wrapped_key_id (bstr16),
  6: key_purpose (uint),      ; 2 items, 3 attachments, 4 aux, 5 export, 16 group(F); value 1 is reserved (the root is never stored as a WrappedKey, §6.2)
  7: key_version (uint),
  8: envelope (bstr)          ; CWE1 envelope of the 32 raw key bytes
}
```

Made exact on 2026-12-23 (owner decision O-08); before that the keys of `kdf_params` were not defined.

- `kdf_params` is a canonical CBOR map with **unsigned integer keys**, like every other structure here: `1` salt (bstr), `2` iterations (uint), `3` info (tstr).
- Which keys are present depends on `kdf_id`:

| `kdf_id` | Field 4 | Used for |
|---|---|---|
| `"none"` | **absent** (not an empty map) | Wrapped DEKs: the wrapping key `KEK_dek` is derived as §6.2 says, nothing is stored about it |
| `"hkdf-sha256"` | `{1: salt, 3: info}` | Reserved; not written by 1.0 |
| `"pbkdf2-sha256"` | `{1: salt (16 bytes), 2: iterations}` | Password-protected export (deferred to R3, SPEC FR-096) |

- All eight fields other than 4 are required. A reader rejects: a `struct version` other than 1, an unknown `alg` or `kdf_id`, a key that is not listed, a missing required field, a field 4 that does not match the table, a `wrapped_key_id` that is not 16 bytes, and non-canonical encoding. Unlike item records, unknown fields are **not** preserved here: a key structure the app does not fully understand must not be used.
- `TestVectors/crypto-v1.json` has the encoded structure of a wrapped DEK under `wrappedDEK.wrappedKeyCBOR`.

### 4.3 Streaming envelope `CWS1` (attachments, backups, exports)

Construction follows the STREAM nonce-based segmentation (Hoang, Reyhanitabar, Rogaway, Vizár 2015) as used by Google Tink's `AES-GCM-HKDF-Streaming`:

```
header: "CWS" | 0x01 | alg 0x01 | key_id(16) | salt(32) | nonce_prefix(7) | segment_size(u32 BE)
segments: for i in 0..N-1:
   nonce_i = nonce_prefix(7) ‖ i (u32 BE) ‖ last(1: 0x00 or 0x01)
   seg_i   = AES-256-GCM(K_f, nonce_i, plaintext_i, aad = header ‖ context)
K_f = HKDF-SHA256(ikm = DEK or backup key, salt = salt, info = "cw/v1/file-key")
```

- Every segment except the last has exactly `segment_size` plaintext bytes; the last segment has `last = 0x01` and may be shorter (including empty). Truncation, reordering, and extension are detected.
- A fresh 32-byte salt per file ⇒ a fresh key per file ⇒ nonce reuse across files is impossible.

### 4.4 Nonce policy

- Single-shot envelopes: 96-bit nonces from the CSPRNG. NIST SP 800-38D bounds random-nonce GCM to 2³² invocations per key; we rotate each DEK at **2³⁰ seals** (persistent counter in `key_registry`, incremented in the same transaction as the write). A realistic wallet will never reach this; the counter exists to make the bound enforced rather than assumed.
- Streaming: deterministic nonces under a per-file key (§4.3).
- **Never** derive a nonce from time, row IDs or counters under a long-lived key.

### 4.5 Test vectors

**Status 2026-12-23:** `TestVectors/crypto-v1.json` exists. It is written by `TestVectors/generate-crypto-v1.js`, an implementation of §3.1, §4.1, §4.3, §5.3, §6.2 and §7.1 in Node.js built-in `crypto`, independent of any Swift code (owner authorization of 2026-12-23). The generator first checks itself against RFC 5869 A.1, GCM test case 14, RFC 4231 case 2 and three BIP-39 reference vectors, and refuses to write if one fails. The file lists the reading of the specification it had to choose where the text was not exact (`interpretations`); those must be confirmed or corrected before `CWCrypto` is written. Not covered: the full backup payload. On 2026-12-23 the owner confirmed the readings listed in the file (padding always adds `0x80`; the attachment content context) and §4.2 was made exact, so the `WrappedKey` structure is covered too. No Swift code has been compared with the file yet.

Stage 1 delivers `TestVectors/crypto-v1.json`: for each format (CWE1, CWS1, wrapped DEK under `KEK_dek`, recovery: WRK ↔ 24 words → `root_id`, `KEK_dek`, backup header + MAC, wrong-phrase and wrong-generation cases), inputs (keys, nonces via injected RNG, plaintext, context) and expected bytes. The Swift test suite and (Stage 6) the TypeScript suite must both pass the same file. Plus RFC 5869 HKDF vectors, NIST GCM vectors (CAVP), and BIP-39 reference vectors (entropy ↔ mnemonic only).

## 5. Local storage protection

### 5.1 Layers

1. **Application-layer AEAD** (this document): all S1–S3 data.
2. **iOS Data Protection** `NSFileProtectionComplete` on DB, WAL, SHM, attachments, snapshots: unreadable while the device is locked.
3. **Keychain** items `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` (WRK⟨device⟩) — not included in device backups, deleted if the passcode is removed.

### 5.2 What is in clear on disk (accepted leakage)

Item/attachment UUIDs, ciphertext lengths (bucketed), row counts, local revision counters, key IDs, schema versions, file timestamps, existence of the app and its Keychain items. Not in clear: item kinds, organizations, names, numbers, dates, categories, tags, flags, images, notes, PINs.

### 5.3 Padding

Each plaintext is padded with ISO/IEC 7816-4 (`0x80` then `0x00…`) to the next multiple of **256 bytes** (header, body, secrets each). Attachments are padded to the next multiple of 4 KiB. Limits size-based inference (e.g. "this item has a PIN" or "image present").

### 5.4 Temporary data

- No plaintext temp files. Image processing (scanner, Photos import) works in memory; `PHPicker` results are loaded as `Data`, never written to `tmp/`.
- `UIImage` caches, barcode render caches, the search index and decrypted models are purged on lock (`LockController.didLock`).
- `URLCache` disabled for the app's sessions (R2).
- SQLite `PRAGMA secure_delete=ON` (ciphertext only, but reduces residual pages), `temp_store=MEMORY`.

## 6. Key management

Hierarchy and lifecycle: [ARCHITECTURE §8, §10](ARCHITECTURE.md).

Decision record: [ADR-008](ADR/ADR-008-recovery-model.md) (recovery scheme 1). This section is normative.

### 6.1 Generation
All symmetric keys: 32 bytes from the OS CSPRNG (`SecRandomCopyBytes`). DEK key IDs: 16 random bytes. Wallet ID: 16 random bytes, generated once at onboarding, never changes (not secret).

### 6.2 Root key and recovery phrase (recovery scheme 1)

**The recovery phrase is the BIP-39 encoding of the Wallet Root Key itself.** The phrase is reconstructed from WRK whenever it must be shown; no separate copy of the phrase or of any recovery entropy is stored, encrypted or not.

| Item | Definition | Length | Stored where |
|---|---|---|---|
| WRK | CSPRNG at onboarding or phrase replacement | 32 bytes | Never stored in plaintext. Only as `WRK⟨device⟩` (Keychain) and as the user's written phrase |
| Phrase | BIP-39 English: checksum = first byte (8 bits) of SHA-256(WRK); the 264 bits WRK ‖ checksum are split into 24 × 11-bit big-endian indices into the English wordlist | 24 words | User only (paper). Never on disk |
| `root_id` | `HKDF-SHA256(ikm=WRK, salt=walletID, info="cw/v1/root-id", L=16)` | 16 bytes | `meta.root_id`, backup header, `key_id` of every wrapped DEK. Not secret |
| `root_generation` | Counter: 1 at onboarding, +1 on every phrase replacement | u32 | `meta.root_generation`, backup header, wrapped-DEK AAD. Not secret |
| `KEK_dek` | `HKDF-SHA256(ikm=WRK, salt=walletID, info="cw/v1/dek-kek", L=32)` | 32 bytes | Never stored; derived at unlock |
| Wrapped DEK | `WrappedKey` (§4.2), `kdf_id "none"`, envelope = `CWE1(key = KEK_dek, key_id = root_id, plaintext = 32-byte DEK, context = "cw/v1/dek" ‖ walletID ‖ dek_key_id ‖ purpose ‖ key_version ‖ root_id ‖ root_generation)` | 32-byte key + CWE1 overhead | `key_registry.wrapped_key`; copied verbatim into backups |
| `WRK⟨device⟩` | `SecKeyCreateEncryptedData(SE public key, .eciesEncryptionCofactorVariableIVX963SHA256AESGCM, WRK)` | Apple-defined | Keychain, `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`, together with `root_id` and `root_generation` as item attributes |
| Backup keys | `backup-key`, `backup-mac` from WRK with salt = backupID (§3.1, §7) | 32 bytes | Never stored |
| `recovery_scheme` | `1` = this table. Readers keep scheme 1 forever; a new scheme needs a new ADR and a new phrase | u8 | `meta.recovery_scheme`, backup header |

Rules:
- **Nonces:** every CWE1 seal (DEK wraps included) uses a fresh 96-bit CSPRNG nonce (§4.4). `KEK_dek` seals at most a few DEKs per root generation, far below any GCM bound. The device wrap uses Apple's ECIES, whose ephemeral key makes every encryption distinct.
- **AAD:** wrapped DEKs bind wallet, DEK identity, purpose, version, root and generation (table above). Apple's ECIES offers no caller AAD; instead, after every device unwrap the app recomputes `root_id` from the unwrapped WRK and **rejects** it unless it equals `meta.root_id`. That detects a swapped or stale Keychain item.
- **No circularity:** WRK is never encrypted under a key derived from itself.
- **Confirmation:** a phrase is "confirmed" once the user re-enters selected words correctly. At onboarding, confirmation may be postponed (OQ-03); `.cwbackup` creation is blocked until it is done (FR-111). On phrase replacement, confirmation is mandatory before commit (§6.6).
- **Memory:** WRK lives in memory only while the wallet is unlocked (as before). The 24 words exist in memory only while displayed or being typed. The view uses a dedicated non-copyable text rendering (no `TextField` with autocorrect/predictive input; `UITextInputTraits` disabled; secure entry for recovery input fields to avoid keyboard learning).
- **Showing the phrase again** (FR-116, J-12): fresh device authentication → SE unwrap → WRK → check `root_id` → encode → display. Nothing is decrypted from storage except WRK itself.
- No passphrase extension (BIP-39 "25th word"). BIP-39 seed derivation (PBKDF2) is not used: WRK is 256 machine-generated bits, so stretching adds nothing.

### 6.3 Unlock sequence (normal)

1. `LAContext` created with localized reason; `touchIDAuthenticationAllowableReuseDuration = 0`.
2. `SecKeyCreateDecryptedData(deviceKey, .eciesEncryptionCofactorVariableIVX963SHA256AESGCM, WRK⟨device⟩)` with `kSecUseAuthenticationContext` → SE requires user presence → WRK.
3. Recompute `root_id`; mismatch with `meta.root_id` ⇒ treat as "device key unavailable" (§6.5).
4. Derive `KEK_dek`; unwrap DEKs from `key_registry` (AEAD, context-bound).
5. Open store, build index. Errors at any step ⇒ locked state; no partial unlock.

### 6.4 Device-bound and portable material

**Design rule:** the app never relies on a Secure Enclave key or a Keychain item surviving passcode removal, device erase, device migration, or restore from any backup. Every such event ends in the phrase path (§6.5).

| Material | Device-bound? | Survives passcode removal | In iPhone device backup | Restored to a new device | Source |
|---|---|---|---|---|---|
| SE private key | Yes | Treat as **no** | Treat as **no** | **No** | Partial: Apple says Secure Enclave hardware keys can't be extracted (ARCH F-23); app-key specifics not confirmed |
| `WRK⟨device⟩` Keychain item (`WhenPasscodeSetThisDeviceOnly`) | Yes | **No**: class keys discarded | **No**: "aren't backed up" | **No** | Verified (ARCH F-22) |
| Wallet database (ciphertext, `NSFileProtectionComplete`) | No (portable) | **Unverified** (F-24) | Yes, unless excluded (OQ-06) | Yes, with restored backup; protection class **unverified** (F-24) | — |
| `.cwbackup` file | No (portable) | n/a | n/a | Yes (user moves the file) | — |
| Phrase (= WRK) | No (user-held) | Yes | Never stored | Yes | — |
| `wallet_id`, `root_id`, `root_generation`, `recovery_scheme` | No (inside the database and backups) | With the database | With the database | With the database | — |

### 6.5 Recovery behavior

**Recovery rule:** phrase + any copy of the wallet database = wallet. The phrase without any copy recovers nothing.

| # | Situation | What the app detects | Behavior |
|---|---|---|---|
| R-1 | Original device, Face ID / passcode available | `WRK⟨device⟩` present, unwrap succeeds, `root_id` matches | Normal unlock (§6.3). Phrase not involved |
| R-2 | Original device after passcode removal | Database present, `WRK⟨device⟩` missing or unwrap fails; `LAContext` reports no passcode | 1) Screen: "Set a device passcode to continue". The wallet is never opened on a passcode-less device (SEC-011). 2) After a passcode exists: phrase entry. 3) WRK = decode(phrase); `root_id` must equal `meta.root_id`. 4) Unwrap all DEKs and decrypt one record of each kind as a check. 5) Create a new SE key and write `WRK⟨device⟩` (two-phase, §6.6). **If the database is unreadable** (F-24 false): recovery on the original device requires a `.cwbackup` **and** the phrase (R-4); without a backup file the data is lost. **The file protection class is never weakened** (e.g. to `CompleteUntilFirstUserAuthentication` or `None`) to make this path work |
| R-3 | Encrypted iPhone backup restored to a new device (or the same device after erase) | Database present (OQ-06 include), no usable `WRK⟨device⟩` | Same as R-2 steps 2–5. If the database was excluded from backups or is unreadable: fresh-install screen with "Restore from backup file" (R-4) |
| R-4 | `.cwbackup` restored to a new device | No local wallet; user picks "I already have a wallet" | Phrase entry → pick file → validation §7.2 in order → summary → Restore → new SE key. On a device that already has a wallet: Replace (pre-restore snapshot, step-up auth) or Merge (FR-103) |
| R-5 | No copy of the database exists | — | Unrecoverable even with the phrase. Onboarding states this |

**Failed recovery** (applies to R-2, R-3, R-4):

| Failure | Detection | Message (en draft) | State change |
|---|---|---|---|
| Word not in the English list | Wordlist lookup per word (first 4 letters are unique in BIP-39) | "Word 7 isn't a recovery word." Field highlighted | None |
| Checksum wrong | BIP-39 checksum | "These words contain a typo. Check each word against your paper." | None |
| Valid phrase, wrong wallet or wrong generation | Derived `root_id` ≠ stored/header `root_id` | "This phrase doesn't open this wallet. If you replaced your phrase, use the one that was current when this copy was made." (Generation number shown when the target is a backup) | None |
| `root_id` matches but a DEK or record fails to decrypt | AEAD failure | "This copy of your wallet is damaged." Offer `.cwbackup` restore | None; quarantine per ARCH §5 |
| App killed during re-enrolment | Pending Keychain item on next launch | Silent repair: keep the item whose WRK yields `meta.root_id`, delete the other | — |

- No attempt counter, delay or wipe: the phrase is 256-bit, so guessing is infeasible, and a wipe-after-N would let a thief destroy the wallet (OQ-20).
- Nothing about the entered words is logged; the input buffer is overwritten after each attempt.

### 6.6 Phrase replacement and key rotation

| Operation | Trigger | Effect on phrase | Steps |
|---|---|---|---|
| **DEK rotation** | Seal counter ≥ 2³⁰, user request, part of phrase replacement | None | ARCHITECTURE §10 (new DEK, background re-encryption, old DEK retired) |
| **Phrase replacement = root rotation** (the only root rotation) | Phrase may be exposed; device may be compromised; (R2) a device is removed | **New phrase** | 1) Fresh device auth → WRK. 2) Generate WRK′; show its 24 words; **mandatory confirmation**. 3) One SQLite transaction: re-wrap every DEK under `KEK_dek′` (`root_id′`, generation + 1); update `meta.root_id`, `meta.root_generation`; mark all DEKs for rotation. 4) Keychain two-phase: write `WRK′⟨device⟩` as pending → commit DB → promote pending → delete old. 5) Background DEK rotation re-encrypts all records and attachments (an attacker holding old DEKs from an old copy can't read records written after this completes). 6) Prompt a new `.cwbackup` and recommend deleting older backups |
| **Device key replacement** | R-2, R-3, user request | None | New SE key; `WRK⟨device⟩` re-written two-phase; `root_id` checked |

**Why every root rotation changes the phrase:** each trigger implies the old WRK or the old phrase may be known to someone. Because the phrase *is* WRK, a rotation that kept the old phrase would protect nothing. (The superseded design that stored the phrase encrypted under WRK had the same property but hid it.)

**Phrase replacement does not revoke old copies (RR-8).** Copies made earlier can't be modified retroactively:
- `.cwbackup` files made earlier still open with the previous phrase.
- iPhone device backups made earlier contain the wallet database whose data keys are protected under the previous root key, so they still open with the previous phrase. (They don't contain the Keychain device wrap, F-22.)
- The app cannot guarantee that earlier device backups no longer hold recoverable old key material.

**Required wording** on the replace-phrase screen, before confirmation (en draft; final copy localized):
> "Your new phrase protects this iPhone and all **new** backups. Backups you made before — Kartka backup files and iPhone backups — can still be opened with your **old** phrase. Changing the phrase does not change or revoke them. Create a new backup now, and delete old backups you no longer need."

After commit, the app MUST offer "Create backup now". It MUST NOT use words like "revoke", "invalidate" or "secure your old backups".

### 6.7 Lock and memory hygiene

- Lock triggers: auto-lock timeout elapsed, user taps Lock, `protectedDataWillBecomeUnavailable` (device locked) — immediate regardless of timeout, app termination.
- Auto-lock timing: on `sceneDidEnterBackground` record time; a background task (≤ ~30 s allowed by iOS) wipes keys if the timeout is ≤ 30 s. For longer timeouts the process may be suspended with keys in memory; on resume the elapsed time is checked before any UI is shown. **Limitation:** keys can reside in a suspended process's memory for up to the chosen timeout; only an attacker with arbitrary memory read on the device (i.e. a compromised OS) can exploit this. Default timeout 1 min.
- Wiping: drop all references to `SymmetricKey` (CryptoKit zeroes its storage on deallocation [implementation behavior, U]), overwrite our own `[UInt8]`/`Data` buffers with `memset_s` before release, clear caches. Swift copy-on-write may leave copies; we minimize copies by keeping raw key bytes only inside CryptoKit types. Documented as best effort (SEC-005).

## 7. Backup encryption

### 7.1 `.cwbackup` layout

```
0      8      magic "CWBACKUP"
8      2      container version (u16 BE) = 1
10     4      header length H (u32 BE), H ≤ 16 KiB
14     H      header: canonical CBOR map
                1: format_version (1)
                2: created_at (RFC 3339 UTC string)
                3: app_version (string)
                4: schema_v (uint)
                5: wallet_id (bstr16)
                6: backup_id (bstr16)
                7: root_id (bstr16) — identifies the phrase generation that opens this file (§6.2); no wrapped root key is stored
                8: payload_alg "CWS1"
                9: payload_key_derivation {kdf:"hkdf-sha256", info:"cw/v1/backup-key", salt: backup_id}
               10: item_count_hint (optional; OQ-07)
               11: root_generation (uint)
               12: recovery_scheme (uint) = 1
14+H   32     header_mac = HMAC-SHA256(K_mac, bytes[0, 14+H)), K_mac = HKDF(WRK, backup_id, "cw/v1/backup-mac")
…             CWS1 stream (context = "cw/v1/backup" ‖ wallet_id ‖ backup_id) of a CBOR sequence:
                manifest {record_count, attachment_count, per-record SHA-256 of plaintext, schema_v per record}
                key_registry entries (DEKs wrapped under KEK_dek, as stored)
                records (as stored envelopes — no re-encryption needed)
                attachments (as stored CWS1 blobs)
```

Records and attachments are copied **as their existing ciphertext** inside the outer stream (double encryption): fast backups, and the outer layer hides counts/sizes/IDs from the storage provider.

### 7.2 Validation before restore (all must pass before any write)

1. Magic and container version supported (else "made by a newer version").
2. Header length H ≤ 16 KiB and ≤ file size; header is canonical CBOR, map depth ≤ 4, only known field types; `recovery_scheme` supported.
3. Obtain WRK: if the device is unlocked and header `root_id` = `meta.root_id`, use the in-memory WRK (same wallet and generation, no phrase). Otherwise ask for the phrase, decode, and require derived `root_id` = header `root_id`.
4. Verify `header_mac` (constant-time compare).
5. Stream-decrypt into a staging database inside the app container (`NSFileProtectionComplete`), never into the live wallet; verify every segment tag and the final-segment flag. Declared lengths are checked against remaining file size before allocation.
6. Verify manifest counts and per-record digests; unwrap every DEK under `KEK_dek` and decrypt every record.
7. Only then: Replace (after automatic pre-restore snapshot, atomic swap) or Merge.

**Malformed or hostile backup behavior.** On any failure the staging database is deleted, the live wallet is untouched, and nothing is logged beyond the error code.

| Code | Cause | Detected at step | Message (en draft) |
|---|---|---|---|
| BK-01 | Not a Kartka backup (magic) | 1 | "This file isn't a Kartka backup." |
| BK-02 | Newer container/format/scheme version | 1–2 | "This backup was made by a newer version. Update the app." |
| BK-03 | Header malformed or over limits | 2 | "This backup is damaged." |
| BK-04 | Phrase doesn't match `root_id` | 3 | §6.5 wrong-wallet/generation message |
| BK-05 | Header MAC fails (header altered) | 4 | "This backup has been changed or damaged and can't be used." |
| BK-06 | Segment tag fails, segments reordered/spliced, file truncated (no final flag) or extended | 5 | Same as BK-05 |
| BK-07 | Manifest count/digest mismatch, DEK or record decrypt failure | 6 | Same as BK-05 |
| BK-08 | Not enough storage for staging | 5 | "Not enough space to check this backup. Free up N MB." |

### 7.3 Password-protected exports `.cwexport`

Same container with: header fields 7, 11, 12 (`root_id`, `root_generation`, `recovery_scheme`) replaced by `export_wrap` (WrappedKey with `kdf_id = "pbkdf2-sha256"`, 600,000 iterations, 16-byte salt) protecting a random **export key**; records are **re-encrypted** under the export key (the wallet's WRK/DEKs are never included). Password strength: minimum 10 characters, strength meter; warning that a weak password is the only protection. Argon2id upgrade path: OQ-11.

### 7.4 Plaintext exports (JSON/CSV)

Allowed only after device authentication + warning; written via the document picker (never to a shared container), PINs excluded unless opted in; file name does not contain organization names.

## 8. Authentication

### 8.1 Secure Enclave key access control

```
SecAccessControlCreateWithFlags(
  kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly,
  [.privateKeyUsage, .userPresence])
```

- `.userPresence` = biometry **or** device passcode; survives biometric enrolment changes (avoids lock-outs).
- **Alternative (OQ-19):** `.biometryCurrentSet` OR passcode — invalidates biometric path when fingerprints/faces change (protects against an attacker who enrols their own face after learning the passcode). Because the passcode already grants enrolment, the security gain is small; usability cost is real.
- No passcode on device ⇒ SE key with this ACL cannot be created ⇒ onboarding explains and stops (SEC-011). If the passcode is later removed, iOS discards the class keys of `…WhenPasscodeSetThisDeviceOnly` items [ARCH F-22], so `WRK⟨device⟩` becomes useless. The wallet then follows recovery path R-2 (§6.5): set a passcode, enter the phrase, re-enrol a new SE key. Onboarding text explains this. **[U]** That the database file stays readable after passcode removal is unverified and is a Stage 1 device check (F-24).

### 8.1a "Protected by the iPhone lock only" mode (FR-118, ADR-009)

Off by default. When the user turns it on (after device authentication and a warning):

- `WRK⟨device⟩` is re-wrapped to a second Secure Enclave key created with `[.privateKeyUsage]` only (no `.userPresence`), still `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`. The first key and its wrap are deleted. Turning the mode off does the reverse.
- The root key therefore still never leaves the device, is still unusable when the device is locked, on another device, in a backup, or after the passcode is removed. What changes: while the iPhone is unlocked, opening the app needs no further proof of presence.
- Sensitive operations (FR-118 list) still call `LAContext.evaluatePolicy(.deviceOwnerAuthentication)`. **In this mode that check is a decision made by the app, not a property of the key**: code running as the app while the device is unlocked could skip it. In the default mode the key itself enforces presence.
- Nothing is weakened for users who leave the mode off.
- **[U]** That a Secure Enclave key without `.userPresence` and with this accessibility class behaves as described (usable only while unlocked, lost on passcode removal, never restored to another device) is taken from Apple's documentation of the accessibility classes and has not been run on a device (PENDING V-18). The mode must not ship before that check, and the spike gets a new case for it in its next revision.

### 8.2 Failure handling

| Situation | Behavior |
|---|---|
| Biometry fails | System retries, then offers passcode (`.userPresence`) |
| Biometry locked out | Passcode via system UI |
| User cancels | Stay on lock screen; "Unlock" button |
| SE key or `WRK⟨device⟩` missing, unwrap fails, or `root_id` mismatch (passcode removed, device erase/restore, migration) | "This iPhone can no longer open your wallet with Face ID or passcode. Enter your recovery phrase." Recovery paths R-2/R-3 (§6.5): the phrase opens the local database; the backup picker is offered only if the local database is missing or unreadable |
| Repeated failures | No app-level counter (the OS enforces passcode throttling); no data wipe-after-N (risk of malicious wipe; OQ-20) |

### 8.3 Sensitive operations requiring fresh authentication

Even when unlocked: view recovery phrase, plaintext export, replace recovery phrase, Delete All/Reset, change auto-lock to a longer value, disable app lock (not offered in R1 — lock is mandatory; OQ-21).

## 9. Sensitive data handling

| Channel | Rule |
|---|---|
| Logs | §ARCHITECTURE 22; CI sentinel scan |
| Notifications | Organization + "expires in N days" only if user allows; default text "A card expires soon" (no S1 in default). Never numbers/PINs |
| Spotlight (R3) | Organization, display name, category only; opt-out deletes index |
| App switcher | Privacy cover view on `sceneWillResignActive` |
| Clipboard | `UIPasteboard.general.setItems(_, options: [.localOnly: true, .expirationDate: now+60s])`; warning on first use; never automatic |
| Screen recording / mirroring | On `UIScreen.isCaptured` hide PIN and recovery phrase; show banner. Screenshots cannot be prevented (iOS limitation) |
| Keyboard | Card number fields: `.asciiCapable`/`.numberPad` keyboard, autocorrection and smart punctuation off, no `textContentType`; PIN uses `SecureField`; recovery-phrase entry disables predictive text |
| Share sheet | Only explicit export actions |
| Crash reports | Apple opt-in diagnostics only; no stack data contains plaintext by construction (no sensitive values in error messages) |
| Accessibility | VoiceOver reads numbers only on explicit action |

## 10. Network security

- **R1: no network code.** The binary links no networking SDKs; `URLSession` is not used by any R1 feature. Verified by network inspection (TEST_PLAN §5.5).
- R2+: ATS enforced, TLS 1.2+ (prefer 1.3); no `NSAllowsArbitraryLoads`.
- WebDAV/NAS: valid public certificates (e.g. Let's Encrypt / Tailscale HTTPS certs) accepted normally; for self-signed certs, explicit user trust-on-first-use of the **SPKI SHA-256 pin** shown as a fingerprint; pin change ⇒ hard failure + explanation. Credentials in Keychain (`WhenUnlockedThisDeviceOnly`). Local network access requires `NSLocalNetworkUsageDescription`. No custom VPN code; Tailscale is the user's responsibility.
- Google OAuth: PKCE, `ASWebAuthenticationSession` (`prefersEphemeralWebBrowserSession = true`), tokens in Keychain, minimal scope `drive.appdata`.
- All uploads are already-encrypted blobs; names are random IDs (`<backupID>.cwbackup`), never organization names.

## 11. Dependency security

- Policy: [ADR-007](ADR/ADR-007-third-party-dependencies.md). R1 target: **zero** third-party runtime dependencies (possible exception: zxing-cpp for Data Matrix, OQ-16).
- Every dependency: exact version pin in `Package.resolved` (committed), license recorded in `THIRD_PARTY_NOTICES`, OSV/GitHub advisory check in CI, quarterly update review, SBOM (CycloneDX) generated at release.
- No binary-only frameworks; no dependencies that perform network I/O, analytics, or dynamic code loading.
- Each dependency must ship a privacy manifest if it uses required-reason APIs [F-16].

**Not implemented (MAS-R, resilience):** jailbreak detection, anti-debugging, obfuscation. Rationale: bypassable, false positives harm users, no server-side secrets to protect. Our confidentiality does not depend on the client being untampered: keys are user-held and hardware-bound.

## 12. MASVS v2.1 control mapping (MAS-L2 + MAS-P)

| Control | Applies | How addressed | Verification |
|---|---|---|---|
| MASVS-STORAGE-1 secure storage of sensitive data | Yes | §5, §6 | Container extraction test (AC-111) |
| MASVS-STORAGE-2 prevent leakage | Yes | §9, §5.4 | Log sentinel scan, snapshot test, pasteboard test |
| MASVS-CRYPTO-1 strong, current crypto | Yes | §3, §4 | Code review; test vectors |
| MASVS-CRYPTO-2 key management | Yes | §6, ARCH §8–10 | Rotation tests; review |
| MASVS-AUTH-1 secure auth/authorization protocols | R2+ (OAuth, relay) | §10; ARCH §17 | Stage 4/7 review |
| MASVS-AUTH-2 local authentication per platform best practice | Yes | §8 (SE-bound, not boolean LAContext) | Physical-device auth matrix |
| MASVS-AUTH-3 step-up for sensitive operations | Yes | §8.3 | UI tests |
| MASVS-NETWORK-1 secure traffic | R2+ | §10 | Proxy inspection |
| MASVS-NETWORK-2 identity pinning | R2 (WebDAV TOFU) | §10 | MITM test |
| MASVS-PLATFORM-1 secure IPC | Yes (document import, share extension, URL types) | Strict UTType checks, size limits, no custom URL scheme actions without confirmation | Malicious file corpus |
| MASVS-PLATFORM-2 WebViews | N/A (no WebViews; privacy policy opened in Safari) | — | Binary inspection |
| MASVS-PLATFORM-3 secure UI | Yes | App switcher cover, capture detection, PIN masking | UI tests + manual |
| MASVS-CODE-1 up-to-date platform | Yes | Minimum iOS 18, built with current SDK | Release checklist |
| MASVS-CODE-2 update enforcement | Partial | No server ⇒ no forced update; format versioning refuses newer data | Downgrade test |
| MASVS-CODE-3 no known-vulnerable components | Yes | §11 | CI advisory scan |
| MASVS-CODE-4 validate untrusted input | Yes | pkpass/CSV/JSON/backup parsers with limits, fuzzing | Fuzz tests (TEST_PLAN §5.4) |
| MASVS-RESILIENCE-1…4 | **Not targeted** | §11 rationale | — |
| MASVS-PRIVACY-1 minimize access | Yes | PhotosPicker (no library permission), camera only when scanning, no location in R1 | Permission audit |
| MASVS-PRIVACY-2 prevent identification | Yes | No identifiers, no analytics | Network inspection |
| MASVS-PRIVACY-3 transparency | Yes | Privacy policy, App Privacy label, privacy manifest | Release review |
| MASVS-PRIVACY-4 user control | Yes | Export, delete all, opt-ins | UI tests |

## 13. Key rotation

Procedures: §6.6 (normative for the root and phrase) and ARCHITECTURE §10. Security invariants:
- The root key is rotated **only** by phrase replacement; there is no root rotation that keeps the phrase (§6.6).
- A rotation is never half-applied: new wrapped keys are committed transactionally; Keychain swaps follow a write-new → verify-unwrap → delete-old sequence.
- Old DEKs are deleted only when no record references them **and** a backup after rotation exists (so a crash cannot strand data).
- Rotation never weakens: algorithms only move forward; format version increments are one-way.

## 14. Known limitations (must appear in user-facing docs where relevant)

1. **Screenshots and screen recording cannot be blocked** on iOS; a displayed barcode is visible to anyone who sees the screen.
2. A **compromised OS** (jailbreak with malware, forensic tooling with code execution while unlocked) can read plaintext from memory while the wallet is unlocked.
3. **Structural metadata** (item count range, change timing, ciphertext sizes) is visible to someone with container access; cloud providers see account identity, sizes and timing.
4. **Loss of both** the recovery phrase and every enrolled device makes data unrecoverable. By design there is no escrow. **The phrase alone is also not enough:** losing the phone with no backup (neither a device backup nor a `.cwbackup`) loses the data even if the user has the phrase (§6.5 R-5).
5. Removing the device passcode makes the device-wrapped key useless; the recovery phrase is then required (R-2). Whether the database stays readable after passcode removal is unverified (ARCH F-24, SPIKE-01). If not, recovery on the original device requires a `.cwbackup` and the phrase; file protection is not weakened to avoid this.
6. **Replacing the recovery phrase does not revoke old copies (RR-8).** New backups use the new phrase. Earlier `.cwbackup` files may still require, and open with, the previous phrase. Earlier iPhone device backups may also contain wallet data protected by the previous root key. Users should create a new backup after replacement. The app cannot guarantee that earlier device backups no longer contain recoverable old key material.
6a. **The phrase is the root key (RR-9).** Anyone holding the phrase and an offline copy of the wallet (forensic extraction of this phone, or an iPhone device backup) can read the wallet. Keep the phrase separate from the phone.
7. Data shared with others (exports, future group sharing) **cannot be revoked** retroactively.
8. Memory zeroization in Swift is best effort.
9. The future web app inherits the web's code-delivery trust problem (ARCHITECTURE §16).
10. Imported boarding passes may be outdated; signature validity says nothing about current flight status.
11. Password-protected exports are only as strong as the chosen password (PBKDF2, not memory-hard). (Deferred to R3, SPEC FR-096.)
12. **With "Protected by the iPhone lock only" turned on (FR-118), anyone holding the unlocked iPhone can open the wallet** and see card numbers and barcodes, as with Photos or Notes. PINs, the recovery phrase and exports still ask for Face ID or the passcode (RR-12).
13. A card given to someone with "Share card" (FR-128), and a printed recovery sheet (FR-119), are outside the app's protection from that moment.
