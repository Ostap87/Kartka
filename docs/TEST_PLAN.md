# Kartka — Test Plan

| | |
|---|---|
| Document | TEST_PLAN.md |
| Version | 1.0 (Stage 0 baseline, approved 2026-11-07) |
| Date | 2026-11-07 |
| Related | [SPEC.md §18 acceptance criteria](SPEC.md), [SECURITY.md §12](SECURITY.md), [THREAT_MODEL.md](THREAT_MODEL.md) |

---

## 1. Strategy

- **Test pyramid:** most logic lives in UI-free Swift packages (ARCHITECTURE §2) and is unit-tested on the macOS host (fast, deterministic). Integration tests run on the iOS Simulator; UI automation covers 14 critical journeys; physical-device testing covers what simulators cannot (Secure Enclave, Face ID/Touch ID, camera, brightness, real scanners).
- **Determinism:** `Clock`, `RandomSource`, `UUIDSource`, `KeyManager` are injected; crypto tests use fixed vectors; property tests use seeded generators.
- **Framework:** Swift Testing (`@Test`, parameterized tests) for unit/integration; XCTest/XCUITest for UI and performance metrics.
- **Gates:** every PR runs unit + integration + lint; nightly runs UI suite, fuzzers (time-boxed), performance; release candidates run everything + manual device matrix.
- **Defect severity:** P0 data loss/security/crash on core path; P1 core feature broken; P2 non-core broken or core degraded; P3 cosmetic. Release blocks on any open P0/P1.

## 2. Unit testing

| Area | What | Technique | Min coverage |
|---|---|---|---|
| Domain model | Construction, invariants (one primary barcode, kind/details match, limits) | Example + property-based | 90% |
| Validation | Every checksum (EAN-13/8, UPC-A/E, ITF-14, Code 39 mod-43); charset/length rules | GS1 published examples; exhaustive single-digit mutation rejection; random valid generator | 100% branches |
| Barcode normalization | NFKC, separators, case; never mutates stored value | Property: `normalize(x)` idempotent; stored value unchanged after save | 100% |
| Leading zeros | 200-value corpus (`leading-zeros.json`) through codec, JSON, CSV, backup | Round-trip equality | — |
| Barcode encoders | Bit patterns vs. spec tables; quiet zone sizes | Golden module matrices; render→Vision decode (integration) | 95% |
| Duplicate detection | Normalized match, org folding, pkpass identity, near-misses | Table-driven | 95% |
| Dates & expiry | LocalDate end-of-day semantics across time zones and DST; Ukrainian/English formatting | Parameterized over TZ list incl. `Europe/Kyiv`, `Pacific/Kiritimati`, `America/St_Johns` | 95% |
| Money | Decimal parsing/formatting per locale, currency minor units | Table-driven | 95% |
| Crypto | CWE1/CWS1 seal/open; AAD binding (each context field mutated ⇒ failure); padding; HKDF labels; PBKDF2; key wrap; BIP-39 encode/decode/checksum | NIST CAVP GCM vectors, RFC 5869 vectors, BIP-39 reference vectors (entropy↔mnemonic), project vectors `crypto-v1.json` | 100% lines |
| Key hierarchy & recovery (SECURITY §6) | Create wallet; WRK ↔ 24 words round-trip (BIP-39 vectors + 10k random); `root_id`/`KEK_dek` derivations against `crypto-v1.json`; unlock (software SE fake); `root_id` mismatch after device unwrap ⇒ phrase path; R-1…R-5 state machine; wrong word / bad checksum / wrong wallet / wrong generation; phrase replacement (confirmation gate, generation +1, DEK rotation scheduled); device-key re-enrolment; FR-111 backup gate. **Negative recovery integrity (from SPIKE-01 S-10, automated):**
- N1 valid but incorrect 24-word phrase;
- N2 phrase of another wallet (both directions);
- N3 one byte changed in an encrypted record;
- N4 one byte changed in a wrapped DEK;
- N5 unsupported `recovery_scheme` (rejected before any key derivation);
- N6 checksum typo;
- N7 unknown word.

Each must fail at its defined stage, open the copy read-only, leave every data-bearing file byte-identical (SHA-256 before/after), create no device key, and never present a partial wallet as restored | State-machine tests incl. injected failure (crash) at every step of replacement and re-enrolment; relaunch repair; positive control in every negative test | 95% |
| Persistence | CRUD, transactions, quarantine on tag failure, migration steps, downgrade refusal | In-memory + temp-file SQLite | 90% |
| Search/index | Folding (Cyrillic, Latin diacritics), prefix tokens, number suffix, sort orders, 5k items | Table + benchmark | 90% |
| Import/export | CSV RFC 4180 edge cases (quotes, CRLF, BOM, empty fields), mapping, JSON schema, transactional rollback | Fixtures + property round-trip | 90% |
| Backup | Writer/reader round-trip, header MAC, manifest checks | Fixtures + mutation | 95% |
| Sync merge (Stage 4) | Convergence, idempotence, commutativity, associativity; all ARCHITECTURE §12.4 scenarios | Property-based with random op schedules across 3–5 simulated replicas | 100% merge code |
| Lock controller | Timeouts with monotonic clock, background/foreground sequences, device-lock notification | Fake clock + event scripts | 95% |
| Brightness controller | State machine transitions, dirty-flag repair | Event scripts | 100% |

## 3. Integration testing (Simulator + device where noted)

| Integration | Tests |
|---|---|
| SQLite on disk | WAL recovery after simulated crash (kill child process mid-transaction, 1,000 iterations — AC-115); file protection attribute set on DB/WAL/SHM/attachments (`FileManager.attributesOfItem`) |
| Keychain | Item attributes (`ThisDeviceOnly`, accessibility class), no synchronizable flag, deletion on Reset |
| Secure Enclave | **Device only:** key creation with ACL, ECIES unwrap requires presence, failure on cancel, behavior after passcode removal (manual) |
| Camera scanning | Recorded-frame injection into detection pipeline (simulator); live scanning on device (§6.2) |
| Photos import | PhotosPicker with fixture images (screenshots of each symbology, low-contrast, rotated, multiple codes) |
| Vision decode of rendered codes | Render each symbology at 3 sizes → `VNDetectBarcodesRequest` → payload equality (AC-104) |
| Notifications | Scheduling/cancel on expiry edit; content contains no S2/S3 (inspect `UNNotificationRequest`) |
| Backup & restore | Files export/import via document picker automation; restore on clean simulator with phrase |
| pkpass | `PKPass(data:)` signature status for valid/tampered fixtures; zip reader limits; `PKAddPassesViewController` presentation |
| Cloud adapters (Stage 4) | CloudKit development container; WebDAV against a local test server (Docker `bytemark/webdav` or Synology test unit) with valid, self-signed and changed certificates; Google Drive test account |
| Import/export | End-to-end through `UIDocumentPicker` with fixtures |

## 4. UI automation (XCUITest)

Launch arguments enable a test mode: in-memory software key store (no SE), seeded wallet, deterministic clock, animations off. Test mode is compiled only into the `Debug`/`UITest` configurations (`#if CW_TEST_HOOKS`) — never into Release (checked by a CI symbol scan).

| # | Journey | Key assertions |
|---|---|---|
| UI-01 | First launch | Onboarding screens, wallet created, privacy text present (uk + en runs) |
| UI-02 | Initial security setup | No phrase screen before the first card; after the first card is saved the phrase is offered (FR-110); confirmation (pick words) succeeds/fails correctly; deferral banner and blocked backup (FR-111, AC-123) |
| UI-03 | Add card manually | Each kind; validation errors; save; appears on home |
| UI-04 | Scan card | Injected frame source → detection → review → save |
| UI-05 | Add from image | Picker fixture → suggestions marked "Suggested" → no record before Save (AC-106) |
| UI-06 | Edit card | All fields; undo; updatedAt changes |
| UI-07 | Display barcode | **Interaction count from launch ≤ 2** for pinned (AC-107); brightness controller called; number shown |
| UI-08 | Search | uk/en queries; Latin accents ignored ("cafe" finds "Café"); "миика" does not find "Мийка", "іжак" does not find "Їжак"; all apostrophe forms find "Комп'ютер"; number suffix; latency signpost (AC-117) |
| UI-09 | Pin | Pin limit 8, ordering, persistence across relaunch (favorites were withdrawn, FR-004) |
| UI-10 | Delete card | One item: no confirmation, undo toast, Recently Deleted restore; Delete Now and bulk delete: confirmation; purge (AC-121) |
| UI-11 | Import cards | CSV with mapping, duplicates (merge/skip/keep both), error summary |
| UI-12 | Export backup | Backup created, file present, last-backup timestamp shown |
| UI-13 | Restore backup | Replace and merge modes; wrong phrase error; tampered file error |
| UI-14 | Authentication failure | Simulated cancel/failure/lockout via test key store; lock screen states; step-up prompts for sensitive ops |
| UI-15 | Lock-only mode (FR-118) | Off by default; step-up to turn on, warning shown; app opens without prompt; PIN, phrase, export, Delete All still prompt; step-up to turn off (AC-119; the key behaviour itself is a device test, V-18) |
| UI-16 | Open a card from the system (FR-123) | Intent with a card name launches the app locked; after unlock Checkout Mode shows that card; with the off-switch no names are offered (AC-120) |
| UI-17 | Share one card (FR-128) | Step-up; preview has no PIN; second confirmation for a gift card; file opens as an import preview in a second install (AC-210) |
| UI-18 | Backup health (FR-129) | States for: phrase unconfirmed, no backup yet, backup today; "Check a backup" on valid, damaged and foreign files (AC-211) |
| UI-19 | Loyalty points (FR-039) | Enter, change, history list, negative value refused (AC-122) |
| UI-20 | Contact card (FR-140…148) | Create two cards; switch fields off for one share; size warning and refusal; "not encrypted" notice before the first share; scan a contact code: preview, save in Kartka, add to Contacts, discard; link opens only on Open (AC-214, AC-217…219) |
| UI-21 | Receipt archive (FR-150…163) | Add by camera (two pages), PhotosPicker and document picker; confirm and correct suggestions; type everything by hand; list order, date filter, search; full-screen view with zoom; share with step-up; delete and restore; first-use text (AC-221…230) |

Each journey also runs: Dark Mode, Dynamic Type `accessibility3`, pseudo-localization, `XCUIApplication().performAccessibilityAudit()`.

## 5. Security testing

| # | Test | Method | Frequency |
|---|---|---|---|
| 5.1 | Crypto test vectors | Unit (§2) | Every PR |
| 5.2 | Authentication failure scenarios | UI-14 + physical matrix §6.1 | Nightly / RC |
| 5.3 | Recovery lifecycle (SECURITY §6.4–§6.6, ADR-008), physical devices | **R-1** normal unlock; Face ID fail → passcode. **R-2** remove passcode → app refuses to open until a passcode is set → phrase opens the **local** database with no backup file → new SE key; repeat with phrase confirmation postponed (no backups exist). **R-3** encrypted iPhone backup restored to a second phone, and to the same phone after Erase All Content → phrase opens the wallet; Keychain/SE keys are absent (never assumed). **R-4** `.cwbackup` on a clean install → phrase → restore. **R-5** no copy → onboarding message verified. **Failures:** unknown word, bad checksum, valid phrase of another wallet, old-generation phrase on current database, current phrase on old-generation backup → correct message, nothing written. **Replacement:** the screen shows the required old-backup wording (SECURITY §6.6) before confirmation and "Create backup now" after commit, and never says "revoke"/"invalidate"; new phrase requires confirmation; old phrase then fails on the local database but still opens an older `.cwbackup` and an older device backup (expected, RR-8); kill the app at each step → relaunch repair leaves exactly one working device wrap; DEK rotation completes. **Re-display:** "Show my phrase" equals the written phrase. **Platform assumptions:** verified first by [SPIKE-01](spikes/SPIKE-01-passcode-removal.md) before any recovery code is written; its cases are re-run here against the real app | RC; SPIKE-01 first in Stage 1 |
| 5.4 | Tampered/malicious input | Bit-flip fuzzing of `.cwbackup` (every byte position on a small file; random on large) — must fail before writes (AC-207) with the expected BK-01…BK-08 code (SECURITY §7.2); header > 16 KiB, header length > file size, unknown `recovery_scheme`, swapped `root_id`, truncated before final segment, appended segment, spliced segments from two backups of the same wallet. Malicious corpus: zip bombs (ratio > 100), 10k-entry zips, `../` paths, symlink entries, deeply nested JSON (depth 10k), 1 GB declared lengths, invalid UTF-8, CSV with 1M columns, PNG/HEIC decompression bombs (AC-202). libFuzzer harness for CSV/JSON/pkpass/CBOR decoders on macOS host | Nightly (time-boxed 30 min) |
| 5.5 | Network traffic inspection | Run full UI suite + manual checklist on device behind a logging proxy (mitmproxy) and capture `nettop`/Xcode network instrument — expected: **zero** connections in R1 | RC |
| 5.6 | Sensitive logging | UI suite seeds sentinel values `CW-SENTINEL-<n>` in every sensitive field; `log collect`/`log show --predicate subsystem == …` on simulator must not contain them; also grep crash logs | Nightly |
| 5.7 | Database extraction | Seed wallet; copy app container (simulator path; device via Xcode "Download Container"); `strings`/hex search for sentinels and organization names in DB, WAL, SHM, attachments, caches, snapshots, `Library/Preferences` (AC-111) | Every RC |
| 5.8 | File protection verification | Device: check `NSFileProtectionKey` attributes; lock device and attempt read from a background task (expect failure) | RC |
| 5.9 | App switcher / capture | Snapshot images in `Library/SplashBoard` (simulator) contain privacy cover only; screen recording hides PIN/phrase | RC |
| 5.10 | Pasteboard | Copy number → verify `localOnly` and expiration options; no automatic copies | RC |
| 5.11 | Dependency vulnerability review | OSV scan of `Package.resolved`; license check | Every PR touching deps + weekly |
| 5.12 | Binary inspection | No test hooks in Release (`nm`/`strings` for `CW_TEST_HOOKS` symbols), ATS config, entitlements minimal, privacy manifest present | RC |
| 5.13 | MASVS checklist walk-through | SECURITY §12 table, each row with evidence link | Stage 3 |
| 5.14 | Independent review | External security review of crypto/key management before 1.0 (OQ-23) | Stage 3 |

## 6. Physical-device testing

### 6.1 Device matrix (minimum)

| Device | Why | Biometry |
|---|---|---|
| iPhone XS or XR on iOS 18.x | Oldest supported hardware (A12), oldest OS | Face ID |
| iPhone SE (2nd or 3rd gen) | Small screen, Touch ID, Home button | Touch ID |
| iPhone 13/14 (mid) on latest iOS 26.x | Mainstream | Face ID |
| Current flagship on latest iOS (27.x) | Newest OS, ProMotion 120 Hz, Dynamic Island | Face ID |
| Pro Max / Plus | Largest screen layouts | Face ID |

Each RC: full journeys UI-01…UI-14 manually on at least 3 of these, including XS/XR and SE.

### 6.2 Scenario checklist

- Face ID success / failure / mask / lockout → passcode; Touch ID wet finger failure; enroll new face after setup (behavior per OQ-19); passcode removal → recovery path R-2 (§5.3).
- Camera permission: first request, denied, later enabled in Settings, restricted (Screen Time).
- Scanner test sheet: printed A4 with every symbology at 3 module sizes, glossy and matte, plus real cards (anonymized), curved surfaces, low light, phone screen as source (scan another phone).
- Offline: airplane mode for the full regression (AC-110).
- Network interruptions (R2): toggle Wi-Fi mid-upload; captive portal; Tailscale off.
- Background/foreground: lock timeout values, device lock while in Checkout Mode, incoming call during Checkout Mode (brightness restore), Control Center pull, app switcher.
- Low storage: fill device to < 200 MB free; save item, create backup — graceful errors, no corruption.
- Low battery / Low Power Mode: brightness boost behavior, animations.
- Termination: force-quit during save, during restore, during migration; relaunch integrity.
- Accessibility: VoiceOver full journeys, Switch Control smoke test, AX5 text, Bold Text, Reduce Motion, Smart Invert (barcode not inverted).
- Localization: device language uk and en; region formats UA/US/DE.

### 6.3 Real retail scanner readability (AC-303)

- At least 3 scanner classes: 1D laser (e.g. older POS), 2D imager (e.g. Zebra/Honeywell-class handheld), presentation scanner at self-checkout. Test at partner stores or with purchased used scanners.
- Matrix: each 1D/2D symbology × brightness boost on/off × Dark Mode on/off × screen protector/no.
- Record pass/fail and time-to-read; failures feed rendering adjustments (module size, quiet zone).

## 7. Offline testing

- R1 regression in airplane mode with no SIM and Wi-Fi off (AC-110).
- Network-link conditioner "100% loss" profile for R2 to verify no blocking UI.
- Static check: the R1 app target and packages must not reference `URLSession`, `NWConnection`, `CFNetwork` APIs except in modules explicitly allowed (none in R1) — enforced by a CI grep/SwiftLint custom rule.

## 8. Performance testing

| Budget | Test | Tool |
|---|---|---|
| NFR-010 cold launch | `XCTApplicationLaunchMetric` (10 iterations) | XCTest metrics on device |
| NFR-011 unlock→home | Signpost interval `unlock` | `XCTOSSignpostMetric` |
| NFR-012 tap→barcode | Signpost `checkout.present` | same |
| NFR-013 search | Benchmark 5,000 items, 1–5 char queries | Swift Testing + `ContinuousClock` (host) and device signposts |
| NFR-014 save | Signpost `store.save` | same |
| NFR-015 scrolling | `XCTOSSignpostMetric.scrollingAndDecelerationMetric` with 5,000 items | device |
| NFR-016 scanner start | Signpost from present to first frame callback | device |
| NFR-017 memory | `XCTMemoryMetric` after unlock with 1,000 items | device |
| NFR-018 backup | Signpost `backup.create` | device |
| NFR-019 size | App Store Connect size report; `xcodebuild -exportArchive` with thinning report locally | per RC |
| NFR-020 energy | Xcode Organizer energy + Instruments Energy Log, 10 min Checkout Mode | RC |

Baselines stored in the Xcode test plan; regressions > 10% fail the nightly job.

## 9. Backup/restore validation

| Case | Expected |
|---|---|
| Round-trip 0, 1, 5,000 items, with/without attachments | Field-level equality, attachment digests match |
| Restore on clean install with phrase | Success; new SE key created; old device unaffected |
| Restore with wrong phrase (other wallet / other generation / typo) | Distinct error per SECURITY §6.5, nothing written |
| Restore same-wallet, same-generation backup while unlocked | No phrase asked (in-memory WRK, `root_id` match) |
| Restore truncated file / extended file / swapped segments | Detected (STREAM last-flag, tags) |
| Restore newer-format backup | "Update the app" message |
| Restore older-format backup (each released version fixture) | Success with migration |
| Merge restore with duplicates | Duplicate UI appears; no overwrite |
| Interrupted restore (kill) | Live wallet unchanged or fully replaced, never mixed (staging + atomic swap) |
| Backup after DEK rotation / phrase replacement | Restorable with the current phrase; older backups restorable only with the phrase of their generation |

## 10. Regression strategy

- Every bug fix includes a failing-first test at the lowest possible layer.
- Fixture libraries are versioned: `Fixtures/db/vN`, `Fixtures/backups/vN`, `Fixtures/pkpass/`, `Fixtures/images/`, `Fixtures/malicious/`.
- Golden images for barcode renders (pixel-exact); any change requires explicit approval in code review.
- Release candidates run the full matrix; patch releases run unit + integration + UI + targeted manual checklist.
- Flaky tests are quarantined within 24 h with an owner and fixed or deleted within 1 week.

## 11. Acceptance criteria traceability

| Stage | AC IDs (SPEC §18) | Primary tests |
|---|---|---|
| 1 | AC-101…AC-123 (slices 1a and 1b, SPEC §18) | §2, §3, UI-01…UI-10, UI-14…UI-16, UI-19, §5.6–5.7, §6, §8 |
| 2 | AC-201…AC-231 | §3 pkpass/import, UI-11…UI-13, UI-17, UI-18, UI-20, UI-21, §5.4, §9 |
| 3 | AC-301…AC-310 | Full suites, §5.5, §5.13–5.14, §6.3, RELEASE.md checklist |
| 4+ | Defined at stage start | §2 sync merge, §3 cloud adapters |

## 12. Test environments and CI

- CI: GitHub Actions or Xcode Cloud (OQ-24) on macOS runners with the release Xcode; simulators for the minimum and latest iOS.
- Test data: synthetic only. Real card numbers are **never** committed; anonymized physical cards used for scanning are photographed with numbers altered or are test cards.
- Secrets: none needed for R1 CI (no network services).
