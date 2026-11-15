# SPIKE-01 results: <YYYY-MM-DD> (PasscodeProbe revision 3.2)

> Copy this file to `RESULTS-<date>.md` before filling it in.
>
> **Rules**
> - A verdict is based only on the device log lines pasted here. "It compiles" or "the app runs" is never a verdict.
> - Every case starts as **Not run**.
> - **Inconclusive** is neither passed nor failed, and it never counts as a recovery result.
> - An inaccessible or "not returned" Keychain item is **not** evidence that the item was deleted.
> - A recreated Secure Enclave key is **not** a recovered original key.

## 1. Environment

| Item | Value |
|---|---|
| Tester | |
| Date(s) | |
| macOS version + build | |
| Xcode version + build | |
| Signing team type | Personal (free) / Paid individual / Organization |
| Bundle ID used | `dev.spike.passcodeprobe` / other: |
| ZIP SHA-256 equals `PasscodeProbe-rev3.2.zip.sha256` | yes / no |
| Files verified with `PasscodeProbe-rev3.2.SHA256SUMS` | yes / no |
| Build fixes (file, line, change). Must not touch protection classes, ACL flags, algorithms, HKDF labels, `SpikeVectors.swift` or the wordlist | none / list |

## 1a. Launch known-answer tests (per device). Any FAIL: stop, the spike is not trustworthy

| Group | Expected | Device A (pass / FAIL + detail) | Device B |
|---|---|---|---|
| BIP39 wordlist line | `ok`, SHA-256 verified | | |
| BIP-39 vectors 1–8 + NFKD | 9 × pass | | |
| HKDF RFC 5869 A.1–A.3 | 3 × pass | | |
| AES-GCM NIST CAVP `gcmEncryptExtIV256.rsp` G1–G6 (see change list §7.1 for exact identifiers) | 6 × pass | | |
| AES-GCM negative control + 5 rejections (ciphertext, tag, nonce, AAD, wrong key) | 6 × pass, each `authenticationFailure` | | |
| Spike root-id, dek-kek, AAD layout, DEK wrap | 4 × pass | | |
| `KAT summary` | `ALL PASS` | | |

## 2. Devices

| Label | Model | Model identifier (LAUNCH line) | iOS version + build | Passcode type | Face ID / Touch ID | Stolen Device Protection |
|---|---|---|---|---|---|---|
| A | | | | | | on / off |
| B | | | | | | |

## 3. Backups and restores (S-7 and S-8 are separate)

| ID | Case | Source | Backup type | Encrypted? | Backup date/time | Tool / OS details | Restored to | Restore procedure (exact steps) | App reinstalled how, before first launch | History from source visible after restore? |
|---|---|---|---|---|---|---|---|---|---|---|
| BK-1 | S-7 | A | Finder | yes | | macOS | B | | Xcode same ID + team / TestFlight / none | yes / no |
| BK-2 | S-7 | A | iCloud | yes | | iCloud | B | | | |
| BK-1 | S-8 | A | Finder | yes | | macOS | A (after erase) | | | |

## 4. Results per case

Verdicts: **Confirmed** (matches expected) · **Refuted** (contradicts expected) · **Observed** (no prior expectation, F-24) · **Inconclusive** (state why) · **Not run**.

| Case | Device | Expected | Observed (paste log lines) | Verdict | Consequence (§6) |
|---|---|---|---|---|---|
| Launch KAT | A, B | all pass (§1a) | (use §1a) | Not run | |
| S-1 Baseline | A | see README | | Not run | |
| S-1 Baseline | B | see README | | Not run | |
| S-2 Database after passcode removal | A | Unknown (F-24a) | | Not run | |
| S-2 Database after passcode removal | B | Unknown (F-24a) | | Not run | |
| S-3 Keychain after passcode removal | A, B | Not accessible (F-22) | (use §5.2) | Not run | |
| S-4 SE key after removal / new passcode | A, B | setup generation round trip NO before and after | (use §5.2) | Not run | |
| S-5 Recovery without original device key | A, B | R1 YES (0 Security calls) if S-2 readable; R2 RECREATED | (use §5.3) | Not run | |
| K6 Keychain independence (destructive) | A, B | every generation REMOVED (neither returned); R1 YES, 0 Security calls | (use §5.3, §5.5) | Not run | |
| S-6 Face ID enrolment change | A or B | C4 setup generation YES | | Not run | |
| S-7 Encrypted backup → other device | A → B (BK-1) | no usable device-bound material on B; files unknown (F-24b) | | Not run | |
| S-7 Encrypted backup → other device | A → B (BK-2) | same | | Not run | |
| S-8 Same device erase + restore | A (BK-1) | same as S-7 | | Not run | |
| S-9 Locked during probe | A, B | `EXECUTED on time`, then wallet files unreadable; otherwise Inconclusive (§5.6) | | Not run | |
| S-10 Negative recovery integrity | A | all fail safely (§5.4) | (use §5.4) | Not run | |
| S-10 Negative recovery integrity | B | same | (use §5.4) | Not run | |

## 5. Detailed observations

### 5.1 File protection (B lines): one row per file per state

States: setup before explicit · setup after explicit · after passcode removal · after restore · locked (+ seconds after lock notification).

| Device | State | Folder / file | Exists? | Protection | Readable? | Error code |
|---|---|---|---|---|---|---|
| | | dir PasscodeProbe (wallet) | | | | |
| | | dir PasscodeProbe/Staging | | | | |
| | | dir PasscodeProbeControl (D1, no explicit attribute) | | | | |
| | | probe.sqlite | | | | |
| | | probe.sqlite-wal | | | | |
| | | probe.sqlite-shm | | | | |
| | | probe.sqlite-journal | | | | |
| | | rollback.sqlite | | | | |
| | | rollback.sqlite-journal | | | | |
| | | probe.bin | | | | |
| | | D1 control-wal.sqlite / -wal / -shm (SQLite flag only) | | | | |
| | | D1 control-rollback.sqlite / -journal (SQLite flag only) | | | | |
| | | Staging/* (S-10: after copy, after explicit) | | | | |
| | | tmp/*, Caches/* (system files: record only) | | | | |

### 5.2 Keychain and Secure Enclave: one row per generation per state

| Device | State | Generation label (origin) | C1 item returned? (+OSStatus) | C2 item data accessible? (+OSStatus) | C3 references (count; SAME / DIFFERENT / ERROR / not returned) | C4 key round trip (the key itself) | C4 wrap decrypt | C5 new key can be generated? |
|---|---|---|---|---|---|---|---|---|
| | baseline | gen1 (original, from Setup) | | | | | | |
| | passcode removed | gen1 (original) | | | | | | |
| | new passcode set | gen1 (original) | | | | | | |
| | after recovery | gen1 (original) | | | | | | |
| | after recovery | gen2 (RECREATED) | | | | | | |
| | after restore (S-7/S-8) | gen1 (original) | | | | | | |

### 5.3 Recovery: one row per attempt

| Device | State | Kind (R1 / K6) | Recoverable without original device key? | Stage/reason if NO | Security calls during recovery (must be 0) | R2 new key generated? | New fingerprint ≠ original? |
|---|---|---|---|---|---|---|---|
| | | | | | | | |

### 5.4 S-10: one row per check

| Device | Check | Expected | Observed | Failed safely? |
|---|---|---|---|---|
| | Positive control | recovered | | — |
| | N1 valid but incorrect phrase (normal path) | root-id | | |
| | N1 diagnostic: wrong key at AES-GCM layer | dek-unwrap-authentication | | |
| | N2 control (other wallet, own phrase) | recovered | | — |
| | N2 phrase of another wallet (normal path) | root-id | | |
| | N2 diagnostic: other wallet's key at AES-GCM layer | dek-unwrap-authentication | | |
| | N2b this phrase on the other wallet | root-id | | |
| | N3 one byte of encrypted record | record-decrypt | | |
| | N4 one byte of wrapped DEK | dek-unwrap | | |
| | N5 unsupported recovery scheme | scheme | | |
| | N6 checksum typo | phrase | | |
| | N7 unknown word | phrase | | |
| | Summary: none recovered / wallet files unchanged / device material unchanged / Security calls = 0 | true / true / true / 0 | | |

### 5.5 K6 deletion proof: one row per generation

| Device | Generation label | Before: SE key refs returned / wrap item status | Delete status: SE key / wrap item | After: SE key refs returned / wrap item status | REMOVED? |
|---|---|---|---|---|---|
| | gen1 (original, from Setup) | | | | |
| | gen2 (RECREATED) | | | | |

The manifest (app-level reference) is kept on purpose; "REMOVED" requires a successful delete **and** "not returned" afterwards at the Keychain/SE layer.

### 5.6 Locked probe: one row per attempt

| Device | Case | Lock-notification time | Execution time (or "none") | Elapsed s | App state at execution | protectedDataAvailable | Log result (EXECUTED on time / INCONCLUSIVE …) | Valid? |
|---|---|---|---|---|---|---|---|---|
| | | | | | | | | |

Rule: only `EXECUTED on time` is a valid locked-state measurement. Every other outcome is **Inconclusive**: never Pass, and never evidence that file protection failed.

## 6. Outcome → architectural decision

Tick what applies. The rules come from `docs/spikes/SPIKE-01-passcode-removal.md`.

| Outcome | Applies? | Decision |
|---|---|---|
| Any launch KAT failed | ☐ | **Stop.** Fix the Swift implementation; no device result is usable |
| S-2: database and all auxiliary files readable after passcode removal | ☐ | R-2 stays. F-24a → Verified |
| S-2: any database file **not** readable | ☐ | R-2 fallback: original-device recovery requires a `.cwbackup` **and** the phrase. Update SECURITY §6.5/§14, onboarding copy, TEST_PLAN 5.3; raise RISK-05. **No weakening of file protection** |
| D1: control `-wal`/`-shm`/`-journal` are Complete with the SQLite flag alone | ☐ | The flag is sufficient for SQLite auxiliary files; the product still sets protection explicitly (defense in depth) |
| D1: any control auxiliary file **not** Complete | ☐ | The product must set protection explicitly on that file type (and on its directory), and test it (record which) |
| Staging copies not Complete before the explicit set | ☐ | The product's restore staging must set protection explicitly after every copy |
| S-3/S-4: device-bound material unusable after removal, not revived by a new passcode | ☐ | Matches design. F-22 stays Verified; F-23 → Verified for app SE keys |
| S-3/S-4: anything still usable | ☐ | Not relied upon; design unchanged; record as a fact |
| S-5 and K6: R1 YES with 0 Security calls; R2 RECREATED with a new fingerprint | ☐ | R-2/R-3 feasible without device material. The product always re-enrols and never expects the original key |
| S-7 / S-8: files restored and readable; no device-bound material usable | ☐ | R-3 stays. F-24b → Verified (per backup type) |
| S-7 / S-8: files missing or unreadable | ☐ | R-3 falls back to R-4; re-assess OQ-06. F-24b → Refuted |
| S-7 / S-8: any SE key or Keychain item usable on another device | ☐ | Contradicts F-22/F-23. **Stop:** review ADR-008 |
| S-7 / S-8 Inconclusive (dev install) | ☐ | Not a recovery result. Repeat with TestFlight |
| S-1/S-9 locked probe Inconclusive | ☐ | Not a result. Repeat; no conclusion about file protection |
| K6: any generation not REMOVED | ☐ | The K6 result is invalid; investigate before using R1 from that run |
| S-10: everything failed safely | ☐ | The recovery-integrity model holds; N1–N7 (with the diagnostics) become automated tests in the crypto package |
| S-10: any check recovered, failed at the wrong stage, changed the wallet or device material, or made Security calls | ☐ | **Stop:** fix before any production work |

## 7. Documentation updates

| File | Section | Change | Done |
|---|---|---|---|
| docs/ARCHITECTURE.md | §25 F-22, F-23, F-24 | Status + evidence | ☐ |
| docs/SECURITY.md | §5, §6.4, §6.5, §14 | Only if an outcome requires it (incl. D1 result) | ☐ |
| docs/spikes/SPIKE-01-passcode-removal.md | Status, Results | Link this file | ☐ |
| docs/TEST_PLAN.md | 5.3, 5.4 | Only if an outcome requires it | ☐ |

## 8. Attached logs

Exported logs, one per device per case group, named `S-<n>-<device>-<date>.txt`.
