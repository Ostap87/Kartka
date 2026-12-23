# Kartka — Threat Model

| | |
|---|---|
| Document | THREAT_MODEL.md |
| Version | 1.0 (Stage 0 baseline, approved 2026-11-07) |
| Date | 2026-11-07 |
| Method | Asset/actor-driven, STRIDE per entry point, likelihood × impact rating, mapped to OWASP MASVS v2.1 |
| Scope | R1 (App Store 1.0) in full; R2+ components at design level (marked) |

Rating scale: Likelihood (L) and Impact (I) are 1–5; Risk = L × I (High ≥ 12, Medium 6–11, Low ≤ 5), assessed **after** planned mitigations ("residual").

---

## 1. Assets

| ID | Asset | Class | Why it matters |
|---|---|---|---|
| AS-1 | Card numbers & barcode payloads | S2 | Account takeover of loyalty points/gift card value; tracking across stores |
| AS-2 | Gift card PINs, balances | S3/S2 | Direct monetary value |
| AS-3 | Personal data: member names, notes, images of cards, boarding passes (name, PNR, flight) | S2 | Identity, travel itinerary; boarding-pass barcodes can enable booking changes |
| AS-4 | Wallet metadata: organizations, categories, expiry dates, usage times | S1 | Profile of habits and locations |
| AS-5 | Wallet Root Key, DEKs | Key | Total compromise of AS-1…4 |
| AS-6 | Recovery phrase (= encoding of the Wallet Root Key, ADR-008) | Key | Total compromise of every copy of that generation (device database, device backups, `.cwbackup` files), forever |
| AS-7 | Secure Enclave device key | Key | Local unlock |
| AS-8 | Backups and exports | Ciphertext | Offline attack target |
| AS-9 | Availability and integrity of the wallet | — | User can't check out / loses data |
| AS-10 | (R2) Cloud/WebDAV credentials, OAuth tokens | Credential | Access to ciphertext, deletion of backups |
| AS-11 | (F) Group keys, membership | Key | Shared-card confidentiality |
| AS-12 | (F) Pass signing key | Credential | Forging passes under our identity |
| AS-13 | App/developer reputation, App Store account | — | Distribution |

## 2. Threat actors

| ID | Actor | Capability | Motivation |
|---|---|---|---|
| A-1 | Casual finder / thief of a **locked** iPhone | Physical possession, no passcode | Resale, opportunistic use |
| A-2 | Person with brief access to an **unlocked** iPhone (shoulder surfer, partner, coworker) | Can tap UI for seconds/minutes, may know passcode | Snooping, stealing gift card value |
| A-3 | Forensic attacker with locked device | Commercial extraction tools, possibly BFU/AFU exploits | Law enforcement / criminal investigation |
| A-4 | Malware or attacker on a **compromised device** (jailbroken, OS exploit) | Read app memory/files while unlocked, hook APIs | Mass credential theft |
| A-5 | Malicious app on the same device (non-jailbroken) | Sandbox-limited; pasteboard, share sheet, URL schemes, files the user opens | Data harvesting |
| A-6 | Attacker obtaining a backup/export file (stolen cloud account, misplaced file, leaked NAS) | Unlimited offline computation | Data theft |
| A-7 | Cloud provider / insider (Apple, Google, NAS host) | Full access to stored ciphertext & metadata | Data mining, legal compulsion |
| A-8 | Network attacker | MITM on Wi-Fi, malicious DNS | Intercept/alter uploads (R2) |
| A-9 | Malicious file author | Crafts pkpass/CSV/JSON/backup/image files and lures the user to open them | Crash, code exec, data injection, phishing |
| A-10 | Physical-world manipulator | Crafted printed codes/images (OCR/barcode manipulation) | Store a wrong number so points go elsewhere; phishing QR |
| A-11 | Malicious or compromised group member / relay operator (F) | Valid membership or server control | Access beyond permission; metadata harvesting |
| A-12 | Supply-chain attacker | Compromised dependency / build tool | Backdoor |
| A-13 | The developer (us) under compulsion | Can ship updates | Insert exfiltration (mitigated only by transparency) |

## 3. Trust boundaries and entry points

```mermaid
flowchart LR
    U((User)) -->|touch, Face ID| APP
    subgraph Device
      APP[App process]
      SE[(Secure Enclave)]
      KC[(Keychain)]
      FSYS[(Container)]
      OS[iOS services: Pasteboard, Notifications, Spotlight, Share sheet, Files]
    end
    EXT[[Files destinations / Cloud / NAS]]
    F[[Untrusted files: pkpass, CSV, JSON, backups, images]]
    CAM[[Camera feed / printed codes]]
    APP <--> SE
    APP <--> KC
    APP <--> FSYS
    APP <--> OS
    APP <-->|ciphertext| EXT
    F -->|open/share/import| APP
    CAM --> APP
```

| Entry point | Boundary crossed | Release |
|---|---|---|
| EP-1 App UI (locked/unlocked) | User → app | R1 |
| EP-2 Camera frames / still images (scanner, OCR, Photos picker) | World → app | R1 |
| EP-3 Document import: `.pkpass`, `.csv`, `.json`, `.cwbackup`, `.cwexport` (R3) (document picker, "Open in", Share extension) | Files/other apps → app | R1 (Stage 2) |
| EP-4 Pasteboard (copy out; paste into fields) | App ↔ OS | R1 |
| EP-5 Notifications, app switcher snapshot | App → OS | R1 |
| EP-6 On-disk container & Keychain | App ↔ storage | R1 |
| EP-7 Backup files written to Files destinations | App → external | R1 |
| EP-8 Universal Links / URL scheme | Other apps → app | R3/F |
| EP-9 Spotlight / App Intents / Siri | OS → app | R3 |
| EP-10 CloudKit / Google Drive / WebDAV network | Network | R2 |
| EP-11 Relay API, signing service | Network | F |
| EP-12 Web app delivery | Network → browser | F |
| EP-13 App update channel (App Store) | Developer → device | R1 |

## 4. Attack scenarios, mitigations and residual risk

| ID | Scenario (STRIDE) | Actor | EP | Mitigations | L | I | Risk | MASVS |
|---|---|---|---|---|---|---|---|---|
| T-01 | **Lost/stolen locked device**: thief reads wallet (I) | A-1 | EP-6 | Data Protection Complete; app-layer AEAD; WRK only via SE key requiring user presence; Keychain ThisDeviceOnly | 1 | 4 | 4 Low | STORAGE-1 |
| T-02 | **Forensic extraction** of locked device (AFU state) recovers DB (I) | A-3 | EP-6 | DB ciphertext independent of Data Protection; SE key not extractable; attacker would need passcode/biometry | 2 | 4 | 8 Med | STORAGE-1, CRYPTO-2 |
| T-03 | **Unlocked device in others' hands**: opens app (S/I) | A-2 | EP-1 | App lock with timeout (default 1 min); immediate lock on device lock; step-up for phrase/export/delete; PIN masked. **If the user turned on "Protected by the iPhone lock only" (FR-118) the app lock is absent**: card numbers and barcodes are then open to A-2; the step-up for PIN/phrase/export/delete remains, as an app-level check (SECURITY §8.1a, RR-12) | 3 | 3 | 9 Med | AUTH-2, AUTH-3 |
| T-04 | Attacker knows device **passcode** (shoulder-surfed) and has the phone | A-2 | EP-1 | `.userPresence` accepts passcode — **cannot defend** fully; option strict biometrics (OQ-19); user education | 2 | 4 | 8 Med | AUTH-2 |
| T-05 | **Compromised device** reads memory/keys while unlocked; hooks LAContext (E/I) | A-4 | EP-6 | Unlock bound to SE crypto (hooking LAContext gives nothing); keys wiped on lock; no secrets in long-lived memory beyond session. Cannot protect an unlocked wallet on a compromised OS | 1 | 5 | 5 Low (accepted) | RESILIENCE (not targeted) |
| T-06 | **App switcher snapshot** shows card (I) | A-2 | EP-5 | Privacy cover on resign-active | 2 | 2 | 4 Low | PLATFORM-3 |
| T-07 | **Notification preview** leaks card info on lock screen (I) | A-2 | EP-5 | Generic notification text by default; never S2/S3 | 2 | 2 | 4 Low | STORAGE-2 |
| T-08 | **Pasteboard leak** to other apps / Universal Clipboard (I) | A-5 | EP-4 | Copy only on explicit action, `.localOnly`, 60 s expiry, warning | 2 | 3 | 6 Med | STORAGE-2 |
| T-09 | **Logs/crash reports** contain card numbers (I) | A-5, A-7 | EP-6 | `privacy: .private`, no sensitive values in errors, CI sentinel scan | 1 | 4 | 4 Low | STORAGE-2 |
| T-10 | **Backup file theft** and offline brute force (I) | A-6 | EP-7 | 256-bit recovery entropy (infeasible); AES-256-GCM; no password-only protection for backups | 1 | 5 | 5 Low | CRYPTO-1 |
| T-11 | **Weak export password** brute-forced (I) | A-6 | EP-7 | PBKDF2 600k, min length + strength meter, warning; Argon2id upgrade path | 3 | 4 | 12 **High** → accepted with UX mitigation; OQ-11 | CRYPTO-1 |
| T-12 | **Tampered backup** (modified/truncated/reordered/spliced) restores bad data (T) | A-6, A-9 | EP-3 | Header MAC, STREAM AEAD with last-flag, manifest digests, full validation before any write | 1 | 4 | 4 Low | CODE-4 |
| T-13 | **Recovery phrase disclosure** (photo in camera roll, shoulder surfing during onboarding) (I) | A-2, A-6 | EP-1 | Capture detection hides phrase; advice to write on paper; phrase replacement + root rotation; screenshot can't be blocked | 3 | 5 | 15 **High** (inherent) | STORAGE-2 |
| T-14 | **Cloud account compromise** gives attacker ciphertext and ability to delete backups (I/D) | A-6, A-7 | EP-10 | E2E; multiple destinations; local data authoritative; retention N | 2 | 3 | 6 Med | — |
| T-15 | **Malicious imported file** (zip bomb, path traversal in pkpass, huge JSON, CSV formula injection, malformed images) causes crash, resource exhaustion, or injection (T/D/E) | A-9 | EP-3 | Hardened parsers: size limits (FR-098), entry count/ratio limits, no filesystem extraction (in-memory zip read), reject `..`/absolute paths, depth limits for JSON, CSV export escapes leading `= + - @`, image decoding via ImageIO with max pixel size; fuzzing | 3 | 3 | 9 Med | CODE-4, PLATFORM-1 |
| T-16 | **Forged/altered pkpass** shows wrong gate/time (S/T) | A-9 | EP-3 | Show signature status (`PKPass(data:)` validation), "may be outdated" notice; no claim of currency | 2 | 2 | 4 Low | CODE-4 |
| T-17 | **OCR/barcode manipulation**: crafted card makes app store attacker's number (T) | A-10 | EP-2 | OCR never auto-accepted; barcode/OCR disagreement surfaced; user confirmation; checksum validation | 2 | 2 | 4 Low | CODE-4 |
| T-18 | **Malicious QR content** (URL) leads to phishing (S) | A-10 | EP-2 | App stores codes; never auto-opens URLs from scanned payloads; links shown as text with explicit "Open" + domain display | 2 | 2 | 4 Low | PLATFORM-1 |
| T-19 | **Network interception** of uploads (I/T) | A-8 | EP-10 | Payloads E2E encrypted; TLS; WebDAV pinning for self-signed; OAuth PKCE | 2 | 2 | 4 Low | NETWORK-1/2 |
| T-20 | **Device clock manipulation** to defeat expiry/lock timeout or skew sync (T) | A-2 | EP-1, EP-10 | Lock timeout uses monotonic clock (`ContinuousClock`/`systemUptime`) not wall time; sync causality from version vectors, not clocks; expiry is informational only | 2 | 2 | 4 Low | — |
| T-21 | **Application downgrade** (older version opens newer data and corrupts it) (T/D) | A-2, accidental | EP-13 | Format/schema version gates → read-only refusal; TestFlight build mix-ups covered | 2 | 3 | 6 Med | CODE-2 |
| T-22 | **Data corruption** (crash mid-write, disk full, bit rot) (D) | — | EP-6 | SQLite WAL + transactions + `synchronous=FULL`; per-record AEAD detects; quarantine; snapshots; backups; low-storage handling | 2 | 4 | 8 Med | — |
| T-23 | **Key loss** (passcode removed, device wiped, SE key invalidated) → data unreachable (D) | accidental | EP-6 | Recovery paths R-2/R-3/R-4 (SECURITY §6.5): phrase opens the local database, a restored device backup, or a `.cwbackup`; design never relies on SE/Keychain survival; backup reminders; onboarding warnings | 3 | 4 | 12 **High** → user-education dependent; F-24 unverified | — |
| T-24 | **Malicious deletion** by person with unlocked phone (D) | A-2 | EP-1 | Recently Deleted (30 days), Delete All requires step-up + typed confirm, auto pre-delete snapshot | 2 | 3 | 6 Med | AUTH-3 |
| T-25 | **Supply-chain compromise** of a dependency (E/I) | A-12 | build | Zero/near-zero deps, exact pins, review diffs on update, no binary deps | 1 | 5 | 5 Low | CODE-3 |
| T-26 | **Malicious update by developer** (exfiltration) (I) | A-13 | EP-13 | Not technically preventable; transparency: privacy label, published network policy ("R1 makes no network requests"), optional open-source release (OQ-22) | 1 | 5 | 5 Low | — |
| T-27 | **Spotlight/Siri exposure** of card info (I) — Spotlight R3; App Intents and controls R1 (FR-123): they only launch the app, which unlocks as usual | A-2 | EP-9 | Index only S1 names; never numbers; intents require auth to display barcode | 2 | 2 | 4 Low | STORAGE-2 |
| T-28 | **Unauthorized group access** (removed member keeps reading new data; forged invites) — F | A-11 | EP-11 | Epoch-based GK rotation on removal; single-use hashed invites w/ TTL; owner-signed membership; revocation limits documented | 2 | 3 | 6 Med | AUTH-1 |
| T-29 | **Relay compromise** (metadata harvest, ciphertext deletion, replay of old states) — F | A-11 | EP-11 | E2E, signed objects with epoch & monotonic version (replay detection), minimal metadata, client-held source of truth | 2 | 3 | 6 Med | NETWORK-1 |
| T-30 | **Signing service abuse** (blind signing oracle issues phishing passes) — F | A-9 | EP-11 | App Attest, rate limits, own Pass Type ID, kill switch; OQ-10 | 3 | 3 | 9 Med | AUTH-1 |
| T-31 | **Web app code tampering** exfiltrates keys — F | A-13, hosting compromise | EP-12 | CSP, SRI, static hosting, reproducible builds; residual | 2 | 5 | 10 Med | — |
| T-32 | **Brightness/idle-timer left modified** after crash drains battery (D, minor) | — | EP-1 | Dirty-flag repair on launch | 2 | 1 | 2 Low | — |
| T-33 | **Screen recording / mirroring** captures PIN or phrase (I) | A-2, A-5 | EP-1 | `isCaptured` detection hides S3 fields | 2 | 3 | 6 Med | PLATFORM-3 |
| T-34 | **Phrase + offline copy of the wallet** (I). Steps: 1) attacker obtains the recovery phrase; 2) attacker obtains an offline copy of the app's database and encrypted wallet files by forensic extraction of the phone (or from an iPhone device backup); 3) attacker decodes the phrase to the root key (WRK), derives `KEK_dek` and unwraps the DEKs stored in `key_registry`; 4) attacker decrypts the wallet contents. **Accepted residual risk RR-9, not mitigated** | A-1, A-3, A-6 | EP-6, EP-7 | Reduce likelihood only: iOS Data Protection with an explicitly set class (`NSFileProtectionComplete`) on DB, WAL, SHM, attachments and snapshots; application-layer AES-256-GCM on every record and key; no plaintext phrase or root key ever persisted (SECURITY §6.2); no sensitive values in logs, crash reports, temporary files, WAL or journal (ciphertext only, `temp_store=MEMORY`, `secure_delete=ON`, SECURITY §5, §9); user guidance to keep the phrase separate from the phone; phrase replacement if exposure is suspected | 1 | 5 | 5 Low (residual, accepted 2026-11-07) | STORAGE-1, STORAGE-2 |
| T-35 | **Old phrase + old copy**: after phrase replacement, an earlier `.cwbackup` or iPhone device backup still opens with the old phrase (I). Phrase replacement does **not** revoke old copies | A-6 | EP-7 | Replace-phrase screen and docs state it (SPEC FR-116); prompt for a new backup; advise deleting old backups; DEK rotation after replacement so data written afterwards is not readable with old keys | 2 | 4 | 8 Med (residual, accepted RR-8) | CRYPTO-2 |
| T-36 | **Substituted or stale Keychain device wrap** (restored from another state, planted item) unlocks a wrong root (S/T) | A-4 | EP-6 | `root_id` recomputed after every device unwrap and compared with `meta.root_id`; mismatch ⇒ phrase path | 1 | 3 | 3 Low | CRYPTO-2 |
| T-37 | **Recovery-entry leakage**: keyboard learning, predictive text, screenshots or logs capture the 24 words (I) | A-2, A-5 | EP-1, EP-4 | Secure entry, predictive text off, no paste suggestion caching, capture detection, words never logged, buffers overwritten | 2 | 5 | 10 Med | STORAGE-2 |
| T-38 | **Interrupted re-enrolment or phrase replacement** leaves no usable device wrap or mixed keys (D) | accidental | EP-6 | Confirmation before commit; one transaction; two-phase Keychain swap; relaunch repair by `root_id`; old DEKs kept until re-encryption completes | 2 | 4 | 8 Med | — |
| T-39 | **Restore of an old backup** to roll back data (deleted cards, old balances) (T) | A-2 | EP-3 | Restore requires device auth + confirmation; summary shows backup date and generation; pre-restore snapshot | 2 | 2 | 4 Low | AUTH-3 |
| T-40 | **Contact QR over-sharing**: a bystander photographs the user's contact QR, or the user shares more fields than intended (I) | A-2 | EP-1 | Per-share field switches (FR-141), preview of exactly what is encoded, first-use explanation that the code is unencrypted and can't be recalled (FR-147), brightness restore and no auto-display | 3 | 2 | 6 Med (inherent to showing a code; accepted, RR-10) | PRIVACY-4 |
| T-41 | **Malicious contact QR**: oversized or malformed vCard, misleading links, or a look-alike profile URL scanned into the app (T/S) | A-9, A-10 | EP-2 | Strict size limit and tolerant-but-bounded parser with fuzzing, preview before saving, links never opened automatically and shown with their real domain (as T-18), no HTML or remote content | 2 | 2 | 4 Low | CODE-4, PLATFORM-1 |
| T-42 | **Receipt image exposure**: a receipt photo shows part of a bank card number, a name or sensitive purchases; it is seen on screen, shared by mistake, or left in readable form outside the encrypted store (I) | A-2 | EP-1 | Images stored only as encrypted attachments (FR-154), never in Photos, caches, Spotlight or notifications (FR-159), app-switcher cover as for cards, share only after authentication and a warning (FR-160) | 2 | 3 | 6 Med (a shared copy is outside the app's control; RR-11) | STORAGE-1, PRIVACY-1 |
| T-43 | **Malicious receipt input**: an oversized or malformed image or PDF, or a QR code on a receipt with a misleading link (T/D) | A-9, A-10 | EP-2 | Size and page limits before decoding, system image and PDF decoders only, QR text never opened automatically and shown with its real domain (FR-158, as T-18) | 2 | 2 | 4 Low | CODE-4, PLATFORM-1 |

## 5. Specific prompt-required considerations

| Concern | Covered by |
|---|---|
| Lost or stolen device | T-01, T-02 |
| Compromised device | T-05 |
| Malicious application | T-08, T-15 (via share/open-in) |
| Backup theft | T-10, T-11, T-12, T-34, T-35 |
| Recovery lifecycle (onboarding, re-display, recovery, replacement, re-enrolment) | T-13, T-23, T-34…T-39 |
| Cloud account compromise | T-14 |
| Relay compromise | T-29 |
| Network interception | T-19 |
| Key extraction | T-02, T-05 (SE key non-exportable; WRK only in memory) |
| Malicious imported files | T-15, T-16 |
| OCR manipulation | T-17, T-18 |
| Unauthorized group access | T-28 |
| Device clock manipulation | T-20 |
| Application downgrade | T-21 |
| Data corruption | T-22 |

## 6. Residual risks accepted for R1 (owner sign-off required)

| ID | Residual risk | Reason accepted |
|---|---|---|
| RR-1 | Unlocked wallet on a compromised OS can be read (T-05) | No app-level defense is reliable; resilience controls are bypassable |
| RR-2 | Passcode knowledge + device possession opens the wallet (T-04) | Same as iOS itself; strict-biometrics option is OQ-19 |
| RR-3 | Recovery phrase exposure via user behavior (T-13) | Inherent to any recoverable E2E design |
| RR-4 | Permanent data loss if phrase and devices are lost (T-23) | Required by "no escrow" principle |
| RR-5 | Weak user-chosen export password (T-11) | Optional feature; recovery-key backups unaffected |
| RR-6 | Structural metadata visible on disk and to cloud providers | Trade-off of ADR-001; bucketing/padding reduce it |
| RR-7 | Developer-shipped malicious update (T-26) | Inherent to app distribution; transparency mitigations |
| RR-8 | Old phrase still opens copies made before a replacement: `.cwbackup` files and iPhone device backups (T-35). **Accepted by owner 2026-11-07** | Copies outside the app's control can't be modified or revoked; the app tells the user and advises a new backup and deleting old ones |
| RR-9 | Phrase + offline copy of the wallet (forensic extraction or device backup) = full access (T-34). **Accepted by owner 2026-11-07** | The phrase is the independent recovery credential; holding it plus the encrypted wallet means holding both recovery components. The alternative, recovery only from a backup the user may not have, is a larger data-loss risk |
| RR-10 | A displayed contact QR can be read by anyone who sees the screen (T-40). **Accepted by the owner 2026-12-23** | Showing the code is the feature; the user chooses the fields each time |
| RR-11 | A receipt image that the user shares or exports is readable by whoever receives it (T-42). **Accepted by the owner 2026-12-23** | Sharing is the user's explicit choice; the app warns first |
| RR-12 | With the optional "Protected by the iPhone lock only" mode on (FR-118, ADR-009), a person holding the unlocked iPhone opens the wallet without further authentication, and the remaining step-up checks are enforced by the app rather than by the key (T-03, weaker against A-4). **Decided by the owner 2026-12-23 (REVIEW R-10); to be confirmed at the Stage 1 security review, after PENDING V-18** | Off by default, explicit warning, chosen per user; a loyalty number is a low-value secret for most people and a failed Face ID at the till is the more common harm. Users who keep the default are unaffected |
| RR-13 | A card shared with FR-128 is a plaintext copy that the receiver, and anyone who sees the QR or gets the file, can use and pass on; it cannot be taken back. **Decided by the owner 2026-12-23 (REVIEW R-20)** | Sharing is the user's explicit, authenticated choice per card; PINs are excluded; value cards need a second confirmation |
| RR-14 | A printed recovery sheet (FR-119) passes the phrase through the system print path (print preview, spooler, the printer's own memory, AirPrint on the local network), none of which the app controls. **Decided by the owner 2026-12-23 (REVIEW R-21)** | Optional, authenticated, with a warning; a mis-copied handwritten phrase is the more common way to lose a wallet. Whether iOS keeps a copy of printed pages is unverified (PENDING V-22) |

## 7. Review cadence

Re-run this model: at the start of each stage, when adding any entry point, before each App Store submission, and after any security-relevant incident. Changes are tracked in this file's history and summarized in RISK_REGISTER.md.
