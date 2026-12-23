# Kartka — Product Specification

| | |
|---|---|
| Document | SPEC.md |
| Stage | 0 — Product & Architecture Definition |
| Version | 1.0 (Stage 0 baseline) |
| Date | 2026-11-07 |
| Status | **Approved 2026-11-07** (Stage 0 product-owner approval; recovery per ADR-008) |
| Related | [ARCHITECTURE.md](ARCHITECTURE.md), [SECURITY.md](SECURITY.md), [DATA_MODEL.md](DATA_MODEL.md), [TEST_PLAN.md](TEST_PLAN.md), [OPEN_QUESTIONS.md](OPEN_QUESTIONS.md) |

**Conventions.** Requirement keywords follow RFC 2119 (MUST, SHOULD, MAY). Every requirement carries an ID and a target release:
`R1` = App Store 1.0 (Stages 1–3), `R2` = Stage 4 (cloud/sync), `R3` = Stage 5 (system integrations), `F` = later future stage.
ID prefixes: `FR` functional, `NFR` non-functional, `SEC` security/privacy, `UX` user experience, `A11Y` accessibility, `L10N` localization, `AC` acceptance criteria.

Items marked **⚠ Challenge** are places where this spec deliberately deviates from, narrows, or clarifies the Stage 0 prompt. Each is cross-referenced to an ADR or open question.

---

## 1. Product overview

Kartka is a free, privacy-focused, offline-first iPhone app that stores loyalty cards, membership cards, gift cards, coupons and boarding passes, and presents their barcodes at checkout. All wallet data is encrypted on the device with keys the user controls. No account, server, or network connection is required for any core function.

## 2. Product goals

| ID | Goal | Measured by |
|---|---|---|
| G-1 | Checkout in ≤ 2 interactions after launch (excluding device authentication) | UI test AC-107; usability test median ≤ 4 s launch→barcode |
| G-2 | Total privacy: no plaintext card data ever leaves the device | Network inspection AC-305; code review; privacy label "Data Not Collected" |
| G-3 | Total offline reliability for core features | Airplane-mode regression suite AC-110 |
| G-4 | Native, premium iOS feel | HIG review, accessibility audit, TestFlight feedback |
| G-5 | Data durability — user can always get their data back | Backup/restore round-trip AC-205; recovery-phrase restore on clean device AC-206 |
| G-6 | Small and fast | Install size < 20 MB (target), performance budgets in NFR-010…NFR-019 |

Non-goals for 1.0: payment cards, NFC, Apple Pay, retailer integrations, any server, any account.

## 3. Target users

- **P1 "Card hoarder"** — 20–200 physical loyalty cards; wants to leave the physical wallet at home.
- **P2 "Deal hunter"** — many coupons and gift cards; cares about balances and expiry.
- **P3 "Privacy-conscious"** — refuses Stocard-style apps due to tracking; wants offline and E2E.
- **P4 "Migrator"** — moving from Stocard (now Klarna), SuperCards, mobile-pocket.
- Secondary (future): families sharing cards (F), multi-device users (R2).

## 4. Supported platforms

| Platform | Release | Notes |
|---|---|---|
| iPhone, native Swift/SwiftUI | R1 | Minimum iOS: **iOS 18.0 proposed** — see [ADR-006](ADR/ADR-006-minimum-ios-version.md), OQ-01 |
| iPad (iPhone app in compatibility mode) | R1 (unoptimized) | Native iPad layout is F |
| Web app (TypeScript, WebCrypto) | F (Stage 6) | Only with a cloud storage configuration |
| Android | Out of scope | Data formats kept platform-neutral |

## 5. Functional requirements

### 5.0 Scope decisions of 2026-12-23

The owner accepted the product recommendations of [REVIEW-2026-12-23.md](REVIEW-2026-12-23.md) §1. The rows below are changed accordingly; a withdrawn requirement keeps its number, which is never reused.

| Decision | Effect in this document |
|---|---|
| R-01 Stage 1 is delivered in two slices, the second about one day after the first | **Slice 1a:** loyalty card only; camera scan and manual entry; EAN-13/UPC-A, EAN-8, Code 128, Code 39, QR; Checkout Mode; list, search, pinned, recent; app lock, encryption, recovery phrase; uk + en. **Slice 1b:** every other R1 requirement. Nothing is removed; the acceptance criteria are split the same way |
| R-02 Favorites dropped | FR-004 withdrawn, FR-006 |
| R-03 Categories only in 1.0 | FR-026 (tags stay in the data model, no tag screens until R3) |
| R-04 One layout in 1.0 | FR-001 (list; the grid is R3) |
| R-05 Undo instead of a confirmation dialog | FR-022 |
| R-06 `.cwexport` deferred | FR-096 |
| R-07 Auto-archive off by default | FR-012 |
| R-08 One alternate barcode in the 1.0 screens | FR-027 |
| R-09 Recovery phrase after the first card | FR-110 |
| R-10 Optional "protected by the iPhone lock only" mode | FR-118, ADR-009, THREAT_MODEL RR-12 |
| R-11 Open a card from outside the app | FR-123 moved to R1 |
| R-12 Search folding that is safe for Ukrainian | FR-007, L10N-004 |
| R-13 Limit on scheduled reminders | FR-127 |
| R-17 Dependencies | NFR-041 |
| R-18 Check-digit hint on manual entry | FR-047 |
| R-20 Share one card | FR-128 |
| R-21 Printable recovery sheet | FR-119 |
| R-22 Built-in list of shop names, no logos | FR-029 |
| R-23 Points balance on a loyalty card | FR-039 |
| R-24 Backup health screen | FR-129 |
| R-25 Contact card and receipt archive do not block 1.0 | §5.12a and §5.12b stay in Stage 2; if Stage 2 runs long, 1.0 ships without them and they follow in 1.1 |

### 5.1 Wallet and home screen

| ID | Requirement | Rel |
|---|---|---|
| FR-001 | The home screen MUST show all non-archived wallet items in a list of coloured tiles. A grid view is added in R3 (decision R-04); the data and the tile design MUST NOT prevent it. | R1 |
| FR-002 | The home screen MUST show a "Pinned" section (max 8 items, user-ordered) above all other content when any item is pinned. | R1 |
| FR-003 | The home screen MUST provide a "Recent" section showing the last 6 items opened in Checkout Mode, togglable in Settings. | R1 |
| FR-004 | **Withdrawn 2026-12-23 (decision R-02).** There is no separate "favorite" mark: Pinned (FR-002) and Recent (FR-003) cover it. Record field #7 `isFavorite` stays in the format: no screen sets or shows it, and a value that arrives by import is kept and exported unchanged (DATA_MODEL §3.1). | — |
| FR-005 | Sort options MUST include: recently used, recently added, alphabetical (locale-aware collation), expiration date (soonest first, no-expiry last), custom order. | R1 |
| FR-006 | Filters MUST include: item type, category, expired/active, used/unused coupons. Filters combine with AND. A tag filter is added with the tag screens (R3, FR-026). | R1 |
| FR-007 | Search MUST match store/organization name, card name, category, tags (when present), notes (opt-in), and card-number suffix (last 4+ digits). Matching ignores case. It ignores diacritics **for Latin letters only** (é = e), and reads the Latin letters ł, ø, đ, ħ, ı, ß, æ, œ, þ, ð as l, o, d, h, i, ss, ae, oe, th, d. It MUST NOT fold Cyrillic letters: in Ukrainian **й**, **ї**, **є**, **ґ** are letters of their own, and removing "diacritics" would make ї equal і and й equal и. The apostrophe forms `'`, `’` and `ʼ` are treated as the same character. The exact behaviour of the platform folding with a Ukrainian locale is unverified (PENDING V-19), so the rule is implemented and tested in `CWDomain`, not delegated to the platform. | R1 |
| FR-008 | Search results MUST update as the user types with latency per NFR-013. | R1 |
| FR-009 | The add action MUST be reachable from the home screen in one tap and offer: Scan, From Photo, Enter Manually, Import File. | R1 |
| FR-010 | The home screen MUST remain responsive with 5,000 items (scale target; see NFR-015). | R1 |
| FR-011 | Custom ordering MUST be editable by drag-and-drop in list view; order persists. | R1 |
| FR-012 | Expired items and used coupons MUST be visually distinguished (an "Expired" / "Used" badge) and are listed after the active ones. They MAY be moved automatically to an "Archive" view; this setting is **off by default** (decision R-07), because a card that leaves the list by itself looks like lost data and many "expired" loyalty cards still work. | R1 |

### 5.2 Card management

| ID | Requirement | Rel |
|---|---|---|
| FR-020 | Users MUST be able to create every item type manually. | R1 |
| FR-021 | Users MUST be able to edit every user-editable field of every item type. | R1 |
| FR-022 | Deleting one item MUST NOT ask for confirmation: it moves the item to "Recently Deleted" for 30 days and offers Undo (FR-023). "Recently Deleted" offers Restore and Delete Now. Delete Now and every deletion of several items at once MUST require confirmation. (Decision R-05.) | R1 |
| FR-023 | Undo MUST be offered for 5 s after delete, archive, mark-as-used (snackbar/toast), in addition to Recently Deleted. | R1 |
| FR-024 | Users MUST be able to duplicate an item; the duplicate gets a new identifier and the suffix " (copy)" in its display name. | R1 |
| FR-025 | Users MUST be able to set item color (palette of 16 + custom), and a front image and optional back image. | R1 |
| FR-026 | Users MUST be able to assign one category per item. Categories are user-manageable; a default set is provided (Groceries, Fashion, Pharmacy, Fuel, Electronics, Restaurants, Travel, Entertainment, Other). Tags stay in the data model (`tagIDs`) and in import/export, but there are no tag screens in 1.0 (decision R-03); they are R3. | R1 |
| FR-027 | An item MAY hold up to 5 barcode records in the data model; exactly one is primary and is shown first in Checkout Mode. The 1.0 screens let the user add and show the primary barcode and **one** alternate (decision R-08); more are kept if they arrive by import and are shown as a plain list in Details. | R1 |
| FR-028 | The store logo MUST be user-provided (photo/crop) or a generated monogram. **⚠ Challenge:** no bundled third-party brand logos in R1 — trademark risk under App Review 5.2 and install-size impact (RISK-08, OQ-09). | R1 |
| FR-029 | The add screen MAY offer a short built-in list of common shop names with a tile colour and the barcode type the shop usually prints, so a card can be added with fewer taps. Names only: no logos, no claim of partnership (FR-028). **⚠ Not legally checked:** a shop name is a trademark used here only to identify the shop; the list ships only after the check in PENDING D-09. The list is a small data file, updated with the app, never fetched. (Decision R-22.) | R1 (1b) |

### 5.3 Item types and fields

Field-level definitions, types, nullability and sensitivity are normative in [DATA_MODEL.md](DATA_MODEL.md). Summary:

| ID | Type | Key fields beyond common fields | Rel |
|---|---|---|---|
| FR-030 | Loyalty card | organization, card name, card number, barcodes | R1 |
| FR-031 | Membership card | + member name, membership ID, level, organization, expiration | R1 |
| FR-032 | Gift card | + balance (decimal), currency (ISO 4217), PIN (hidden by default), expiration, purchase date, manual balance history | R1 |
| FR-033 | Coupon | + title, description, discount text, promo code, optional barcode, expiration, single-use flag, used state + used date | R1 |
| FR-034 | Boarding pass | imported from `.pkpass` only in R1; extracted fields + original package retained | R1 (Stage 2) |

Common fields: id, type, organization, display name, notes, color, images, category, tags (no tag screens in 1.0, FR-026), pinned, custom order, created, updated, last used, archived, deleted-at.

| ID | Requirement | Rel |
|---|---|---|
| FR-035 | Gift card PIN MUST be masked by default and revealed only by an explicit tap; reveal auto-hides after 30 s or on leaving the screen. | R1 |
| FR-036 | Gift card balance updates MUST be manual; each update is recorded in a local balance history (date, old, new, note). | R1 |
| FR-037 | Coupons MUST support "Mark as used"; single-use coupons marked used move to Archive. | R1 |
| FR-038 | Boarding pass detail MUST show a persistent notice: "Information may be outdated — check with the airline." Times are shown in the departure airport's time zone when it is present in the pass. | R1 |
| FR-039 | A loyalty card MAY carry a points balance typed by the user (a plain decimal number, no currency), with the same manual history as a gift card balance (FR-036). Nothing is fetched from the shop. (Decision R-23.) | R1 (1b) |

### 5.4 Barcode scanning

| ID | Requirement | Rel |
|---|---|---|
| FR-040 | The camera scanner MUST recognize EAN-13, EAN-8, UPC-A, UPC-E, Code 128, Code 39, ITF (ITF-14 and Interleaved 2 of 5), QR, PDF417, Aztec, Data Matrix, offline. | R1 |
| FR-041 | **⚠ Challenge — UPC-A:** Apple's Vision/AVFoundation have no distinct UPC-A symbology; a UPC-A code is reported as EAN-13 with a leading `0` (ARCHITECTURE §6.3). UPC-A is a strict subset of EAN-13 — the bar pattern is identical — so checkout rendering is unaffected. The app MUST store the barcode payload exactly as decoded (13 digits), record `symbology = ean13` and set `displayHint = upcA` when the first digit is `0`, so the human-readable number is shown as the 12 digits printed on the physical card. The user can switch the hint. | R1 |
| FR-042 | Scanned values MUST be stored byte-exact as decoded (leading zeros preserved, no trimming, no numeric conversion). Card numbers are always strings. | R1 |
| FR-043 | Checksums MUST be validated for EAN-13, EAN-8, UPC-A, UPC-E, ITF-14 (mandatory check digit) and, when the user indicates it is present, Code 39 mod-43. A failed checksum MUST block save until the user corrects or explicitly overrides with "Save anyway" (logged as `validationOverride=true`). | R1 |
| FR-044 | The user MUST be able to correct a recognized value and change its symbology before saving. | R1 |
| FR-045 | When a frame contains several barcodes the scanner MUST let the user pick one (tap highlight). | R1 |
| FR-046 | Unsupported symbologies MUST produce a clear message naming the detected format (if known) and offer manual entry. | R1 |
| FR-047 | A manual-entry path MUST exist for every supported symbology with live format validation. When only the check digit is wrong, the screen SHOULD say which last digit the other digits call for ("the last digit should be 7 if the rest is right"), without changing what the user typed (decision R-18). | R1 |
| FR-048 | If the device does not support the primary scanner (see ARCHITECTURE §6.2), the app MUST fall back to the AVFoundation scanner transparently. | R1 |
| FR-049 | Scanning MUST NOT require network access and MUST NOT request location. | R1 |

### 5.5 OCR

| ID | Requirement | Rel |
|---|---|---|
| FR-050 | Using on-device Vision text recognition, the app MUST propose: card number, organization name, coupon code, expiration date. | R1 |
| FR-051 | OCR proposals MUST be shown as editable suggestions with a visual "Suggested" marker; nothing OCR-derived is saved without an explicit user confirmation step. | R1 |
| FR-052 | OCR MUST run with `recognitionLanguages` including `uk-UA` and `en-US` where supported. | R1 |
| FR-053 | When a barcode and an OCR number disagree, the barcode value wins as the default proposal and the discrepancy is shown. | R1 |

### 5.6 Add from Photos / screenshots

| ID | Requirement | Rel |
|---|---|---|
| FR-060 | The app MUST use `PhotosPicker` (out-of-process picker) so no Photos library permission is requested. | R1 |
| FR-061 | Barcode detection and OCR MUST run on the selected image; the user can crop/zoom to a region and re-run detection. | R1 |
| FR-062 | A preview of extracted data MUST be confirmed before the item is created. | R1 |
| FR-063 | The app MUST accept images shared via the Share Sheet (share extension) — **R1 if size budget allows, otherwise R3** (OQ-14). | R1/R3 |
| FR-064 | Source images used only for extraction MUST NOT be persisted unless the user chooses to keep them as the card image. | R1 |

### 5.7 Checkout Mode

| ID | Requirement | Rel |
|---|---|---|
| FR-070 | Opening an item from the home screen MUST open Checkout Mode directly (barcode visible), not an edit/detail form. Details are one tap away. | R1 |
| FR-071 | The barcode MUST be rendered black-on-white regardless of Dark Mode, with quiet zones at least as large as the symbology specification requires (table in ARCHITECTURE §6.4; the app applies ≥ 10X on both sides of every 1D code, 4 modules for QR, ≥ 1 module for Data Matrix/Aztec, ≥ 2X for PDF417). | R1 |
| FR-072 | 1D barcodes MUST be rendered with integer device-pixel module widths (no anti-aliased bars) and at least 2 px per module. | R1 |
| FR-073 | The human-readable card number MUST be shown under the code, grouped for readability (display-only grouping; stored value unchanged). | R1 |
| FR-074 | Screen brightness MUST be raised to maximum on presentation (setting, default on) and restored to the exact prior value on dismissal, backgrounding, lock, or interruption, and re-applied on return to foreground while still presenting. | R1 |
| FR-075 | The idle timer MUST be disabled while Checkout Mode is visible and restored on exit. | R1 |
| FR-076 | Pinch-to-zoom and a full-screen toggle MUST be available; rotating the device to landscape SHOULD present 1D codes enlarged. | R1 |
| FR-077 | Rendering MUST be deterministic: the encoded value is the stored value; a unit test round-trips render→decode for every symbology (AC-104). | R1 |
| FR-078 | Opening Checkout Mode MUST update `lastUsedAt` locally. | R1 |

### 5.8 Validation and duplicate detection

| ID | Requirement | Rel |
|---|---|---|
| FR-080 | Format validation per symbology: allowed character set and lengths (e.g. EAN-13 = 13 digits incl. check; Code 39 = `0-9A-Z -.$/+%`; Code 128 = ASCII 0–127). | R1 |
| FR-081 | Normalized number = Unicode NFKC → remove spaces, hyphens, dots → uppercase. Used only for comparison; never written back to `cardNumber`. | R1 |
| FR-082 | Expiration validation: expiration must not precede purchase date; items whose expiration is in the past show "Expired". Dates without time are interpreted as end-of-day in the device's current time zone. | R1 |
| FR-083 | Duplicate check runs on manual save, scan save, and import, comparing (normalized number, normalized organization, symbology) and source identifiers (e.g. pkpass `passTypeIdentifier`+`serialNumber`). | R1 |
| FR-084 | On a potential duplicate the user MUST choose Merge (field-by-field picker), Skip, or Keep Both. No silent overwrite in any path. | R1 |

### 5.9 Import / export

| ID | Requirement | Rel |
|---|---|---|
| FR-090 | Import `.pkpass` via Share Sheet, Files ("Open in"), and in-app document picker. Pass signature validity MUST be checked and shown (valid / invalid / unknown); invalid passes MAY be imported with a warning. A boarding pass keeps its fields (FR-034). A store card, a coupon and a generic pass are offered as a loyalty card, a coupon and a membership card with the organization, the description and the barcodes only; the card number, balance and expiry day are not derived from the pass, and the import screen shows the pass's fields so the user can copy them. An event ticket is not imported in R1 (owner, 2026-12-23). | R1 (Stage 2) |
| FR-091 | Imported boarding passes MUST offer "Add to Apple Wallet" using the original signed package (no re-signing). | R1 (Stage 2) |
| FR-092 | Import CSV (documented generic schema, UTF-8, RFC 4180) and the app's JSON export format. | R1 (Stage 2) |
| FR-093 | Import of competitor exports ONLY where a real export format is verified (OQ-08). No reverse-engineering of private databases. | R1 if available |
| FR-094 | Every import MUST show a preview with field mapping (CSV), per-row validation status, and duplicate status before committing. | R1 |
| FR-095 | Import MUST be transactional: either all accepted rows commit or none; rows the user excluded or that failed validation are reported in an import summary. | R1 |
| FR-096 | Export: single item, selection, full wallet — formats: encrypted backup (`.cwbackup`), plaintext JSON, plaintext CSV. The password-protected export (`.cwexport`) is deferred to R3 (decision R-06): it would add a second encrypted format and a weak-password risk for little benefit in 1.0. | R1 (Stage 2) |
| FR-097 | Plaintext exports MUST require device authentication and an explicit warning confirmation; PINs are excluded unless the user ticks "Include PINs". | R1 |
| FR-098 | Import size limits: file ≤ 50 MB, ≤ 10,000 rows, pkpass ≤ 10 MB uncompressed total with per-entry limits (malicious-file defense, see THREAT_MODEL T-15). | R1 |

### 5.10 Backup and restore (R1 scope)

| ID | Requirement | Rel |
|---|---|---|
| FR-100 | The user MUST be able to create a full encrypted backup file and save it via the Files picker to any location (iCloud Drive, On My iPhone, third-party providers, external drive). | R1 |
| FR-101 | Backups MUST be restorable on a new device using only the backup file and the recovery phrase. | R1 |
| FR-102 | Before restore, the app MUST validate the backup (format, version, authentication, manifest counts) and show a summary (item count, date, app version). | R1 |
| FR-103 | Restore modes: "Replace wallet" (requires confirmation + device auth; a pre-restore local backup is created automatically) and "Merge into wallet" (duplicate detection applies). | R1 |
| FR-104 | Settings MUST show last successful backup time and a reminder (configurable: never / 7 / 30 days) when no backup exists after N changes. | R1 |
| FR-105 | Automatic backup to a chosen destination (iCloud Drive folder via security-scoped bookmark, WebDAV NAS) with modes Automatic / Ask / Manual. | R2 |
| FR-106 | The app MUST display pending-backup count and last error for automatic destinations. | R2 |

### 5.11 Security, lock and onboarding (functional view)

| ID | Requirement | Rel |
|---|---|---|
| FR-110 | First launch MUST run onboarding: value proposition → create wallet (generates keys, no ceremony) → enable Face ID/Touch ID → add the first card. **The recovery phrase is shown after the first card is saved** ("You now have something to lose"), not before (decision R-09): the root key exists from the first second either way, and a person with nothing stored yet has no reason to write 24 words down. The rules of FR-111 apply from that moment. Storage choice in R1 is "On this iPhone" only (OQ-05). | R1 |
| FR-111 | **⚠ Challenge:** recovery-phrase confirmation MAY be deferred ("Remind me later") but the app MUST then show a persistent, dismissible-per-session banner and block creating backups until confirmed (because the phrase is the only key to a backup file). Rationale: forcing a 24-word ceremony before first use harms activation; decision OQ-03. | R1 |
| FR-112 | App lock with timeouts: Immediately, 30 s, 1 min, 5 min, 15 min (default: 1 min). The lock is on by default; FR-118 describes the one way to relax it. | R1 |
| FR-113 | Unlock via Face ID / Touch ID with device passcode fallback; if biometrics and passcode are unavailable, the app MUST explain that a device passcode is required (see SEC-011). | R1 |
| FR-114 | Restore wallet from recovery phrase + backup on a clean install ("I already have a wallet"). | R1 |
| FR-115 | Settings → Data: delete selected items, clear a category, Delete All Data (re-auth + typed confirmation), Reset App (deletes data, keys, caches, settings, Spotlight entries). | R1 |
| FR-116 | Settings → Security: show recovery phrase again (requires device auth; reconstructed from the root key, never read from storage), replace recovery phrase (creates a new root key and phrase, requires confirmation before it takes effect, re-encrypts data in the background; the old phrase stops opening this wallet but **older backup files and iPhone device backups** still open with it). Before confirmation the screen MUST state: new backups use the new phrase; existing `.cwbackup` files may still require the previous phrase; existing iPhone device backups may also contain data protected by the previous key; the user should create a new backup; the app cannot guarantee that earlier device backups no longer hold recoverable old key material (exact wording: SECURITY §6.6). After commit it MUST offer "Create backup now". The UI MUST NOT imply that replacement revokes old backups. | R1 |
| FR-117 | When the device key is unavailable (passcode removed, device erased/restored, migration), the app MUST offer phrase recovery of the local database (SECURITY §6.5 R-2/R-3) and require a device passcode before opening the wallet. | R1 |
| FR-118 | Settings → Security MAY offer **"Protected by the iPhone lock only"** (off by default; decision R-10, [ADR-009](ADR/ADR-009-device-lock-only-mode.md)). When it is on, the app opens without its own Face ID / passcode step. Turning it on requires device authentication and a warning that anyone holding the unlocked iPhone can open the wallet. Still requiring device authentication every time, in either mode: revealing a PIN (FR-035), showing or replacing the recovery phrase (FR-116), the printable sheet (FR-119), plaintext export and share (FR-097, FR-128, FR-160), Delete All Data and Reset (FR-115), and turning this mode on or off. Data at rest stays encrypted and tied to this device and its passcode in both modes. Whether the platform behaves as ADR-009 assumes is unverified (PENDING V-18); the mode MUST NOT ship before that check. | R1 (1b) |
| FR-119 | Settings → Security MAY produce a printable recovery sheet: the 24 words, the date and the wallet name, for the system print dialog only. It requires device authentication and a warning that the printed page opens the wallet together with any copy of its data (RR-9). The sheet is never saved as a file by the app and is not offered to the share sheet. (Decision R-21, THREAT_MODEL RR-14.) | R1 (Stage 2) |

### 5.12 Reminders and integrations

| ID | Requirement | Rel |
|---|---|---|
| FR-120 | Local notifications before the expiration date of any card that has one — loyalty card, membership, coupon, gift card (decision 2026-12-23: loyalty cards included; boarding passes have none, their dates are not copied from the pass). Default 3 days before at 09:00 local, set for the whole wallet. Each card can turn its reminder off or choose its own number of days (0…365; 0 = the day itself); the time of day is always the wallet's. A used coupon has no reminder. When a card is added later than its reminder moment, the reminder fires on the date itself if that is still ahead. No server. Notification body MUST NOT contain card numbers or PINs. Scheduling follows FR-127. JSON export carries the card's choice as `reminderOff` / `reminderDaysBefore`. | R1 |
| FR-121 | Boarding pass departure reminder (default 3 h before) where departure time is known. | R1 (Stage 2) |
| FR-122 | Spotlight indexing of display name, organization and category only; off-switch in Settings removes all indexed entries. | R3 |
| FR-123 | App Intents / Shortcuts "Show my [organization] card" and a Control Center / Action Button control that opens a chosen card: both only launch the app, which unlocks as usual and then shows Checkout Mode. No card data is stored outside the app for them; the list of names offered to the system is the same data Spotlight may see (FR-122) and has the same off-switch. Moved from R3 to R1 (decision R-11), because it gives most of the speed of a widget without decrypted data outside the app. Details of iOS 18 controls are unverified (PENDING V-21). | R1 (1b) |
| FR-124 | Nearby store suggestions (opt-in, user-defined locations, on-device, region monitoring limits). | F |
| FR-125 | AirDrop / QR encrypted transfer. | R3 |
| FR-126 | Apple Wallet export of user-created cards (server-side signing). | F (Stage 5, gated by OQ-10) |
| FR-127 | iOS keeps at most 64 pending local notification requests per app, and gives no error for the rest. The app MUST therefore schedule only the soonest reminders (at most 60, across cards and receipts) and MUST rebuild the schedule on every launch and after every change that affects a reminder. Which reminders are chosen is pure logic in `CWDomain`, tested without a device. (Decision R-13.) | R1 |
| FR-128 | The user MAY give one loyalty or membership card to another person: as a QR code on screen that another copy of Kartka scans, or as a `kartka-export` JSON file through the share sheet. It is a one-time **plaintext** copy, so it requires device authentication and a warning (as FR-097). PINs are never included. Gift cards and coupons carry value, so sharing one needs a second, explicit confirmation. The receiver sees the preview and duplicate check of any import (FR-094). This is not group sharing (FR-134) and not the encrypted transfer of FR-125. (Decision R-20, THREAT_MODEL RR-13.) | R1 (Stage 2) |
| FR-129 | Settings → Backup MUST show the state of the user's safety net in one place: whether the recovery phrase is confirmed, the date of the last `.cwbackup`, whether the iPhone's own backup includes the wallet (OQ-06), and a "Check a backup" action that runs the whole validation of SECURITY §7.2 on a chosen file **without** restoring it. (Decision R-24; extends FR-104.) | R1 (Stage 2) |

### 5.12a My contact card (owner idea, 2026-11-23; scheduled for Stage 2)

A personal card with the details the user chooses to show to another person: phone, email, web page, Instagram and other social profiles. The other person scans a QR code from the user's screen.

| ID | Requirement | Rel |
|---|---|---|
| FR-140 | The user MAY create one or more contact cards (for example "Personal", "Work"), each with: name, optional organization, phone numbers, emails, web pages, social profiles (Instagram, Telegram, Facebook, LinkedIn, X, TikTok, YouTube, or any link) and a short note. | R1 (Stage 2) |
| FR-141 | Before showing the QR code, the user MUST be able to switch individual fields on or off for that share. Only the switched-on fields are put into the code. | R1 (Stage 2) |
| FR-142 | **⚠ Challenge:** the QR code MUST contain a standard vCard 3.0, not a private format. Any phone camera can then read it and offer "Add contact", so the other person does **not** need Kartka. Kartka additionally recognizes the same code in its own scanner. | R1 (Stage 2) |
| FR-143 | Sharing MUST work fully offline, with no server and no link shortener: the data is in the code itself. | R1 (Stage 2) |
| FR-144 | When Kartka scans a contact QR code, it MUST show a preview and offer: save in Kartka as a received contact, add to iOS Contacts (system sheet, no Contacts permission), or discard. Nothing is saved or opened automatically, and links are shown as text with an explicit Open action (T-18). | R1 (Stage 2) |
| FR-145 | The contact QR screen MUST use the Checkout Mode display rules (black on white, quiet zone, brightness boost and restore). | R1 (Stage 2) |
| FR-146 | The app MUST show the encoded size and warn above 600 bytes (dense codes scan poorly), and MUST refuse above 1,500 bytes, asking the user to switch fields off. | R1 (Stage 2) |
| FR-147 | Before the first share the app MUST explain that the code is **not encrypted**: anyone who scans or photographs the screen gets the shown fields, and a shared contact can't be taken back. | R1 (Stage 2) |
| FR-148 | Own contact cards and received contacts are stored encrypted like every other item (sensitivity S2). They are never indexed in Spotlight and never appear in notifications. | R1 (Stage 2) |

Design notes:
- Social profiles are written as `X-SOCIALPROFILE` (Apple's vCard extension) and also as plain `URL` lines, so phones that ignore the extension still get the link. How iOS and Android import these lines is **unverified** and is tested on devices (OQ-29).
- Encoding and decoding live in `Packages/CWDomain` (`ContactCard`, `VCard`), are pure Swift, and are unit-tested in CI. The QR image itself is drawn by Core Image in the UI layer.
- This is not group sharing (FR-134): nothing is synchronized, and the receiver gets a one-time copy.

### 5.12b Receipt archive (owner idea, 2026-12-05; scheduled for Stage 2 — OQ-30)

The user photographs a purchase receipt and keeps it as proof of purchase, for example to return or exchange goods or to claim a warranty. Paper receipts are easily lost, and thermal paper fades. This is a small archive, **not** the Stage 8 module (FR-135): no line items, no statistics, no price comparison.

| ID | Requirement | Rel |
|---|---|---|
| FR-150 | The user MAY add a receipt by photographing it in the app (one or more pages, so a long receipt can be captured in parts), by choosing images through `PhotosPicker`, or by choosing an image or PDF through the document picker. No Photos library permission is requested (FR-060). | R1 (Stage 2) |
| FR-151 | Using on-device text recognition (FR-050…052), the app MUST propose the purchase date and SHOULD propose the total, the currency and the shop name. Proposals are editable suggestions marked "Suggested"; nothing is saved without the user's confirmation (FR-051). Recognition runs on the device only. | R1 (Stage 2) |
| FR-152 | If nothing is recognized, or the proposal is wrong, the user MUST be able to type every field by hand. The purchase date is required and is never filled in silently: the user either confirms a suggestion or enters a date. | R1 (Stage 2) |
| FR-153 | A receipt has: purchase date (required), shop name, a short title of what was bought, total and currency (optional; `Decimal`, never floating point), notes, category and tags, an optional link to one of the user's cards, an optional "return until" date and an optional "warranty until" date. | R1 (Stage 2) |
| FR-154 | **⚠ Challenge (differs from FR-064):** the receipt image is the evidence, so it MUST always be kept. It is stored only as an encrypted attachment, is never written to the Photos library, temporary files or caches in readable form, and is not indexed in Spotlight. | R1 (Stage 2) |
| FR-155 | The stored image MUST stay legible: it is not reduced below the resolution needed to read the smallest print. The exact limit per page is set after a device test (PENDING V-17); the general 2048 px attachment limit (DATA_MODEL §4) is not assumed to be enough for a long receipt. | R1 (Stage 2) |
| FR-156 | The app MUST show a receipt full screen with zoom and pan, so it can be shown to shop staff, with the date, shop and total above it. A brightness boost is available as in Checkout Mode and is restored the same way. | R1 (Stage 2) |
| FR-157 | Receipts live in their own section, not among the cards, so the path to a barcode (G-1) does not get longer. The list is sorted by purchase date (newest first), can be filtered by a date range, and is searchable by shop, title and notes. | R1 (Stage 2) |
| FR-158 | If the receipt carries a QR code (for example a fiscal check code), the app MAY store its text with the receipt. It is never opened automatically. It is shown as text with an explicit Open action that hands the link to the browser (T-18); the app itself still makes no network request. | R1 (Stage 2) |
| FR-159 | Optional local reminders before the "return until" and "warranty until" dates, with the rules of FR-120. The notification text contains no shop name, amount or title. | R1 (Stage 2) |
| FR-160 | The user MAY share or save one receipt (image or PDF) through the system share sheet, after device authentication and a warning that the copy leaves the app's encryption (as FR-097). | R1 (Stage 2) |
| FR-161 | Receipts and their images are part of `.cwbackup`. The app MUST show how much storage receipts use and the expected backup size, and MUST handle a full disk without losing existing data. | R1 (Stage 2) |
| FR-162 | Deleting a receipt moves it to Recently Deleted like any other item; its images are removed after the same 30-day window. | R1 (Stage 2) |
| FR-163 | The app MUST NOT promise that a shop will accept a photo instead of the paper receipt. The first-use text says that Kartka keeps a copy, that acceptance depends on the shop and on local law, and that the paper original of an expensive purchase is worth keeping. | R1 (Stage 2) |

Design notes:
- **Scope change (owner decision, 2026-12-05):** the receipt archive is built in Stage 2. SPEC §17 still keeps purchase *analytics* (line items, statistics, price comparison) out of the first release; they stay in Stage 8, which extends the same records.
- **Storage:** photos are far larger than card records. The scale targets so far assume 5,000 items and 200 images (AC-205). A receipt archive can hold thousands of images, so backup size, backup time and restore memory need their own budget and tests before this ships.
- **Sensitivity:** a receipt can show part of a bank card number, a name, a loyalty number and what was bought (for example medicine). Receipts are S2 data, like card images.
- **Legal:** whether a copy of a receipt is enough for a return or a warranty claim is **not verified** here and differs between countries (PENDING D-07).
- **Unverified platform points:** recognition quality for Ukrainian thermal receipts, and the format of fiscal QR codes (PENDING V-17, D-08).
- The pure logic already exists in `Packages/CWDomain` and is unit-tested in CI: `Receipt`, `ReceiptValidator`, `ReceiptListing` and `ReceiptTextScanner` (finds a date, a total and a currency in recognized text; day-first dates; a doubtful value gives no suggestion). The record codec and all screens are Stage 2 work.

### 5.13 Future modules (specified at intent level only)

FR-130 CloudKit sync (R2) · FR-131 Google Drive backup (R2, conditional) · FR-132 WebDAV/Synology backup (R2) · FR-133 Web app (F) · FR-134 Family/group sharing (F) · FR-135 Receipts & purchase analytics (F) · FR-136 AI deal search (F, opt-in). Architecture for these is in ARCHITECTURE.md §§14–19; detailed requirements are written at the start of their stage.

## 6. Non-functional requirements

### 6.1 Offline

| ID | Requirement |
|---|---|
| NFR-001 | Every R1 feature MUST work with no network interface available (airplane mode), verified by AC-110. |
| NFR-002 | The R1 build MUST make **zero** network requests in normal operation. Exceptions are user-initiated only: opening a support/privacy URL in Safari, and (R2) user-configured backup destinations. |
| NFR-003 | No feature may degrade or block because a cloud destination is unreachable. |

### 6.2 Performance budgets

Measured on the **reference low-end device** (oldest iPhone supported by the minimum iOS — iPhone XS/XR class, A12) and the **reference current device**. Method: XCTest `XCTApplicationLaunchMetric`, `XCTClockMetric`, `XCTMemoryMetric`, Instruments, signposts (`OSSignposter`). Release build, 1,000-item seeded wallet unless noted; median of 10 runs.

| ID | Metric | Budget (A12) | Budget (current) |
|---|---|---|---|
| NFR-010 | Cold launch to lock screen interactive | ≤ 800 ms | ≤ 400 ms |
| NFR-011 | Biometric success → home screen populated (1,000 items) | ≤ 300 ms | ≤ 150 ms |
| NFR-012 | Tap item → barcode fully rendered | ≤ 150 ms | ≤ 80 ms |
| NFR-013 | Search keystroke → results updated (5,000 items) | ≤ 50 ms | ≤ 20 ms |
| NFR-014 | Save single item (encrypt + commit) | ≤ 50 ms | ≤ 20 ms |
| NFR-015 | Home scroll at 5,000 items | no hitches > 1 frame at 60 Hz in 95% of frames (`XCTOSSignpostMetric.scrollingAndDecelerationMetric`) | same at 120 Hz |
| NFR-016 | Camera scanner first frame | ≤ 700 ms | ≤ 400 ms |
| NFR-017 | Resident memory, home idle (1,000 items) | ≤ 80 MB | ≤ 80 MB |
| NFR-018 | Full backup creation (1,000 items, no images) | ≤ 2 s | ≤ 1 s |
| NFR-019 | Install size (App Store "Install size" for reference device) | **< 20 MB target**, hard ceiling 35 MB | — |
| NFR-020 | Battery: 10 min continuous Checkout Mode | no more energy than system Camera idle; Xcode Energy gauge "Low" outside of camera/brightness | — |
| NFR-021 | Warm launch (resume, still unlocked) → last screen | ≤ 200 ms | ≤ 100 ms |

### 6.3 Reliability and data integrity

| ID | Requirement |
|---|---|
| NFR-030 | No write may leave the database in a partially-updated state (all multi-row writes in one SQLite transaction). |
| NFR-031 | Crash or force-quit during any write MUST lose at most the in-flight write; verified by a kill-during-write test (AC-115). |
| NFR-032 | Database schema migrations MUST be forward-only, transactional, and preceded by an automatic local encrypted snapshot; failure rolls back and the app stays usable on the old schema. |
| NFR-033 | Opening data written by a newer app version (downgrade) MUST be detected and refused read-only with a clear message, never corrupted. |
| NFR-034 | Corruption of a single record (auth tag failure) MUST NOT prevent access to the rest of the wallet; the damaged record is quarantined and reported. |

### 6.4 Maintainability and size

| ID | Requirement |
|---|---|
| NFR-040 | Business logic MUST live in Swift packages with no SwiftUI import (testable on macOS host). |
| NFR-041 | Third-party dependencies: **zero**, except what an accepted ADR admits (ADR-007). |
| NFR-042 | Unit test line coverage: Domain, Crypto, Persistence, ImportExport ≥ 85%; overall ≥ 70%. Coverage is a floor, not a goal. |
| NFR-043 | Swift 6 language mode with strict concurrency checking enabled; zero warnings policy in CI. |

## 7. Card types and data fields

Normative definitions: [DATA_MODEL.md §3](DATA_MODEL.md). Sensitivity classes used everywhere:

| Class | Meaning | Examples |
|---|---|---|
| S3 Secret | Never displayed by default, never exported in plaintext by default, never indexed | Gift card PIN, recovery phrase (never stored in any form; reconstructed from the root key, SEC-004) |
| S2 Sensitive | Encrypted at rest; never logged, indexed, or placed in notifications | Card numbers, barcode payloads, member name, notes, images, pkpass package, balances |
| S1 Private metadata | Encrypted at rest; may be shown in notifications/Spotlight only if the user allows | Organization, display name, category, tags, expiration date |
| S0 Operational | May be stored unencrypted | Record UUID, schema version, key ID, ciphertext length |

## 8. User journeys

| ID | Journey | Interactions (target) |
|---|---|---|
| J-01 | First launch → wallet created → phrase saved → first card scanned | ≤ 12 taps + scan |
| J-02 | **Checkout**: launch → (Face ID) → tap pinned/recent card → barcode shown | **1** tap after auth (G-1 allows 2) |
| J-03 | Checkout via search: launch → (Face ID) → tap search, type 2–3 letters → tap result | 2 taps + typing (**⚠** typing is outside the 2-interaction target; pinning/recents cover the 2-tap goal) |
| J-04 | Add by scanning: + → Scan → aim → confirm fields → Save | 3 taps + aim |
| J-05 | Add from screenshot: + → From Photo → pick → confirm → Save | 4 taps |
| J-06 | Gift card balance update after purchase | card → Details → Balance → enter → Save |
| J-07 | Coupon used at checkout | in Checkout Mode → "Mark as used" → Undo available |
| J-08 | Import boarding pass from Mail | Share → Kartka → preview → Import |
| J-09 | Backup to Files | Settings → Backup → Create Backup → choose location |
| J-10 | New phone restore | install → "I already have a wallet" → enter phrase → pick backup file → summary → Restore |
| J-11 | Authentication failure | Face ID fails ×N → passcode fallback → passcode unavailable → explanatory screen |
| J-12 | Lost phrase while device still works | Settings → Security → View phrase (device auth) |

## 9. Navigation model

```mermaid
flowchart TD
    L[Lock screen] -->|auth| H[Home: Pinned · Recent · All]
    H -->|tap item| C[Checkout Mode]
    C -->|Details| D[Item details]
    D -->|Edit| E[Edit sheet]
    H -->|+| A[Add menu: Scan · Photo · Manual · Import]
    A --> S[Scanner] --> R[Review & confirm] --> H
    H -->|search field| Q[Search results] --> C
    H -->|toolbar| ST[Settings]
    ST --> SEC[Security & Recovery]
    ST --> BK[Backup & Restore]
    ST --> DATA[Data & Privacy]
    ST --> ABOUT[About · Privacy policy · Support]
```

Single `NavigationStack` root; Add, Edit, Import, Restore are sheets; Checkout Mode is a full-screen cover. No tab bar in R1 (single primary surface); revisit if R3 adds sections.

## 10. UX requirements

| ID | Requirement |
|---|---|
| UX-001 | Follow Apple HIG; system components first; custom components only for card tiles and barcode presentation. |
| UX-002 | Light and Dark Mode; card tiles use the item color with automatic contrast-safe foreground (WCAG AA 4.5:1 for text). |
| UX-003 | Every screen defines loading, empty, error and success states (documented in the Stage 1 UI spec). Empty home shows one primary action: "Add your first card". |
| UX-004 | Haptics: success on save/scan lock-on, warning on validation failure, selection on reorder. Respect system haptics setting. |
| UX-005 | Animations use system springs; all respect Reduce Motion (cross-fade substitutes). |
| UX-006 | Destructive actions use the `.destructive` role. Deleting one item needs no confirmation and offers Undo (FR-022, FR-023); Delete Now, bulk deletion, Delete All Data and Reset use confirmation dialogs. |
| UX-007 | Lock screen shows only app branding; no item content behind blur. |
| UX-008 | The app switcher snapshot MUST show a privacy cover whenever the app has any wallet content on screen (SEC-020). |
| UX-009 | Error messages: plain language, what happened + what to do; never expose internal error codes alone (code shown as secondary text for support). |
| UX-010 | No interstitials, ratings prompts in the first 7 days, or upsells. Rating prompt via `requestReview` at most per Apple's limits, only after a successful checkout use on ≥ 5 distinct days. |

## 11. Accessibility

| ID | Requirement |
|---|---|
| A11Y-001 | All controls have accessibility labels; card tiles read "Organization, type, [expires date]"; card numbers are read digit-by-digit only on explicit request (rotor action "Read number"). |
| A11Y-002 | Full Dynamic Type support up to AX5 on every screen; layouts reflow (tiles become full-width rows at accessibility sizes). |
| A11Y-003 | Barcode image is labelled "Barcode for [organization]" and is not scaled by Dynamic Type (readability requirement), while surrounding text is. |
| A11Y-004 | Contrast ≥ WCAG 2.2 AA; verified with Xcode Accessibility Inspector audit (`XCUIApplication.performAccessibilityAudit()` in UI tests, available iOS 17+). |
| A11Y-005 | Reduce Motion, Reduce Transparency, Bold Text, Increase Contrast, Smart Invert (barcode excluded via `accessibilityIgnoresInvertColors`). |
| A11Y-006 | All 14 critical journeys (TEST_PLAN §4) executed manually with VoiceOver and at AX3 text size before each release. |

## 12. Localization

| ID | Requirement |
|---|---|
| L10N-001 | Languages at R1: Ukrainian (uk) and English (en). Base development language: English. |
| L10N-002 | All user-facing strings in String Catalogs (`.xcstrings`), including plurals (Ukrainian one/few/many/other). Lint rule rejects string literals in `Text(...)` that are not `LocalizedStringKey`/`LocalizedStringResource`. |
| L10N-003 | Dates, numbers, currencies via `FormatStyle` with the user's locale; currency per item uses ISO 4217 code. |
| L10N-004 | Search folding follows FR-007: case-insensitive for every script, diacritic-insensitive for Latin letters only, never for Cyrillic. The platform call `String.folding(options: [.caseInsensitive, .diacriticInsensitive], locale:)` MUST NOT be applied to Cyrillic text. |
| L10N-005 | Pseudo-localization (double-length) run in UI tests to catch truncation. |
| L10N-006 | Privacy policy and App Store metadata in both languages. |

## 13. Security and privacy requirements (summary)

Full detail in [SECURITY.md](SECURITY.md); threats in [THREAT_MODEL.md](THREAT_MODEL.md).

| ID | Requirement | Rel |
|---|---|---|
| SEC-001 | All S1–S3 data encrypted at rest with AES-256-GCM using keys from the documented hierarchy, independent of iOS Data Protection (which is applied in addition: `NSFileProtectionComplete` for DB and attachments). | R1 |
| SEC-002 | Root key never leaves the device except wrapped by the recovery key or (R2) a device/group key. | R1 |
| SEC-003 | Device unwrap key held in the Secure Enclave, usable only after user presence (biometry or passcode). | R1 |
| SEC-004 | Recovery phrase: BIP-39 English wordlist encoding of the 256-bit wallet root key itself (24 words, OQ-02). Never stored in any form (plaintext or encrypted), never logged or transmitted; re-displayed after device authentication by re-encoding the root key (OQ-04 as revised by ADR-008). Phrase + any copy of the wallet database (this device, iPhone device backup, backup file) opens the wallet; the phrase without any copy recovers nothing, and onboarding MUST say so. Normative: SECURITY §6.2–§6.6. | R1 |
| SEC-005 | Key material zeroized from app memory on lock (best effort; Swift memory model limitations documented). | R1 |
| SEC-006 | No analytics, advertising, tracking, or crash-reporting SDKs. Crash data only via Apple's opt-in system diagnostics (Xcode Organizer). | R1 |
| SEC-007 | No sensitive (S1–S3) values in logs; `os.Logger` with `privacy: .private` by default; a CI test scans logs from the UI test run for seeded card numbers. | R1 |
| SEC-008 | No plaintext S2/S3 in notifications, Spotlight, widgets, Siri responses, clipboard (except explicit copy). | R1 |
| SEC-009 | Clipboard copy of a card number shows a warning the first time, uses `UIPasteboard` local-only + expiration (60 s default) via `setItems(_:options:)` with `.localOnly` and `.expirationDate`, which does not overwrite newer clipboard content. | R1 |
| SEC-010 | Backups and exports authenticated-encrypted; tampering detected before any record is applied. | R1 |
| SEC-011 | The app MUST refuse to create a wallet on a device without a passcode set (Secure Enclave access control requires it) and explain why. | R1 |
| SEC-012 | ATS enforced with no global exceptions; R2 WebDAV allows user-approved certificate pinning for self-signed NAS certificates. | R2 |
| SEC-013 | Privacy policy and App Privacy label match actual behavior; verified by network inspection AC-305 each release. | R1 |
| SEC-020 | App switcher snapshot privacy cover. | R1 |
| SEC-021 | Screenshot limitation documented: iOS cannot block screenshots or screen recording; the app MAY detect `UIScreen.capturedDidChange` and blur S3 fields (PIN) while recording. | R1 |
| SEC-022 | Jailbreak detection is **not** a security control and is not implemented in R1 (bypassable; see THREAT_MODEL A-4). | — |

## 14. Offline behavior

- The local encrypted database is the single source of truth (NFR-001…003).
- R2 cloud features operate on a local outbox; failures never block local edits.
- Boarding passes: shown from stored data offline; no claim of currency. Pass web-service updates (`webServiceURL`) are **not** contacted in R1 (would leak network metadata to the airline and require a network feature) — OQ-12.

## 15. Import / export

See §5.9; formats are normative in [DATA_MODEL.md §9](DATA_MODEL.md) and [ARCHITECTURE.md §11](ARCHITECTURE.md).

## 16. Backup and restore

See §5.10 and [ARCHITECTURE.md §11](ARCHITECTURE.md). Key property: **a backup is restorable with only the file and the recovery phrase**, on any device, without the original storage provider.

## 17. Out of scope (initial release)

Bank/credit/debit cards; payments; Apple Pay; NFC; Apple Watch; widgets; retailer APIs and automatic balance lookup; group sharing; relay server; web app; purchase analytics (the receipt archive of §5.12b is in Stage 2); AI deal search; nearby-store suggestions; multi-device sync; server-side Wallet pass signing; bundled brand-logo catalog; Android; native iPad layout.

**⚠ Challenge — widgets & Watch:** competitor apps heavily use Lock Screen widgets/Watch for checkout. They remain out of scope per the prompt, but the architecture keeps a read-only "checkout projection" API so they can be added in R3 without redesign (OQ-13).

## 18. Acceptance criteria per stage

Each AC is verifiable by an automated test (T), manual test script (M), or inspection (I). Test case IDs map in [TEST_PLAN.md](TEST_PLAN.md).

### Stage 1 — Core Wallet MVP

Stage 1 is delivered in two slices about one day apart (§5.0, decision R-01). A criterion marked **1a** must pass for the first slice; **1b** for the second. Where a criterion covers several kinds or symbologies, slice 1a checks it for what 1a contains (loyalty card; EAN-13/UPC-A, EAN-8, Code 128, Code 39, QR) and slice 1b for everything.

| Slice | Criteria |
|---|---|
| 1a | AC-101, AC-102, AC-103, AC-104, AC-105 (each within the 1a scope), AC-107, AC-108, AC-109, AC-110, AC-111, AC-113, AC-115, AC-116, AC-117, AC-121, AC-123 |
| 1b | AC-101…AC-105 in full, AC-106, AC-112, AC-114, AC-118, AC-119, AC-120, AC-122, and every 1a criterion again on the 1b build |

Accessibility (AC-112) and the performance budgets (AC-114) are measured once, on the 1b build, because the slices are one day apart; a slice-1a build is not released to anyone outside the test group before they pass.

| ID | Criterion | Method |
|---|---|---|
| AC-101 | Create, edit, duplicate, delete, restore-from-Recently-Deleted for each of the 4 manual item types | T (UI) |
| AC-102 | Scanner recognizes each of the 11 required symbologies from the physical test sheet (TEST_PLAN §6.2) on the A12 reference device, ≥ 95% within 3 s | M |
| AC-103 | Leading-zero corpus (TEST_PLAN fixture `leading-zeros.json`, 200 values) round-trips scan → store → render → decode unchanged | T |
| AC-104 | Render→decode round-trip for all supported symbologies, 1,000 random valid values each, 100% match | T |
| AC-105 | Checksum validator passes GS1 published examples and rejects all single-digit mutations | T |
| AC-106 | OCR suggestions are never persisted without confirmation (UI test asserts no record exists before Save) | T |
| AC-107 | Pinned item: launch → auth → 1 tap → barcode visible (UI test counts interactions) | T |
| AC-108 | Brightness restored to prior value after: dismiss, background, lock, incoming call simulation, crash-relaunch | T + M |
| AC-109 | Face ID / Touch ID success, failure, lockout, passcode fallback, no-passcode device | M (physical) |
| AC-110 | Full Stage 1 regression in airplane mode passes; zero network requests observed by proxy | M + I |
| AC-111 | Database file, WAL, and app container contain no seeded card number or organization name in plaintext (extraction test) | T + I |
| AC-112 | Light/Dark, Dynamic Type AX5, VoiceOver for all Stage 1 journeys; `performAccessibilityAudit` passes with no unwaived issues | T + M |
| AC-113 | uk and en complete; no hardcoded strings (lint); pseudo-loc no truncation in critical screens | T |
| AC-114 | Performance budgets NFR-010…017 met on reference devices | T (perf) |
| AC-115 | Kill-during-write test: 1,000 randomized kills, zero corrupted databases | T |
| AC-116 | Recovery phrase generated, confirmed, never present in logs/DB/container dumps | T + I |
| AC-117 | Search and name comparison (FR-007): Latin accents ignored; й, ї, є, ґ never equal to и, і, е, г; apostrophe forms equal. Unit tests in `CWDomain`, plus the same cases on an Apple platform | T |
| AC-118 | Reminders (FR-127): with 200 items that have reminders, at most 60 requests are pending, they are the soonest ones, and the schedule is rebuilt after relaunch and after an edit | T + M |
| AC-119 | "Protected by the iPhone lock only" (FR-118): off by default; turning it on or off asks for device authentication; with it on, the app opens without a prompt but PIN reveal, the phrase, export and Delete All still ask; after device lock the key is unusable. **Gated by PENDING V-18**: if the platform check fails, the feature is withdrawn and this criterion with it | M (physical) |
| AC-120 | Opening a card from the system (FR-123): the intent and the control only launch the app; the barcode appears only after the normal unlock; nothing but names is given to the system, and the off-switch removes them. App group container and extension storage hold no card data | M + I |
| AC-121 | Deleting one item asks nothing, shows Undo, and the item is in Recently Deleted; Delete Now and bulk deletion ask for confirmation (FR-022) | T (UI) |
| AC-122 | Points balance on a loyalty card (FR-039): typed, changed, history kept, survives relaunch and JSON export/import | T |
| AC-123 | The recovery phrase is offered after the first card is saved, not before (FR-110); until it is confirmed the banner stays and `.cwbackup` creation is refused (FR-111) | T (UI) |

### Stage 2 — Import, Export, Backup

| ID | Criterion | Method |
|---|---|---|
| AC-201 | pkpass import from Share Sheet, Files, picker; fields extracted for the 10-pass fixture set; signature status correct for valid/tampered fixtures | T |
| AC-202 | Malicious-file corpus (zip bombs, path traversal, oversized JSON, malformed CSV) rejected without crash or memory > 150 MB | T |
| AC-203 | CSV/JSON import preview, mapping, duplicate resolution; transactional rollback on injected failure | T |
| AC-204 | Export JSON → import JSON on clean install reproduces identical item set (field-level equality) | T |
| AC-205 | Backup → restore (replace and merge) round-trip, 5,000 items + 200 images, equality verified | T |
| AC-206 | Restore on a clean device/simulator using phrase + backup file only | T + M |
| AC-207 | Any single-bit flip in a backup file is detected and restore aborts before applying any record | T (fuzz) |
| AC-208 | Wrong phrase / wrong password produce a distinct, non-leaky error; no partial restore | T |
| AC-209 | Schema migration v1→v2 test with snapshot and rollback on injected failure | T |
| AC-210 | Share one card (FR-128): asks for device authentication; the shared data has no PIN; a gift card or coupon asks a second time; the receiving app shows the import preview and the duplicate check | T + M |
| AC-211 | Backup health (FR-129): shows phrase state and last backup date; "Check a backup" reports valid / damaged / wrong phrase for the fixtures of AC-207 and AC-208 and leaves the wallet unchanged (database bytes compared before and after) | T |
| AC-212 | Printable recovery sheet (FR-119): asks for device authentication; no file with the words is left in the container, caches or the share sheet (container dump after printing) | T + I |
| AC-213 | Receipt storage budget (REVIEW R-19): size per page, total size, backup time and restore memory are set as numbers after the legibility test (PENDING V-17) and then met with 2,000 receipt pages. **No numbers exist yet**; this criterion cannot pass until they do | T (perf) |
| AC-214 | Contact card (FR-140, FR-141): create "Personal" and "Work" cards with every field type; switching a field off removes it from the code and only from that share; the stored card is unchanged | T (UI) |
| AC-215 | Contact code is a standard vCard 3.0 (FR-142, FR-143): the code made by the app decodes to the text `VCard.encode` gives for the switched-on fields, byte for byte; made in airplane mode with zero network requests | T + I |
| AC-216 | Contact code is read by other phones (FR-142): the system camera of an iPhone and of an Android phone offers "Add contact" with name, phone, email and at least the web link of a social profile (PENDING V-10) | M |
| AC-217 | Scanned contact (FR-144): preview shown; nothing is saved or opened until the user chooses; "save in Kartka", "add to Contacts" (no Contacts permission prompt) and "discard" each do only that; a link is plain text until Open is pressed; a code that is not a vCard or is over 1,500 bytes is refused with a message | T (UI) + M |
| AC-218 | Contact code size (FR-146): the encoded size is shown; the warning appears above 600 bytes; above 1,500 bytes no code is drawn and the user is asked to switch fields off | T |
| AC-219 | Contact code display (FR-145) and notice (FR-147): the screen follows the Checkout Mode rules and restores brightness; the "not encrypted" text is shown before the first share and cannot be skipped without acknowledging it | T (UI) |
| AC-220 | Contact privacy (FR-148): own and received contacts are absent from a container dump in readable form, from Spotlight and from notifications | I |
| AC-221 | Add a receipt (FR-150, FR-154): by camera (several pages), by PhotosPicker and by the document picker (image and PDF), with no Photos permission prompt; a receipt cannot be saved without an image; no readable image is left in Photos, temporary files or caches (container dump) | T (UI) + I |
| AC-222 | Suggestions from the receipt text (FR-151, FR-152): for the receipt fixture set the proposed date equals the printed date in at least the share of cases fixed when the set is assembled (PENDING V-17 fixtures; **no number yet**); every proposal is marked "Suggested" and nothing is saved without confirmation; with recognition returning nothing every field can be typed and the date is required | T + M |
| AC-223 | Receipt fields (FR-153): date, shop, title, total with currency, notes, category, tags, linked card, return and warranty dates survive relaunch and a backup round-trip with field-level equality; a total is never a floating-point number (the 0.1 + 0.2 case) | T |
| AC-224 | Legibility (FR-155, FR-156): on the long-receipt fixture the smallest print is readable at full zoom on the smallest supported screen; zoom and pan work; the brightness boost is restored on leaving | M |
| AC-225 | Receipt section (FR-157): receipts never appear among the cards; the path to a barcode is not longer than before (AC for G-1 re-run with 500 receipts present); list order, date-range filter and search by shop, title and notes match `ReceiptListing` | T (UI) |
| AC-226 | Receipt code (FR-158): the text of a printed code is stored exactly as scanned and shown as text; nothing is opened without the Open action; the app makes no network request | T + I |
| AC-227 | Receipt reminders (FR-159): fire before the return and warranty dates by the rules of FR-120; the notification text has no shop name, amount or title | T |
| AC-228 | Share a receipt (FR-160): asks for device authentication and shows the "leaves encryption" warning; the shared file is the image or PDF only | T (UI) |
| AC-229 | Receipts in backups and deletion (FR-161, FR-162): receipts and images restore from `.cwbackup`; storage used by receipts and the expected backup size are shown; a full disk during capture loses no existing data; a deleted receipt is restorable for 30 days and its images are gone after purge | T |
| AC-230 | Wording (FR-163): the first-use text is shown once, in uk and en, and no screen, store text or notification says or implies that a shop accepts a copy | I |
| AC-231 | Receipts in the JSON export: typed fields only, valid against `kartka-export-v1.schema.json`; the export screen says photos are not included; importing such a file creates no receipt and reports how many were left out | T |

AC-214…AC-231 were drafted on 2026-12-23 from FR-140…148 and FR-150…163 and are **not yet reviewed by the owner**. AC-222 has no pass number until the receipt fixture set exists.

### Stage 3 — App Store 1.0

| ID | Criterion | Method |
|---|---|---|
| AC-301 | All Stage 1–2 AC re-run on release candidate build | T + M |
| AC-302 | Physical-device matrix (TEST_PLAN §6.1) passed | M |
| AC-303 | Checkout readability verified with ≥ 3 physical retail scanner types (laser 1D, imager 1D/2D, phone-screen-optimized) | M |
| AC-304 | Security review: MASVS checklist (SECURITY.md §12) completed, no open High findings | I |
| AC-305 | Network inspection (proxy + `nettop`) during full regression: zero unexpected connections | I |
| AC-306 | Privacy policy (uk/en) published; App Privacy label = "Data Not Collected"; privacy manifest present and accurate | I |
| AC-307 | Export compliance answers documented and approved (RELEASE.md §6) | I |
| AC-308 | TestFlight external beta ≥ 2 weeks, ≥ 20 testers, zero open P0/P1 defects | M |
| AC-309 | Install size measured from App Store Connect size report; < 20 MB or documented exception | I |
| AC-310 | Review notes and demo data prepared (RELEASE.md §8) | I |

### Stage 4–9

Acceptance criteria are drafted at the start of each stage and must include, at minimum: Stage 4 — every conflict scenario in ARCHITECTURE §13.4 as an automated test and a 3-device convergence soak test; Stage 5 — Spotlight/Siri never expose S2/S3 (inspection of indexed attributes); Stage 6 — web key never persisted (storage inspection); Stage 7 — removed member cannot decrypt content created after removal; Stage 8 — product normalization precision ≥ 95% on a labelled corpus; Stage 9 — outbound payload inspection shows only user-approved fields.
