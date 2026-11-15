# SPIKE-01 — Passcode removal, device-key loss and device-backup restore

| | |
|---|---|
| Stage | 1, **first task**. Gate for the recovery implementation |
| Status | **Revision 3.1 accepted by the owner for the Mac build (2026-11-07).** Package `Spikes/_packages/PasscodeProbe-rev3.1.zip`, SHA-256 `cc99f8aa6b7d9d201ba54d5bac19f7b0e650afeb467530c6822d8d370b5ee229`. Not yet compiled; no case has a result. **Mac and device runs follow [SPIKE-01-MAC-VALIDATION.md](SPIKE-01-MAC-VALIDATION.md)** (environment record, untouched baseline + working copy, full logs, PASS/FAIL/INCONCLUSIVE/NOT RUN, stop rules). Revisions 2 and 3 are preserved in `Spikes/_packages/`; review and changes: [`Spikes/REVISION-3-CHANGE-LIST.md`](../../Spikes/REVISION-3-CHANGE-LIST.md). Source: [`Spikes/PasscodeProbe/`](../../Spikes/PasscodeProbe/README.md) (build + procedure in its README, results in its `RESULTS_TEMPLATE.md`) |
| Decision it validates | ADR-008 (accepted 2026-11-07), SECURITY §6.4–§6.5, ARCHITECTURE F-22, F-23, F-24 |
| Output | This file's "Results" section filled in, F-22…F-24 in ARCHITECTURE §25 updated to Verified/Refuted, and SECURITY §6.5 / §14 updated if a result differs |

## Purpose

ADR-008 assumes the following platform behavior, which must be confirmed on real iPhones **before** the recovery mechanism is implemented:

1. The wallet database (`NSFileProtectionComplete`) stays readable after the user removes the device passcode.
2. `WhenPasscodeSetThisDeviceOnly` Keychain items and the Secure Enclave key become unusable at that point.
3. After an encrypted iPhone backup is restored to another device, the database is present and readable, and no usable Keychain item or Secure Enclave key exists.

Approval of ADR-008 does not cover implementing the full recovery mechanism or skipping security tests before these results exist.

## Scope rules

- **Throwaway spike app** "PasscodeProbe" in its own folder (`Spikes/PasscodeProbe/`), bundle ID `dev.spike.passcodeprobe`, unrelated to Card Wallet. It contains no Card Wallet code, has no dependencies, and is deleted or archived after the results are recorded.
- **No real data.** It writes a fixed 4 KiB test blob, a 32-byte random test key and a small SQLite file in WAL mode, all marked as test data. The test root key stands in for the recovery phrase; it is stored only as an ECIES ciphertext under the Secure Enclave key, never in plaintext and never through any fallback.
- **Recreated ≠ recovered.** Every Secure Enclave key generation is identified by its public-key fingerprint, so the log distinguishes "the original key is still usable" from "a new key was created".
- **No weakening.** The spike uses exactly the protection classes the product will use: `NSFileProtectionComplete` for the files, and `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly` with `[.privateKeyUsage, .userPresence]` for the Secure Enclave key. It must not try other classes to "make it work".
- **Logging:** only result codes, error codes and timestamps go to an on-screen log and an exportable text file. No key bytes are ever logged.
- **Requires:** a Mac with the current Xcode, two physical iPhones (ideally one A12 such as an XS or XR, one recent), and an Apple ID for signing. Neither phone may hold personal data the tester can't afford to lose: the tests erase and restore devices.

## What the spike app does (revision 3.1)

The full controls and step-by-step procedure are in [`Spikes/PasscodeProbe/README.md`](../../Spikes/PasscodeProbe/README.md). In summary:

| Area | How it is tested |
|---|---|
| **Real key hierarchy** | Setup creates a random 256-bit test WRK and shows its real **24-word BIP-39 phrase** once. The official wordlist is verified by SHA-256. Input is NFKD-normalized. The test wallet is built as in ADR-008: WRK → HKDF(salt = walletID) → KEK → AES-GCM-wrapped random DEK → encrypted record + encrypted file, with `recovery_scheme = 1` stored in the database. Recovery takes the 24 words and never touches the Secure Enclave or Keychain |
| **Launch known-answer tests (gate)** | All 8 official BIP-39 256-bit vectors + an NFKD case; HKDF RFC 5869 A.1–A.3; AES-256-GCM: six NIST CAVP entries from `gcmEncryptExtIV256.rsp`, each identified by section and `Count = 0`, compared byte-for-byte with the NIST file text and reproduced by Node.js (full provenance: `Spikes/REVISION-3-CHANGE-LIST.md` §7.1); AES-GCM must reject modified ciphertext, tag, nonce, AAD and a wrong key; the spike's own derivations and AAD layout. Any failure disables every experiment |
| **File protection (every file)** | Main DB, `-wal`, `-shm` (persistent WAL), `-journal`, a second DB in rollback-journal mode and its `-journal`, the encrypted file, S-10 staging copies, and every file in `tmp/` and `Caches/`. Missing expected files are reported. Protection is logged before and after the explicit `NSFileProtectionComplete` set, so the SQLite open flag's own effect is visible. **D1 control (owner-approved):** two databases with random bytes only, in a sibling folder without an explicit protection attribute, opened with the same SQLite flag and never set explicitly. Their auxiliary files show what the flag alone does. Probes of the wallet are read-only (P7) and run after the file scan |
| **Keychain and Secure Enclave (separately)** | C1 item returned? · C2 item data accessible? · C3 SE key references (count; SAME / DIFFERENT / ERROR / not returned) · C4 per generation: the key's own encrypt/decrypt round trip, separately from the wrap decrypt (runs even when authentication fails) · C5 can a new SE key be generated? Labels come from each generation's recorded origin (setup / recreated), never from its number "Not returned" is never reported as "deleted" |
| **Recovery vs recreation** | R1 wallet recoverable from the phrase without any device key · R2 new device key generated, always labelled **RECREATED, not the original**, with fingerprints of both |
| **Keychain independence (K6, destructive)** | Every Security-framework call is counted; R1 and S-10 must make none. K6 is a separate, confirmed, destructive test. For each generation it records what is returned, the delete status of the SE key and of the wrap item, and that neither is returned afterwards. The manifest is kept, so deletion is proven at the Keychain/SE layer. Then it recovers from the phrase |
| **Locked probe (S-1/S-9)** | Starts at iOS's protected-data-will-become-unavailable notification and probes 15 s later (Apple discards the Complete key about 10 s after lock; the ~30 s background allowance limits the wait); the lock-notification time, execution time, elapsed seconds and app state are logged. Only "EXECUTED on time" (≤ 20 s, app not active) is a valid measurement. Background expiry, late execution, execution after unlock, or no recorded execution is **Inconclusive**: never a pass, and never evidence that protection failed. No background-execution workaround is used |
| **Negative integrity (S-10)** | N1–N7 on temporary copies with positive controls. N1/N2 additionally run a **diagnostic** wrong-key unwrap that must fail AES-GCM authentication (the normal recovery path is unchanged). Baselines (file fingerprints, device-material counts, Security call count) are taken before anything opens the wallet |

## Test cases

| # | Case | Record |
|---|---|---|
| Launch | **Known-answer tests** | Every KAT line; `KAT summary ALL PASS` is required before any case runs |
| S-1 | Baseline | C1–C5, B per file (before/after explicit protection), P9 while locked |
| S-2 | **Database readability after passcode removal** | B for every database file and the encrypted file; P7 |
| S-3 | **Keychain after passcode removal** | C1 and C2 separately, with OSStatus |
| S-4 | **Secure Enclave key after removal, then a new passcode** | C3, C4, C5 before and after setting a new passcode |
| S-5 | **Recovery without the original device key** | R1, R2, then C4 for gen1 and gen2 after relaunch |
| K6 | **Recovery with all device-bound material deleted** | Device material returned after delete; R1 result; Security calls during recovery (must be 0) |
| S-6 | Face ID enrolment change | C4 gen1 |
| S-7 | **Encrypted iPhone backup restored to another device** | Separate records per backup type (Finder encrypted, iCloud); C1–C5, B, R1/R2 |
| S-8 | **Same device: erase and restore** (separate from S-7) | Same as S-7 |
| S-9 | Device locked during probe | P9, B: unreadable, no crash |
| S-10 | **Negative recovery integrity** | N1 valid but incorrect phrase · N2/N2b phrase of another wallet · N3 one byte of the encrypted record · N4 one byte of a wrapped DEK · N5 unsupported recovery scheme · N6 checksum typo · N7 unknown word. Each must fail at its expected stage; nothing reported as recovered; wallet files unchanged; no device key created |

**Recording rules:**
- An inconclusive development-build restore (S-7/S-8) is recorded as **Inconclusive**, never as a successful or failed recovery test.
- An inaccessible or "not returned" Keychain item is not evidence of deletion.
- A recreated key is never a recovered original key.

## Pass / fail and consequences

| Result | Consequence |
|---|---|
| S-2 readable (all database files) | R-2 stays as specified (phrase opens the local database on the original device) |
| **S-2 not readable** | Document the fallback: **recovery on the original device requires a `.cwbackup` and the recovery phrase.** Update SECURITY §6.5 R-2, §14 item 5, the onboarding copy and TEST_PLAN 5.3. Backup reminders become higher priority (RISK-05). **Do not weaken file protection** |
| Any launch KAT fails | Stop. No device result is usable until the Swift implementation passes |
| D1 control auxiliary files Complete with the SQLite flag alone | The flag is sufficient; the product still sets protection explicitly (defense in depth) |
| D1 control auxiliary file not Complete, or staging copies not Complete before the explicit set | The product must set protection explicitly on that file type and its directory, and test it |
| S-3 or S-4 shows a Keychain item or SE key still usable after passcode removal | Not relied upon. Design unchanged (it already treats them as lost). Record it as a fact only |
| S-7/S-8 database restored and readable | R-3 stays as specified |
| S-7/S-8 database missing or unreadable | R-3 falls back to R-4 (`.cwbackup` + phrase). Re-assess OQ-06 (including the database in device backups) |
| Any SE key or Keychain item usable after a restore to another device | Contradicts F-22/F-23. Stop and review ADR-008 before implementation |
| S-10 all fail safely, wallet unchanged | Recovery-integrity model holds. N1–N7 become automated tests in the crypto package (TEST_PLAN §2) |
| S-10 anything recovered, wrong stage, or wallet changed | Stop. Fix before any production work |

## Approval status (2026-11-07)

| Item | Decision |
|---|---|
| SPIKE-01 architecture | Approved |
| Source generation | Approved (revision 3 change list, D1 option a; revision 3 deviations 2 and 3 approved, 1 corrected in revision 3.1) |
| Mac compilation + "KAT summary: ALL PASS" on both iPhones | **Pending: next milestone** (revision 3.1 accepted for build 2026-11-07) |
| Physical-device testing | **Pending**. Blocked until the milestone is met and reviewed |
| Recovery architecture | Approved, subject to platform validation |
| Production crypto implementation | **Not approved** |

## Results

_To be filled in by the tester in `Spikes/PasscodeProbe/RESULTS-<date>.md` (from its `RESULTS_TEMPLATE.md`). Then link it here._
