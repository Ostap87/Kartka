# Kartka — Architecture

| | |
|---|---|
| Document | ARCHITECTURE.md |
| Version | 1.0 (Stage 0 baseline) |
| Date | 2026-11-07 |
| Status | **Approved 2026-11-07** (Stage 0 product-owner approval; recovery per ADR-008) |
| Normative companions | [SECURITY.md](SECURITY.md) (crypto details), [DATA_MODEL.md](DATA_MODEL.md) (schemas), [ADR/](ADR/) (decisions) |

Facts about Apple and third-party APIs are tagged where they matter: **[V]** verified against a primary source during Stage 0 (source in [§25](#25-verified-platform-facts-and-sources)), **[U]** unverified / must be re-checked at the start of the stage that uses it.

---

## 1. High-level architecture

Kartka R1 is a single-process iOS app with **no server**. The design is a layered, offline-first core with pluggable outward-facing adapters added in later stages.

```mermaid
flowchart TB
    subgraph Device["iPhone (trust boundary: app sandbox + Secure Enclave)"]
        UI["UI (SwiftUI, @Observable view models)"]
        APP["Application services<br/>(use cases: AddItem, PresentCheckout, Backup, Restore, Import)"]
        DOM["Domain<br/>(entities, validation, barcode rules, merge rules)"]
        SEC["Security<br/>(KeyManager, LockController, Authenticator)"]
        CRY["Crypto<br/>(envelope format, AEAD, KDF, BIP-39)"]
        PER["Persistence<br/>(SQLite store of encrypted records, in-memory index)"]
        IE["ImportExport / Backup"]
        PLT["Platform adapters<br/>(Camera, Vision, Photos, Notifications, Brightness, Spotlight*)"]
        SYN["Sync engine* (R2)"]
        SE[("Secure Enclave<br/>device key")]
        KC[("Keychain")]
        DB[("wallet.sqlite<br/>ciphertext rows")]
        FS[("Attachments/*.cwa<br/>ciphertext files")]
    end
    subgraph External["Outside the trust boundary (sees ciphertext only)"]
        FILES["Files destinations<br/>(user-chosen)"]
        CK["CloudKit private DB* (R2)"]
        GD["Google Drive appDataFolder* (R2)"]
        NAS["WebDAV / Synology* (R2)"]
    end
    UI --> APP --> DOM
    APP --> SEC --> CRY
    APP --> PER --> CRY
    APP --> IE --> CRY
    APP --> PLT
    APP --> SYN --> CRY
    SEC --> SE
    SEC --> KC
    PER --> DB
    PER --> FS
    IE --> FILES
    SYN --> CK
    IE --> GD
    IE --> NAS
```

`*` = later stage. Arrows are compile-time dependencies; the Domain depends on nothing.

**Key properties**

1. Plaintext exists only in app memory while the wallet is unlocked.
2. Everything written to disk, to the Files app, or (later) to any cloud is an authenticated ciphertext in one documented, versioned, platform-neutral envelope format.
3. Unlocking is **cryptographic**, not a boolean: the root key is unwrapped by a Secure Enclave key whose use requires user presence. No "isAuthenticated" flag gates access to data.
4. The same encrypted record format is used for local storage, backup and (R2) sync, so later stages add transport, not new crypto.

## 2. Logical module structure

Local Swift packages in one Xcode workspace. Module boundaries are enforced by package dependencies (a module cannot import what it does not declare).

| Module | Responsibility | May depend on | Imports SwiftUI? |
|---|---|---|---|
| `CWDomain` | Entities, value types, validation, barcode rules (checksums, normalization), duplicate detection, merge rules, errors | Foundation only | No |
| `CWCrypto` | Envelope encode/decode, AEAD wrappers, HKDF/PBKDF2, key wrapping, streaming AEAD, BIP-39, random | CryptoKit, CommonCrypto, Security | No |
| `CWSecurity` | Key hierarchy lifecycle, Secure Enclave device key, Keychain, LocalAuthentication, lock state machine, auto-lock | CWCrypto, CWDomain | No |
| `CWPersistence` | SQLite access, schema migrations, encrypted record store, attachment store, in-memory index & search | CWDomain, CWCrypto | No |
| `CWBarcode` | Symbology encoders (rendering to bit matrices), quiet-zone layout, decode adapters (Vision/AVFoundation) behind protocols | CWDomain, (Vision, CoreImage) | No |
| `CWCapture` | Camera scanner (DataScanner / AVFoundation), OCR pipeline, Photos picker processing | CWBarcode, CWDomain, VisionKit, AVFoundation | UIKit bridge only |
| `CWImportExport` | pkpass reader, CSV/JSON codecs, import preview/mapping, export writers, backup writer/reader | CWDomain, CWCrypto, CWPersistence (protocols) | No |
| `CWPlatform` | Notifications, brightness/idle-timer controller, Spotlight (R3), App Intents and controls (R1, SPEC FR-123), file coordination | CWDomain | No |
| `CWSync` (R2) | Sync engine, CRDT merge, transports (CloudKit), outbox | CWDomain, CWCrypto, CWPersistence | No |
| `CWUI` | Screens, components, view models, navigation, design system | all above via protocols | Yes |
| `Kartka` (app target) | Composition root, app lifecycle, scene handling, entitlements | everything | Yes |

```mermaid
flowchart LR
    App[Kartka app] --> CWUI
    App --> CWSecurity & CWPersistence & CWCapture & CWImportExport & CWPlatform & CWBarcode
    CWUI --> CWDomain
    CWSecurity --> CWCrypto --> |none| X(( ))
    CWPersistence --> CWCrypto & CWDomain
    CWImportExport --> CWCrypto & CWDomain
    CWCapture --> CWBarcode --> CWDomain
    CWPlatform --> CWDomain
    CWSecurity --> CWDomain
```

`CWUI` depends on **protocols** (declared in `CWDomain` or in small `…Interface` targets) rather than concrete stores, so previews and UI tests use in-memory fakes.

## 3. Domain model

Normative field-level definitions are in [DATA_MODEL.md](DATA_MODEL.md). Conceptual model:

```mermaid
classDiagram
    class WalletItem {
      +ItemID id
      +ItemKind kind
      +ItemHeader header   // S1: listing/search data
      +ItemBody body       // S2: numbers, notes, details
      +ItemSecrets secrets // S3: PIN
      +RecordMeta meta     // timestamps, version, sync metadata
    }
    class ItemHeader {
      organization
      displayName
      categoryID
      tagIDs
      colorRGBA
      isFavorite
      pinnedRank
      customRank
      expiresOn
      lastUsedAt
      archivedAt
      deletedAt
    }
    class Barcode {
      BarcodeID id
      Symbology symbology
      Payload payload    // bytes/string exactly as decoded
      DisplayHint hint
      isPrimary
      validationOverride
    }
    class ItemBody {
      cardNumber
      barcodes: [Barcode]
      notes
      kindDetails: KindDetails
      attachmentIDs
    }
    class KindDetails {
      <<enum>>
      loyalty
      membership(MembershipDetails)
      giftCard(GiftCardDetails)
      coupon(CouponDetails)
      boardingPass(BoardingPassDetails)
    }
    WalletItem --> ItemHeader
    WalletItem --> ItemBody
    ItemBody --> Barcode
    ItemBody --> KindDetails
    WalletItem --> Category
    WalletItem --> Tag
    ItemBody --> Attachment
```

Design rules:

- Entities are **value types** (`struct`, `Sendable`, `Codable`). Identity is a UUIDv4 (`ItemID`), never a database rowid.
- `KindDetails` is a closed enum with associated values: adding a kind is a schema-versioned change.
- The split into **header / body / secrets** is a deliberate encryption boundary (§6, §9): the header is decrypted for every item at unlock to drive listing and search; the body only when an item is opened; secrets only on explicit reveal.
- Money is `Decimal` + ISO 4217 code, never `Double`.
- Dates: instants as UTC `Date`; date-only values (expiry) as `DateComponents`-backed `LocalDate` (year, month, day) to avoid time-zone drift.

## 4. Database technology evaluation

Full ADR: [ADR-001](ADR/ADR-001-database-technology.md). Summary:

| Criterion | A. SQLCipher (full-DB encryption) | B. SQLite3 Multiple Ciphers / other encrypted SQLite | C. System SQLite + application-layer AEAD records (**recommended**) | D. SwiftData/Core Data + field encryption |
|---|---|---|---|---|
| What is encrypted | Every page incl. indexes, WAL, journal | Same | Every sensitive column value (header/body/secrets blobs); attachments as files | Only explicitly encrypted attributes; store metadata, indexes, history tables in clear |
| Plaintext on disk | None (temp files configurable) | None | None — SQLite never receives plaintext; WAL/journal hold only ciphertext | Risk of plaintext in indexes, persistent history, spotlight |
| Metadata visible on disk | File size | File size | Row count, ciphertext sizes, row-level change pattern, UUIDs | Schema, many attributes |
| Query/search on encrypted data | Full SQL, FTS5 | Full SQL | **In-memory** index after unlock (fine at ≤ 10k items) | Only unencrypted attributes |
| Third-party dependency | Yes — SQLCipher 4.20 C library via official `SQLCipher.swift` SPM (BSD-3) [F-08]; GRDB integration needs a fork [F-09]; binary size impact to measure | Yes | **None** | None |
| Crypto provider | CommonCrypto on Apple; AES-256-CBC + HMAC-SHA512 pages (4.x). 5.0 beta switches to GCM with an incompatible format [F-08] → migration risk | Own implementation | Apple CryptoKit | CryptoKit |
| Export compliance | Non-OS crypto library ⇒ non-exempt; French declaration if sold in France [F-15] | Same | OS-provided crypto only ⇒ simplest path [F-15] | Same as C |
| Format portable to web/Android | SQLCipher DB file is portable, but sync/backup still need a record format | Same | **Record envelope = backup format = sync format** | No |
| Key management | Raw key via `PRAGMA key`; page HMAC | Similar | Our documented hierarchy, AAD binding per record | Ours |
| Engineering effort | Low for storage; key integration moderate | Moderate | Moderate (record store + index ~1.5k LOC) | Low, but fights the framework |

**Decision: C.** Rationale:

1. The scale target (≤ 10,000 items, typically < 300) makes in-memory search trivially fast (NFR-013), removing SQLCipher's main advantage.
2. Zero third-party code in the most security-critical path; Apple CryptoKit is the vetted implementation.
3. The envelope format is reused unchanged for backups, exports, the web app (WebCrypto supports AES-GCM + HKDF), and sync — one format to specify, test and audit.
4. Smaller binary (supports NFR-019) and simpler export-compliance story.
5. Per-record AEAD with AAD binding detects tampering and record swapping at row granularity and allows quarantining a corrupt record (NFR-034); SQLCipher fails the whole page/database.

**Accepted costs:** structural metadata (number of items, approximate sizes, change timing) is visible to anyone who can read the app container; mitigated by iOS Data Protection Complete class and by padding ciphertexts to 256-byte buckets (SECURITY §5.3). If a future feature needs SQL-level queries over sensitive data (e.g. receipt analytics with millions of rows, Stage 8), SQLCipher is re-evaluated for that store only.

**SQL access layer:** a thin internal wrapper over the system `libsqlite3` C API (≈ 400 LOC: open, prepare, bind, step, transaction, migrations). GRDB.swift is the alternative (MIT, mature); see ADR-007 and OQ-15. Recommendation: **thin wrapper** — the store has 6 tables and no relational queries over encrypted content, so an ORM adds little.

## 5. Persistence architecture

### 5.1 Files on disk

| Path (Application Support, excluded from iCloud device backup? — see note) | Content | File protection |
|---|---|---|
| `Wallet/wallet.sqlite` (+ `-wal`, `-shm`) | Encrypted records, wrapped DEKs, metadata | `NSFileProtectionComplete` |
| `Wallet/Attachments/<uuid>.cwa` | Encrypted images, pkpass packages | `NSFileProtectionComplete` |
| `Wallet/Snapshots/<ts>.cwbackup` | Pre-migration / pre-restore local snapshots (keep last 3) | `NSFileProtectionComplete` |
| Keychain | Wrapped root key (device-wrapped), Secure Enclave key reference, (R2) WebDAV/Google credentials | `…WhenPasscodeSetThisDeviceOnly` / `…WhenUnlockedThisDeviceOnly` |

**Note on iCloud/Finder device backups:** the `Wallet/` directory is **included** in the user's device backup by default. This is safe because content is ciphertext and the device-wrapped root key lives in a `ThisDeviceOnly` Keychain item that does not migrate — so a restored device backup contains the encrypted wallet but requires the **recovery phrase** to open. This gives users a free, zero-config disaster-recovery path. OQ-06 asks whether to exclude it instead (`isExcludedFromBackup`).

`NSFileProtectionComplete` means the DB is unreadable while the device is locked. Consequence: no background database work while the device is locked (acceptable: R1 has no background work; R2 background sync must use `CompleteUnlessOpen` for an outbox file or run only when unlocked — §12.6).

### 5.2 Tables (summary; DDL in DATA_MODEL §8)

| Table | Columns stored in clear (S0) | Encrypted columns |
|---|---|---|
| `meta` | key, value (schema version, wallet ID, app version, format version) | — |
| `key_registry` | key_id, purpose, version, state, created_at, wrapped_by | wrapped_key (AEAD under root key) |
| `records` (wallet items, receipts, contact cards; DATA_MODEL §8, decision of 2026-12-23) | record_id, record_type, schema_v, key_id, rev (local monotonic) | header_ct, body_ct, secrets_ct (nullable) |
| `attachments` | attachment_id, owner_id (any record), key_id, byte_len | file content in `.cwa`; metadata_ct (mime, dims) |
| `aux_records` | record_id, record_type (category / tag / settings / device / backup log), schema_v, key_id, rev | payload_ct |
| `outbox` (R2) | seq, record_id, enqueued_at | — (points to records) |

Item kind, timestamps, the pinned rank and organization are **inside** `header_ct`, not in clear columns. Only the record type (item / receipt / contact card) is in the clear.

### 5.3 In-memory index and search

```mermaid
sequenceDiagram
    participant L as LockController
    participant K as KeyManager
    participant S as RecordStore
    participant I as WalletIndex (actor)
    L->>K: unlock(context)
    K-->>L: RootKey (in memory)
    L->>S: openSession(keys)
    S->>S: SELECT record_id, header_ct FROM records WHERE record_type = 1
    S->>I: decrypt headers (parallel, TaskGroup) → build index
    I-->>L: ready (≤ NFR-011)
    Note over I: Search = folded-token prefix match over<br/>organization, name, tags, category, number suffix
    L->>I: lock() → wipe index, keys, caches
```

- Index structure: array of `ItemHeader` + a token → posting-list dictionary of folded tokens (case/diacritic-insensitive, Ukrainian-aware) + a suffix map for the last 4–6 characters of card numbers (number suffixes are stored in the header as `numberSuffix` precisely so bodies need not be decrypted for search; documented as S1 leakage in DATA_MODEL).
- Notes search is opt-in (notes are in the body; enabling it decrypts bodies at unlock).
- Memory: 5,000 headers × ~600 B ≈ 3 MB.
- Nothing from the index is written to disk; on lock the index is dropped and keys are wiped.

### 5.4 Write path

1. Use case validates the domain object (`CWDomain`).
2. `RecordCodec` serializes header/body/secrets with a deterministic binary encoding (**CBOR, RFC 8949**, canonical form; schema in DATA_MODEL §7) and pads to the size bucket.
3. `Envelope.seal` encrypts each part with the current items DEK, AAD = `(format, walletID, itemID, part, schema_v, key_id)`.
4. One SQLite transaction writes the row (and outbox entry in R2). WAL mode, `synchronous=FULL` for crash durability (NFR-031).
5. Index updated after commit.

### 5.5 Migrations

- **Envelope/record schema migrations** (field changes) are lazy-or-eager: each record carries `schema_v`; the codec reads all known versions; a background migration rewrites records to the latest version in batches of 200 per transaction.
- **SQLite schema migrations** are ordered, transactional, forward-only steps keyed by `PRAGMA user_version`. Before any migration an encrypted local snapshot is written to `Snapshots/` (NFR-032).
- **Downgrade protection:** if `meta.format_version` or any record `schema_v` exceeds what the binary understands, the store opens **read-only** and the UI explains that the app must be updated (NFR-033).

## 6. Barcode subsystem (capture, validation, rendering)

### 6.1 Symbology mapping

| Required | Domain `Symbology` | Vision `VNBarcodeSymbology` | AVFoundation `AVMetadataObject.ObjectType` | Render via |
|---|---|---|---|---|
| EAN-13 | `.ean13` | `.ean13` | `.ean13` | in-house encoder |
| EAN-8 | `.ean8` | `.ean8` | `.ean8` | in-house |
| UPC-A | `.ean13` + `displayHint .upcA` | reported as `.ean13` with leading 0 | reported as `.ean13` | in-house (EAN-13) |
| UPC-E | `.upce` | `.upce` | `.upce` | in-house |
| Code 128 | `.code128` | `.code128` | `.code128` | Core Image `CICode128BarcodeGenerator` or in-house |
| Code 39 | `.code39` (+ `.code39Mod43` / full-ASCII variants) | `.code39`, `.code39Checksum`, `.code39FullASCII`, `.code39FullASCIIChecksum` | `.code39`, `.code39Mod43` | in-house |
| ITF | `.itf14`, `.i2of5` | `.itf14`, `.i2of5`, `.i2of5Checksum` | `.itf14`, `.interleaved2of5` | in-house |
| QR | `.qr` | `.qr` (+ `.microQR`) | `.qr` | Core Image `CIQRCodeGenerator` |
| PDF417 | `.pdf417` | `.pdf417` (+ `.microPDF417`) | `.pdf417` | Core Image `CIPDF417BarcodeGenerator` |
| Aztec | `.aztec` | `.aztec` | `.aztec` | Core Image `CIAztecCodeGenerator` |
| Data Matrix | `.dataMatrix` | `.dataMatrix` | `.dataMatrix` | **library required** (see 6.4) |
| (bonus) Codabar, GS1 DataBar | `.codabar`, `.gs1DataBar*` | available | `.codabar`, `.gs1DataBar*` | in-house (Codabar) / defer DataBar |

All Vision/AVFoundation symbology names above must be re-verified against the SDK at Stage 1 start [see §25].

### 6.2 Scanner selection

- **Primary:** VisionKit `DataScannerViewController` with `recognizedDataTypes: [.barcode(symbologies: required)]` (+ `.text()` for OCR assist). Available only when `DataScannerViewController.isSupported && isAvailable` (requires A12 Bionic or newer and camera permission [see §25]).
- **Fallback:** `AVCaptureSession` + `AVCaptureMetadataOutput` with the listed object types; used when DataScanner is unsupported/unavailable or for symbologies DataScanner fails on during testing.
- **Still images (Photos, crop):** `VNDetectBarcodesRequest` + `VNRecognizeTextRequest` (or the Swift-native `DetectBarcodesRequest` / `RecognizeTextRequest` on iOS 18+).
- All three are wrapped behind `BarcodeDetecting` / `TextRecognizing` protocols in `CWBarcode` so tests feed images and recorded frames.

With the proposed minimum iOS 18 and A12 baseline, every supported device supports DataScanner; AVFoundation remains for robustness and for any symbology regressions found in device testing.

### 6.3 Value integrity

- Payload is stored as decoded: `payloadString` for text symbologies; plus `payloadBytes` when the decoder provides raw bytes (QR/Aztec/PDF417/Data Matrix binary mode) so non-UTF-8 payloads survive.
- Card numbers are `String`; no numeric types anywhere in the barcode path (leading zeros, FR-042).
- **UPC-A**: stored as 13-digit EAN-13; rendered as EAN-13 (identical bars); human-readable shows 12 digits when `displayHint == .upcA` (FR-041).
- **GS1-128 / FNC1**: Code 128 payloads beginning with FNC1 must round-trip; `CICode128BarcodeGenerator` cannot emit FNC1 [U], so GS1-128 uses the in-house Code 128 encoder.
- Checksums: GS1 mod-10 (EAN/UPC/ITF-14), Code 39 mod-43 (optional), Code 128 mod-103 is part of the symbology (computed at render, not stored).

### 6.4 Rendering

- Encoders output a **module matrix** (`[Bool]` rows × cols or a 1D bar width list); a single renderer draws it to a `CGImage` with integer pixel module widths (FR-072) and the quiet zone from this table:

| Symbology | Spec quiet zone | App applies |
|---|---|---|
| EAN-13 | 11X left, 7X right (GS1) | 11X / 10X |
| EAN-8 | 7X / 7X | 10X / 10X |
| UPC-E | 9X / 7X | 10X / 10X |
| Code 128, Code 39, ITF | 10X | 12X |
| QR | 4 modules | 4 |
| Data Matrix | 1 module | 2 |
| Aztec | none required | 2 |
| PDF417 | 2X | 4X |

- **Core Image has no EAN/UPC/Code 39/ITF/Data Matrix generator** [see §25]. EAN/UPC/Code 39/ITF/Codabar/Code 128 encoders are small, fully specified algorithms (≈ 60–150 LOC each) implemented in-house and validated by decoding with Vision in tests (AC-104). These are encoding tables, not cryptography, so in-house implementation is appropriate.
- **Data Matrix** needs ECC200 Reed-Solomon and module placement. Options: (a) **zxing-cpp** v3.x official `ZXingCpp` SPM wrapper, which writes Data Matrix and all 1D formats [F-07] (Apache-2.0 + bundled zint licence; size impact to measure in a Stage 1 spike); (b) test whether Core Image's `CIBarcodeGenerator` + `CIDataMatrixCodeDescriptor` renders (unconfirmed [F-06]); (c) in-house encoder validated against zxing-cpp vectors. Recommendation: Stage 1 spike tries (b) first (zero dependency), then (a). Decision ADR-007 / OQ-16. If neither ships in 1.0, Data Matrix items are scan-only and show the stored original image.
- The rendered code is canonical in Checkout Mode (sharp, correct quiet zones). The original photo stays viewable as a secondary option ("Show original").

### 6.5 Checkout Mode brightness controller

`BrightnessController` (in `CWPlatform`, `@MainActor`) is a small state machine:

```mermaid
stateDiagram-v2
    [*] --> Idle
    Idle --> Presenting: present() / save prior = screen.brightness; set 1.0; idleTimerDisabled = true
    Presenting --> Suspended: scenePhase != .active / restore prior; idleTimerDisabled = false
    Suspended --> Presenting: scenePhase == .active && still presenting / re-save prior; set 1.0
    Presenting --> Idle: dismiss() / restore prior; idleTimerDisabled = false
    Suspended --> Idle: dismiss()
```

- Uses the window scene's `UIScreen` (not the deprecated `UIScreen.main`).
- Prior value persisted in memory **and** in `UserDefaults` with a "dirty" flag so that a crash while presenting is repaired at next launch (AC-108).
- Brightness animation over 0.25 s; skipped with Reduce Motion.

## 7. Crypto architecture

Normative details (byte layouts, test vectors plan): [SECURITY.md §3–§6](SECURITY.md). ADR-002 and ADR-003.

| Primitive | Choice | Implementation | Web equivalent |
|---|---|---|---|
| AEAD | AES-256-GCM, 96-bit nonce, 128-bit tag | CryptoKit `AES.GCM` | WebCrypto `AES-GCM` |
| Streaming AEAD (attachments, backups) | AES-256-GCM segmented "STREAM" construction (per-file key via HKDF, nonce = prefix ‖ counter ‖ last-flag), 64 KiB segments | CryptoKit + in-house framing (no new primitive) | WebCrypto |
| KDF (high-entropy input) | HKDF-SHA-256 (RFC 5869) | CryptoKit `HKDF<SHA256>` | WebCrypto `HKDF` |
| Password KDF (export passwords only) | PBKDF2-HMAC-SHA-256, ≥ 600,000 iterations, 16-byte salt (OWASP) | CommonCrypto `CCKeyDerivationPBKDF` | WebCrypto `PBKDF2` |
| Key wrapping | AES-256-GCM with AAD (purpose, key ID) | CryptoKit | WebCrypto |
| Device binding | Secure Enclave P-256 key; ECIES `eciesEncryptionCofactorVariableIVX963SHA256AESGCM` | Security framework `SecKeyCreateEncryptedData` | n/a (device-only) |
| Device pairing / group keys (future) | X25519 + HPKE (RFC 9180), Ed25519 signatures | CryptoKit `HPKE`, `Curve25519` | WebCrypto X25519 [see §25] or HPKE JS lib |
| Mnemonic | BIP-39 **encoding only** (entropy ↔ words + checksum), English list | In-house (≈ 100 LOC) + bundled wordlist | Same |
| Randomness | `SecRandomCopyBytes` / CryptoKit `SymmetricKey(size:)` | System CSPRNG | `crypto.getRandomValues` |

**Why not ChaCha20-Poly1305?** Both are fine; AES-GCM has hardware acceleration on all A-series chips and native WebCrypto support (ChaCha20 is not in WebCrypto), which matters for the web app.

**Why not Argon2id for passwords?** It is the better password KDF, but neither CryptoKit nor WebCrypto provides it; adding libsodium/argon2 to iOS and a WASM build to the web is not justified for the only password-based use (optional export passwords). The format carries a KDF identifier so Argon2id can be added later (OQ-11).

### 7.1 Envelope format `CWE1` (summary)

```
+--------+---------+--------+----------+-----------+-------------+------------------+---------+
| magic  | version | alg_id | key_id   | aad_len   | nonce       | ciphertext       | tag     |
| "CWE"  | 0x01    | 0x01   | 16 bytes | u16 BE    | 12 bytes    | n bytes          | 16 bytes|
+--------+---------+--------+----------+-----------+-------------+------------------+---------+
AAD actually authenticated = header bytes (magic..nonce) ‖ context AAD (not stored; reconstructed by reader)
```

Context AAD binds the ciphertext to *where it belongs* (wallet ID, record ID, part, schema version), so a ciphertext copied into another row, item, or wallet fails authentication. Full spec: SECURITY §4.

## 8. Key hierarchy

```mermaid
flowchart TB
    PH["Recovery phrase: 24 BIP-39 words<br/>= encoding of WRK itself<br/>(user's paper only; reconstructed for display)"]
    SEK["Secure Enclave P-256 device key<br/>(device-bound, userPresence)"]
    WRK["Wallet Root Key (WRK, 256 bit random)"]
    PH <-->|BIP-39 encode / decode| WRK
    SEK -->|ECIES wraps| WRK_D["WRK⟨device⟩<br/>Keychain, WhenPasscodeSetThisDeviceOnly<br/>(not backed up, not migrated)"]
    WRK -->|HKDF cw/v1/root-id| RID["root_id (16 B, public)<br/>meta, backups, DEK key_id"]
    WRK -->|HKDF cw/v1/dek-kek| KEK["KEK_dek"]
    KEK -->|wraps| DEK1["Items DEK (random)"]
    KEK -->|wraps| DEK2["Attachments DEK (random)"]
    KEK -->|wraps| DEK3["Settings/aux DEK (random)"]
    WRK -->|HKDF salt=backupID| BK["Per-backup key + MAC key"]
    WRK -.->|R2 wraps| GK["Group keys (F)"]
    DEK1 --> REC["Item records"]
    DEK2 -->|HKDF per file| FK["Per-file keys → .cwa"]
```

| Key | Generated | Stored as | Lives in memory | Rotation |
|---|---|---|---|---|
| Key | Generated | Stored as | Lives in memory | Rotation |
|---|---|---|---|---|
| WRK (= recovery phrase) | Onboarding / phrase replacement, `SecRandomCopyBytes` | Only `WRK⟨device⟩` (Keychain) and the user's paper phrase. No other copy, encrypted or not | While unlocked; words only while displayed/typed | Phrase replacement (the only root rotation) |
| Device key | Secure Enclave, at onboarding and at every re-enrolment | SE (reference in Keychain); device-bound | Never (private key in SE) | Device key replacement |
| `root_id`, `root_generation` | HKDF from WRK / counter | `meta`, backup headers, DEK `key_id` | — (public) | With WRK |
| `KEK_dek` | HKDF(WRK, `cw/v1/dek-kek`) | Never stored | While unlocked | With WRK |
| DEKs | Random 256-bit | `key_registry`, wrapped by `KEK_dek` | While unlocked | DEK rotation (also forced after phrase replacement) |
| Per-file / per-backup keys | HKDF from DEK/WRK + random salt | Not stored (salt stored) | During operation | Implicit (new salt every file) |

Normative definitions: SECURITY §6.2. Decision: ADR-008.

**Why the phrase encodes WRK itself.** The phrase can be reconstructed whenever it must be shown, so no second copy of it exists. Every legitimate reason to rotate the root (phrase exposed, device compromised, device removed) also requires a new phrase, so tying the two together costs nothing (ADR-008).

**Why DEKs under a KEK derived from WRK?** Phrase replacement re-wraps a handful of DEKs instead of re-encrypting data at once; DEK rotation then re-encrypts in the background. WRK itself is never used directly as a cipher key.

**Authentication vs key availability (SEC-003).** LocalAuthentication alone returns a boolean that a compromised process can bypass. Here the SE private key carries `SecAccessControl` with `.privateKeyUsage` + `.userPresence`; the SE performs the ECDH only after it has itself verified biometry/passcode. Without that, WRK cannot be unwrapped — there is no code path that reads data after a "success" flag. An `LAContext` is passed (`kSecUseAuthenticationContext`) only to control prompt text and to reuse one authentication for the unlock sequence.

## 9. Recovery mechanism

- **Format:** BIP-39 English wordlist, 24 words = 256-bit entropy + 8-bit checksum. Used purely as an *encoding* with typo detection. **⚠ Challenge:** BIP-39's seed derivation (PBKDF2-HMAC-SHA512, 2048 iterations, salt `"mnemonic"+passphrase`) is designed for HD cryptocurrency wallets and to stretch potentially low-entropy user mnemonics. Our entropy is machine-generated at 256 bits, so key stretching adds nothing; the 24 words decode directly to WRK, and all keys come from WRK through HKDF-SHA-256 with domain-separation labels. This is documented so a third party can re-implement recovery from the spec alone (SECURITY §6.2; ADR-003, ADR-008; 24 words decided in OQ-02).
- **Recovery flow (new device):**

```mermaid
sequenceDiagram
    actor U as User
    participant A as App (new device)
    participant F as Backup file
    U->>A: "I already have a wallet" + 24 words
    A->>A: validate words + BIP-39 checksum → WRK
    U->>A: choose backup file
    A->>F: read header (wallet_id, root_id, root_generation, scheme)
    A->>A: root_id' = HKDF(WRK, salt=wallet_id, "cw/v1/root-id")
    alt root_id' ≠ header root_id
        A-->>U: "This phrase doesn't open this backup" (+ generation hint)
    else ok
        A->>A: create new SE device key; WRK⟨device⟩ = ECIES(WRK)
        A->>A: verify + import backup (streaming, authenticated)
        A-->>U: summary → Restore
    end
```

- **Recovery paths (normative: SECURITY §6.5, R-1…R-5).** The rule is: phrase + any copy of the database = wallet. Secure Enclave keys and the Keychain device wrap are assumed lost after passcode removal, erase, migration or any restore (SECURITY §6.4).

  | # | Situation | Needed | Path |
  |---|---|---|---|
  | R-1 | Original device, Face ID / passcode | Device auth | SE → `WRK⟨device⟩` → WRK |
  | R-2 | Original device after passcode removal | New passcode + phrase | phrase → WRK → check `root_id` → unwrap DEKs → new SE key |
  | R-3 | Encrypted iPhone backup restored to a new device (or same device after erase) | Phrase | Same as R-2 on the restored database |
  | R-4 | `.cwbackup` on a new device | Phrase + file | Sequence diagram above |
  | R-5 | No copy of the database | — | **Unrecoverable even with the phrase** (R1 is local-only) |

- Loss model (shown during onboarding, in uk/en): *Your recovery phrase opens your wallet only together with a copy of it: this iPhone, a device backup or a Kartka backup file. If you lose this iPhone without a backup, or lose the phrase and can no longer unlock this iPhone, nobody can recover your cards, including us.*
- No server-side or developer-side escrow exists.
- Recovery-format versioning: `recovery_scheme` (= 1) in `meta` and every backup header; `root_generation` identifies which phrase opens a given copy (SECURITY §6.2).

## 10. Key rotation

| Operation | Trigger | Steps (single SQLite transaction unless noted) | Rollback |
|---|---|---|---|
| DEK rotation | Usage counter ≥ 2³⁰ seals, user "rotate keys", suspected compromise | 1) new DEK (state `active`), old → `retiring`; 2) new writes use new DEK; 3) background re-encrypt batches of 200 rows; 4) when no row references old key_id → `retired` → deleted after next successful backup | Before step 4 old DEK still decrypts everything; abort = keep both |
| **Phrase replacement = root rotation** (the only root rotation) | Phrase may be exposed, device compromise suspicion, R2 device removal | 1) fresh device auth; 2) new WRK′, show 24 words, **mandatory confirmation**; 3) one transaction: re-wrap all DEKs under `KEK_dek′`, `meta.root_id`/`root_generation` updated, all DEKs marked for rotation; 4) Keychain two-phase swap of `WRK′⟨device⟩`; 5) background DEK rotation re-encrypts all data; 6) prompt new backup. **Old backups and device backups remain openable with the old phrase**; UI recommends deleting them (SECURITY §6.6) | Nothing committed before confirmation; transaction atomic; two-phase Keychain (write `pending`, commit DB, promote, delete old); on relaunch keep the item whose WRK yields `meta.root_id` |
| Device key replacement | R-2/R-3 recovery, manual | Requires WRK (unlocked, or decoded from the phrase); generate new SE key; write `WRK⟨device⟩`; verify `root_id` | Old item kept until new one verified by a test unwrap |
| Group key rotation (F) | Member removal, periodic | §18 | — |

Backups carry the `root_id` and `root_generation` of the phrase that opens them; old backups remain restorable with the phrase of their generation.

## 11. Storage provider abstraction and backup architecture

### 11.1 Interfaces

```swift
// Interface sketch (illustrative, not implementation)
protocol BackupDestination: Sendable {
    var id: DestinationID { get }
    var capabilities: DestinationCapabilities { get }   // canList, canDelete, maxObjectSize
    func healthCheck() async -> DestinationHealth       // real round-trip, not NWPathMonitor
    func put(_ object: BackupObject, name: String) async throws
    func list() async throws -> [BackupObjectInfo]
    func get(_ name: String) async throws -> URL        // streams to temp file
    func delete(_ name: String) async throws
}

protocol SyncTransport: Sendable { /* R2: fetchChanges / sendChanges for encrypted record states */ }
```

Backup destinations and sync transports are **separate** abstractions: a backup destination stores opaque files; a sync transport stores per-record encrypted states with optimistic concurrency. CloudKit implements `SyncTransport` (and optionally `BackupDestination`); Google Drive and WebDAV implement only `BackupDestination`. This prevents "two sync engines" (§21.4 of the prompt).

| Destination | Stage | Mechanism | Auth | Observes |
|---|---|---|---|---|
| Files export | R1 | `UIDocumentPickerViewController` export/import, user picks location | none (system) | whatever the chosen provider sees: file name, size, time |
| iCloud Drive folder | R2 | Security-scoped bookmark to a user-chosen folder; `NSFileCoordinator` | Apple ID (system) | file size, times |
| WebDAV (Synology, Tailscale) | R2 | `URLSession` PUT/GET/PROPFIND/DELETE, TLS; credentials in Keychain | Basic/Digest over TLS | file size, times, client IP |
| Google Drive appDataFolder | R2 (conditional) | Drive REST v3, `spaces=appDataFolder` | OAuth 2.0 PKCE via `ASWebAuthenticationSession`, scope `drive.appdata` | Google account, sizes, times |
| CloudKit | R2 | §14 | Apple ID (system) | Apple ID, record count/sizes/times |

### 11.2 Backup file format `.cwbackup` (summary; normative SECURITY §7)

```
[ magic "CWBACKUP", container version, header length ]
[ header (canonical CBOR, ≤ 16 KiB) ]
  format_version: 1, created_at, app_version, schema_v,
  wallet_id, backup_id, item_count_hint (optional, OQ-07),
  root_id, root_generation, recovery_scheme: 1      — no wrapped root key; the phrase is the key
  payload: CWS1, key = HKDF(WRK, salt=backup_id, "cw/v1/backup-key"), 64 KiB segments
[ header_mac: HMAC-SHA256(HKDF(WRK, backup_id, "cw/v1/backup-mac"), magic..header) ]
[ STREAM-encrypted payload: CBOR sequence → manifest, key_registry entries, records, attachments ]
```

- The **manifest** (first encrypted segment) lists record IDs, counts, schema versions and a SHA-256 over each record's plaintext; validation decrypts everything and checks the manifest before *any* write to the live wallet (AC-207).
- No plaintext card data, no recovery phrase, no device key in the file.
- Restorable without the original provider: it's a single self-contained file.
- (Deferred to R3, SPEC FR-096.) Optional password-protected exports (`.cwexport`) use the same payload format with an `export_wrap` (`pbkdf2-sha256`) instead of the root fields, and *no* WRK — they contain only a random export key, so sharing an export never reveals the wallet root key.

### 11.3 Backup modes and scheduling (R2)

- **Automatic:** after each committed change, enqueue `BackupJob` (coalesced, debounce 60 s). Execution when app is active, or opportunistically via `BGProcessingTask`/`BGAppRefreshTask` (no timing guarantees [see §25]). Before upload: `healthCheck()` (e.g. WebDAV `PROPFIND` on target folder) — `NWPathMonitor` is only a hint to retry sooner.
- **Ask:** banner "N changes not backed up — Back up now".
- **Manual:** Settings only.
- UI: last successful backup per destination, pending count, last error, retention policy (keep last N = 10, configurable).

## 12. Synchronization protocol (Stage 4 design)

### 12.1 Evaluation: operation log vs. state-based records

| | Encrypted append-only op log | **Encrypted state-based CRDT records (recommended)** |
|---|---|---|
| Server stores | Every event forever (or until compaction) | One ciphertext per item (latest merged state) |
| Duplicate / out-of-order delivery | Needs idempotency keys + causal buffering | Merge is idempotent, commutative, associative by construction |
| Device offline for months | Must replay a long log; log compaction is hard when you cannot read the log server-side (E2E) | Pulls current states, merges once |
| Compaction | Requires a client to snapshot and *all* devices to have acknowledged | Not needed |
| Fits CloudKit | Many tiny records, zone growth | One CKRecord per item, `CKSyncEngine` change tokens |
| Audit history | Natural | Not inherent (local balance history covers the main need) |

**⚠ Challenge:** the prompt asks to evaluate an append-only change log; we recommend **state-based** replication of per-item encrypted CRDT states, keeping a *local* outbox only. ADR-005.

### 12.2 Record state

Each synced item state (encrypted as one envelope) contains, per field (or field group), a **multi-value register**:

```
FieldRegister<T> {
  values: [ (value: T, dot: (deviceID, counter), hlc: HLC) ]   // usually 1 entry; >1 = unresolved conflict
  vv: VersionVector                                             // { deviceID: counter }
}
ItemState { itemID, fields: {name → FieldRegister}, deleted: FieldRegister<Bool>, schema_v }
```

- **Version vectors** give exact causality ("did B see A's write?"). Device IDs are random 128-bit per device-enrolment; devices per wallet are bounded (target ≤ 16, retired devices pruned after acknowledged migration).
- **Hybrid Logical Clocks** (HLC: physical ms + logical counter + device ID) give a deterministic *display* order among concurrent values. HLC never decides whether data is kept.

### 12.3 Merge

`merge(a, b)` per field: keep every value whose dot is not dominated by the other side's version vector; join the vectors. Result: if one write causally follows the other, the newer replaces it; if writes are concurrent, both survive.

Concurrent survivors are then handled by the field's **conflict policy**:

| Policy | Fields | Behavior |
|---|---|---|
| `autoLWW` | color, pinned rank, custom rank, lastUsedAt, view prefs | Present the max-HLC value; discard the others on next local write (low-value, no user prompt) |
| `preserve` | card number, barcodes, PIN, balance, notes, expiry, organization, display name, member fields | Present max-HLC value; keep others; item shows "Conflicting edits" badge; user picks or merges |
| `setUnion` | tags, attachment IDs | Add-wins observed-remove set (OR-Set) |
| `counter` | none in R2 (balances are user-entered absolute values → `preserve`) | — |

### 12.4 Required scenarios

| Scenario | Outcome |
|---|---|
| Two devices edit **different** fields | Both edits kept; no prompt |
| Two devices edit the **same** field concurrently | `autoLWW`: max-HLC wins silently; `preserve`: both kept, user resolves |
| Device A deletes, device B concurrently edits | `deleted` register and edited field are concurrent ⇒ item is **kept**, flagged "Deleted on A, edited on B"; user confirms delete or keep. Never silent loss |
| Device offline for months | On reconnect it fetches all changed states (change token, or full scan if token expired) and merges; causality from version vectors is exact regardless of elapsed time; tombstones are retained indefinitely (one small record per deleted item; OQ-17 on GC) |
| Device clock wrong (hours/years) | Causality unaffected (VVs). HLC only orders concurrent values; HLC physical component is clamped to `max(local physical, received hlc)`; HLCs more than 24 h ahead of local clock are accepted for ordering but flagged in diagnostics; worst case: a wrong-clock device's concurrent value is *displayed* first — still preserved for `preserve` fields |
| Duplicate events | Merge is idempotent |
| Out-of-order arrival | Merge is commutative and associative |
| Same record created on two devices (e.g. both scanned the same card) | Different itemIDs ⇒ two items; duplicate detector (FR-083) offers merge on next unlock |
| Device replaced / removed | Remove device: its VV entries stay (needed for causality); WRK rotation (§10) so the removed device cannot decrypt future states |
| Key rotation during sync | Envelope carries key_id; devices fetch the key registry record first; unknown key_id ⇒ defer record and fetch keys |

### 12.5 Device enrolment (R2)

New device joins by either (a) recovery phrase → WRK directly; derived `root_id` must match the CloudKit key-blob record, or (b) **pairing** with an existing device: new device shows a QR with an ephemeral X25519 public key; existing device scans, both display a 6-digit SAS derived from the transcript; on match, the existing device sends WRK sealed with HPKE to the ephemeral key. No server trust required.

### 12.6 Background constraints

CloudKit pushes (silent, `content-available`) are delivered best-effort; `CKSyncEngine` schedules sync when the app runs. With `NSFileProtectionComplete` the database is unreadable while the device is locked, so background sync is limited to downloading ciphertext into a staging area (`CompleteUntilFirstUserAuthentication`) and merging on next unlock. Honest UX: "Synced when you open the app."

## 13. Conflict resolution (summary)

See §12.3–12.4. Invariants verified by property-based tests in Stage 4: (1) convergence — any delivery order of the same set of states yields byte-identical merged states; (2) no-loss — every `preserve`-field value written by any device is either present in the merged state or was causally overwritten by a write from a device that had seen it; (3) idempotence.

## 14. CloudKit integration (Stage 4)

- Container `iCloud.<bundle-id>`; **private database**, custom zone `Wallet`.
- Record types: `ItemState` (fields: `envelope` as `Bytes` or `CKAsset` if > 64 KiB, `keyID`, `schemaV`), `KeyBlob` (wallet_id, `root_id`, `root_generation`, key registry with DEKs wrapped by `KEK_dek`; no wrapped root key), `Device` (device ID, enrolment pubkey, display name *encrypted*).
- Sync driver: `CKSyncEngine` (available iOS 17+ [see §25]); we implement its delegate, mapping pending local changes from the outbox and merging fetched records via §12.3.
- We do **not** rely on CloudKit's `encryptedValues` or Advanced Data Protection for confidentiality — data is already E2E encrypted with our keys; those features are defense in depth.
- Storage counts against the user's iCloud quota [see §25]; quota-exceeded errors surface as a non-blocking banner; local operation continues.
- What Apple can observe: Apple ID, number of items, ciphertext sizes (bucketed), modification times, device count, IP addresses.

## 15. Google Drive integration (Stage 4, conditional)

- Role: **backup destination only** (not a sync transport) unless product data later justifies sync on Drive (it would need our own locking via `If-Match`/ETags and is a second engine — rejected for now).
- Scope `https://www.googleapis.com/auth/drive.appdata` → hidden per-app folder [see §25 for OAuth verification class].
- OAuth via `ASWebAuthenticationSession` + PKCE without the Google SDK (dependency avoidance); refresh token in Keychain (`WhenUnlockedThisDeviceOnly`).
- Requires a Google Cloud project and OAuth consent screen; `drive.appdata` is a non-sensitive scope, so only basic verification applies [F-12]. Quota accounting and web/iOS client sharing are undocumented and must be tested before Stage 6 relies on them (RISK-12).
- Observes: Google account, file sizes, times.

## 16. Web application architecture (Stage 6)

```mermaid
flowchart LR
    B["Browser SPA (TypeScript)<br/>WebCrypto, keys in memory only"] -->|OAuth / CloudKit JS sign-in| P["Storage provider<br/>(Google Drive appDataFolder or CloudKit JS)"]
    B -.->|pairing QR + SAS| PH["iPhone app"]
    S["Static hosting<br/>(CSP, SRI, no server code)"] --> B
```

- Same envelope, record CBOR, and HKDF labels → decoders shared via a conformance test-vector suite (JSON vectors produced by the Swift implementation in Stage 1).
- Key arrives by pairing (preferred) or phrase entry; held in a non-extractable `CryptoKey` where possible; nothing in `localStorage`/`IndexedDB` except encrypted cache (opt-in).
- **Inherent limitation:** web crypto code is delivered by a server each visit; whoever controls hosting can ship code that exfiltrates keys. Mitigations: static hosting with strict CSP, Subresource Integrity, reproducible builds, published hashes; documented as residual risk.
- Provider choice: CloudKit JS can access the private database with Apple ID sign-in and shows no deprecation notice [F-11], but has no `CKSyncEngine` equivalent — the web client re-implements change fetching. Google Drive appDataFolder sharing between web and iOS clients of one Cloud project is undocumented [F-12] and must be proven by a spike before Stage 6.
- WebCrypto supports AES-GCM, HKDF, PBKDF2 everywhere and X25519/Ed25519 in Safari 17+, Chrome 133+, Firefox 130+ [F-19], so pairing can use native WebCrypto.

## 17. Relay API proposal (Stage 7)

**⚠ Challenge first:** for iPhone-only families, **CloudKit sharing (`CKShare`, shared database)** provides invitations, membership and transport with no server operated by us and no accounts beyond Apple ID. Recommendation: Stage 7 starts with CKShare; a custom relay is built only if web/Android members are required (OQ-18).

If a relay is required — Cloudflare Workers + D1 (metadata) + R2 (blobs) is a reasonable minimal stack (no servers to patch, global edge, low cost); alternatives: Fly.io + SQLite, Supabase. The API stores only opaque IDs, ciphertext, minimal membership metadata.

| Endpoint | Purpose | AuthZ |
|---|---|---|
| `POST /v1/devices` | Register device public keys (Ed25519 identity, X25519 HPKE) | App Attest assertion |
| `POST /v1/groups` | Create group (opaque ID), owner = caller | Signed request |
| `POST /v1/groups/{id}/invites` | Create single-use invite token (hash stored), TTL 72 h | Owner signature |
| `POST /v1/invites/{token}/accept` | Join with device keys | Token + App Attest |
| `PUT /v1/groups/{id}/objects/{oid}` | Upload encrypted shared-card state | Member signature; owner-only for owner objects |
| `GET /v1/groups/{id}/changes?since=` | Pull ciphertext changes | Member signature |
| `DELETE /v1/groups/{id}/members/{mid}` | Remove member | Owner signature |
| `DELETE /v1/me` | Delete all data tied to this device identity | Signed |

Authentication: per-device Ed25519 signatures over (method, path, body hash, timestamp, nonce) — no passwords; App Attest to limit abuse. Rate limits per device key and per IP. Retention: objects deleted when unshared; inactive groups purged after 12 months. Backups: D1 time-travel + R2 versioning; disaster loss is non-fatal because owners hold source data locally. Account deletion (App Store 5.1.1(v)) via `DELETE /v1/me`.

## 18. Group-sharing architecture (Stage 7)

- **Identity:** each device has an Ed25519 signing key and X25519 HPKE key, generated in the app (CryptoKit). Member = set of devices.
- **Group key GK** (random 256-bit, versioned). Distributed to each member device as HPKE(member X25519 pub, GK, info = groupID‖epoch). Owner signs the membership list per epoch.
- **Shared card = reference:** the owner's item ID; the shared object is the owner's item state re-encrypted under GK (subset of fields chosen by owner; PIN excluded by default). Owner edits re-publish the shared object; members never write owner fields (they may keep private "member notes" locally).
- **Unshare:** owner deletes the shared object; members' apps remove it from view on next sync.
- **Member removal:** new epoch → new GK′ distributed to remaining members; all still-shared objects re-encrypted under GK′.
- **Limits (stated in UI and docs):** a removed member keeps whatever they already downloaded or screenshotted. Revocation protects only *future* changes. A member's device can always copy a barcode it has displayed.

## 19. Apple Wallet export architecture (Stage 5, optional)

Facts: a `.pkpass` is a ZIP with `pass.json`, images, `manifest.json` (SHA-1 of each file) and `signature` (PKCS #7 detached signature over `manifest.json`, signed with the Pass Type ID certificate, including the Apple WWDR intermediate) [see §25]. The signing private key must never ship in the app.

**Design: blind manifest signing.**

```mermaid
sequenceDiagram
    participant A as App
    participant S as Signing service (isolated)
    A->>A: build pass.json (+ random 128-bit salt field), images
    A->>A: manifest.json = SHA-1 of each file
    A->>A: App Attest assertion over SHA-256(manifest.json)
    A->>S: POST /v1/sign {manifest.json, assertion}
    S->>S: verify attestation, rate limit, check manifest structure
    S->>S: PKCS#7 sign with key held in HSM/KMS
    S-->>A: signature (DER)
    A->>A: zip → .pkpass → PKAddPassesViewController
```

- The service sees only a manifest of hashes; the random salt in `pass.json` prevents brute-forcing low-entropy card numbers from the SHA-1. **The card number never leaves the device in plaintext.**
- **Trade-off:** the service is a *blind signing oracle* — it cannot enforce content policy (e.g. a pass impersonating an airline). Mitigations: App Attest, strict rate limits per attested key, and a dedicated Pass Type ID so every pass is visibly issued under Kartka's identity; content rules such as `organizationName` cannot be enforced without seeing `pass.json`. Decision deferred: OQ-10 (blind signing vs. content-visible signing with policy checks). Trademark/brand use risk: RISK-08.
- Completely separate deployment, credentials, and code base from any relay (prompt §10.3).

Imported third-party passes (boarding passes) are **not** re-signed: the original airline-signed package is stored and can be added to Apple Wallet as-is (FR-091).

## 20. Dependency injection

- **Composition root:** `AppEnvironment` built once in `KartkaApp.init()`; it constructs concrete implementations and wires them by initializer injection.
- Every service is defined by a protocol owned by the consuming module; implementations are `final class` (actors where they own mutable state) with `let` dependencies.
- View models (`@Observable @MainActor final class`) receive dependencies through their initializer; SwiftUI views receive view models or use-case factories via `@Environment` keys defined in `CWUI`. No `EnvironmentObject` singletons for services.
- No global mutable state, no service locators, no singletons except Apple's (`UIApplication`, `UNUserNotificationCenter` — wrapped behind protocols).
- Tests: in-memory `RecordStore`, fake `KeyManager` (software keys), fake `Clock`, fake `RandomSource` for deterministic vectors.

## 21. Error handling

- Each module declares a typed error enum (Swift 6 typed throws where it clarifies contracts): `CryptoError`, `StoreError`, `KeyError`, `ImportError`, `BackupError`, `ScanError`.
- Errors carry **no sensitive payload** (no card numbers, no file contents) — only codes and non-sensitive context.
- Application layer maps errors to `UserFacingError { title, message, recoverySuggestion, supportCode }` (localized).
- `fatalError`/`precondition` only for programmer errors (invariant violations), never for I/O, crypto or user input.
- Crypto failures are deliberately coarse to the user ("can't open this file with this phrase") — no oracle distinguishing wrong key vs. tampering in user-visible text; detailed code goes to the private log.
- Partial failure policy: record-level decrypt failure ⇒ quarantine that record and continue (NFR-034); import ⇒ transactional all-or-nothing (FR-095); restore ⇒ validate fully before applying.

## 22. Logging

- `os.Logger(subsystem: "<bundle-id>", category: <module>)`; dynamic values default to `privacy: .private`; `.public` only for enums/counts/durations.
- **Never** log: card numbers, barcode payloads, PINs, names, notes, organization names, file contents, key material, recovery words, OAuth tokens.
- No log files written by the app; no remote logging. Users can share a sysdiagnose if they choose.
- `OSSignposter` intervals for performance budgets (unlock, index build, render, search).
- CI guard: the UI-test run seeds sentinel values (`CW-SENTINEL-…`) and fails if any appears in `log collect` output (TEST_PLAN §5.6).

## 23. Performance considerations

- Unlock path: SE ECIES unwrap (single prompt) → open DB → decrypt headers in parallel (`TaskGroup`, chunked) → index. Budget NFR-011.
- Rendering: barcode `CGImage` cached per (item, barcode, size class) in memory only; cleared on lock.
- Images: thumbnails generated at import (≤ 512 px longest side, HEIC) and stored encrypted; full images decrypted on demand.
- Home list: `List` with stable IDs (a grid is R3, SPEC FR-001); header models are small structs; no per-cell decryption.
- Install size: no bundled fonts or logo catalogs; SF Symbols; asset catalog thinning; BIP-39 wordlist (≈ 13 KB). Target < 20 MB.
- Launch: no work before first frame except reading `meta` from `UserDefaults` (lock settings); DB is opened after unlock.

## 24. Architectural trade-offs (summary)

| Decision | We gain | We give up |
|---|---|---|
| App-layer AEAD over system SQLite (vs SQLCipher) | No dependency, one portable format, per-record integrity | Structural metadata visible on disk; in-memory search only |
| Secure Enclave device key with `.userPresence` | Hardware-bound, cryptographic unlock | Simulator needs a software fallback (DEBUG only); no background decryption |
| BIP-39 encoding + HKDF (not BIP-39 seed) | Simple, web-compatible, no wasted stretching | Not interoperable with crypto-wallet tools (intentional) |
| 24-word phrase | 256-bit recovery secret | Onboarding friction (OQ-02/OQ-03) |
| State-based CRDT sync (vs op log) | Idempotent, compaction-free, good fit for CloudKit | No server-side history; more complex merge code |
| Device backup inclusion of ciphertext | Free disaster recovery via iCloud/Finder backups | Encrypted wallet copies exist in Apple backups (still need phrase) |
| No widgets/Watch in 1.0 | Smaller scope, fewer exposure surfaces | Competitive gap at checkout (OQ-13) |
| No bundled brand logos | No trademark risk, small binary | Less visual polish out of the box |

## 25. Verified platform facts and sources

Research pass performed 2026-11-07. "Verified" = confirmed on a primary source; "Partial" = press/secondary or inferred; "Unverified" = carried to OPEN_QUESTIONS.md. Re-check every item at the start of the stage that relies on it.

| # | Fact | Status | Source |
|---|---|---|---|
| F-01 | Since 2026-04-28 App Store uploads must be built with Xcode 26+ / iOS 26 SDK. iOS 27 / Xcode 27 released Sept 2026; no Xcode 27 upload deadline announced yet | Verified (rule) / Partial (27 release) | developer.apple.com/news/upcoming-requirements/ |
| F-02 | iOS 17 and iOS 18 support the same devices (A12+: iPhone XS/XR and later, SE 2). iOS 26 dropped XS/XS Max/XR (floor A13). iOS 27 dropped none | Partial | Press reports of Apple device lists |
| F-03 | Apple usage (2026-06-07): iOS 26 on 79% of all iPhones, 86% of last-4-years iPhones | Verified | developer.apple.com/support/app-store/ |
| F-04 | `DataScannerViewController` iOS 16+, A12 Bionic or later; check `isSupported` and `isAvailable`; takes `VNBarcodeSymbology` | Verified | developer.apple.com/documentation/visionkit/scanning-data-with-the-camera |
| F-05 | `VNBarcodeSymbology` includes aztec, codabar, code39 (+checksum, full ASCII), code93, code128, dataMatrix, ean8, ean13, gs1DataBar (+expanded, limited), i2of5 (+checksum), itf14, microPDF417, microQR, msiPlessey, pdf417, qr, upce. **No UPC-A**; AVFoundation reports UPC-A as EAN-13 with leading 0 (TN2325); Vision assumed same → test | Verified / Partial (Vision UPC-A) | developer.apple.com/documentation/vision/vnbarcodesymbology; TN2325 |
| F-06 | Core Image generators: QR, Aztec, PDF417, Code 128, generic `CIBarcodeGenerator`. **No EAN/UPC/Code 39/ITF generator.** `CIDataMatrixCodeDescriptor` exists but rendering via `CIBarcodeGenerator` is unconfirmed → treat as unsupported until tested | Verified / Unverified (Data Matrix) | developer.apple.com/documentation/coreimage/generator-filters |
| F-07 | zxing-cpp v3.1.1 (2026-07-29), Apache-2.0, active; official iOS wrapper `ZXingCpp` via SPM with Reader + Writer; writes EAN/UPC/Code 39/ITF/Data Matrix; writer backed by bundled **zint** (separate license to attribute) | Verified | github.com/zxing-cpp/zxing-cpp |
| F-08 | SQLCipher Community 4.20.0 (2026-10-27), BSD-3-Clause; official `SQLCipher.swift` SPM package; 4.x = AES-256-CBC + HMAC-SHA512 per page, PBKDF2-HMAC-SHA512 256k iterations; CommonCrypto provider on Apple (inferred from build flag). **SQLCipher 5.0.0-beta.1 (2026-10-22) moves to AES-256-GCM, 4.x-incompatible by default** | Verified / Partial (provider) | github.com/sqlcipher; zetetic.net/sqlcipher/design |
| F-09 | GRDB 7.12.0 (MIT) supports SQLCipher via SPM only by forking GRDB and enabling the SQLCipher target; CocoaPods otherwise | Verified | GRDB.swift Package.swift/README |
| F-10 | CryptoKit min iOS: AES.GCM 13, ChaChaPoly 13, HKDF 14, AES.KeyWrap 15, SecureEnclave.P256 13, Curve25519 13, **HPKE 17**; iOS 26 adds ML-KEM-768/1024, X-Wing, ML-DSA (incl. Secure Enclave variants). **No PBKDF2/Argon2** in CryptoKit (use CommonCrypto PBKDF2) | Verified | developer.apple.com/documentation/cryptokit |
| F-11 | `CKSyncEngine` iOS 17+; private DB counts toward user's iCloud quota; CloudKit JS can access private DB with user sign-in, no deprecation notice | Verified | developer.apple.com/documentation/cloudkit |
| F-12 | Drive scope `drive.appdata` is **non-sensitive** (basic OAuth verification); folder hidden, app-private. Quota accounting and web/iOS client sharing within one Cloud project **not documented** | Verified / Unverified | developers.google.com/workspace/drive/api/guides/appdata |
| F-13 | BGTaskScheduler gives no timing guarantees; BGAppRefreshTask ≈ 30 s. `BGContinuedProcessingTask` (iOS 26) continues a user-initiated foreground task in background with visible progress, cancellable | Verified | developer.apple.com/documentation/backgroundtasks |
| F-14 | `PKPass(data:)` throws `invalidSignature` for bad signatures; `PKPass` does **not** expose the barcode message; `PKAddPassesViewController` can add any validly signed pass. Signing: Pass Type ID cert, SHA-1 `manifest.json`, PKCS #7 detached signature incl. WWDR intermediate + signing time | Verified | developer.apple.com/documentation/passkit; walletpasses/building-a-pass |
| F-15 | Export compliance: encryption provided by the OS is exempt from documentation; shipping a non-OS standard crypto library (e.g. SQLCipher) → `ITSAppUsesNonExemptEncryption=YES` and French declaration if distributed in France. US annual self-classification report appears not required for a complete end-user 5D992.c app under 15 CFR 740.17(e)(3), but Apple/BIS pages still say "might" | Partial — **legal review** | Apple export-compliance docs; 15 CFR 740.17 |
| F-16 | Privacy manifest (`PrivacyInfo.xcprivacy`) required-reason APIs enforced since 2024-05-01. New age-rating tiers (13+/16+/18+), questionnaire due 2026-01-31. EU DSA trader status required for EU distribution since 2025-02-17 | Verified | Apple developer news |
| F-17 | OWASP MASVS v2.1.0 (2024-01) incl. MASVS-PRIVACY; MASTG v2.0.0 (2026-06). Levels L1/L2/R replaced by **testing profiles MAS-L1, MAS-L2, MAS-R, MAS-P** | Verified | github.com/OWASP/masvs; mas.owasp.org/Profiles |
| F-18 | BIP-39: License MIT; entropy 128–256 bits (multiples of 32); checksum ENT/32 bits of SHA-256; seed PBKDF2-HMAC-SHA512, 2048 iter, salt "mnemonic"+passphrase | Verified | github.com/bitcoin/bips bip-0039 |
| F-19 | WebCrypto: AES-GCM, HKDF, PBKDF2 universal; X25519 (Chrome 133, Firefox 130, Safari 17), Ed25519 (Chrome 137, Firefox 129, Safari 17) | Verified (X25519/Ed25519) | MDN browser-compat-data |
| F-20 | Stocard: acquired by Klarna; app discontinued (reported 2025-07-07), cards migrated to Klarna app; no user export found. SuperCards: iCloud backup + QR transfer, no documented export file. mobile-pocket: no export format found | Partial / Unverified | stocardapp.com; iCulture; SuperCards feature board |
| F-21 | OWASP Password Storage: PBKDF2-HMAC-SHA256 600,000 iterations; Argon2id preferred (e.g. m=19 MiB, t=2, p=1) | Verified | cheatsheetseries.owasp.org |
| F-22 | Keychain `WhenPasscodeSetThisDeviceOnly` items: available only with a passcode; "aren't backed up"; don't sync to iCloud Keychain; if the passcode is removed or reset, the items are rendered useless (class keys discarded). Other `ThisDeviceOnly` items are UID-protected in backups and useless on another device | Verified (checked 2026-11-07) | Apple Platform Security Guide, "Keychain data protection" |
| F-23 | Secure Enclave hardware keys "can't be extracted" by software; UID unique per device. Whether an app's SE private key is ever restored after erase/restore is not stated, so the design assumes it is always lost (SECURITY §6.4) | Partial | Apple Platform Security Guide, "Secure Enclave"; developer.apple.com SE pages not machine-readable at check time |
| F-24 | (a) An `NSFileProtectionComplete` file stays readable after the user removes the device passcode; (b) its protection class is kept when restored from an encrypted device backup. Apple's guide describes the class key as derived from passcode + UID but does not address either case | **Unverified → SPIKE-01 (Stage 1, first task)** | Apple Platform Security Guide, "Data Protection classes" |
