# SPIKE-01: Mac build and device validation procedure (revision 3.2)

| | |
|---|---|
| Applies to | `Spikes/_packages/PasscodeProbe-rev3.2.zip`, SHA-256 `982677a94a59496785851cd1ad0e2539a0779f82c29a98f506f7937915d8d4c8` |
| Owner requirements | Added 2026-11-07, on top of the package's own README and RESULTS_TEMPLATE; clarified 2026-11-07 (trusted checksum reference, fail-closed build command, precise KAT milestone) |
| Status | **Accepted by the owner for execution**, with the clarifications in §3, §4 and §6 |
| Why a separate file | The revision 3.2 package is frozen. Its README and template can't change without creating a new revision, so these extra requirements live here. Where this file and the package README differ, **this file wins** |

## Gate status

| Gate | Status |
|---|---|
| Architecture and ADR-008 | **Accepted** |
| Revision 3.2 for Mac build | **Accepted** |
| Revision 3.2 package immutability | **Reported by the author; not yet independently verified by the owner**. Revision 3.2 replaced 3.1 on 2026-11-15 after the owner asked for a deeper review; its hash is reported by the author and matches what CI built. The tester verifies it in §3 against the trusted reference |
| Xcode compilation + `KAT summary \| ALL PASS` | **Pending: next milestone** |
| Physical-device SPIKE-01 cases (S-1…S-10, K6) | **Pending**. Blocked until the milestone above is met |
| Production cryptography | **Blocked** |

**Next milestone:** a clean Xcode build **and** `KAT summary | ALL PASS` on both iPhones. No device experiment (Setup, S-1…S-10, K6) runs before both are achieved.

## 0. What CI has already shown (pre-check, not device evidence)

A GitHub Actions macOS runner builds `Spikes/PasscodeProbe/` on every change (`.github/workflows/passcodeprobe-build.yml`) and publishes the logs to the `ci-logs` branch.

| Check (2026-11-15, macOS 26.7.2, Xcode 26.6, iOS SDK 26.5) | Revision 3.1 | Revision 3.2 |
|---|---|---|
| Source matches its SHA256SUMS on the runner | yes | yes |
| Device SDK build, unsigned (`-sdk iphoneos`) | exit 0, BUILD SUCCEEDED, no Swift warnings | same |
| Simulator build | exit 0 | exit 0 |
| Launch in the iOS 26.2 Simulator | 28 KATs pass, summary ALL PASS | same |

- **What this establishes:** the source compiles with a current Xcode, and the Swift implementations of BIP-39, HKDF and AES-GCM reproduce the published vectors.
- **What it does not establish:** anything about the Secure Enclave, the Keychain, file protection or passcode behavior. The Simulator has no Secure Enclave (the log shows C5 as NO, as expected). The milestone in §6 still requires the build and the KATs on **two physical iPhones**, with the evidence in §4.
- Read the CI logs with `git fetch origin ci-logs` and `git show origin/ci-logs:ci-out/<file>`.

## 1. Stop rules (execution boundaries)

| Condition | Action |
|---|---|
| Any `KAT … \| FAIL` line, or `KAT summary` is not `ALL PASS` | **Stop immediately.** Run no experiment. Save the full log and build log and report them |
| Compiling would require changing cryptographic logic, security attributes (protection classes, Keychain accessibility, access-control flags), `SpikeVectors.swift`, `bip39-english.txt`, HKDF labels or algorithms | **Stop.** Don't make the change. Write a revision proposal (a new revision with new checksums) |
| A compile fix is only syntactic or an API-signature adaptation that doesn't touch the items above | Allowed in the **working copy** only, recorded in §3 |
| K6 | Run only against disposable test data (a fresh PasscodeProbe Setup) on test phones |
| Device | Two **physical** iPhones. The Simulator can't establish Secure Enclave lifecycle behavior; no Simulator result counts |
| A Keychain item or key is "not returned" | Never interpret this as proof of secure deletion. Record it as "not returned" |
| An iOS operation is unavailable, didn't run, or ran too late | Record **INCONCLUSIVE** or **NOT RUN**. Never PASS |

## 2. Record the environment (before building)

Create `Spikes/evidence/rev3.2/<YYYY-MM-DD>/environment.md` with:

| Item | Value |
|---|---|
| Mac model (Apple menu → About This Mac) and chip | |
| macOS version and build (`sw_vers`) | |
| Xcode version and build (`xcodebuild -version`) | |
| iOS SDK used (`xcodebuild -showsdks`) | |
| iPhone A: marketing model, model identifier (from the app's LAUNCH line), iOS version **and build** (Settings → General → About) | |
| iPhone B: same | |
| Signing: team type (personal / paid individual / organization), Team ID, bundle ID actually used, automatic or manual signing | |
| Build configuration (Debug or Release) and destination | |
| Swift language mode (expected: Swift 5, from the project) | |
| Tester name, date, time zone | |

## 3. Preserve the baseline; build from a working copy

```
Spikes/evidence/rev3.2/<date>/
  baseline/              <- unzip PasscodeProbe-rev3.2.zip here; NEVER edit
  working/               <- a copy of baseline/; build from here; fixes go here
  build/                 <- Xcode build logs
  logs/                  <- exported app logs
  environment.md
  build-fixes.diff       <- diff of working/ against baseline/ (empty if no fixes)
  RESULTS-<date>.md      <- copied from the package's RESULTS_TEMPLATE.md
```

1. **Verify the ZIP against the trusted reference before unzipping.** The trusted reference is the hash in this document, as recorded in the repository's git history, **not** the `.sha256` file shipped next to the ZIP: if both files had been altered, they could still agree.

   ```
   shasum -a 256 PasscodeProbe-rev3.2.zip
   ```

   The output must be exactly `982677a94a59496785851cd1ad0e2539a0779f82c29a98f506f7937915d8d4c8`. Record the full output in `environment.md`. If it differs, **stop** (FAIL: package integrity).
2. Unzip into `baseline/`, then run `shasum -a 256 -c PasscodeProbe-rev3.2.SHA256SUMS` inside `baseline/PasscodeProbe/`. Every file must report OK. The per-file list is trusted only because it came from the ZIP verified in step 1.
   - **Then make the archive and the baseline read-only for the whole run:** `chmod a-w PasscodeProbe-rev3.2.zip` and `chmod -R a-w baseline`. Record both commands in `environment.md`.
3. Copy to the working copy: `cp -R baseline/PasscodeProbe working/`.
4. Build from `working/` only.
5. After building, record every change: `diff -ru baseline/PasscodeProbe working/PasscodeProbe > build-fixes.diff`. For each change, also note in `RESULTS-<date>.md` ("Build fixes") the file, line, reason and the exact compiler error it fixed.
6. Re-check that `baseline/` is unchanged: `shasum -a 256 -c PasscodeProbe-rev3.2.SHA256SUMS` again.

## 4. Capture evidence (complete logs, not summaries)

| Evidence | How | File |
|---|---|---|
| Full Xcode build log **and exit status** | Command line, from `working/PasscodeProbe/`, using the fail-closed block below this table. If you build in the Xcode app instead: Report navigator → the build → *Export…* (the full log, all messages, not a filtered view), and record Xcode's "Build Succeeded" or "Build Failed" together with the error and warning counts | `build/xcodebuild-<timestamp>.log`, `build/xcodebuild-<timestamp>.exit` |
| Warnings | Kept in the full log. Additionally list the warning count and every warning in security-relevant files (Spike*.swift, ProbeModel.swift) | `build/warnings.txt` |
| Install/run | Xcode Run on each phone; note the time | `RESULTS-<date>.md` |
| App log | In the app: *Export log* → AirDrop to the Mac, **after every case**. Each line has an ISO-8601 timestamp and a step code (KAT, P1-P2, B, P7, C1–C5, R1, R2, K6, P9, S-10) that serves as the test identifier | `logs/<case>-<device>-<timestamp>.txt`, e.g. `logs/KAT-A-20261108T101500.txt` |
| Screenshots | Optional, supporting only. Never a substitute for the exported log | `logs/screens/` |

**Fail-closed build command.** A failed `xcodebuild` must never look successful just because `tee` succeeded:

```
set -o pipefail
TS=$(date -u +%Y%m%dT%H%M%SZ)
xcodebuild -project PasscodeProbe.xcodeproj -target PasscodeProbe -configuration Debug \
  -sdk iphoneos DEVELOPMENT_TEAM=<TEAMID> -allowProvisioningUpdates build \
  2>&1 | tee "../../build/xcodebuild-$TS.log"
STATUS=$?
echo "$STATUS" > "../../build/xcodebuild-$TS.exit"
echo "xcodebuild exit status: $STATUS"
```

- `set -o pipefail` works in both zsh (the macOS default) and bash. With it, `$?` is xcodebuild's status, not tee's.
- **The build counts as clean only if** the exit status is `0` **and** the log ends with `** BUILD SUCCEEDED **`.
- Any other status is a FAIL, recorded with the status value.
- Warnings don't block, but each one in a security-relevant file is reported (`build/warnings.txt`).

The first milestone's evidence is `build/xcodebuild-*.log` and `build/xcodebuild-*.exit`, plus `logs/KAT-A-*.txt` and `logs/KAT-B-*.txt`, both showing every `KAT … | pass` line and `KAT summary | ALL PASS`.

## 5. Result categories

Every case, and every row in the results tables, gets exactly one of these:

| Category | Meaning | Maps to the package template's verdicts |
|---|---|---|
| **PASS** | The observed log matches the documented expectation | Confirmed |
| **FAIL** | The observed log contradicts the expectation, **or** a stop rule was triggered | Refuted |
| **OBSERVED** | No prior expectation existed (F-24a/b); the observation is recorded as the result | Observed |
| **INCONCLUSIVE** | The case ran but couldn't produce a valid measurement: locked probe not executed on time, development-build restore lost the app data, an iOS operation was unavailable | Inconclusive |
| **NOT RUN** | The case was not attempted (blocked by a stop rule or not reached) | Not run |

- INCONCLUSIVE and NOT RUN are never counted as PASS.
- An unavailable iOS operation is never a PASS.
- A FAIL caused by a stop rule says which rule.

## 6. Order of execution

1. §2 environment → §3 baseline/working copy → build (§4).
2. Launch on **iPhone A**: check the `BIP39` line and every `KAT` line → export the log.
3. Launch on **iPhone B**: same.
4. **Milestone check: every item below must hold.** If any doesn't, stop (§1) and report.

   | # | Criterion | Evidence |
   |---|---|---|
   | M1 | Clean build: exit status `0` and `** BUILD SUCCEEDED **`; build configuration and destination recorded | `build/*.log`, `build/*.exit`, `environment.md` |
   | M2 | **All 28 expected KATs executed** on each phone, none skipped or silently bypassed. Expected lines, each exactly once per launch:<br>• "KAT BIP-39 vector 1/8" … "8/8" (8);<br>• "KAT BIP-39 NFKD (full-width word, no-break spaces)" (1);<br>• "KAT HKDF RFC 5869 A.1", "A.2", "A.3" (3);<br>• "KAT AES-GCM NIST CAVP … Count = 0", G1–G6 (6);<br>• "KAT AES-GCM negative control (unmodified opens)" (1);<br>• "KAT AES-GCM rejects" modified ciphertext, modified tag, modified nonce, modified AAD, wrong key (5);<br>• "KAT Spike" root-id derivation, dek-kek derivation, DEK AAD layout, DEK wrap (fixed nonce) (4) | `logs/KAT-A-*.txt`, `logs/KAT-B-*.txt`. Count the lines; a missing or extra line is a FAIL |
   | M3 | Each of the 28 lines reads "pass", and the summary line reads "KAT summary", "ALL PASS", "28 known-answer tests passed; experiments enabled" on **each** physical iPhone | Same logs |
   | M4 | No KAT failure and no unexplained omission; the "BIP39", "ok", "wordlist SHA-256 verified" line is present | Same logs |
   | M5 | Logs exported from **both** devices and retained unmodified | `logs/` |
   | M6 | The app does not allow experiments after a KAT failure: see the note below | Source review + launch log |

   **M6 note.** Revision 3.1 still ran the automatic launch probe after a failed KAT run. Revision 3.2 closes this in code:
   - after a failed KAT run the launch probe is skipped and the log shows `LAUNCH PROBE | skipped`;
   - `quickProbe` and `armLockedProbe` refuse in the model code, as Setup, C4, Recover, K6 and S-10 already did;
   - the gate also fails if the number of executed tests is not 28.

   If any KAT fails, the run still stops (§1), and any later line in that launch's log is not evidence.

   **A successful build and a successful KAT run are separate results. Neither of them, alone or together, is production security approval.**
5. Only after the milestone is met and **reviewed**: run S-1…S-10 and K6 as in the package README, applying §1 and §5. K6 only on disposable test data.
6. Hand over `Spikes/evidence/rev3.2/<date>/` complete: environment, baseline, working copy, `build-fixes.diff`, build logs, app logs and the filled-in results.

## 7. What the owner will review

| Evidence | Review focus |
|---|---|
| Xcode build log, `build-fixes.diff` | Compiler errors, warnings, unintended source changes |
| KAT output | Vector correctness; fail-closed behavior (experiments disabled on any failure) |
| S-1–S-4 | File protection, Keychain and Secure Enclave lifecycle |
| S-5–S-9 | Recovery, device migration, backup behavior |
| S-10 | Negative tests, tampering, authentication failures |
| F-22–F-24 | Whether the original recovery assumptions are supported by device evidence |

The review uses the evidence files themselves, not reported outcomes.
