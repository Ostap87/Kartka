# PasscodeProbe: SPIKE-01 test app (revision 3.2)

A throwaway iPhone app that checks the platform assumptions behind ADR-008 (the Card Wallet recovery model) on real devices.
- Protocol and decision mapping: [`docs/spikes/SPIKE-01-passcode-removal.md`](../../docs/spikes/SPIKE-01-passcode-removal.md).
- Record results in [`RESULTS_TEMPLATE.md`](RESULTS_TEMPLATE.md).
- Changes since revision 2: [`../REVISION-3-CHANGE-LIST.md`](../REVISION-3-CHANGE-LIST.md) §6 (revision 3) and §7 (revision 3.1: NIST-only AES-GCM vectors with full provenance, K6 deletion proof, locked-probe result rules) and §8 (revision 3.2: fail-closed launch gate, CI compile check).

> **Status: compiles and passes its launch self-tests in the iOS Simulator; not yet run on a device.**
> - A GitHub Actions macOS runner builds this folder with Xcode 26 for the device SDK (unsigned) and the Simulator on every change, launches it in the Simulator and collects the app log (`.github/workflows/passcodeprobe-build.yml`; results on the `ci-logs` branch).
> - Revision 3.1 built with no errors or Swift warnings, and all 28 known-answer tests passed in the Simulator. See the change list §8 for the revision 3.2 result.
> - **This is not device evidence.** The Simulator has no Secure Enclave. No SPIKE-01 case (S-1…S-10, K6) has a result; those need two physical iPhones and `docs/spikes/SPIKE-01-MAC-VALIDATION.md`.

## Approval status (owner, 2026-11-07)

| Item | Decision |
|---|---|
| SPIKE-01 architecture | Approved |
| Revision 3 change list | Approved, D1 option (a) |
| Revision 3 deviations | 1 rejected (corrected in 3.1); 2 approved; 3 conditionally approved (rules added in 3.1) |
| Mac compilation | Pending |
| Physical-device testing | Pending (after compilation and review) |
| Recovery architecture (ADR-008) | Approved, subject to platform validation |
| Production crypto implementation | **Not approved** |

## Isolation boundaries

- Standalone SwiftUI app. Bundle ID `dev.spike.passcodeprobe`, unrelated to Card Wallet. No Card Wallet code and no third-party code.
- **Test data only:** a random 256-bit test root key and its **24-word BIP-39 test phrase**, a random data key, one encrypted record, one 4 KiB encrypted file, and random bytes in the D1 control databases.
- **Same protection as the product, never weakened:**
  - The wallet database and its WAL, SHM and journal files, the rollback-mode database, the encrypted file and the staging copies use `NSFileProtectionComplete`: the SQLite open flag first, then set explicitly.
  - Secure Enclave key: `WhenPasscodeSetThisDeviceOnly` + `[.privateKeyUsage, .userPresence]`.
  - Device wrap: an ECIES ciphertext in a `WhenPasscodeSetThisDeviceOnly` Keychain item. No other copy of the key or phrase exists.
- **D1 measurement control (owner-approved):** two databases containing only random bytes, in a sibling folder `PasscodeProbeControl/` created **without** an explicit protection attribute. They are opened with the same SQLite protection flag and never given an explicit protection class. Their `-wal`/`-shm`/`-journal` classes show what the SQLite flag alone does. No wallet data is ever stored there.
- **What the log contains:** result codes, OSStatus/NSError codes, SHA-256 fingerprints and non-secret IDs. It never contains key bytes, phrase words or plaintext; for a mistyped word only its position is logged. The first 200 lines are always kept.

## Requirements

| Item | Requirement | Record the exact value |
|---|---|---|
| Mac | macOS supported by the Xcode below | macOS version + build |
| Xcode | **26.0 or later** (iOS 26 SDK, ARCHITECTURE F-01) | Xcode version + build |
| Deployment target | iOS 18.0 | — |
| iPhone A | Ideally an A12 device (XS / XR) on **iOS 18.x** | Model, model identifier (LAUNCH line), iOS version + build |
| iPhone B | A recent iPhone on **iOS 26 or 27** | Same |
| Apple ID | A free personal team works for everything except possibly S-7/S-8 (profiles expire after 7 days) | Team type |
| Data | **Both phones must hold no data you need** | — |
| Simulator | **Not valid** (no Secure Enclave) | — |

## Build

1. Unzip `PasscodeProbe-rev3.2.zip`.
   - Verify the ZIP: `shasum -a 256 PasscodeProbe-rev3.2.zip` must equal the value in `PasscodeProbe-rev3.2.zip.sha256`.
   - Verify the files: run `shasum -a 256 -c PasscodeProbe-rev3.2.SHA256SUMS` inside the folder.
2. Open `PasscodeProbe.xcodeproj` → target **PasscodeProbe** → *Signing & Capabilities* → choose your **Team**. If the bundle ID is taken, use another one without "cardwallet" and record it.
3. On each iPhone, turn on *Settings → Privacy & Security → Developer Mode*. Then choose the iPhone as the destination and press **Run**.
4. **If the build fails:**
   - Fix only compile errors.
   - **Never** change protection classes, access-control flags, algorithms, HKDF labels, `SpikeVectors.swift` (generated) or `bip39-english.txt`.
   - Record every change under "Build fixes".
5. **Launch gate.** The log must show every `KAT … | pass` line and `KAT summary | ALL PASS`. The summary must say 28 tests passed; a missing or extra test counts as a failure. If any KAT fails, nothing else runs: the launch probe is skipped (`LAUNCH PROBE | skipped`), every button is disabled, and the model code refuses every probe and experiment. Record the failing lines and **stop**: the Swift implementation is not trustworthy.

## App controls

| Button | Does | Log codes |
|---|---|---|
| Setup | Requires a passcode, and refuses if device material from an earlier run is still returned. Creates the test wallet (scheme 1, WAL), the rollback-mode database, the D1 control databases and SE key generation 1 (origin: setup). Logs file protection before and after the explicit set. Shows the **24-word test phrase once**. If anything fails, everything Setup created is removed and the cleanup is verified | `SETUP`, `B`, `P7` |
| Quick probe | No prompt. Reports:<br>• P1-P2 status;<br>• for each generation: C1 item returned?, C2 data accessible?, C3 key references (how many; SAME / DIFFERENT / ERROR);<br>• C5 can a new key be generated?;<br>• B for each folder and file (system files in tmp/Caches marked "record only");<br>• then P7 (read-only) | as listed |
| Full probe | Asks for Face ID or the passcode, and still tests the keys if that fails. For each generation, off the main thread, C4 reports: references found, the **key's own round trip** (encrypt/decrypt 32 random bytes), the wrap decrypt, and the wallet check | `C4` |
| Recover with test phrase… | R1: opens the wallet from the phrase alone, logging the Security-framework call count during recovery (must be 0). R2: only if R1 succeeded and a passcode exists, enrols a **RECREATED** key | `R1`, `R2` |
| K6 (DESTRUCTIVE)… | After a confirmation dialog, for each generation: logs what is returned, deletes the SE key and the wrap item (with status), and checks that neither is returned any more. Then a sweep, then R1 (call count must be 0). The manifest is kept on purpose, so deletion is proven at the Keychain/SE layer, not in the app. The original key cannot be used again; use Recover afterwards to enrol a **new** key | `K6` |
| S-10 negative recovery tests… | Takes baselines first (file fingerprints, device-material counts, call count). Then a positive control and N1–N7, including the AES-GCM diagnostics for N1/N2 | `S-10` |
| Arm locked probe | Waits for iOS's protected-data-will-become-unavailable notification, then probes 15 s later. Logs the lock-notification time, execution time, elapsed seconds, app state and protected-data status. See the result rules below | `P9`, `B`, `P7` |
| Export log / Clear log / Reset everything | Reset logs each delete's status and verifies that nothing remains | `RESET` |

**Phrase entry:** paste, copy and cut are disabled, and so are autocorrect, spelling, smart punctuation and inline prediction. The text is cleared on submit, on cancel and when the app leaves the foreground. Phrase screens are covered in the app switcher and while the screen is captured. Limitation: Swift and UIKit text storage can't be guaranteed to be wiped from memory.

## Test procedure

Run on **each** phone unless stated, and **export the log after every case**. A result that differs from the expectation is a finding to record.

| Case | Steps | Expected |
|---|---|---|
| **Launch** | Fresh install, open | All `KAT … pass`, `KAT summary ALL PASS` |
| **S-1 Baseline** | Setup (write the 24 words) → Quick probe → Full probe → Arm locked probe → lock → wait 60 s → unlock | C1 RETURNED `accessible=akpu`; C2 YES; C3 SAME, 1 key; C4 setup generation YES (round trip ok, wrap ok, wallet recovered); C5 YES. B: wallet files `NSFileProtectionComplete` after the explicit set; record the "before explicit" and **D1 control** classes as observed. P9: ≥ 10 s after the lock notification, wallet files `UNREADABLE`, `protectedDataAvailable=false` |
| **S-2 Database after passcode removal** | Turn the passcode off (turn off Stolen Device Protection first if required) → force-quit → open → Quick probe | **Unknown (F-24a).** Record every B line and P7 |
| **S-3 Keychain after passcode removal** | Same run: C1, C2 | F-22: not accessible. Record C1 and C2 **separately**; "NOT RETURNED" is not proof of deletion |
| **S-4 SE key after removal, then a new passcode** | Same run: C3, C5, then Full probe (authentication will fail; C4 still runs). Set a **new** passcode → force-quit → open → Quick probe → Full probe | C4 setup generation: round trip NO before **and** after the new passcode. C5 NO without a passcode, YES after |
| **S-5 Recovery without the original device key** | With the new passcode: Recover → force-quit → open → Quick probe → Full probe | If S-2 was readable: R1 YES with 0 Security calls; R2 creates a RECREATED key whose fingerprint differs from the original; after relaunch C4 RECREATED YES and original NO. If S-2 was unreadable: R1 NO at `database-open`/`record-read`/`file-read`, and R2 NOT ATTEMPTED |
| **K6 Keychain independence (destructive)** | After S-5 (or S-1): K6 → confirm → enter the phrase | Per generation: `K6 after … REMOVED (neither returned)`; device material returned = none; K6 R1 YES with 0 Security calls |
| **S-6 Face ID enrolment change** | Reset → Setup → *Reset Face ID*, enrol again → Full probe | C4 setup generation YES |
| **S-7 Encrypted backup → another phone** | A: Reset → Setup (write the new phrase) → Quick probe → back up A (Finder, *Encrypt local backup* on; separately iCloud). B: erase → restore → reinstall the app (caveat) → open → Quick probe → Full probe → Recover → Full probe | C1–C4: no usable device-bound material on B. B lines: **unknown (F-24b)**. R1 YES only if the files are restored and readable |
| **S-8 Same phone, erase and restore** | A: Erase All Content and Settings → restore from the S-7 Finder backup → reinstall → same probes as S-7 | As S-7. Record separately |
| **S-9 Locked during probe** | Arm locked probe → lock → wait 60 s → unlock | As S-1's P9, no crash. Apply the locked-probe result rules |
| **S-10 Negative recovery integrity** | After S-1 or S-5: S-10 → correct phrase → Run | See below |

### S-10 expected results

| Check | Must fail at |
|---|---|
| Positive control (correct phrase) | — must be `recovered` |
| N1 valid but incorrect phrase (normal path) | `root-id` |
| N1 diagnostic: wrong key at the AES-GCM layer | `dek-unwrap-authentication` (CryptoKit `authenticationFailure`) |
| N2 control (other wallet, its own phrase) | — must be `recovered` |
| N2 phrase of another wallet (normal path) | `root-id` |
| N2 diagnostic: other wallet's key at the AES-GCM layer | `dek-unwrap-authentication` |
| N2b this phrase on the other wallet | `root-id` |
| N3 one byte changed in the encrypted record | `record-decrypt` |
| N4 one byte changed in the wrapped DEK | `dek-unwrap` |
| N5 unsupported recovery scheme | `scheme` (before any key derivation) |
| N6 checksum typo | `phrase` |
| N7 unknown word | `phrase` |
| Summary | `ALL FAILED SAFELY`: none recovered; wallet files unchanged; device material unchanged; Security calls = 0 |

The diagnostics are a separate function used only by S-10. The normal recovery path is unchanged.

### Locked-probe result rules (S-1, S-9)

- **Valid result:** only `P9 locked probe | EXECUTED on time` (≤ 20 s after the lock notification, app not active) counts. The B lines that follow it are the locked-state measurement.
- **Inconclusive, never Pass:**
  - `P9 background time expired | INCONCLUSIVE`;
  - `P9 locked probe | INCONCLUSIVE (executed late or after unlock)`;
  - `P9 previous run | INCONCLUSIVE` at the next launch;
  - no P9 execution line at all.
- **An Inconclusive result is not evidence that file protection failed.** Repeat the case. Don't add background-execution workarounds.

### Caveat for S-7 / S-8 (development builds)

A restore reinstalls apps from the App Store, and a development build is not there.
- **Procedure:** after the restore and before opening anything, install the same build (same bundle ID and team) from Xcode.
- **If phone A's history is missing** (the first log lines don't show A's LAUNCH/SETUP, and the B lines show the files absent), record **Inconclusive: dev-install limitation**. That is neither a successful nor a failed recovery result. Repeat with a TestFlight internal build.

## After testing

- Fill in `RESULTS-<date>.md` from the template and attach the logs.
- Update F-22…F-24 in `docs/ARCHITECTURE.md` §25 and apply the consequences in the SPIKE-01 protocol.
- Reset the app and delete it from both phones.
