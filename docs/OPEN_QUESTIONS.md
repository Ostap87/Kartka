# Kartka — Open Questions

| | |
|---|---|
| Version | 0.1 · 2026-11-07 |
| Priority | **P0** = must be answered before Stage 1 starts (OQ-25 is answered conditionally; its remaining owner actions gate the first TestFlight upload) · **P1** = before the stage that needs it (noted) · **P2** = can wait |

Summary (by priority):

| ID | Question | Priority | Recommendation | Owner approval |
|---|---|---|---|---|
| OQ-01 | Minimum iOS version | P0 | iOS 18.0 | **Approved 2026-11-07** |
| OQ-05 | Onboarding storage choice in 1.0 (prompt requires Local/iCloud/Google) | P0 | Local only in 1.0; providers in R2 | **Approved 2026-11-07** |
| OQ-02 | Recovery phrase length | P0 | 24 words | **Approved 2026-11-07** |
| OQ-03 | Allow deferring phrase confirmation | P0 | Yes, with banner and backup block | **Approved 2026-11-07** |
| OQ-04 | Allow re-display of the phrase | P0 | Yes; reconstructed from the root key (ADR-008) | **Approved 2026-11-07**; mechanism per ADR-008 (accepted) |
| OQ-25 | Developer account type, bundle ID, EU trader status | P0 (conditional) | Organization account, **if** a legal entity exists | **Approved conditionally 2026-11-07.** Open: legal entity, D-U-N-S, bundle ID, DSA status. Blocks the first TestFlight upload, not Stage 1 local development |
| OQ-22 | Open-source the app? | P1 (Stage 1) | **Decided 2026-12-23:** Closed until 1.0; open under MPL-2.0 after the external security review | Yes |
| OQ-15 | GRDB vs thin SQLite wrapper | P1 (Stage 1) | Thin wrapper | No (engineering) |
| OQ-16 | Data Matrix rendering approach | P1 (Stage 1 spike) | Core Image test first, else zxing-cpp | Yes if dependency |
| OQ-19 | Strict biometrics option | P1 (Stage 1) | **Decided 2026-12-23:** `.userPresence`, no strict mode in 1.0 | Yes |
| OQ-21 | Allow disabling app lock | P1 (Stage 1) | **Decided 2026-12-23:** yes, as an opt-in "Protected by the iPhone lock only" mode, off by default (FR-118, ADR-009, RR-12); gated by PENDING V-18 | Yes |
| OQ-20 | Wipe after N failed unlocks | P1 (Stage 1) | **Decided 2026-12-23:** No | Yes |
| OQ-06 | Include ciphertext wallet in device backups | P1 (Stage 1) | **Decided 2026-12-23:** Include | Yes |
| OQ-09 | Bundled brand logos | P1 (Stage 1) | **Decided 2026-12-23:** No logos | Yes |
| OQ-13 | Widgets / Watch in 1.0 | P1 (Stage 1 planning) | **Decided 2026-12-23:** Not in 1.0 | Yes |
| OQ-14 | Share extension in 1.0 | P1 (Stage 2) | Yes, if size budget OK | Yes |
| OQ-08 | Competitor import formats | P1 (Stage 2) | Generic CSV only until samples exist | Yes |
| OQ-07 | Item count hint in backup header | P1 (Stage 2) | Omit | No |
| OQ-11 | Argon2id for export passwords | P1 (Stage 2) | PBKDF2 now, Argon2 later | No |
| OQ-12 | Boarding pass live updates | P1 (Stage 2) | No updates in 1.0 | Yes |
| OQ-23 | External security review | P1 (Stage 3) | Yes, before 1.0 | Yes (budget) |
| OQ-24 | CI platform | P1 (Stage 1) | Xcode Cloud or GitHub Actions | No |
| OQ-26 | App Store category | P1 (Stage 3) | Utilities | Yes |
| OQ-27 | Export compliance legal review | P1 (Stage 3) | Yes | Yes |
| OQ-28 | Product name | P1 (Stage 1) | **Decided 2026-11-15: Kartka**; App Store availability still to check | Yes |
| OQ-29 | Contact card sharing (FR-140…148) | P1 (Stage 2 planning) | **Decided 2026-11-23:** Stage 2; standard vCard; received contacts can go to Kartka or iOS Contacts. Device import test still open | Yes |
| OQ-30 | Receipt archive (FR-150…163) | P1 (Stage 2 planning) | **Decided 2026-12-05:** Stage 2. Own section, QR stored as text, RR-11 accepted (2026-12-23) | Yes |
| OQ-17 | Tombstone garbage collection | P2 (Stage 4) | Keep indefinitely | No |
| OQ-18 | Family sharing: CKShare vs custom relay | P2 (Stage 7) | CKShare first | Yes |
| OQ-10 | Apple Wallet export: pursue? blind signing? | P2 (Stage 5) | Defer; if pursued, blind signing | Yes |

---

### OQ-01 — Minimum iOS version
- **Why it matters:** device reach vs. test cost and available APIs.
- **Options:** iOS 17 (A12+, three OS generations to test) · **iOS 18** (A12+, same devices) · iOS 26 (A13+, drops XS/XR).
- **Recommended:** iOS 18.0 (ADR-006).
- **Consequences:** 17 adds test cost for a tiny audience; 18 balanced; 26 cuts ~20% of iPhones (June 2026 data) and 2018 devices.
- **Owner approval:** Yes.
- **Decision (2026-11-07):** Approved as recommended.

### OQ-02 — Recovery phrase length (12 vs 24 words)
- **Why:** security margin vs. onboarding friction and transcription errors.
- **Options:** 12 words (128-bit) · **24 words (256-bit)**.
- **Recommended:** 24 words.
- **Consequences:** 128-bit is still beyond brute force today; 256-bit gives margin for decades-long backup exposure in cloud storage (and against quantum key-search speed-ups). 24 words roughly doubles the writing/confirmation effort.
- **Owner approval:** Yes.
- **Decision (2026-11-07):** Approved as recommended.

### OQ-03 — May the user postpone recovery-phrase confirmation?
- **Why:** prompt says "show during setup, require confirmation"; forcing it before first use hurts activation.
- **Options:** Mandatory before using the app · **Deferrable with persistent banner; backups blocked until confirmed** · Optional.
- **Recommended:** Deferrable (SPEC FR-111).
- **Consequences:** Mandatory = safest but higher drop-off; deferrable = some users never confirm (mitigated: no backups possible without it, banner, reminders); optional = unacceptable data-loss risk.
- **Owner approval:** Yes (deviates from literal prompt).
- **Decision (2026-11-07):** Approved as recommended (deviation from the literal prompt accepted).

### OQ-04 — Store the recovery entropy (encrypted) to allow "Show my phrase"?
- **Why:** users who lose the paper copy can re-display it while they still have a working device.
- **Options:** **Store E wrapped by WRK** · Never store (only shown once; lost paper ⇒ must replace phrase).
- **Recommended:** Store wrapped (SECURITY §6.2).
- **Consequences:** Storing adds no new attack (anyone with WRK already has the data) and enables J-12; never-store is marginally "purer" but requires phrase replacement + new backups when paper is lost.
- **Owner approval:** Yes.
- **Decision (2026-11-07):** Approved as recommended.
- **Revision (2026-11-07, owner request; accepted with ADR-008):** the *outcome* stays ("Show my phrase" works on an unlocked device), but the *mechanism* changes: the phrase is the encoding of the root key and is reconstructed from it, so **no copy of the phrase or entropy is stored**. See ADR-008 and SECURITY §6.2.

### OQ-05 — Onboarding storage choice in 1.0
- **Why:** prompt §8.1 requires Local/iCloud/Google choice; §8.3 recommends local-only 1.0. Contradiction to resolve.
- **Options:** **Show only "On this iPhone" in 1.0** (explain that backups can go to iCloud Drive/Google Drive via Files) · Show providers as "Coming soon" · Ship providers in 1.0.
- **Recommended:** Local only; no "coming soon" placeholders (App Review 2.1 completeness risk).
- **Consequences:** Option 1 keeps 1.0 small and network-free; option 2 risks review friction; option 3 pulls Stage 4 into 1.0 (months of work, OAuth, sync).
- **Owner approval:** Yes.
- **Decision (2026-11-07):** Approved as recommended (deviation from prompt §8.1 accepted).

### OQ-06 — Include the encrypted wallet in iCloud/Finder device backups?
- **Decision (owner, 2026-12-23):** Include the encrypted wallet in device backups (ciphertext only; the device key is not migrated, so the phrase is needed after a restore).
- **Why:** free disaster recovery vs. having encrypted copies in Apple backups.
- **Options:** **Include** (ciphertext; device key not migrated ⇒ phrase needed; the phrase decodes to the root key and opens the restored database, SECURITY §6.5 R-3) · Exclude (`isExcludedFromBackup`).
- **Recommended:** Include.
- **Consequences:** Include: users who restore a phone from iCloud backup get their wallet back with the phrase; Exclude: data loss for users who never made a manual backup.
- **Owner approval:** Yes.

### OQ-07 — Plaintext item count in backup header?
- **Why:** helps restore preview before entering phrase; leaks count to storage provider.
- **Options:** Include · **Omit (count shown after unlock of header)**.
- **Recommended:** Omit. **Consequences:** minor UX loss vs. small metadata leak. **Approval:** No.

### OQ-08 — Competitor migration
- **Why:** P4 persona; prompt asks to investigate.
- **Findings:** Stocard discontinued (merged into Klarna, no export found); SuperCards: iCloud/QR transfer only, no documented export; mobile-pocket: nothing found [ARCH F-20].
- **Options:** **Generic CSV + mapping UI; add specific importers when real export samples are provided** · Reverse-engineer private formats (rejected: legal/ToS risk, fragile).
- **Recommended:** Option 1; product owner/testers to supply real exports if available.
- **Approval:** Yes.

### OQ-09 — Bundled store logos
- **Decision (owner, 2026-12-23):** No bundled logos. The built-in list of shop names without logos (FR-029) stays, gated by PENDING D-09.
- **Options:** **No logos (user photo / monogram)** · Curated logo catalog · Downloaded logos.
- **Recommended:** No logos in 1.0. **Consequences:** catalog = trademark risk (App Review 5.2), size, maintenance; download = network requests (violates R1 zero-network). **Approval:** Yes.

### OQ-10 — Apple Wallet export of user-created cards
- **Why:** requires our signing service; blind signing vs. content-visible signing trade-off (ARCH §19); brand/trademark risk.
- **Options:** Don't build · **Defer; if built, blind manifest signing with App Attest** · Content-visible signing with policy checks (server sees card numbers — violates "no plaintext on server").
- **Recommended:** Defer to Stage 5 re-evaluation. **Approval:** Yes.

### OQ-11 — Argon2id for password-protected exports
- **Options:** **PBKDF2-SHA256 600k now (OS crypto), Argon2id later via versioned KDF ID** · Add libsodium now.
- **Consequences:** libsodium adds a dependency, non-OS crypto (export-compliance change), WASM for web. **Approval:** No.

### OQ-12 — Boarding pass updates via pass web service
- **Options:** **No updates in 1.0 (static, with "may be outdated" notice; "Add to Apple Wallet" for live updates)** · Contact `webServiceURL`.
- **Consequences:** contacting airline servers breaks the zero-network promise and leaks IP/usage to airlines. **Approval:** Yes.

### OQ-13 — Lock Screen widgets / Apple Watch in 1.0
- **Decision (owner, 2026-12-23):** Not in 1.0. Fast opening is covered by FR-123 (App Intent, Control Center / Action Button control), which keeps no decrypted data outside the app.
- **Why:** competitors offer fast checkout via widgets/Watch; prompt lists them out of scope.
- **Recommended:** Keep out of 1.0; architecture keeps a "checkout projection" API; first post-1.0 candidate. Note: a widget showing a barcode needs a decrypted copy accessible to the widget extension — a deliberate security trade-off to design later. **Approval:** Yes.

### OQ-14 — Share extension for images/pkpass in 1.0
- **Why:** "Share screenshot → Kartka" is a natural add flow; extension cannot unlock the wallet, so it drops files into an App Group inbox (Complete protection) for import on next unlock.
- **Recommended:** Yes in Stage 2 if the size budget allows. **Approval:** Yes.

### OQ-15 — SQL access layer
- **Options:** **Thin internal wrapper** · GRDB 7 (MIT).
- **Consequences:** wrapper ≈ 400 LOC to own; GRDB is excellent but a dependency for little gain with 5 tables. **Approval:** No.

### OQ-16 — Data Matrix rendering
- **Options:** Core Image `CIBarcodeGenerator` + `CIDataMatrixCodeDescriptor` (unconfirmed) · zxing-cpp 3.x via SPM · In-house encoder · Scan-only (show original image).
- **Recommended:** Stage 1 spike: Core Image first, then zxing-cpp (measure size). **Approval:** Yes if a dependency results.

### OQ-17 — Sync tombstone garbage collection
- **Recommended:** Keep tombstones indefinitely in Stage 4 (tiny); revisit with telemetry-free size estimates. **Approval:** No.

### OQ-18 — Family sharing transport
- **Options:** **CloudKit sharing (CKShare)** — no server, Apple ID required, iOS only · Custom relay (Cloudflare Workers/D1/R2) — cross-platform, we operate a service, account-deletion and abuse obligations.
- **Recommended:** CKShare first; relay only if web/Android members required. **Approval:** Yes.

### OQ-19 — Strict biometrics (invalidate on enrolment change)
- **Decision (owner, 2026-12-23):** `.userPresence`; no strict-biometrics mode in 1.0.
- **Options:** **`.userPresence` (default)** · `.biometryCurrentSet` + passcode fallback · User setting.
- **Consequences:** strict mode protects against someone who knows the passcode enrolling their face, but the passcode alone already unlocks; risk of lock-outs. **Approval:** Yes.

### OQ-20 — Erase wallet after N failed attempts
- **Decision (owner, 2026-12-23):** No wipe after failed unlocks.
- **Recommended:** No — iOS already throttles passcode attempts; app-level wipe enables malicious data destruction (T-24). **Approval:** Yes.

### OQ-21 — Allow users to turn off the app lock
- **Earlier recommendation:** No in 1.0 (keys must be SE-unwrapped anyway; "no lock" would require storing WRK without user presence, weakening T-01/T-03). Offer longest timeout 15 min.
- **Decision (owner, 2026-12-23, REVIEW R-10):** allow it as an explicit opt-in, off by default. The root key stays device-bound and passcode-bound; only the extra presence check on opening the app is dropped. PIN reveal, the phrase, exports and destructive actions keep device authentication. Design in ADR-009 and SECURITY §8.1a; residual risk RR-12; platform behaviour unverified until PENDING V-18, and the mode does not ship before that.

### OQ-22 — Open source / source-available
- **Decision (owner, 2026-12-23):** Closed (all rights reserved, private repository) until 1.0. After the external security review (OQ-23), publish the source under MPL-2.0. The legal effect of the license choice has not been reviewed (PENDING D-06).
- **Why:** strongest mitigation for "trust us" (T-26) and a differentiator for P3 users; affects licensing of all code from the first commit.
- **Options:** Closed · Source-available (e.g. publish for audit) · Open source (GPL-3.0/MPL-2.0/Apache-2.0).
- **Recommended:** Decide before first commit; leaning open source (MPL-2.0 or Apache-2.0). **Approval:** Yes.

### OQ-23 — External security review before 1.0
- **Recommended:** Yes — focused review of SECURITY.md implementation (crypto, key management, parsers). Budget/time decision. **Approval:** Yes.

### OQ-24 — CI platform
- **Options:** Xcode Cloud (native signing, limited free hours) · GitHub Actions macOS runners. **Approval:** No.

### OQ-25 — Developer account, bundle ID, EU trader status
- **Decision (owner, 2026-12-23):** do not wait for a legal entity. If none exists when the Apple Developer Program is joined, enroll as an **Individual** and accept that the personal name is shown as seller and that trader contact details are published in the EU. Still the owner's actions: say whether a legal entity exists, choose the bundle ID (permanent), declare trader status. Unverified: how Apple enrolls a Ukrainian sole proprietor (FOP); check the enrollment page before paying.
- **Why:** seller name shown publicly; D-U-N-S for organizations; DSA trader status publishes contact details in the EU [F-16]; bundle ID is permanent.
- **Options:** Individual · **Organization**.
- **Recommended:** Organization (if a legal entity exists) and reserve bundle ID before Stage 1 TestFlight. **Approval:** Yes.
- **Decision (2026-11-07): conditional.** Use an Organization account **if and only if** a legal entity exists that can obtain a D-U-N-S number and enroll. If none exists by the time of the first TestFlight upload, the owner either creates one or explicitly chooses an Individual account and accepts that the personal name appears as seller and that DSA trader contact details are published in the EU. This decision is not final until one of those two happens.
- **Still open (owner actions):**
  1. Confirm the legal entity and get a D-U-N-S number.
  2. Choose and reserve the bundle ID. It is permanent and also scopes Keychain items, so changing it later strands keys.
  3. Declare EU trader status.
- **Gate:** these block the first TestFlight upload (RELEASE.md). They do not block Stage 1 local development, which uses a placeholder development bundle ID (`.dev` suffix) and personal or team development signing. Any data created under the placeholder ID is test data only.

### OQ-26 — App Store category
- **Recommended:** Utilities (primary), Lifestyle (secondary). Finance implies payments. **Approval:** Yes.

### OQ-27 — Export compliance confirmation
- **Why:** OS-only crypto appears exempt; BIS/Apple language is ambiguous for self-classification [F-15].
- **Recommended:** Short legal review at Stage 3; re-review if any non-OS crypto is added. **Approval:** Yes.

### OQ-28 — Product name
- **Why:** the original working name "Card Wallet" was too close to Apple Wallet (RISK-08) and too generic to find.
- **Decision (owner, 2026-11-15):** the product and repository are named **Kartka** (Ukrainian "картка", card). Repository: `kartka`. The original Stage 0 prompt (`docs/PROMPT-stage0-v2.md`, `docs/source/`) keeps the old name as a historical document; the frozen SPIKE-01 packages are unchanged.
- **Still open:** App Store name availability and trademark check for "Kartka" before the first TestFlight upload.

### OQ-29 — Contact card sharing (owner idea, 2026-11-23)
- **Why:** the owner wants to show chosen personal details (phone, Instagram, web page and so on) to another person through a QR code. Requirements: SPEC §5.12a (FR-140…148).
- **Decisions needed:**
  1. **Release. Decided by the owner on 2026-11-23: Stage 2.** The screens are built in Stage 2, after the Stage 1 MVP; the model and codec in `Packages/CWDomain` already exist.
  2. **Format. Decided by the owner on 2026-11-23: standard vCard**, readable by any phone camera.
  3. **Received contacts. Decided by the owner on 2026-11-23: offer both** (save in Kartka, or add to iOS Contacts).
  4. Residual risk RR-10 (a shown code can be photographed): not explicitly signed off yet.
- **Unverified:** how the iOS and Android cameras import `X-SOCIALPROFILE` and multiple `URL` lines from a QR vCard. Needs a device test with real phones before the wording in FR-142 is final.
- **Already done (no gate involved):** the pure-Swift model and vCard codec with unit tests, in `Packages/CWDomain`.
- **Owner approval:** Yes.

### OQ-30 — Receipt archive (owner idea, 2026-12-05)
- **Decision (owner, 2026-12-23):** receipts get their **own section** (not mixed with cards); the receipt QR is **stored as text and opened only on request**; residual risk **RR-11 accepted**.
- **Why:** the owner wants to photograph receipts, have the date recognized (or type it), and later show the receipt and its photo when returning goods. Requirements: SPEC §5.12b (FR-150…163).
- **Conflict:** SPEC §17 and the original prompt keep receipts out of the first release (Stage 8, with analytics). This idea is a smaller feature (an archive of proof of purchase), but adding it earlier is still a scope change.
- **Decisions needed:**
  1. **Release. Decided by the owner on 2026-12-05: Stage 2** (after the MVP, together with import, backup and the contact card; it reuses the Stage 1 camera, text recognition and encrypted attachments). Options were Stage 1, Stage 2 and Stage 8.
  2. **Place in the app.** **Own section (recommended)** · mixed with cards on the home screen (slows the path to a barcode, G-1).
  3. **QR code on the receipt.** **Store the text and open only on request (recommended)** · ignore it · check it online automatically (rejected: breaks the zero-network rule).
  4. Residual risk RR-11 (a shared receipt image is readable by the receiver).
- **Unverified:** recognition quality on Ukrainian thermal receipts; image size needed for legibility; the fiscal QR format; whether shops and the law accept a copy of a receipt (PENDING V-17, D-07, D-08).
- **Already done (no gate involved):** the pure-Swift receipt model, validation, listing and the search for a date, a total and a currency in recognized text, with unit tests, in `Packages/CWDomain`.
- **Owner approval:** Yes.
