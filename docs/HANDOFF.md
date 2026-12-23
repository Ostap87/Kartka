# Kartka — project handoff and continuation brief

| | |
|---|---|
| Purpose | One file that lets a person or any AI model (Claude, GPT or another) continue this project with nothing lost: what the product is, every decision and rule, what exists, what has been verified and how, and what to do next |
| State described | Repository `main` on 2026-12-23. Last commit verified by GitHub CI: `83b1dc5` (run of 2026-12-23, Linux). Written 2026-12-02; receipt archive added 2026-12-05; review, owner decisions, crypto test vectors and the new-requirement code added 2026-12-23 |
| Earlier names | "Card Wallet", "Card Wallet Pro" (working names until 2026-11-15). The product and repository are now **Kartka** |
| Keep it current | Update §6, §9 and §10 whenever work is done. If this file and another document disagree, the other document wins (see §3) and this file must be corrected |

**Українською, коротко.** Цей файл — «пам'ять» проєкту. Щоб продовжити роботу з будь-якою AI-моделлю, відкрийте нову сесію в папці репозиторію і вставте підказку з §1. Модель прочитає цей файл і документи, на які він посилається, і знатиме, на якій стадії проєкт, що зроблено, що перевірено, що заблоковано і що робити далі.

---

## 1. Prompt to paste into a new AI session

```
You are continuing the Kartka project (an offline-first, end-to-end encrypted
iPhone wallet for loyalty cards, gift cards, coupons and boarding passes).

1. Read docs/HANDOFF.md completely. It is the project memory.
2. Then read CLAUDE.md, docs/PENDING_VERIFICATION.md and docs/OPEN_QUESTIONS.md.
3. Read any other document in docs/ before you change the area it covers.
   docs/SPEC.md, ARCHITECTURE.md, SECURITY.md and DATA_MODEL.md are the source
   of truth. If code and documents disagree, stop and ask me.
4. Obey the hard rules in HANDOFF §4 without exception. In particular:
   production cryptography, key storage, recovery and storage of real data are
   BLOCKED until SPIKE-01 has device results; frozen spike packages are never
   edited; nothing is called "verified" without evidence.
5. Tell me in a few lines what state the project is in and what you propose to
   do next (HANDOFF §10), then wait for my go-ahead for anything that needs an
   approval gate. Work that needs no gate (HANDOFF §10.1) you may start.
6. Reply to me in Ukrainian. Write code, comments and documents in English.
```

---

## 2. What the product is

- **Kartka** (Ukrainian *картка*, "card"): a free, private, offline-first iPhone app that stores loyalty cards, membership cards, gift cards, coupons and boarding passes and shows their barcodes at checkout.
- All wallet data is encrypted on the device with keys only the user holds. No server, no account, no ads, no analytics, no tracking. Release 1 makes **zero network requests**.
- Goals (SPEC §2): barcode on screen in at most 2 interactions after launch; nothing readable ever leaves the device; everything core works offline; native iOS feel; the user can always get data back (backup file + recovery phrase); install size under 20 MB.
- Not in 1.0 (SPEC §17): bank cards, payments, Apple Pay, NFC, Apple Watch, widgets, retailer APIs, group sharing, relay server, web app, receipts, AI deal search, sync between devices, bundled brand logos, Android, native iPad layout.
- Stack: Swift 6 (strict concurrency), SwiftUI, minimum iOS 18.0, system SQLite, CryptoKit + Secure Enclave + Keychain. **Zero third-party dependencies** (ADR-007).
- Languages: user interface in Ukrainian and English. Documents and code in English. The owner writes in Ukrainian and is answered in Ukrainian.

### Stages (from the original prompt, `docs/PROMPT-stage0-v2.md`)

| Stage | Content | Status |
|---|---|---|
| 0 | Product specification and architecture (documents only) | **Approved 2026-11-07** |
| 1 | Core wallet MVP: items, scanning, Checkout Mode, encryption, lock, recovery phrase | **Approved to start 2026-11-07, but only SPIKE-01 may run first**; see §5 |
| 2 | Import, export, backup; pkpass; contact card screens (FR-140…148); receipt archive (FR-150…163) | Not started (pure-logic parts exist, see §6) |
| 3 | App Store 1.0 | Not started |
| 4 | Cloud storage and sync (CloudKit) | Design only |
| 5 | System integrations (Spotlight, Siri, optional Apple Wallet export) | Design only |
| 6 | Web application | Design only |
| 7 | Family and group sharing | Design only |
| 8 | Receipts and purchase analytics | Design only |
| 9 | AI deal search | Design only |
| 10 | Continuous improvement | — |

Every stage needs the owner's explicit approval before it starts. Acceptance criteria: SPEC §18 (AC-101…116 for Stage 1, AC-201…209 for Stage 2, AC-301…310 for Stage 3).

---

## 3. Where everything is

Repository: `https://github.com/Ostap87/Kartka` (private), branch `main`. Local folder on the owner's PC: `…\Documents\!PERSONAL\Git-Dev-Repo\kartka`.

| Path | Content | Authority |
|---|---|---|
| `CLAUDE.md` | Engineering rules, current stage, prohibited shortcuts | Binding |
| `docs/SPEC.md` | Requirements with IDs (FR, NFR, AC), journeys, stage criteria | Source of truth |
| `docs/ARCHITECTURE.md` | Modules, persistence, barcode subsystem, crypto overview, sync design, §25 platform facts F-01…F-24 with their verification status | Source of truth |
| `docs/SECURITY.md` | **Normative** crypto formats (CWE1, CWS1, `.cwbackup`), key management and recovery (§6), known limitations (§14) | Source of truth |
| `docs/DATA_MODEL.md` | Field numbers, enum codes, SQLite schema, JSON and CSV formats | Source of truth |
| `docs/THREAT_MODEL.md` | Threats T-01…T-41, residual risks RR-1…RR-10 | Source of truth |
| `docs/TEST_PLAN.md`, `docs/RELEASE.md`, `docs/RISK_REGISTER.md` | Tests, release steps, risks | Source of truth |
| `docs/ADR/` | ADR-001…008. Accepted ADRs are immutable; a change is a new ADR | Binding decisions |
| `docs/OPEN_QUESTIONS.md` | OQ-01…OQ-29 with decisions | Decision log |
| `docs/PENDING_VERIFICATION.md` | Everything built or decided but **not yet verified**, and what is needed to verify it | Must be kept current |
| `docs/spikes/SPIKE-01-passcode-removal.md` | Spike protocol and test cases | Binding for the spike |
| `docs/spikes/SPIKE-01-MAC-VALIDATION.md` | Build and device procedure, stop rules, evidence, milestone M1–M6. **Wins over the package README where they differ** | Binding for the spike |
| `docs/PROMPT-stage0-v2.md`, `docs/source/*.pdf` | The original Stage 0 prompt and the product description (Ukrainian). Historical; keep the old name | History |
| `Spikes/PasscodeProbe/` | SPIKE-01 throwaway app, revision 3.2 source. **Not product code** | Frozen |
| `Spikes/_packages/` | Frozen, checksummed ZIPs of revisions 1, 2, 3, 3.1, 3.2 | Frozen |
| `Spikes/REVISION-3-CHANGE-LIST.md` | Spike reviews, changes per revision, test-vector provenance (§7.1) | History |
| `Packages/CWBarcode`, `Packages/CWDomain`, `Packages/CWImportExport` | Product code written so far (pure Swift) | See §6 |
| `.github/workflows/` | CI (see §7) | — |

---

## 4. Hard rules (never break; ask the owner if a task seems to require it)

### 4.1 Approval gates

1. No stage starts without the owner's explicit approval.
2. **Blocked until SPIKE-01 has device results and F-22…F-24 in ARCHITECTURE §25 are updated:** production cryptography, key storage, the recovery mechanism (phrase recovery, re-enrolment, phrase replacement), and storage of real user data.
3. Approval of an ADR is not approval to skip a security test, and not approval to implement the whole recovery mechanism before the platform assumptions are validated (owner, 2026-11-07).
4. A successful build and a successful known-answer-test run are separate results. Neither is production security approval.

### 4.2 Security rules given by the owner (verbatim intent)

- Do not downgrade file protection. Never weaken iOS file protection or Keychain accessibility to make a recovery path work.
- Do not store the recovery phrase in plaintext. In the accepted design no copy of the phrase or of recovery entropy is stored at all, encrypted or not.
- Do not add a fallback that silently stores the root key outside Secure Enclave protection.
- Do not assume encrypted iPhone backups preserve device-bound Keychain items.
- Phrase confirmation at onboarding may be postponed, but backups stay blocked until it is confirmed (FR-111).
- Never invent cryptography. Formats, labels and parameters are in SECURITY.md; a change needs a format version bump and an ADR.

### 4.3 Spike rules

- Frozen spike packages are never edited. Any change is a **new revision with new checksums**.
- If any known-answer test fails: stop immediately, run no experiment.
- If compiling would require changing cryptographic logic, security attributes, test vectors or the wordlist: stop and write a revision proposal.
- K6 (destructive) runs only against disposable test data.
- Two **physical** iPhones are required. A Simulator result never counts as device evidence.
- A Keychain item that is "not returned" is never proof of secure deletion. A recreated key is never a recovered key.
- Do not rely only on the `.sha256` file shipped next to a ZIP; the trusted hash is the one recorded in the repository's documents and git history.
- Build commands must fail closed (`set -o pipefail`, record the `xcodebuild` exit status).
- Never copy spike code into the product.

### 4.4 Honesty rules

- Never claim something works or is verified without evidence (test output, CI log, device run). Say exactly what was checked and by what.
- Never present facts recalled from memory as verified. The owner rejected AES-GCM test vectors written from memory; revision 3.1 uses only NIST CAVP entries compared byte-for-byte with the NIST file. The same standard applies to any vector, table or platform claim.
- Give full checksums, never abbreviated ones, where integrity matters.
- Everything unverified goes into `docs/PENDING_VERIFICATION.md`.
- Challenge assumptions (the original prompt asks for this): where a requirement is contradictory or risky, say so and record it as an open question.

### 4.5 Data-integrity rules for card data

- Card numbers and barcode payloads are `String` or `Data`, never numbers. Never trim, pad, uppercase or otherwise "clean" a stored value.
- The only sanctioned transformation: a 12-digit UPC-A is stored as EAN-13 `"0" + value` with display hint `upcA` (the bars are identical).
- Normalized forms (`Normalization.number`, `.organization`) are used only for comparison and search. They are never written back to an item.
- Money is `Decimal` with an ISO 4217 code, never floating point. Date-only values are `LocalDate`.
- OCR results are never saved without the user's confirmation. Imports never overwrite silently.

### 4.6 Project separation

The project must have **nothing in common with the owner's work project "VideoLink App"**. It was started inside that repository by mistake and moved out on 2026-11-15. Never put Kartka files, notes or memory into the VideoLink folder, and never the reverse.

---

## 5. Decisions already made (do not reopen without the owner)

### 5.1 Architecture (ADR-001…008, all Accepted)

| ADR | Decision |
|---|---|
| 001 | System SQLite (WAL) through a thin in-house wrapper; each record is an AES-256-GCM envelope; attachments are encrypted files. No SQLCipher, SwiftData, Core Data or GRDB |
| 002 | Envelopes `CWE1` (single shot) and `CWS1` (streaming). AAD = header + caller context (wallet ID, record ID, part, schema version). Plaintext = canonical CBOR, padded (ISO 7816-4) to 256-byte buckets. DEK rotation at 2³⁰ seals |
| 003 | Secure Enclave device wrap + 24-word BIP-39 phrase. Recovery part superseded by ADR-008 |
| 004 | Local database is the source of truth. 1.0: manual `.cwbackup` export through the Files picker. Later: CloudKit private database as the only sync transport; Drive/WebDAV only as backup destinations |
| 005 | Sync (Stage 4): state-based encrypted CRDT records with version vectors, not an operation log. Conflicts in user data are kept and shown, never dropped |
| 006 | Minimum iOS 18.0 |
| 007 | Zero third-party runtime dependencies. One possible exception to be decided by a test: zxing-cpp for Data Matrix drawing (OQ-16). In-house: barcode encoders, CBOR, ZIP reader, BIP-39 |
| 008 | **Recovery model.** See §5.2 |

### 5.2 Recovery model (ADR-008, accepted 2026-11-07 with amendments a–c; normative text SECURITY §6)

- The 24 BIP-39 words **are** the 256-bit wallet root key (WRK) plus an 8-bit checksum. To show the phrase again the app unlocks through the Secure Enclave and encodes WRK. Nothing recovery-related is stored.
- All derivations are HKDF-SHA-256 with salt = walletID: `root_id = HKDF(WRK, "cw/v1/root-id", 16 bytes)` (public), `KEK_dek = HKDF(WRK, "cw/v1/dek-kek", 32 bytes)` wraps random DEKs; backup keys use salt = backupID and labels `"cw/v1/backup-key"`, `"cw/v1/backup-mac"`. WRK is never used directly as a cipher key and never encrypted under a key derived from itself.
- Device wrap: ECIES under a Secure Enclave P-256 key with `[.privateKeyUsage, .userPresence]`, Keychain accessibility `WhenPasscodeSetThisDeviceOnly`. After every unwrap the app recomputes `root_id` and compares it with the stored one.
- `recovery_scheme = 1`; `root_generation` is a counter raised on each phrase replacement.
- One rule: **phrase + any copy of the database = wallet.** Device-bound material (Secure Enclave key, Keychain wrap) is never relied on after passcode removal, erase, migration or restore.
- Recovery paths: R-1 normal unlock; R-2 same device after passcode removal (new passcode → phrase → check `root_id` → open local database → new device key); R-3 device backup restored (same as R-2); R-4 `.cwbackup` + phrase on a new device; R-5 no copy of the database = unrecoverable.
- Phrase replacement is the only root rotation: fresh authentication, new WRK, mandatory confirmation, one transaction re-wrapping DEKs, two-phase Keychain swap, then background rotation of all DEKs.
- No attempt limit, no wipe on failed attempts. No escrow, no server recovery.
- Accepted residual risks: **RR-8** (the old phrase still opens copies made before a replacement; the UI must never imply replacement revokes old backups) and **RR-9** (phrase + an offline copy of the wallet = full access).
- Fallback if SPIKE-01 shows the database is unreadable after passcode removal: recovery on the original device needs a `.cwbackup` and the phrase. File protection is not weakened.

### 5.3 Open questions already decided

| ID | Decision |
|---|---|
| OQ-01 | iOS 18.0 minimum |
| OQ-02 | 24-word phrase |
| OQ-03 | Phrase confirmation may be postponed; banner shown; backups blocked until confirmed |
| OQ-04 | "Show my phrase" is allowed; reconstructed from the root key (ADR-008) |
| OQ-05 | 1.0 onboarding offers only "On this iPhone"; no "coming soon" placeholders |
| OQ-25 | Developer account: Organization **only if** a legal entity exists; otherwise the owner explicitly chooses Individual. Not final. Blocks the first TestFlight upload, not local development |
| OQ-28 | Name: **Kartka** (2026-11-15). App Store availability and trademark not yet checked |
| OQ-29 | Contact card: built in Stage 2; standard vCard 3.0; a received contact can be saved in Kartka or added to iOS Contacts (2026-11-23). RR-10 not signed off |

**OQ-30 receipt archive** (SPEC §5.12b, FR-150…163): the owner decided on 2026-12-05 that it is built in **Stage 2**. This changes SPEC §17: only purchase analytics stay out of the first release (Stage 8). Still open inside OQ-30: own section (recommended), QR handling (store the text, open only on request), residual risk RR-11.

Still open with a recommendation (see `docs/OPEN_QUESTIONS.md`): OQ-06 include ciphertext wallet in device backups (yes), OQ-09 no bundled logos, OQ-12 no boarding-pass live updates, OQ-13 no widgets/Watch in 1.0, OQ-14 share extension in Stage 2, OQ-15 thin SQLite wrapper, OQ-16 Data Matrix (test Core Image first, else zxing-cpp), OQ-19 `.userPresence` and no strict-biometrics mode, OQ-20 no wipe after failed unlocks, OQ-21 app lock cannot be turned off, OQ-22 license, OQ-23 external security review, OQ-26 category Utilities, OQ-27 export-compliance legal review.

---

## 6. What exists today

### 6.1 Documents

All Stage 0 documents listed in §3 are complete and approved. Later additions: SPEC §5.12a (contact card, FR-140…148), SPEC §5.12b (receipt archive, FR-150…163, Stage 2), THREAT_MODEL T-40…T-43, RR-10 and RR-11, DATA_MODEL §5.1 (receipt record sketch), DATA_MODEL §7 enum codes and codec notes, §9 JSON notes, `docs/PENDING_VERIFICATION.md`.

### 6.2 SPIKE-01 "PasscodeProbe" (throwaway test app)

- Purpose: confirm on real iPhones the platform behavior ADR-008 assumes (file readability after passcode removal, loss of Keychain and Secure Enclave material, behavior after a device-backup restore), plus negative recovery tests.
- Bundle ID `dev.spike.passcodeprobe`, Swift 5 mode, no dependencies, test data only.
- Revisions: 1, 2, 3, 3.1 (accepted by the owner for the Mac build on 2026-11-07), **3.2 (current, 2026-11-15)**. Revision 3.2 has not had a separate acceptance review (PENDING O-02).
- Trusted hashes (SHA-256 of the ZIP):
  - revision 3.2: `982677a94a59496785851cd1ad0e2539a0779f82c29a98f506f7937915d8d4c8`
  - revision 3.1: `cc99f8aa6b7d9d201ba54d5bac19f7b0e650afeb467530c6822d8d370b5ee229`
- 28 launch known-answer tests gate everything: 8 official BIP-39 256-bit vectors, 1 NFKD case, HKDF RFC 5869 A.1–A.3, 6 NIST CAVP AES-256-GCM entries (`gcmEncryptExtIV256.rsp`, `Count = 0`), AES-GCM rejection cases, and the spike's own derivations. The gate also fails if the number of executed tests is not 28.
- Revision 3.2 changes over 3.1: launch probe skipped after a failed gate (`LAUNCH PROBE | skipped`); `quickProbe` and `armLockedProbe` refuse in model code; Secure Enclave key lookup falls back to a single-match query; paste fully blocked in the phrase field; one log-truncation marker. No change to protection classes, flags, algorithms, labels, vectors or the wordlist.
- **Status: compiles in CI and passes 28/28 tests in the Simulator. It has never run on a device. No test case (S-1…S-10, K6) has a result.**
- Next milestone (M1–M6 in SPIKE-01-MAC-VALIDATION §6): clean Xcode build and `KAT summary | ALL PASS` on two physical iPhones, with exported logs. Only after that is reviewed may S-1…S-10 and K6 run.

### 6.3 Product code (pure Swift, no Apple-only frameworks, no dependencies)

No app target, no UI, no encryption, no storage exists yet. What exists:

**`Packages/CWBarcode`** — 1D barcode encoders producing a bar pattern (`LinearPattern`).
- `GS1` mod-10 check digit; `EAN13`, `UPCA` (drawn as EAN-13), `EAN8`, `Code39`, `ITF` (including ITF-14).
- `cwbarcode-dump`: writes test barcodes as PBM images plus a manifest, so an independent decoder (zbar) can read them back in CI.
- `Code128`: ASCII 0–127 with the shortest choice of code sets A, B and C; `encodeGS1` puts FNC1 after the start character and draws each ASCII GS (0x1D) as the FNC1 separator. `UPCE` (8 digits, number systems 0 and 1, check digit verified against the expanded UPC-A). `Codabar` (the start and stop letters A–D are part of the value).
- The dump tool's samples are decoded in CI by two independent readers, zbar and ZXing. zbar cannot read UPC-E of number system 1, so those ten samples are checked by ZXing alone.
- `Code39.encodeFullASCII` (pairs per ISO/IEC 16388; ZXing reads every pair back) and `mod43CheckCharacter`; a mod-43 value already holds its check character and is drawn with `Code39.encode`.
- Not yet written: the pixel renderer, 2D codes (Core Image on device), GS1 DataBar.

**`Packages/CWDomain`** — the domain model (imports Foundation only).
- `WalletItem` with `KindDetails` (`loyalty`, `membership`, `giftCard`, `coupon`, `boardingPass`); the kind is derived from the details, so an item cannot carry details of another kind. Fields include colour, pin rank, custom rank, attachments, archive and delete dates.
- `Barcode` (symbology, `payloadString`, `payloadBytes`, display hint, checksum state), `Symbology` with payload validation, `LocalDate`, `DecimalText`.
- `GiftCardDetails.updateBalance` keeps a bounded balance history; balances are typed by the user, never fetched.
- `ItemValidator` (issues and blocking issues), `DuplicateDetector`, `Normalization` (`number`, `organization`, `numberSuffix`: last 4 characters, only for numbers of 8 or more characters).
- `CBOR`: canonical subset of RFC 8949 §4.2.1, tested against the RFC's Appendix A examples.
- `ItemRecordCodec`: an item as three CBOR maps: header (#1–18), body (#30–37), secrets (#50). Unknown top-level fields are preserved on rewrite. **Stored enum codes are in DATA_MODEL §7 and must never be renumbered; field numbers are never reused.**
- `ContactCard` and `VCard` (vCard 3.0 encode and decode; social profiles written as `X-SOCIALPROFILE` and also as `URL` lines; encoded-size function for the 600-byte warning and 1,500-byte limit).
- `Receipt`, `ReceiptValidator`, `ReceiptListing` (newest purchase first, date range, search) and `ReceiptTextScanner`: finds a purchase date, a total and a currency in text recognized on a receipt. Dates are read day-first (`dd.mm.yyyy`, `dd/mm/yyyy`, `yyyy-mm-dd`, two-digit years with `.` or `/`); `a/b/yyyy` with both parts up to 12 is marked ambiguous; the suggested date is the latest one not in the future. Totals come only from lines with a whole "total" word (Ukrainian and English), not from tax, discount, change or payment lines; "amount due" wins over "total". Doubtful numbers such as `1,234` give no suggestion. Everything is a suggestion the user confirms. `ReceiptRecordCodec`: a receipt as two CBOR maps, header #1–#13 and body #30–#33 (DATA_MODEL §5.1; numbers proposed, not frozen), with `decodeHeader` for the list and unknown fields preserved.
- `ItemListing`: filter (active / archived / deleted), sort (recently used, name, created, custom; pinned items always first; ties end on the item ID so the order is deterministic), search (every word must match; names ignore case; numbers ignore spaces, hyphens and dots; notes only when asked).

**`Packages/CWImportExport`** — depends on CWDomain by local path.
- `CSV`: bounded RFC 4180 reader and writer; formula-injection protection on export, except card numbers and barcode values, which are written unchanged and always quoted.
- `CSVItems`: column set and header aliases, suggested mapping, import rows to items, export.
- `JSONExchange`: plaintext `kartka-export` version 1 (DATA_MODEL §9.1); keys sorted; absent values omitted; deleted items not exported; PIN only when asked.
- `Inflate`: pure-Swift DEFLATE decoder (RFC 1951) with an output limit, and `CRC32`.
- `ZIPArchive`: in-memory reader for untrusted archives. Refuses encryption, ZIP64, multi-disk archives, symbolic links, duplicate names, unsafe names (absolute, `..`, `.`, `\`, `:`, control characters, over 255 bytes), unknown compression methods; limits on archive size, entry count, entry size, total size and compression ratio; verifies size and CRC-32 of everything returned. Never writes a file.
- `PKPassFile`: reads `pass.json` from a `.pkpass` (identifiers, organization, description, style, up to 5 barcodes, up to 100 fields, dates kept as text, `voided`). `ParsedPass.boardingPassItem` makes a wallet item; barcodes of unknown format are skipped; text is copied unchanged; dates are not converted. **It does not check the pass signature** (that needs PassKit on a device). `ParsedPass.walletItem` also offers a store card as a loyalty card, a coupon as a coupon and a generic pass as a membership card (organization, description and barcodes only; nothing is derived from the fields); an event ticket has no kind and is not imported.

### 6.4 Evidence so far

| What | Evidence | Limits |
|---|---|---|
| Spike revisions 3.1 and 3.2 compile for the device SDK (unsigned) and the Simulator, no errors, no Swift warnings | `ci-logs` branch (macOS 26.7.2, Xcode 26.6, iOS SDK 26.5), 2026-11-15 | Not a signed device build |
| Spike: 28/28 known-answer tests pass | `ci-logs`, `sim-app-log.txt`, iOS 26.2 Simulator | Simulator has no Secure Enclave; not device evidence |
| Package unit tests: CWDomain 162, CWImportExport 93, CWBarcode 33, all passing, no compile errors; zbar scan check 66 of 66 and ZXing 75 of 75 (76 samples) | `ci-logs-packages` branch (check its commit against `main`), Ubuntu 26.04, Swift 6.4.3; also locally in Docker image `swift:6.4.2` | Linux only. The macOS job has never run (no runner was assigned on 2026-12-23) |
| Crypto test vectors `TestVectors/crypto-v1.json` (HKDF labels, recovery phrase, CWE1, wrapped DEK, CWS1, backup header MAC; with must-fail cases) | Written by `TestVectors/generate-crypto-v1.js` with Node.js `crypto`; the generator checks itself against RFC 5869 A.1, GCM test case 14, RFC 4231 case 2 and three BIP-39 reference vectors before writing | Independent of Swift, but **not compared with any Swift code** and not reviewed by a cryptographer. The readings it chose are listed in the file (`interpretations`, PENDING O-08) |
| zbar decodes all 24 generated test barcodes to the exact input | `ci-logs-packages`, `zbar-decode.txt` | One software decoder; no real retail scanner |
| DEFLATE decoder equals zlib output for stored, fixed and dynamic blocks; ZIP reader rejects 16 hostile or malformed archives, every truncation and every single-byte change of one small archive without crashing | Same CI run | Vectors made with Node.js zlib; no real airline passes, no memory measurement |

Everything else is unverified. The complete list is `docs/PENDING_VERIFICATION.md`.

---

## 7. How the work is done (environment and practical details)

### 7.1 Owner's situation

- Works on Windows 11. **No Mac.** One personal iPhone 13 Pro Max. The Apple Developer Program will be bought later.
- Consequence: nothing can be compiled or run locally. **GitHub Actions is the only compiler and test runner.**
- The owner allowed committing and pushing straight to `main` (2026-11-15). `CLAUDE.md` still says "never commit directly to main"; that rule applies again once there is an app and a second contributor. Ask if unsure.
- The owner wants step-by-step progress, deep self-review of written code, and a running list of everything that still needs hardware or accounts.

### 7.2 Git

- Remote `https://github.com/Ostap87/Kartka.git`, branch `main`, private.
- Identity: `Ostap87 <Ostap87@users.noreply.github.com>`.
- `.gitattributes` forces LF and treats ZIPs, the BIP-39 wordlist and checksum files as binary. This keeps the SHA-256 lists valid on any OS. Do not change it.
- The GitHub repository description and topics are set by the owner by hand (no API access from the sessions so far).

### 7.3 CI

| Workflow | Runs on | Does | Results |
|---|---|---|---|
| `.github/workflows/passcodeprobe-build.yml` | macOS runner, Xcode 26.6 | Verifies the spike's checksums, builds for the device SDK unsigned and for the Simulator, launches the app in the Simulator and captures its log | Branch `ci-logs`, folder `ci-out/` |
| `.github/workflows/packages-test.yml` | Ubuntu, Swift 6.4 | `swift test` in each package; builds `cwbarcode-dump` and decodes every image with zbar and with ZXing; validates an export sample against the JSON Schema; checks the interface texts | Branch `ci-logs-packages`, folder `ci-out/` (`*-test.log`, `*-test.exit`, `zbar-decode.txt`, `environment.txt`) |

Reading results without the GitHub website:

```
git ls-remote origin ci-logs-packages          # wait until this hash changes after a push
git fetch origin
git show origin/ci-logs-packages:ci-out/cwdomain-test.log
git show origin/ci-logs-packages:ci-out/cwdomain-test.exit
```

A run takes roughly 2–4 minutes for the packages. Each run replaces the previous results.

### 7.4 Working method that proved reliable

- Because there is no local compiler: read every new Swift file again before pushing, check bracket balance with a small script, then let CI compile. Fix and push again until the exit files are `0`.
- Package tests use **XCTest**, because they run on Linux. (`CLAUDE.md` names Swift Testing for the app; decide when the app target exists.)
- Code must work on Linux Foundation too: for example JSON numbers and booleans may arrive as `Int`, `Double`, `Bool` or `NSNumber` depending on the platform (`PKPassFile.text` handles all).
- Test vectors come from an independent implementation or a published standard, never from the code under test and never from memory: RFC 8949 Appendix A, RFC 5869, the BIP-39 vector file, NIST CAVP, zlib (through a Node.js generator that writes a generated Swift file), zbar.
- Generated files carry a "GENERATED, do not edit" header and name their generator.
- Document edits are done with scripts that fail when an expected anchor is missing, so a silent non-edit cannot happen.
- Tests are deterministic: time, "today" and IDs are passed in as parameters.

---

## 8. Details that are easy to lose

- **UPC-A** is never a separate symbology: stored as 13-digit EAN-13 with hint `upcA`; Apple's scanners report it that way too (F-05; the Vision part is still to be confirmed on a device).
- **Leading zeros** are data. `"0012"` and `"12"` are different numbers everywhere, including normalization.
- **Interleaved 2 of 5** needs an even number of digits; an odd one is never fixed automatically, the user is asked.
- **Header leak by design:** header field #16 holds the last 4 characters of the number so search can match endings without opening the body; only for numbers of at least 8 characters.
- **Unknown-field preservation** applies to the three top-level maps only. Adding a field inside a barcode map or a kind-details map needs a new `schema_v`.
- **Decimal text** is written without exponent and without trailing zeros (`"150.5"`); readers accept `"150.50"`.
- **CSV export** never alters card numbers or barcode values, even if they start with `+` or `-`; they are quoted instead.
- **JSON export** leaves out items in Recently Deleted and leaves out the PIN unless the user opts in.
- **pkpass:** dates in a pass carry time zones and are kept as text; they are never reduced to a calendar day by guesswork. `PKPass` (PassKit) does not expose the barcode message (F-14), which is why `pass.json` is parsed in-house. Pass contents are never treated as live flight information; no pass web service is contacted (OQ-12).
- **Contact QR** is a plain vCard and is **not encrypted**; the app must say so before the first share (FR-147). Links from a scanned contact are shown as text with an explicit Open action (T-18).
- **Core Image** can draw QR, Aztec, PDF417 and Code 128 only (F-06). EAN, UPC, Code 39, ITF and Codabar are in-house. Core Image's Code 128 cannot emit FNC1, so GS1-128 needs the in-house encoder. Data Matrix is undecided (OQ-16).
- **Bundle ID is permanent** and scopes Keychain items; choose it once (OQ-25). Development uses a placeholder with a `.dev` suffix and test data only.
- **Uploads to the App Store need Xcode 26 or later** (F-01). Platform facts in ARCHITECTURE §25 were researched on 2026-11-07 and must be re-checked at the start of the stage that relies on them.
- **ISO 4217 minor-unit lists** in `ItemValidator` were compared on 2026-12-23 with SIX Group's List One published 2026-09-17 (three codes were missing and were added: UYI, CLF, UYW). The table changes; repeat the comparison before a release (PENDING D-01).
- **SPIKE-01 on the owner's only iPhone:** S-2…S-5 turn the passcode off (Apple Pay cards are removed from the phone) and S-8 erases the phone. S-7 needs a second iPhone. A development build may lose its data on restore, so TestFlight builds are preferred for S-7/S-8.
- **Receipt archive (Stage 2):** the photo is the evidence and is always kept, unlike other source images (FR-064 vs FR-154). The app must never promise that a shop accepts a copy (FR-163). A receipt is its own record type, not a wallet item kind, and lives in its own section.
- **A second independent review of the spike logic never finished** (the reviewer session hit a usage limit). The compiler and Simulator run replaced it only for syntax and vectors (PENDING D-04).

---

## 9. What is blocked, and by what

| Blocked work | Needs |
|---|---|
| (not blocked) GitHub CI was refused for some hours on 2026-12-23 because of the account billing | If it happens again: the account owner fixes GitHub → Settings → Billing & plans. Meanwhile compile and test locally (allowed by the owner; image `swift:6.4.2` is downloaded): from the repository root, `docker run --rm -v "${PWD}/Packages:/src:ro" swift:6.4.2 bash -c "cp -r /src /work && cd /work/CWDomain && swift test"` (same for `CWBarcode`, `CWImportExport`). Copying first keeps build output out of the OneDrive folder |
| Spike milestone and device cases (PENDING V-01…V-08) | A Mac with Xcode **or** the Apple Developer Program with TestFlight and signing in CI; iPhones (two for S-7) |
| `CWCrypto`, `CWSecurity`, `CWPersistence`, recovery, backup format code, any storage of real data | SPIKE-01 device results recorded, F-22…F-24 updated, owner review |
| App target, UI, scanner, Checkout Mode, Face ID, pixel rendering | A Mac or macOS CI with signing; device tests V-09…V-14 |
| pkpass signature check, real-pass tests (V-15, V-16) | PassKit on a device or Simulator |
| First TestFlight upload | A-01 developer account, A-02 bundle ID, A-03 name check, OQ-25 |
| Release | D-02 export compliance, D-03 security review, D-06 license, Stage 3 criteria |

---

## 10. What to do next

### 10.1 Possible now (no Mac, no account, no gate)

> **Read first:** [`REVIEW-2026-12-23.md`](REVIEW-2026-12-23.md) §0 — what the owner decided on 2026-12-23 and what was done. In short: all product recommendations accepted (SPEC §5.0 lists every changed requirement, ADR-009 adds the optional lock mode); the code-review fixes are in commit `cfdd92c` but **have never been compiled** (CI blocked, §9); crypto test vectors exist in `TestVectors/`.
>
> GitHub CI is green for the current code (run 10, commit `9617354`), including the zbar scan check after the Code 39 change.
>
> Written and tested on 2026-12-23 after the decisions: the Latin-only search fold and apostrophe rule (FR-007), header filters with a `usedAt` header field #19, the expiry sort and the Recent section (FR-003, FR-005, FR-006), reminder selection (FR-127). Also written and tested: loyalty points (FR-039: `LoyaltyDetails`, codec, validation, JSON) and the check-digit hint (FR-047: `Symbology.checkCharacter(forBody:)`, `completedPayload`). Note `KindDetails.loyalty` is now a constant for `.loyaltyCard(LoyaltyDetails())`; match on `.loyaltyCard`. Later the same day: documents brought in line with the decisions (SPEC §18 slices and new AC, TEST_PLAN UI-15…19), import problems as codes (`ImportProblem`), CSV `points` column, vCard 2.1 quoted-printable, reminder candidates from items and receipts, and the fixes of a second independent review (REVIEW §5). Then, on the owner's request: reminders for loyalty cards, a per-card reminder choice (header #20, #21, `ItemReminder`), the ZIP local header checked against the central directory, pkpass `messageEncoding` (`PassBarcode.payload`) and `voided` (boarding pass #18). Then: boarding-pass fields #1–#20 (`BoardingPassInfo`, DATA_MODEL §3.6 "As implemented"), date-time text written and read by hand (`InstantText`, no `ISO8601DateFormatter`), ZIP names equal after case and Unicode folding refused as duplicates. That commit (`fe418c8`) was not compiled locally — the Docker engine would not start — and was checked by GitHub CI run 13 only. A Swift test that reads `TestVectors/crypto-v1.json` belongs to `CWCrypto`, which is still blocked by the spike gate.

Small and optional; pure logic only, tested in Linux CI:

1. (Done 2026-12-23) `CWBarcode`: UPC-E, Codabar, Code 128 with GS1-128.
2. Boarding pass: storing the original .pkpass as an attachment (#16, needs `CWPersistence`, blocked by the spike gate); the PassKit signature check on a device (#15). `boardingAt` (#8) is done (2026-12-23, only from a field holding a full date-time).
3. (Done 2026-12-23) JSON Schema `docs/kartka-export-v1.schema.json`, checked by `tools/validate-export-schema.py`. Also done: receipt record codec; other pass styles; draft interface texts `Localization/strings-draft.json` (uk, en) checked by `tools/check-strings.js`, which fails when an issue code has no text.
7. (Done 2026-12-23/24) Code 39 Full ASCII (`Code39.encodeFullASCII`) and the mod-43 check character; receipts in the JSON export (typed fields only, export-only: `JSONImportResult.receiptsNotImported` counts them, because a receipt without its photo is not saved, FR-154); acceptance criteria AC-214…231 for the contact card and the receipt archive (drafts, not reviewed by the owner).
8. What is left without a Mac is small: more interface texts as screens are specified; fixture sets (10 passes for AC-201, receipts for AC-222) need real files from the owner.
4. (Done 2026-12-23) ISO 4217 lists compared with the official table.
5. A macOS CI job that builds and tests the three packages for Apple platforms (no signing needed).
6. Keep `docs/PENDING_VERIFICATION.md` and this file current.

### 10.2 Owner decisions waiting

| # | Decision |
|---|---|
| O-01, O-03…O-08 | **All decided 2026-12-23** — see PENDING_VERIFICATION §4 and OPEN_QUESTIONS. In short: RR-10 and RR-11 accepted; no strict biometrics, no wipe, wallet included in device backups, no logos, no widgets in 1.0; pure-Swift DEFLATE kept; receipts in their own section; one `records` table; macOS CI job by hand and weekly; crypto vector readings confirmed |
| O-02 | Acceptance review of spike revision 3.2: together with the first device run, as one new revision that also adds the V-18 case |
| OQ-25 (O-09) | Decided 2026-12-23: Individual account if no legal entity exists. Still needed from the owner: whether an entity exists, the bundle ID, EU trader status; then joining the Apple Developer Program, which unblocks every device check |
| OQ-22 | Decided 2026-12-23: closed until 1.0, then MPL-2.0 after the external security review |

### 10.3 When a Mac or a Developer account is available (in this order)

1. Follow `docs/spikes/SPIKE-01-MAC-VALIDATION.md` exactly: verify the ZIP hash, keep the baseline read-only, build from a working copy with the fail-closed command, record the environment.
2. Reach the milestone: clean build + `KAT summary | ALL PASS` (28 tests) on the iPhones, logs exported. Stop here for the owner's review.
3. Run S-1…S-10 and K6 (K6 on disposable test data only). Record results with the categories PASS / FAIL / OBSERVED / INCONCLUSIVE / NOT RUN.
4. Update F-22…F-24 in ARCHITECTURE §25 and, if a result differs from the assumption, SECURITY §6.5 and §14, the onboarding wording and TEST_PLAN 5.3. Move verified items to the bottom table of PENDING_VERIFICATION.
5. Owner review of the evidence. Only then is production cryptography unblocked.
6. Quick device checks that can run alongside: V-09 (retail scanners), V-10 (vCard import on iOS and Android cameras), V-11 (Vision UPC-A), V-12 (Core Image Data Matrix).

### 10.4 Stage 1 after the spike (each part behind its approval)

1. Create the Xcode project and the remaining packages in dependency order: `CWCrypto` → `CWSecurity`, `CWPersistence`, `CWCapture`, `CWPlatform` → `CWUI` → app target. Establish the build and test commands in `CLAUDE.md`.
2. `CWCrypto`: CWE1, CWS1, HKDF labels, BIP-39, padding; publish `TestVectors/crypto-v1.json`; turn the spike's N1–N7 negative cases into automated tests.
3. `CWSecurity`: Secure Enclave wrap, Keychain, unlock, lock and memory hygiene.
4. `CWPersistence`: SQLite wrapper, schema v1 (DATA_MODEL §8), write path, kill-during-write test (AC-115).
5. Onboarding with the recovery phrase, item screens, scanner, Checkout Mode with brightness control, search and sorting (wired to `ItemListing`), uk and en strings, accessibility.
6. Meet AC-101…AC-116.

### 10.5 Later stages

- Stage 2: import/export screens (CSV mapping, JSON), `.cwbackup` (`.cwexport` is deferred to R3), pkpass import with PassKit signature status, share extension (OQ-14), contact card screens (FR-140…148), receipt archive (FR-150…163: capture, record codec, viewer, reminders, storage budget). Criteria AC-201…209; criteria for the contact card and the receipt archive are AC-214…231 (drafts).
- Stage 3: release work in `docs/RELEASE.md`; criteria AC-301…310.
- Stages 4–9: designs are in ARCHITECTURE §11–§19; acceptance criteria are drafted at the start of each stage.

---

## 11. History in brief

| Date | Event |
|---|---|
| 2026-11-07 | Stage 0 documents approved; ADR-001…007 accepted; P0 questions decided. ADR-008 discussed and accepted with amendments (a)–(c). Stage 1 approved with SPIKE-01 first. Spike revisions 1 → 2 → 3 → 3.1 written and reviewed by the owner; revision 3.1 accepted for the Mac build; Mac validation procedure accepted with three clarifications (trusted hash, fail-closed build command, precise milestone) |
| 2026-11-15 | Project separated from the VideoLink repository into its own folder and GitHub repository; renamed **Kartka**. Deeper review on the owner's request: first real compilation through GitHub Actions; revision 3.2 produced |
| 2026-11-23 | Owner: no Mac for now, developer account later; continue with work that needs neither. Contact card idea added (Stage 2, vCard, both save options). `CWBarcode`, `CWDomain`, first `CWImportExport` code; `PENDING_VERIFICATION.md` created |
| 2026-11-24 | Item record codec, JSON and CSV exchange, item listing, hardened ZIP reader, DEFLATE decoder, `pass.json` parsing. All package tests green in CI |
| 2026-12-02 | This handoff written |
| 2026-12-05 | Owner idea: receipt archive (photo, recognized or typed date, shown when returning goods). Specified in SPEC §5.12b; owner chose Stage 2 (OQ-30). Receipt model and text scanner written in `CWDomain` |
