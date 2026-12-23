# Kartka — Data Model

| | |
|---|---|
| Document | DATA_MODEL.md |
| Version | 1.0 (Stage 0 baseline) — record schema version **1** |
| Date | 2026-11-07 |
| Status | **Approved 2026-11-07** (Stage 0; `meta` keys per ADR-008) |
| Related | [ARCHITECTURE.md §3, §5](ARCHITECTURE.md), [SECURITY.md §4](SECURITY.md) |

---

## 1. Conventions

| Type | Meaning | Encoding (CBOR) |
|---|---|---|
| `UUID` | RFC 9562 v4, random | bstr(16) |
| `Instant` | UTC point in time, ms precision | uint (ms since Unix epoch) |
| `LocalDate` | Calendar date without time zone | tstr `YYYY-MM-DD` |
| `Text` | Unicode string, ≤ limit (characters, and 4 × limit UTF-8 bytes). Names, labels and notes are NFC-normalized on input. **Codes are never normalized or changed in any way:** `cardNumber`, barcode `payloadString`, `promoCode`, `pin`, `membershipID` and a receipt's `qrText` are stored byte for byte as entered or decoded (FR-042) | tstr |
| `Decimal` | Exact decimal, at most 38 digits | tstr canonical: no exponent, no trailing fraction zeros (`"12.5"`, `"200"`); never float. Readers accept `"12.50"` |
| `Currency` | ISO 4217 alpha code | tstr(3) |
| `RGBA` | sRGB color | uint32 |
| `Bytes` | Raw binary | bstr |

**Sensitivity:** S0 operational (may be clear), S1 private metadata (encrypted, header part), S2 sensitive (encrypted, body part), S3 secret (encrypted, secrets part). See SPEC §7.

**Nullability:** `?` = optional (absent key in CBOR; never encoded as null).

**Part:** H = header ciphertext (decrypted at unlock for listing/search), B = body (decrypted when the item is opened), S = secrets (decrypted on explicit reveal), — = not in an item record.

Field numbers (`#`) are the CBOR map keys; they are **never reused**. Removing a field retires its number.

## 2. Identifiers

| ID | Type | Scope | Notes |
|---|---|---|---|
| `walletID` | UUID | One per wallet, stable across devices and restores | Not secret; used as KDF salt and AAD |
| `itemID` | UUID | Global | Assigned at creation; duplicates (FR-024) get new IDs |
| `barcodeID`, `attachmentID`, `categoryID`, `tagID`, `balanceEntryID` | UUID | Global | |
| `deviceID` | UUID | Per device enrolment | Regenerated on reinstall/restore |
| `keyID` | 16 random bytes | Per key | |
| `backupID` | UUID | Per backup file | KDF salt |
| `rev` | uint64 | Local only, monotonic per DB | Change detection; not synced |

## 3. Wallet items

### 3.1 Common fields (all kinds)

| # | Field | Type | Null | Part | Sens. | Validation |
|---|---|---|---|---|---|---|
| 1 | `kind` | enum {loyalty=1, membership=2, giftCard=3, coupon=4, boardingPass=5} | no | H | S1 | — |
| 2 | `organization` | Text ≤ 120 | no (required for all kinds) | H | S1 | trimmed, non-empty |
| 3 | `displayName` | Text ≤ 120 | yes | H | S1 | defaults to organization in UI |
| 4 | `colorRGBA` | RGBA | no | H | S1 | default derived from organization hash |
| 5 | `categoryID` | UUID | yes | H | S1 | must reference existing category, else nil |
| 6 | `tagIDs` | [UUID] ≤ 20 | no (empty) | H | S1 | unique |
| 7 | `isFavorite` | Bool | no | H | S1 | **Unused since 2026-12-23** (favorites withdrawn, SPEC FR-004): no screen sets or shows it. The field stays in the format and in JSON/CSV; a value that arrives by import is stored and exported unchanged |
| 8 | `pinnedRank` | uint16 | yes | H | S1 | nil = not pinned; ≤ 8 pinned |
| 9 | `customRank` | Text (fractional index, base-62) | yes | H | S1 | lexicographic order; insert-between without renumbering; absent until the user reorders |
| 10 | `expiresOn` | LocalDate | yes | H | S1 | ≥ `purchasedOn` if both |
| 11 | `createdAt` | Instant | no | H | S1 | |
| 12 | `updatedAt` | Instant | no | H | S1 | ≥ createdAt |
| 13 | `lastUsedAt` | Instant | yes | H | S1 | set on Checkout Mode open |
| 14 | `archivedAt` | Instant | yes | H | S1 | |
| 15 | `deletedAt` | Instant | yes | H | S1 | Recently Deleted; purge after 30 days |
| 16 | `numberSuffix` | Text = 4 | yes | H | **S1 (deliberate)** | last 4 characters of the normalized card number when it has at least 8 characters; otherwise of the primary barcode payload under the same condition; otherwise absent; enables search without body decryption. Documented leakage into header |
| 17 | `searchTokens` | — | — | — | — | **not stored**; computed in memory |
| 18 | `thumbnailAttachmentID` | UUID | yes | H | S1 | |
| 19 | `usedAt` | Instant | yes | H | S1 | **derived**, like #16: a copy of the coupon's `usedAt`, written on every save so the used/unused filter (FR-006) needs no body. Absent for other kinds. On a whole-item read the value in the coupon details wins |
| 20 | `reminderOff` | Bool | yes | H | S1 | The card's own choice: no expiration reminder (FR-120). Written only when true. |
| 21 | `reminderDaysBefore` | UInt 0…365 | yes | H | S1 | The card's own number of days before the date (0 = the day itself) instead of the wallet's setting. The time of day is always the wallet's. Absent = follow the wallet's setting. Ignored when #20 is true. |
| 30 | `cardNumber` | Text ≤ 128 | yes | B | S2 | stored exactly as entered/decoded |
| 31 | `barcodes` | [Barcode] ≤ 5 | no (may be empty) | B | S2 | exactly one `isPrimary` if non-empty |
| 32 | `notes` | Text ≤ 4,000 | yes | B | S2 | |
| 33 | `attachmentIDs` | [UUID] ≤ 10 | no | B | S2 | front, back, original, pkpass |
| 34 | `details` | KindDetails (§3.3–3.7) | no | B | S2 | must match `kind` |
| 35 | `source` | enum {manual, camera, photo, import, pkpass, restore, duplicate} + optional importBatchID | no | B | S2 | provenance for duplicate detection |
| 36 | `validationOverride` | Bool | no | B | S2 | user saved despite failed checksum |
| 37 | `conflicts` | [ConflictEntry] | no | B | S2 | R2 sync; empty in R1 |
| 50 | `pin` | Text ≤ 32 | yes | **S** | S3 | gift cards (and optionally membership) |

### 3.2 Barcode (embedded value)

| # | Field | Type | Null | Validation |
|---|---|---|---|---|
| 1 | `barcodeID` | UUID | no | |
| 2 | `symbology` | enum (ARCHITECTURE §6.1): ean13, ean8, upce, code128, code39, code39Mod43, code39FullASCII, itf14, i2of5, codabar, qr, microQR, pdf417, microPDF417, aztec, dataMatrix, gs1DataBar… | no | |
| 3 | `payloadString` | Text ≤ 4,096 | yes* | per-symbology charset & length (§10) |
| 4 | `payloadBytes` | Bytes ≤ 4,096 | yes* | for binary-mode 2D codes; *at least one of 3/4 present |
| 5 | `displayHint` | enum {none, upcA, groupedDigits, hidden} | no | `upcA` only with ean13 starting with `0` |
| 6 | `isPrimary` | Bool | no | |
| 7 | `label` | Text ≤ 40 | yes | e.g. "Member", "Coupon" |
| 8 | `checksumState` | enum {valid, notApplicable, overridden} | no | |

### 3.3 Membership details
| # | Field | Type | Null |
|---|---|---|---|
| 1 | `memberName` | Text ≤ 120 | yes |
| 2 | `membershipID` | Text ≤ 128 | yes |
| 3 | `level` | Text ≤ 60 | yes |
| 4 | `issuingOrganization` | Text ≤ 120 | yes (defaults to `organization`) |
| 5 | `validFrom` | LocalDate | yes |

### 3.4 Gift card details
| # | Field | Type | Null | Validation |
|---|---|---|---|---|
| 1 | `balance` | Decimal | yes | ≥ 0, ≤ 10⁹, scale ≤ currency minor units |
| 2 | `currency` | Currency | yes (required if balance) | ISO 4217 |
| 3 | `purchasedOn` | LocalDate | yes | ≤ today |
| 4 | `initialValue` | Decimal | yes | ≥ 0 |
| 5 | `balanceHistory` | [BalanceEntry] ≤ 500 (oldest pruned) | no | |

`BalanceEntry { #1 id UUID, #2 at Instant, #3 previous Decimal?, #4 new Decimal, #5 note Text≤200? }`

### 3.5 Coupon details
| # | Field | Type | Null |
|---|---|---|---|
| 1 | `title` | Text ≤ 120 | no |
| 2 | `descriptionText` | Text ≤ 2,000 | yes |
| 3 | `discountText` | Text ≤ 60 | yes (free text, e.g. "-20%", "2 for 1") |
| 4 | `promoCode` | Text ≤ 64 | yes |
| 5 | `singleUse` | Bool | no |
| 6 | `usedAt` | Instant | yes |
| 7 | `validFrom` | LocalDate | yes |

Coupon must have at least one of `promoCode`, a barcode, or `descriptionText`.

### 3.6 Boarding pass details
| # | Field | Type | Null | Source |
|---|---|---|---|---|
| 1 | `airline` | Text | yes | pass.json `organizationName` / field keys |
| 2 | `passengerName` | Text | yes | field values (heuristic keys: `passenger`, `name`) |
| 3 | `flightNumber` | Text | yes | |
| 4 | `originCode` / 5 `destinationCode` | Text (IATA) | yes | |
| 6 | `departureAt` | Instant + `departureTimeZone` (#7 Text IANA) | yes | `relevantDate` / field values with `dateStyle` |
| 8 | `boardingAt` | Instant | yes | |
| 9 | `seat` / 10 `gate` / 11 `terminal` / 12 `boardingGroup` | Text | yes | |
| 13 | `passTypeIdentifier` | Text | no | pass.json |
| 14 | `serialNumber` | Text | no | pass.json — duplicate key with #13 |
| 15 | `signatureStatus` | enum {valid, invalid, unknown} | no | `PKPass(data:)` |
| 16 | `pkpassAttachmentID` | UUID | no | original package (encrypted attachment) |
| 17 | `expirationDate` | Instant | yes | pass.json `expirationDate` |
| 18 | `voided` | Bool | no | pass.json `voided` |
| 19 | `rawFields` | [ {key, label, value} ] ≤ 100 | no | for display of unmapped fields |
| 20 | `importedAt` | Instant | no | |

Barcodes from pass.json `barcodes[]` (or legacy `barcode`) map to §3.2 (`PKBarcodeFormatQR/PDF417/Aztec/Code128`), `messageEncoding` is applied exactly or not at all (code: `PassBarcode.payload`). An ASCII-only message is stored as text (#3) when the encoding is ASCII-compatible. A message with other characters is stored as bytes (#4): the bytes of ISO-8859-1 (the default when the pass names no encoding) or of UTF-8. Any other case — an encoding with no exact table in the code (Windows-1252 with non-ASCII text, UTF-16, Shift_JIS…), or a character the encoding cannot hold — is **not imported**, and the import screen lists that barcode (`unconvertedBarcodeIndexes`); nothing is guessed. A voided pass (#18, written only when true) is shown as such and is still the same pass for duplicate detection.

**As implemented (2026-12-23, `BoardingPassInfo`):** all fields #1–#20 are in the model, the record codec, the validator and the JSON export.
- #2–#5 and #9–#12 are filled from the front-side pass fields whose key is one of a short list of common names (`passenger`/`name`, `flight`, `origin`/`from`, `destination`/`to`, `seat`, `gate`, `terminal`, `group`/`zone`…), value exactly as written. Issuers choose their own keys, so a field may stay empty; every field is kept in #19 either way. An airport code is taken only when the value is exactly three ASCII capital letters.
- #6 comes from `relevantDate` and #17 from `expirationDate`, only when the text names a moment (date, time and offset). #7 stays empty: a pass date carries an offset, not a zone name. #8 is filled from the first front-side field whose key is one of `boarding`, `boardingTime`, `boardingAt`, `boards`, `boardTime` (letters and digits compared, case ignored) and whose value is a full date-time; a boarding time written as plain text ("10:30") has no date and no zone, so it gives no #8 and stays in #19 only.
- #15 is `unknown` until PassKit checks the pass on a device; a JSON import can never set it to `valid`. #16 and #20 are optional in the code until attachment storage exists.
- Limits: #1, #2 ≤ 120 characters; #3–#5, #9–#12 ≤ 16; #19 ≤ 100 fields, each key ≤ 64, label ≤ 200, value ≤ 2,000. A longer pass field is left out whole, never cut, and the import screen lists it (`omittedFieldIndexes`).
- JSON names: the field names above, with #17 as `passExpirationDate`; #15 and #16 are not exported.

### 3.7 Loyalty details
| # | Field | Type | Null | Validation |
|---|---|---|---|---|
| 1 | `pointsBalance` | Decimal | yes | ≥ 0, ≤ 10⁹, at most 3 fraction digits; a plain number, no currency (SPEC FR-039) |
| 2 | — | — | — | reserved: `tier` Text (F) |
| 3 | `pointsHistory` | [BalanceEntry] ≤ 500 (oldest pruned) | no | written when not empty |

A card with no points is an empty map, as before. JSON export writes `details.pointsBalance` and CSV writes the `points` column (neither carries the history, as for gift cards).

## 4. Categories, tags, attachments

| Entity | Fields | Encryption |
|---|---|---|
| Category | `#1 id`, `#2 name Text≤40`, `#3 symbolName Text?` (SF Symbol), `#4 colorRGBA?`, `#5 sortRank`, `#6 isDefault Bool`, `#7 createdAt`, `#8 updatedAt` | payload_ct (S1) |
| Tag | `#1 id`, `#2 name Text≤30` (unique, case-insensitive), `#3 createdAt` | payload_ct (S1) |
| Attachment | `#1 id`, `#2 itemID`, `#3 role {front, back, original, thumbnail, pkpass}`, `#4 mimeType`, `#5 pixelWidth?`, `#6 pixelHeight?`, `#7 byteLength` (plaintext), `#8 sha256` (plaintext digest, inside ciphertext), `#9 createdAt` | metadata_ct (S2) + file `.cwa` CWS1 (S2) |

Deleting a category sets `categoryID = nil` on affected items (no cascade delete). Deleting an item deletes its attachments after the 30-day Recently Deleted window.

Limits: images re-encoded to HEIC, ≤ 2048 px longest side (original kept only if user opts "keep original"), thumbnail ≤ 512 px; pkpass ≤ 10 MB.

## 5. Purchase history (Stage 8 — sketch, not in schema v1)

`Receipt { id, itemID?, merchant S2, purchasedAt, currency, total Decimal, lines: [ReceiptLine], sourceAttachmentID?, fiscalQR? }`, `ReceiptLine { rawName S2, normalizedProductID?, quantity Decimal, unit enum{piece,kg,l,…}, unitPrice Decimal, discount Decimal? }`, `Product { id, canonicalName, brand?, packageSize Decimal?, packageUnit? }`. Stored in a **separate** encrypted store (likely SQLCipher, re-evaluated in Stage 8; ARCHITECTURE §4). Normalization rules: package size and unit must match for price comparison; fuzzy name matches require user confirmation.

### 5.1 Receipt archive (SPEC §5.12b, Stage 2; not in schema v1; OQ-30)

A receipt is its own record type, not a `WalletItem` kind: it has no barcode to present and must not appear on the home screen. It uses the same envelope, padding and store as items. The fields, as modelled in `Packages/CWDomain` (`Receipt`), are:

`Receipt { id, purchasedOn LocalDate (required), merchant Text≤80?, title Text≤80?, total Decimal?, currency ISO 4217? (required when total is set), notes?, categoryID?, tagIDs, linkedItemID?, returnUntil LocalDate?, warrantyUntil LocalDate?, qrText Text?, pageAttachmentIDs [UUID] (1…10, in order), createdAt, updatedAt, archivedAt?, deletedAt? }`

- Field numbers (proposed 2026-12-23, implemented in `ReceiptRecordCodec`, not frozen until the first release that stores receipts; PENDING V-28). Two parts, no secrets part. **Header** (what the list, the search by shop and the reminders need): #1 `purchasedOn` (date text, required), #2 `merchant`, #3 `title`, #4 `total` (decimal text), #5 `currency`, #6 `categoryID`, #7 `tagIDs` (always written), #8 `returnUntil`, #9 `warrantyUntil`, #10 `createdAt` (required), #11 `updatedAt` (required), #12 `archivedAt`, #13 `deletedAt`. **Body:** #30 `notes`, #31 `linkedItemID`, #32 `qrText`, #33 `pageAttachmentIDs` (required, in page order). Absent values are left out; unknown top-level fields are kept; numbers are never reused.
- Attachment role `receiptPage` is added to §4. Its size limit is set after the legibility test (PENDING V-17).
- `purchasedOn` is a calendar date as printed on the receipt, with no time zone. A printed time, if kept, is stored as text.
- The Stage 8 sketch above (`lines`, products, `fiscalQR`) would extend this record; nothing here depends on it.

## 6. Device, backup and settings metadata

| Entity | Fields | Where | Sens. |
|---|---|---|---|
| WalletMeta | walletID, formatVersion, schemaV, createdAt, appVersionLastOpened | `meta` table (clear) | S0 |
| DeviceInfo | deviceID, enrolledAt, displayName (e.g. "Work iPhone" — user-editable), platform, appVersion | aux record (encrypted) | S1 |
| KeyRegistryEntry | keyID, purpose (2 items, 3 attachments, 4 aux), version, state {active, retiring, retired}, createdAt, sealCount, wrappedKey (DEK sealed with `KEK_dek`, SECURITY §6.2) | `key_registry` | S0 + wrapped |
| BackupRecord | backupID, destinationID, createdAt, sizeBytes, itemCount, result {ok, failed(code)}, fileName | aux record (encrypted) | S1 |
| DestinationConfig (R2) | destinationID, kind, displayName, url (WebDAV), bookmark (iCloud folder), pinnedSPKI?, mode {auto, ask, manual}, retention | aux record (encrypted); secrets in Keychain | S1/S3 |
| Settings | lockTimeout, layout, sort, showRecents, notesSearch, reminderDefaults, brightnessBoost, spotlightEnabled (R3) | lock-related in `UserDefaults` (S0: needed before unlock); rest in aux record (encrypted) | S0/S1 |

`UserDefaults` holds **only**: lock timeout, onboarding-complete flag, brightness repair flag + prior value, layout preference. Nothing that reveals wallet content.

## 7. Record encoding

- Each item is three CBOR maps (header #1–#18, body #30–#37, secrets #50), canonical encoding (RFC 8949 §4.2.1), each wrapped in a CWE1 envelope (SECURITY §4.1) with padding.
- Unknown field numbers encountered by an older reader are **preserved** (round-tripped verbatim) when the record is rewritten — forward compatibility for multi-device (R2) and downgrade safety.
- `schema_v` (S0 column + inside AAD) = 1.
- **Stored enumeration codes (implemented in `Packages/CWDomain`, `ItemRecordCodec`; never renumber):**
  - `kind` (#1): loyalty 1, membership 2, giftCard 3, coupon 4, boardingPass 5.
  - `source` (#35): manual 1, camera 2, photo 3, import 4, pkpass 5, restore 6, duplicate 7.
  - Barcode `symbology` (#2): the lowercase name as text, for example `ean13`, `code128`, `qr`.
  - Barcode `displayHint` (#5): none 0, upcA 1, groupedDigits 2, hidden 3.
  - Barcode `checksumState` (#8): notApplicable 0, valid 1, overridden 2.
- `Decimal` text is written without an exponent and without trailing fraction zeros (`"150.5"`, `"200"`); readers accept any plain decimal text (`"150.50"`).
- Unknown-field preservation applies to the three top-level maps. A barcode map and the kind-details map do not keep unknown fields, so adding a field inside them requires a new `schema_v`.
- **Until the first release, schema version 1 is not frozen.** No stored data exists yet, so fields added before then (header #19, #20, #21, loyalty details #1 and #3, boarding pass #18, all of 2026-12-23) are part of version 1. From the first build that stores real data, the rule above applies without exception.
- Implementation notes for the v1 codec:
  - #4 `colorRGBA`, #8 `pinnedRank`, #9 `customRank` and #18 are written only when set; an absent colour means the default derived from the organization.
  - #16 `numberSuffix` is the last **4** characters of the normalized primary number and is written only when that number has at least 8 characters. It is recomputed on every write and ignored on read.
  - Gift card `balanceHistory` is details field #5 (written when not empty).
  - Not yet written: #37 `conflicts` (Stage 4), the boarding pass fields other than #13 and #14 (Stage 2). Loyalty points (§3.7) are written since 2026-12-23.
  - A header can be read alone (`ItemRecordCodec.decodeHeader`), and the PIN alone (`decodePIN`). Listing and search use `ItemHeader` only.
  - The encoder refuses anything the decoder would refuse: a part larger than 1 MiB, an amount that is not a number or has more than 38 digits.
  - Instants are whole milliseconds; code rounds a date (`Date.roundedToMilliseconds`) where it enters the model.

## 8. SQLite schema (v1)

```sql
PRAGMA journal_mode = WAL;
PRAGMA synchronous = FULL;
PRAGMA foreign_keys = ON;
PRAGMA secure_delete = ON;
PRAGMA temp_store = MEMORY;
PRAGMA user_version = 1;

CREATE TABLE meta (
  key   TEXT PRIMARY KEY,
  value BLOB NOT NULL
) WITHOUT ROWID;
-- Required meta keys (SECURITY §6.2, ADR-008). None is secret; no root key,
-- recovery phrase or recovery entropy is stored here in any form.
--   wallet_id            16 bytes, set at onboarding, never changes
--   root_id              16 bytes = HKDF(WRK, wallet_id, "cw/v1/root-id")
--   root_generation      u32 BE, 1 at onboarding, +1 per phrase replacement
--   recovery_scheme      u8 = 1
--   phrase_confirmed     u8 0/1 (gates .cwbackup creation, FR-111)
-- root_id / root_generation change only inside the phrase-replacement transaction.

CREATE TABLE key_registry (
  key_id      BLOB PRIMARY KEY CHECK (length(key_id) = 16),
  purpose     INTEGER NOT NULL,
  version     INTEGER NOT NULL,
  state       INTEGER NOT NULL,          -- 0 active, 1 retiring, 2 retired
  seal_count  INTEGER NOT NULL DEFAULT 0,
  created_at  INTEGER NOT NULL,
  wrapped_key BLOB NOT NULL              -- WrappedKey CBOR (SECURITY §4.2)
) WITHOUT ROWID;

-- One table for every encrypted user record (owner decision O-06, 2026-12-23).
-- Before this decision the table was "items" and attachments pointed at it.
CREATE TABLE records (
  record_id   BLOB PRIMARY KEY CHECK (length(record_id) = 16),
  record_type INTEGER NOT NULL,          -- 1 wallet item, 2 receipt, 3 contact card. Reveals the type and the
                                         -- count per type: S0, accepted (as for aux_records)
  schema_v    INTEGER NOT NULL,
  key_id      BLOB NOT NULL REFERENCES key_registry(key_id),
  rev         INTEGER NOT NULL,          -- local monotonic revision
  header_ct   BLOB NOT NULL,             -- what lists and search need
  body_ct     BLOB NOT NULL,
  secrets_ct  BLOB,                      -- NULL when no secrets
  quarantined INTEGER NOT NULL DEFAULT 0 -- set when AEAD open fails
) WITHOUT ROWID;
CREATE INDEX records_rev ON records(rev);
CREATE INDEX records_type ON records(record_type);

CREATE TABLE attachments (
  attachment_id BLOB PRIMARY KEY CHECK (length(attachment_id) = 16),
  owner_id      BLOB NOT NULL REFERENCES records(record_id) ON DELETE CASCADE,  -- any record type
  key_id        BLOB NOT NULL REFERENCES key_registry(key_id),
  byte_len      INTEGER NOT NULL,        -- ciphertext length (bucketed)
  metadata_ct   BLOB NOT NULL
) WITHOUT ROWID;
CREATE INDEX attachments_owner ON attachments(owner_id);

CREATE TABLE aux_records (                -- categories, tags, settings, device info, backup log
  record_id  BLOB PRIMARY KEY CHECK (length(record_id) = 16),
  record_type INTEGER NOT NULL,           -- reveals type (category/tag/settings): S0 accepted
  schema_v   INTEGER NOT NULL,
  key_id     BLOB NOT NULL REFERENCES key_registry(key_id),
  rev        INTEGER NOT NULL,
  payload_ct BLOB NOT NULL
) WITHOUT ROWID;

-- R2 only (migration v2):
-- CREATE TABLE outbox (seq INTEGER PRIMARY KEY, record_id BLOB NOT NULL, enqueued_at INTEGER NOT NULL);
-- CREATE TABLE sync_state (zone TEXT PRIMARY KEY, change_token BLOB);
```

No column contains S1–S3 plaintext. `rev` is local and never exported.

`record_type` is not trusted: each type is sealed under its own context label (SECURITY §4.1), so a row whose type column was changed fails authentication instead of being read as another type. Where another document still says "the `items` table", it means `records` with `record_type = 1`; this section wins.

## 9. Import / export formats

### 9.1 Generic JSON (`kartka-export`, plaintext, version 1)

```json
{
  "format": "kartka-export",
  "version": 1,
  "exportedAt": "2026-11-07T10:00:00Z",
  "app": {"name": "Kartka", "version": "1.0.0"},
  "items": [
    {
      "id": "8f8c…-uuid",
      "kind": "loyalty | membership | giftCard | coupon | boardingPass",
      "organization": "Сільпо",
      "displayName": "Власний рахунок",
      "cardNumber": "0012345678905",
      "barcodes": [{"symbology": "ean13", "payload": "0012345678905", "payloadBase64": null, "displayHint": "upcA", "primary": true}],
      "color": "#FF6A00FF",
      "category": "Groceries",
      "tags": ["family"],
      "favorite": true,
      "notes": "…",
      "expiresOn": "2027-01-31",
      "reminderDaysBefore": 14,
      "createdAt": "…", "updatedAt": "…", "lastUsedAt": null,
      "details": { "balance": "250.00", "currency": "UAH", "pin": null }
    }
  ]
}
```

- Card numbers and payloads are **strings** (leading zeros). Decimals are strings. Dates ISO 8601.
- `pin` present only if the user opted in (FR-097).
- Images and pkpass are omitted from JSON (available in `.cwbackup`/`.cwexport`); optional `"attachments": "omitted"` marker.
- Implemented in `Packages/CWImportExport` (`JSONExchange`): absent values are left out rather than written as null (null is accepted on import); keys are sorted; items in Recently Deleted are not exported; `archivedAt` is included; kind details use the keys `memberName`, `membershipID`, `level`, `issuingOrganization`, `validFrom`, `balance`, `currency`, `purchasedOn`, `initialValue`, `title`, `description`, `discountText`, `promoCode`, `singleUse`, `usedAt`, `passTypeIdentifier`, `serialNumber`. Balance history, pinned state and custom order are not part of version 1 of this format. Import never rejects the whole file for one bad entry: bad entries are listed with their position.
- Receipts (added 2026-12-24, still version 1 because the key is optional and older readers ignore it): an optional top-level `receipts` list with `id`, `purchasedOn`, `merchant`, `title`, `total`, `currency`, `notes`, `category`, `tags`, `linkedItemID` (the `id` of an entry in `items`), `returnUntil`, `warrantyUntil`, `qrText`, `pages` (number of images), `attachments: "omitted"`, `createdAt`, `updatedAt`, `archivedAt`. Export only: an import reports how many receipts the file lists and creates none, because a receipt without its image is not saved (FR-154); `.cwbackup` is the way to move receipts.
- The JSON Schema is `docs/kartka-export-v1.schema.json` (draft 2020-12). It describes form only (types, date and decimal text, known kinds and symbologies); value rules such as check digits and length limits are the app's. CI validates an export holding every kind and field against it with an independent validator, and a Swift test fails when the exporter and the schema name different keys.

### 9.2 Generic CSV (version 1)

UTF-8 (BOM accepted on import, written on export for Excel compatibility), RFC 4180, header row required. Columns (order-insensitive on import; unknown columns offered for mapping):

`kind, organization, display_name, card_number, barcode_format, barcode_value, category, tags (semicolon-separated), favorite (true/false), notes, expires_on (YYYY-MM-DD), balance, currency, pin, promo_code, coupon_title, member_name, membership_id, points`

`points` (loyalty points balance, a plain decimal) was added on 2026-12-23 as the last column; a file without it imports as before.

- Import: per-column mapping UI; `barcode_format` accepts names in §3.2 plus common aliases (`EAN13`, `EAN-13`, `UPC-A`→ean13+upcA hint, `CODE_128`, `QR_CODE`).
- Export: values beginning with `=`, `+`, `-`, `@`, tab, CR are prefixed with `'` to prevent spreadsheet formula injection (T-15) — **except** the code columns `card_number`, `barcode_value`, `pin`, `promo_code` and `membership_id`, which are written as-is but always quoted (a leading `+`/`-`/`=`/`@` there is preserved, because changing one character makes a code useless; a warning is placed in the export notes and on the export screen).
- Import, JSON and CSV: every imported item gets a **new** `itemID`. The `id` in a JSON file is kept only as `originalID` for the review screen; an entry that repeats an `id` already seen in the same file is rejected. An import therefore can never overwrite an existing item, and the duplicate check (FR-083) always runs.

### 9.3 Encrypted formats

`.cwbackup` and `.cwexport`: SECURITY §7.

### 9.4 Competitor formats

None verified as available (ARCHITECTURE F-20). Stocard is discontinued (cards migrated to Klarna); SuperCards and mobile-pocket have no documented export file. Importers are built only once a real export sample and its documentation exist (OQ-08). The generic CSV mapping UI is the migration path meanwhile.

## 10. Validation rules (summary)

| Rule | Detail |
|---|---|
| EAN-13 | 13 digits, GS1 mod-10 check digit |
| EAN-8 | 8 digits, mod-10 |
| UPC-A (input) | 12 digits, mod-10 → stored as ean13 `"0"+value`, hint upcA |
| UPC-E | 8 digits (number system 0/1 + 6 + check); check digit computed via expansion to UPC-A |
| ITF-14 | 14 digits, mod-10 |
| I2of5 | even number of digits (odd → user prompted to add leading 0 explicitly; never automatic) |
| Code 39 | `[0-9A-Z \-.$/+%]`, optional mod-43; full-ASCII variant allows ASCII 0–127 |
| Code 128 | ASCII 0–127 (FNC1 for GS1-128 represented as `\u001D`-separated application identifiers), ≤ 80 chars |
| Codabar | `[0-9\-$:/.+]` with start/stop `A–D` |
| QR / Aztec / PDF417 / Data Matrix | length within symbology capacity at chosen ECC; bytes allowed |
| Normalization (duplicate detection only) | NFKC → remove whitespace, `-`, `.` → uppercase; organization: case/diacritic fold + trim |
| Dates | `expiresOn ≥ purchasedOn`, `validFrom ≤ expiresOn` |
| Money | non-negative, ≤ 10⁹, scale ≤ minor units of currency |

## 11. Synchronization metadata (Stage 4)

Added in schema v2 inside the encrypted body/header (never in clear columns):

```
SyncMeta {
  #1 itemVV: VersionVector                 // {deviceID: counter}
  #2 fieldRegisters: { fieldNumber → FieldRegister }   // ARCHITECTURE §12.2
  #3 tombstone: FieldRegister<Bool>
  #4 createdBy: deviceID
}
HLC { physicalMs: uint64, logical: uint16, deviceID: UUID }   // ordering tiebreak only
ConflictEntry { fieldNumber, value (CBOR), dot, hlc, detectedAt }
```

Version vectors are pruned only for devices removed **and** whose entries are dominated in every known replica (Stage 4 detail).

## 12. Versioning and migration strategy

| Layer | Version carrier | Policy |
|---|---|---|
| Envelope (CWE1/CWS1) | magic + version byte | New version only for crypto changes; readers support all prior versions indefinitely |
| Record schema | `schema_v` column + AAD | Additive changes (new optional field numbers) don't bump; semantic/required changes bump; codec reads all versions; background upgrade |
| SQLite schema | `PRAGMA user_version` | Ordered transactional migrations; pre-migration snapshot |
| Backup container | header `format_version` | Readers accept ≤ own version; newer ⇒ explicit "update the app" |
| Export JSON/CSV | `version` field / documented columns | Importers accept all published versions |

Migration test requirement: every released schema version keeps a fixture database in `Fixtures/db/v{N}.sqlite` (with known keys) that CI migrates to the latest and verifies.
