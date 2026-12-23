# Kartka — Pending verification

Everything that has been built or decided but **not yet verified**, grouped by what is needed to verify it. Update this file whenever something is added, verified or dropped. When an item is verified, move it to the bottom table with the evidence.

Last updated: 2026-12-23.

> **GitHub CI works again (2026-12-23).** It was blocked by the account billing for part of the day; the owner restored it. Run 10 for commit `9617354`: CWBarcode 16, CWDomain 134, CWImportExport 56 tests, 0 failures; zbar scan check 24 of 24. The same code also passed locally in the `swift:6.4.2` Docker image, which remains an allowed fallback.

## 1. Needs a Mac with Xcode (or a paid developer account with TestFlight) and iPhones

| # | What to verify | How | Blocks |
|---|---|---|---|
| V-01 | SPIKE-01 on physical iPhones: launch known-answer tests, S-1…S-10 and K6 (revision 3.2) | `docs/spikes/SPIKE-01-MAC-VALIDATION.md` | All encryption, key storage, recovery and storage code |
| V-02 | F-24a: an `NSFileProtectionComplete` database stays readable after the device passcode is removed | SPIKE-01 S-2 | Recovery path R-2 (SECURITY §6.5) |
| V-03 | F-24b: files and their protection class survive an encrypted device-backup restore | SPIKE-01 S-7, S-8 (S-7 needs a second iPhone; a development build may lose its data on restore, so TestFlight is preferred) | Recovery path R-3, OQ-06 |
| V-04 | F-22, F-23: Keychain `WhenPasscodeSetThisDeviceOnly` items and Secure Enclave keys are unusable after passcode removal and on another device | SPIKE-01 S-3, S-4, S-7 | ADR-008 assumptions |
| V-05 | D1: what the SQLite file-protection flag alone does for `-wal`, `-shm`, `-journal` | SPIKE-01 control databases | Product rule for explicit protection (SECURITY §5) |
| V-06 | The spike's fail-closed path really blocks everything when a known-answer test fails | Only read in code so far; needs a deliberately broken build on a Mac | Trust in the spike gate |
| V-07 | Secure Enclave key lookup with a match-all query returns access-controlled keys | SPIKE-01 C3 lines | Spike finding R3 |
| V-08 | The locked-device probe runs in time in the background | SPIKE-01 S-1, S-9 | Locked-state measurement |
| V-09 | Generated EAN-13, UPC-A, EAN-8, Code 39 and ITF barcodes scan from an iPhone screen on real retail scanners (laser and imager) | TEST_PLAN §6.3, AC-303. Only zbar has decoded them so far | RISK-02 |
| V-10 | How the iOS and Android cameras import a vCard QR with `X-SOCIALPROFILE` and several `URL` lines | Show the contact QR to real phones | FR-142 wording, OQ-29 |
| V-11 | F-05: Vision / DataScanner reports UPC-A as EAN-13 with a leading zero, like AVFoundation | Scanner test sheet on a device | FR-041 |
| V-12 | F-06: Core Image can or cannot draw Data Matrix | Small device or Simulator test | OQ-16 (zxing-cpp decision) |
| V-13 | Secure Enclave unlock time on an old device (iPhone XS class) | Device timing | NFR performance budgets |
| V-14 | Checkout Mode brightness boost and restore, Face ID flows, screenshots and app-switcher cover | Device tests in TEST_PLAN | Stage 1 acceptance |
| V-15 | A `.pkpass` signature is checked with PassKit (`PKPass(data:)`) and the result is shown to the user. `PKPassFile` reads `pass.json` only and does not check `manifest.json` or `signature` | Valid and tampered pass fixtures on a device or Simulator (TEST_PLAN pkpass row) | FR-034 import of boarding passes, T-16 |
| V-16 | The in-memory ZIP reader with real passes from airlines and with the malicious-file corpus under a memory limit (AC-202). CI covers hand-made hostile archives and single-byte damage of one small archive only | Device or Simulator run with Instruments | T-15 |
| V-17 | Receipt archive: on-device text recognition of dates and totals on real Ukrainian thermal receipts (faded, crumpled, long); the image size per page needed to read the smallest print; capture of long receipts in parts | Device test with a set of real receipts | FR-151, FR-155, OQ-30. `ReceiptTextScanner` is tested with synthetic text only |
| V-18 | "Protected by the iPhone lock only" mode (FR-118, ADR-009): a Secure Enclave key created with `[.privateKeyUsage]` and no `.userPresence`, accessibility `WhenPasscodeSetThisDeviceOnly`, is usable only while the device is unlocked, is lost when the passcode is removed, and is not restored to another device | New spike case in the next PasscodeProbe revision, on a device | FR-118 must not ship before this |
| V-19 | What `String.folding(options: .diacriticInsensitive, locale: uk)` does to й, ї, є, ґ on iOS (the specification no longer relies on it, FR-007) | A unit test on an Apple platform | L10N-004 |
| V-20 | Which local notification requests iOS keeps when more than 64 are added (sources disagree), and that rebuilding the schedule on launch is enough | Device test | FR-127 |
| V-21 | iOS 18 Control Center / Action Button controls and App Intents that open the app on a chosen card without storing card data outside the app | Device test | FR-123 |
| V-22 | Whether iOS or the printer keeps a copy of a printed page (print preview cache, AirPrint) | Document check and device test | FR-119, RR-14 |
| V-23 | JSON import tells `true`/`false` from numbers by the number's stored type (`objCType` "c"/"B"). Checked on Linux Foundation only; on Apple Foundation `1 as? Bool` also succeeds, so `"favorite": 1` may be read as true there | macOS CI job (`ReminderExchangeTests`, import tests) | JSON import, FR-120 |
| V-24 | `InstantText` (hand-written date-time text) agrees with `ISO8601DateFormatter` on Apple Foundation as it does on Linux | macOS CI job (`InstantTextTests.testAgreesWithTheSystemFormatter`) | JSON export/import, pkpass dates |
| V-25 | Real boarding passes: which field keys airlines use, and whether the short key list fills passenger, flight, seat and gate often enough to be useful | A few real .pkpass files from the owner (parsed locally, never committed) | DATA_MODEL §3.6, FR-034 |
| V-26 | Generated Code 128, GS1-128, UPC-E and Codabar barcodes scan on real retail scanners. UPC-E of number system 1 has been read by one decoder only (ZXing): zbar reads number system 0 only | Device and scanners, as V-09 | RISK-02 |
| V-27 | Interface texts (`Localization/strings-draft.json`, 124 texts, uk and en): never seen on a screen, not reviewed by an editor, plural forms not built | The app target; an editor's read of the Ukrainian text | Every screen |
| V-28 | Receipt record field numbers (DATA_MODEL §5.1: header #1–#13, body #30–#33) are proposed, not frozen; no storage code has used them | Owner review when Stage 2 storage starts | Receipt archive |
| V-30 | Acceptance criteria AC-214…AC-231 (contact card, receipt archive) are drafts written from the requirements | Owner review; AC-222 needs a number once receipt fixtures exist | Stage 2 sign-off |
| V-29 | Store card, coupon and generic passes offered as loyalty card, coupon and membership: tested with hand-written pass.json only, no real pass of these styles | Real .pkpass files of these styles | FR-090 |

Available now: one iPhone 13 Pro Max (personal device). With it and a Mac or TestFlight, everything above except V-03's second-device part and the old-device timing in V-13 can be done. S-2…S-5 turn the passcode off (Apple Pay cards are removed) and S-8 erases the phone.

## 2. Needs accounts or registrations

| # | What | Needed for |
|---|---|---|
| A-01 | Apple Developer Program (USD 99 per year). Decide Organization or Individual (OQ-25): legal entity, D-U-N-S number, EU trader status | TestFlight, signing in CI, V-01 without a Mac, release |
| A-02 | Choose and reserve the bundle ID. It is permanent (OQ-25) | First TestFlight upload |
| A-03 | Check that the app name "Kartka" is free on the App Store and not a trademark problem (OQ-28) | First TestFlight upload |
| A-04 | Later stages only: Google Cloud project (Drive), Cloudflare (relay), Pass Type ID certificate | Stages 4–7 |

## 3. Needs a document check or a specialist

| # | What | Why it is uncertain |
|---|---|---|
| D-01 | ISO 4217 minor units in `ItemValidator`: compared on 2026-12-23 with SIX Group List One published 2026-09-17 (see §5) | The table is amended a few times a year: repeat the comparison before each release |
| D-02 | Export compliance classification (OQ-27) | Needs a legal read before release |
| D-03 | External security review of the crypto design and code (OQ-23) | No independent expert has reviewed it |
| D-04 | A second independent review of the spike's test logic | The second reviewer stopped on a usage limit; the compiler and Simulator covered syntax and vectors only |
| D-05 | Items marked `[re-verify]` in `docs/RELEASE.md` and the "Partial" or "Unverified" facts in ARCHITECTURE §25 (F-12 Drive quota, F-15, F-20 competitor exports) | Platform rules change; some were never confirmed |
| D-06 | License choice (OQ-22) | Until chosen, all rights are reserved |
| D-07 | Whether a photo or copy of a receipt is accepted for returns, exchanges and warranty claims (Ukraine first, then the EU) | Not checked against the law or shop practice; the app must not promise it (FR-163) |
| D-08 | Format and content of QR codes printed on fiscal receipts | Not checked against a primary source; FR-158 only stores the text |
| D-09 | Using shop names (word marks, no logos) in a built-in list to identify the shop of a card (FR-029) | Not checked with a lawyer or against App Review 5.2; the list ships only after the check |

## 4. Needs an owner decision

| # | Decision |
|---|---|
| O-01 | **Decided 2026-12-23:** residual risk RR-10 accepted |
| O-02 | Acceptance review of spike revision 3.2. **Decided 2026-12-23:** it is done together with the first device run, as one new revision that also adds the case for the device-lock-only mode (V-18). Still open until then |
| O-03 | **Decided 2026-12-23:** OQ-06 include in device backups; OQ-09 no logos; OQ-13 no widgets or Watch in 1.0; OQ-19 no strict biometrics; OQ-20 no wipe; OQ-21 opt-in lock mode (ADR-009); OQ-22 closed until 1.0, then MPL-2.0 after the external review |
| O-04 | **Decided 2026-12-23:** keep the pure-Swift DEFLATE decoder as the only code path (it is what CI tests); Apple `Compression` is not used |
| O-05 | **Decided 2026-12-23:** receipts in their own section; receipt QR stored as text and opened on request; RR-11 accepted |
| O-06 | **Decided 2026-12-23:** one `records` table with `record_type`; attachments belong to any record (DATA_MODEL §8) |
| O-07 | **Decided 2026-12-23:** macOS job added (`.github/workflows/packages-macos.yml`), started by hand and once a week, not on every push, to limit paid macOS minutes. **It has not run yet:** the first manual run (2026-12-23) was cancelled by GitHub after 15 minutes in the queue ("The job was not acquired by Runner of type hosted", macOS runner capacity). So nothing has been tested on an Apple platform; read the result of the next weekly or manual run |
| O-08 | **Decided 2026-12-23:** the readings in `TestVectors/crypto-v1.json` are confirmed; SECURITY §4.2 (`WrappedKey`) made exact and covered by a vector. The vectors show that implementations agree, not that the scheme is sound: that is the external review (OQ-23) |
| O-09 | OQ-25, still the owner's actions: say whether a legal entity exists (if not: Individual account, decided 2026-12-23), choose the permanent bundle ID, declare EU trader status |

## 5. Verified so far (with evidence)

| What | Evidence |
|---|---|
| Spike revisions 3.1 and 3.2 compile with Xcode 26.6 for the device SDK and the Simulator, no errors or Swift warnings | `ci-logs` branch, runs 1–2 |
| The spike's 28 launch known-answer tests pass in the iOS Simulator (BIP-39, HKDF, AES-GCM) | `ci-logs` branch, `sim-app-log.txt`. Not device evidence |
| ISO 4217 minor units: every code whose minor unit is not 2 is in `ItemValidator` (0: 17 codes, 3: 7 codes, 4: 2 codes); UYI, CLF and UYW were missing and were added | `list-one.xml` from six-group.com, `Pblshd="2026-09-17"`, SHA-256 `33139b438657d1cee116ba737807ea71d19d6de4b90f799a09c56f0cc6a1b0ff`, read by a script on 2026-12-23; `CurrencyMinorUnitTests` |
| Code 128 (all 107 bar patterns, sets A, B and C, shift, every change of set), GS1-128 with FNC1, UPC-E (both number systems, all ten check digits), Codabar (all 20 characters): decoded to the exact input | zbar 0.23.93 (66 of 66 samples it can read) and zxing-cpp 2.3.0 (75 of 75 compared; includes Code 39 Full ASCII for every ASCII character except NUL, tab, LF and CR), locally in Docker on 2026-12-23 and in CI (`zbar-decode.txt`, `zxing-decode.txt`). Software decoders only |
| `docs/kartka-export-v1.schema.json` is a valid JSON Schema (2020-12); an export holding every kind and every field validates; ten malformed files do not; the exporter writes no key the schema lacks and the schema names no key the exporter lacks | python-jsonschema 4.23 locally and in CI (`schema-check.txt`); `ExportSchemaTests` |
| `CWBarcode` (15), `CWDomain` (91) and `CWImportExport` (43) unit tests pass on Linux (Swift 6.4.2), commit `852d9b7` | `ci-logs-packages` branch |
| The DEFLATE decoder reproduces zlib output for stored, fixed and dynamic blocks; the ZIP reader rejects 16 hostile or malformed archives and survives every truncation and single-byte change of one small archive | `ci-logs-packages` branch, `cwimportexport-test.log`. Vectors made with Node.js zlib; no real passes |
| zbar decodes all 24 generated test barcodes to the exact input values | `ci-logs-packages` branch, `zbar-decode.txt` |
