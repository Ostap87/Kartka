# Kartka — Pending verification

Everything that has been built or decided but **not yet verified**, grouped by what is needed to verify it. Update this file whenever something is added, verified or dropped. When an item is verified, move it to the bottom table with the evidence.

Last updated: 2026-12-23.

> **GitHub CI is not running (2026-12-23).** GitHub refused the "Packages test" run with: "The job was not started because recent account payments have failed or your spending limit needs to be increased." Only the account owner can fix this (GitHub → Settings → Billing & plans). **The packages were compiled and tested locally instead** (local run on the owner's PC, 2026-12-23: official Docker image `swift:6.4.2` (Linux x86_64), `swift test` in each package): CWBarcode 16, CWDomain 126, CWImportExport 54 tests, 0 failures, no compile errors. That run is not recorded on `ci-logs-packages` and did not include the zbar scan check, which only the workflow runs; the last zbar result (24 of 24) is from commit `852d9b7`, before `Code39.swift` was changed.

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
| D-01 | ISO 4217 minor units: the lists of zero-decimal and three-decimal currencies in `ItemValidator` | Written from memory, not compared with the official ISO table |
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
| O-01 | Accept residual risk RR-10 (a displayed contact QR can be photographed) |
| O-02 | Acceptance review of spike revision 3.2 (revision 3.1 was the last one formally accepted) |
| O-03 | P1 open questions for Stage 1 in `docs/OPEN_QUESTIONS.md` (for example OQ-06, OQ-19, OQ-20). OQ-21 was decided on 2026-12-23 |
| O-04 | DEFLATE for `.pkpass` is decoded by in-house pure-Swift code (`Inflate.swift`, about 200 lines, compared with zlib output in CI). ADR-007 named the reader as in-house and noted that Apple `Compression` can decode raw DEFLATE. Decide: keep the pure-Swift decoder (runs in Linux CI, one code path), or switch to `Compression` on device and keep the Swift decoder for tests only |
| O-05 | Receipt archive (OQ-30; stage decided: Stage 2): own section or mixed with cards, handling of the receipt QR code, residual risk RR-11 |
| O-06 | Database layout before `CWPersistence` is written: one `records` table for items, receipts and contact cards, and attachments that are not tied to `items` by a foreign key (REVIEW A-03) |
| O-07 | Add a macOS job that runs the package tests on an Apple platform (REVIEW A-09). It uses paid macOS minutes on a private repository |
| O-08 | Confirm or correct the readings of SECURITY.md listed under `interpretations` in `TestVectors/crypto-v1.json` |

## 5. Verified so far (with evidence)

| What | Evidence |
|---|---|
| Spike revisions 3.1 and 3.2 compile with Xcode 26.6 for the device SDK and the Simulator, no errors or Swift warnings | `ci-logs` branch, runs 1–2 |
| The spike's 28 launch known-answer tests pass in the iOS Simulator (BIP-39, HKDF, AES-GCM) | `ci-logs` branch, `sim-app-log.txt`. Not device evidence |
| `CWBarcode` (15), `CWDomain` (91) and `CWImportExport` (43) unit tests pass on Linux (Swift 6.4.2), commit `852d9b7` | `ci-logs-packages` branch |
| The DEFLATE decoder reproduces zlib output for stored, fixed and dynamic blocks; the ZIP reader rejects 16 hostile or malformed archives and survives every truncation and single-byte change of one small archive | `ci-logs-packages` branch, `cwimportexport-test.log`. Vectors made with Node.js zlib; no real passes |
| zbar decodes all 24 generated test barcodes to the exact input values | `ci-logs-packages` branch, `zbar-decode.txt` |
