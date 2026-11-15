# PasscodeProbe: revision 2 review and revision 3 change list

| | |
|---|---|
| Baseline reviewed | Revision 2, frozen. ZIP SHA-256 `34769b322a8da245bcc7621d29423cffc1435215c88e8017d02e28cbbd0c4fdf`; the folder still matches `PasscodeProbe-rev2.SHA256SUMS` |
| Review method | An independent read-only review by a separate reviewer that had not seen the author's notes on the code (only the six known gaps), plus author spot checks of the findings against the source. **Static review only**: nothing has been compiled or run |
| Readable source | `_packages/PasscodeProbe-rev2-source.md` (all source inline, with line numbers and per-file SHA-256) |
| Status | **Approved by owner 2026-11-07 with D1 option (a). Implemented in revision 3** (§6), **corrected in revision 3.1** (§7). **Revision 3.1 accepted for the Mac build on 2026-11-07** (ZIP SHA-256 `cc99f8aa…5ee229`). Uncompiled and untested |

## 1. Review result

- **Critical findings:** none, and no definite compile errors.
- **High: two defects that would produce false results on a device.**
  - F1: S-1/S-9 could falsely conclude that file protection fails.
  - F2: the "SQLite flag alone" measurement is confounded.
- **Medium:** five defects that weaken or mislabel measurements (F3–F7).
- **Low:** eight smaller issues (F8–F15).
- **The six known gaps (K1–K6) are confirmed.** In addition, the four BIP-39 vectors used are all constant-byte patterns, so they can't detect byte-order bugs (F15).

Confirmed correct:
- BIP-39 packing and checksum, and the wordlist hash.
- HKDF salt, labels and lengths.
- AES-GCM usage (random 96-bit nonce, combined format, AAD binding).
- Scheme checked before any key derivation.
- Recovery opens read-only.
- SQLite constants (`0x00100000`, `SQLITE_FCNTL_PERSIST_WAL = 10`).
- Secure Enclave access-control flags and the ECIES algorithm.
- No phrase words or key bytes in logs.
- Staging cleanup.
- All project references.

## 2. Findings

| ID | Sev. | Where (rev 2) | Defect | Effect on results |
|---|---|---|---|---|
| **F1** | High | ProbeModel 426–436; README S-1/S-9 | The delayed probe runs 10 s after the tap. Apple discards the Complete class key about 10 s *after* lock, so a probe 7 s after lock still sees readable files | S-1/S-9 falsely "Refuted": protection appears not to work |
| **F2** | High | SpikeSupport 90–95; ProbeModel 119–125, 347–371 | The app directory and `Staging/` are created with Complete protection, so new files may inherit it. The "before explicit protection" reading can't isolate what the SQLite flag set | The "auxiliary file not Complete → product must set it explicitly" rule can never trigger |
| F3 | Med | SpikeWallet 136–156 | Database or file **read** errors are reported as `record-decrypt` / `file-decrypt` | An unreadable or missing file after restore looks like tampering |
| F4 | Med | ProbeModel 232 | P7 opens the wallet under test **read-write** at every launch: a checkpoint can happen, and missing `-wal`/`-shm` get recreated | R1 in S-5/S-7/S-8 tests a copy the app already changed; later file readings describe recreated files |
| F5 | Med | ProbeModel 249–267 | C4 never tests the SE private key itself: without a passcode no C4 line is written at all, and with the wrap item missing it says `UNKNOWN` | S-4's key question (is the original SE key usable?) is never answered |
| F6 | Med | ProbeModel 113–161; SpikeKeychain 18–58, 92–101, 131–144 | A failed Setup leaves an SE key and a Keychain item behind. A retry makes a duplicate key under the same tag; lookup returns an arbitrary one; `RESET` logs `ok` without checking delete status | A baseline after an incomplete reset looks like key loss |
| F7 | Med | ProbeModel 302–314, 179, 258 | Without a manifest, the recreated key becomes "gen1 (original)" | Breaks the rule that a recreated key is not a recovered one |
| F8 | Low | SpikeWallet 178–186 | A stale staging `-wal` can survive between N3/N4/N5 copies | Earlier tampering can leak into later checks |
| F9 | Low | ProbeModel 328–336, 411 | The fingerprint is taken after the positive control; "no device key created" is true by construction | The S-10 safety summary is weaker than stated |
| F10 | Low | ContentView 113–141, 155 | No app-switcher or screen-capture cover for the phrase sheet; plain `TextField` for phrase entry | A test phrase can reach a snapshot image on disk |
| F11 | Low (uncertain) | ProbeModel 38–42, 93 | Launch probe runs in the `App` `@State` initializer and touches `UIApplication.shared` | Possible launch crash |
| F12 | Low | README; SpikeSupport 114–132, 198 | S-1 expects every tmp/Caches file to be Complete (system files can't be); file scan stops at 50 silently; log capped at 2,000 lines; README path to ZIP wrong | Misleading expectations, lost history |
| F13 | Low | ProbeModel 193–195 | A fingerprint error is logged as "DIFFERENT key" | A false key-change finding |
| F14 | Low (uncertain) | ProbeModel 270 | ECIES decrypt on the main thread | UI blocks if the system prompts again |
| F15 | Low | SpikeBIP39 41–50 | The 4 chosen vectors are constant-byte patterns | Byte-order bugs undetected (folds into K1) |
| K1 | High | SpikeBIP39 | 4 of 8 official 256-bit vectors in Swift | — |
| K2 | **Critical** (owner) | SpikeCrypto | No HKDF or AES-GCM known-answer tests | — |
| K3 | High | SpikeWallet, ProbeModel S-10 | N1/N2 stop at the `root_id` check; AES-GCM authentication with a wrong key is never exercised | — |
| K4 | High | ContentView, BIP39 | The phrase passes through Swift `String`, which can't be reliably zeroed | — |
| K5 | Medium | SpikeBIP39 | No NFKD normalization | — |
| K6 | Medium | SpikeWallet | No runtime proof that recovery doesn't touch Keychain/SE | — |

## 3. Revision 3 changes (proposed)

Rules for all changes:
- No protection class, access-control flag, algorithm or HKDF label is weakened or changed, except where D1 below asks the owner to decide.
- Revision 2 stays frozen in `_packages/`.

### A. Known-answer tests (K1, K2, F15, owner's extra AES-GCM/HKDF requirement)

A new `SpikeSelfTests.swift` runs at launch, logs `KAT | pass/fail` per vector, and **disables all tests if any fails**. It covers:
1. **BIP-39:** all **8** official 256-bit English vectors from `trezor/python-mnemonic` `vectors.json`, both directions.
2. **HKDF-SHA256:** RFC 5869 test cases 1–3 (SHA-256), taken from the RFC text and cross-checked with Node.js `crypto.hkdfSync`. Plus vectors for the spike's own derivations (`passcodeprobe/root-id`, `passcodeprobe/dek-kek`) generated independently in Node.js from fixed inputs. Exact bytes are checked: salt, info, output length.
3. **AES-256-GCM:** published 256-bit-key vectors (McGrew–Viega GCM test cases 13–16; the exact source is cited in the file) and cross-checked with Node.js. Plus negative cases that must each fail authentication:
   - ciphertext modified;
   - tag modified;
   - nonce modified;
   - AAD modified;
   - wrong key.

### B. Recovery chain and S-10 (K3, K6, F3, F8, F9)

4. **Separate read and decrypt stages:** `record-read`, `file-read`, `record-decrypt`, `file-decrypt`. "Authentication failed" is reported only for AES-GCM `open` errors (F3).
5. **Diagnostic authentication test for N1/N2 (K3):** a separate function, `diagnosticUnwrapIgnoringRootID`, used **only in S-10**, attempts the DEK unwrap with the wrong key and must fail AES-GCM authentication. The normal recovery path is unchanged and still rejects at `root_id`. N1 and N2 each report both results.
6. **Runtime proof of Keychain/SE independence (K6):**
   - Every Security-framework call goes through one counter in `SpikeKeychain`. R1 and S-10 log the counter before and after; it must be unchanged.
   - S-5 also runs R1 once more after the gen1 Keychain item and key have been deleted.
7. **Fresh staging (F8):** delete the staging database, `-wal`, `-shm` and `-journal` before every copy.
8. **Stronger S-10 summary (F9):**
   - The fingerprint is taken **before** the positive control.
   - "No device key created" is checked against the Keychain (count of `PasscodeProbe.se.gen*` keys before and after), not the manifest.

### C. Measurements (F1, F2, F4, F5, F12)

9. **Locked-probe timing (F1):**
   - The probe starts when `protectedDataWillBecomeUnavailableNotification` arrives, then waits 30 s.
   - It logs the seconds between the lock notification and each read.
   - README: lock right after tapping, wait 60 s.
10. **P7 read-only (F4):** launch and manual probes open the wallet read-only, and the B scan always runs before P7.
11. **C4 tests the key itself (F5):**
    - Encrypt 32 random bytes with the generation's public key and decrypt them with the private key, independent of the wrap item.
    - Run this even when authentication fails or no passcode exists; the failure code is the measurement.
    - Log three things separately: authentication result, key test, wrap decrypt.
12. **README and scan fixes (F12):**
    - Expectations for `tmp/`/`Caches/` system files say "record only".
    - The file scan logs when it is truncated.
    - The log keeps 10,000 lines and the first 200 lines of history are never dropped.
    - The ZIP path is corrected.
13. **SQLite-flag control (F2): see decision D1.**

### D. State and labelling (F6, F7, F13, F11, F14)

14. **Transactional Setup (F6):**
    - Any error triggers cleanup of what was created.
    - Delete-before-add for keys and items.
    - Lookups use `kSecMatchLimitAll` and log the number found; more than 1 is flagged.
    - `RESET` logs each delete's `OSStatus` and then verifies nothing remains.
15. **Origin label (F7):** `Generation` gets an `origin` field (`setup` or `recreated`). Labels use it, never the generation number. A rebuilt manifest marks the original as "unknown".
16. **Fingerprint error (F13):** a fingerprint error is logged as `ERROR`, never as `DIFFERENT`.
17. **Launch timing (F11):** the launch probe runs from `.task` on the first scene, not in an initializer.
18. **Main thread (F14):** ECIES encrypt/decrypt runs off the main actor, with results posted back.

### E. Phrase handling (K4, K5, F10)

19. **NFKD normalization (K5):** apply NFKD (`decomposedStringWithCompatibilityMapping`) to the input before lowercasing and splitting, as BIP-39 specifies. A self-test covers a case where normalization changes the input, for example full-width letters or a no-break space between words.
20. **Lifetime and capture (K4, F10):**
    - The entry field is cleared on submit, cancel and backgrounding, with no autocorrect, no spelling suggestions and no smart punctuation.
    - Paste is disabled (no pasteboard use).
    - The reveal and entry sheets are covered when `scenePhase != .active` and when the screen is captured.
    - Decoded bytes are zeroed after use.
    - **Documented limitation:** Swift `String` can't be guaranteed to be wiped. The spike minimizes lifetime but does not claim zeroization.

### F. Packaging

21. **Release steps:**
    - Bump to revision 3.
    - Update README, RESULTS_TEMPLATE (new KAT section, key-test column, origin column, D1 rows) and the SPIKE-01 protocol.
    - Produce `PasscodeProbe-rev3.zip`, `PasscodeProbe-rev3.SHA256SUMS` and the full ZIP SHA-256.
    - Produce `PasscodeProbe-rev3-source.md`.
    - Write a rev2 → rev3 diff summary.
    - Re-run structural checks.
    - Run the Node.js cross-checks for every embedded vector. These show the vectors are right, **not** that the Swift code is: Swift must pass them on the Mac.

## 4. Decisions needed from the owner

| # | Decision | Options | Recommendation |
|---|---|---|---|
| **D1** | **How to measure what the SQLite open flag alone does (F2)**, given the rule "never weaken file protection" | (a) Add a **control** database, holding only random test bytes and no wallet data, in a separate directory created *without* an explicit protection attribute, so the app's default class applies. Compare its `-wal`/`-shm`/`-journal` classes with the protected directory's. The wallet under test stays fully Complete. (b) Don't measure it; the product always sets protection explicitly on every file and directory | **(a)**. It is a measurement control, not a weakening of the wallet, and it answers whether the product can rely on the flag. If (a) is rejected, (b) becomes a product rule in SECURITY §5 |
| D2 | Sources for the AES-GCM known-answer vectors | McGrew–Viega test cases 13–16 (widely reproduced) or NIST CAVP `gcmEncryptExtIV256` entries | McGrew–Viega 13–16 plus 2 NIST CAVP entries, all cross-checked in Node.js |
| D3 | Paste in phrase entry | Disable (safer, more typing) or allow | Disable |

## 5. Out of scope for revision 3

- Production crypto, envelope formats (CWE1/CWS1) and real wallet data.
- Raw SQLite page-level fuzzing (TEST_PLAN 5.4, production).
- Anything requiring a paid account (TestFlight for S-7/S-8 remains a procedure note).

## 6. Implementation status (revision 3)

Owner decisions: **D1 = (a)** control database; D2 and D3 as recommended, with the deviation noted below.

| # | Item | Status | Where (rev 3) |
|---|---|---|---|
| 1 | BIP-39: all 8 vectors, both directions | Done | `SpikeVectors.swift` (generated), `SpikeSelfTests.bip39Tests` |
| 2 | HKDF RFC 5869 A.1–A.3 + spike-label vectors | Done | `SpikeSelfTests.hkdfTests`, `spikeDerivationTests` |
| 3 | AES-GCM known answers + 5 negative cases | Done, **deviation 1** | `SpikeSelfTests.gcmTests`, `gcmNegativeTests` |
| 4 | Separate read/decrypt stages | Done | `SpikeWallet.attemptRecovery` |
| 5 | Diagnostic AES-GCM authentication test for N1/N2 | Done | `SpikeWallet.diagnosticUnwrapIgnoringRootID`, S-10 only |
| 6 | Runtime Keychain/SE independence | Done, **deviation 2** | `SpikeKeychain.calls`; R1, K6, S-10 |
| 7 | Fresh staging copies | Done | `SpikeWallet.copy` |
| 8 | Stronger S-10 summary | Done | baselines before control; Keychain counts; call count |
| 9 | Locked-probe timing | Done, **deviation 3** | `ProbeModel.armLockedProbe` |
| 10 | P7 read-only, after the B scan | Done | `ProbeModel.probeFiles` |
| 11 | C4 tests the key itself, off the main actor | Done | `SpikeKeychain.evaluate`, `roundTrip` |
| 12 | README/scan/log fixes | Done | scan limit 100 with `TRUNCATED` line; log keeps first 200 + up to 10,000 lines; system files "record only" |
| 13 | D1 control databases | Done | `SpikeFiles.controlDirectory`, `SpikeWallet.createControlDatabases` |
| 14 | Transactional Setup, delete-before-add, all-match lookups, verified Reset | Done | `ProbeModel.setup`, `cleanUpAfterFailedSetup`, `reset`; `SpikeKeychain` |
| 15 | Origin label | Done | `Generation.origin`, `Manifest.originalKnown` (manifest key bumped to v2) |
| 16 | Fingerprint error logged as ERROR | Done | `probeGenerationWithoutAuth` |
| 17 | Launch work from `.task` | Done | `ProbeModel.start()`, `ContentView` |
| 18 | ECIES off the main actor | Done | `Task.detached` in `fullProbe` |
| 19 | NFKD | Done | `BIP39.tokens`; NFKD self-test |
| 20 | Phrase lifetime and capture | Done | `PhraseTextView` (no paste/copy/cut, no autocorrect/spelling/smart punctuation/prediction), cleared on submit/cancel/background, `PrivacyCover` |
| 21 | Packaging | Done | `_packages/PasscodeProbe-rev3.*` |

**Deviations from the approved list:**
1. **[Rejected by owner; replaced in revision 3.1, §7.1]** **AES-GCM sources (D2).** The list said McGrew–Viega 13–16 plus 2 NIST entries. Revision 3 uses McGrew–Viega **13–14** plus 2 NIST CAVP entries with AAD (`gcmEncryptExtIV256.rsp`, PTlen 128/AADlen 128 and PTlen 408/AADlen 160, Count 0).
   - I had no machine-readable source for test cases 15–16, so I didn't include them.
   - The 13–14 values come from the specification as I remember them, and Node.js reproduced them exactly.
   - The NIST entries were parsed from NIST's own archive and also reproduced exactly.
2. **[Approved]** **K6.** This is a separate button ("K6: delete device keys, then recover"), not an automatic extra step inside S-5. It deletes all device-bound material, so it has to be the tester's explicit choice.
3. **[Conditionally approved; result rules added in revision 3.1, §7.3]** **Locked-probe delay.** The list said 30 s after the lock notification; revision 3 waits **15 s**.
   - iOS gives a backgrounded app roughly 30 s of execution, so a 30 s wait risks suspension before the probe runs.
   - 15 s is still past Apple's documented ~10 s key-discard point.
   - The exact delay is logged with every locked probe.

**Checks done on Windows (not compilation):**
- Revision 2 is untouched and verified against its checksums.
- Every project reference resolves, and brackets balance in every Swift file.
- No stale rev-2 symbols remain.
- Every embedded vector was reproduced with Node.js crypto, directly from the downloaded sources:
  - RFC 5869 text from rfc-editor.org;
  - the NIST CAVP archive;
  - trezor/python-mnemonic `vectors.json`;
  - bitcoin/bips `english.txt`.
- **The Swift code has not been compiled or executed.** Whether it is correct will be shown only by the launch self-tests on a device.

**Most likely compile-risk spots** (please check these first in Xcode):
- `UITraitCollection.sceneCaptureState` in `PrivacyCover` (iOS 17 API).
- `MainActor.assumeIsolated` inside the notification observer.
- `Task.detached` capturing `LAContext` and `[Generation]` (Swift 5 mode: warnings at most).
- `CryptoKitError.authenticationFailure` pattern matching.
- `AES.GCM.SealedBox(nonce:ciphertext:tag:)`.

## 7. Revision 3.1: corrections after owner review of revision 3

Owner decisions (2026-11-07):
- Deviation 1 (AES-GCM cases 13–14) is **rejected**: test values recalled from memory are not traceable to a published source.
- Deviation 2 (K6 as a separate button) is **approved**.
- Deviation 3 (15 s locked probe) is **conditionally approved**, with result rules.

**Revision 3 is frozen** (`_packages/PasscodeProbe-rev3.zip`, SHA-256 `537cc5cc9fa330a1a3dad3340ede340d19964f37c74d282fc78e1b46a952e871`). Revision 3.1 changes only the three items below. The wallet security model, recovery flow, protection settings and all other test logic are unchanged.

### 7.1 AES-GCM vector provenance (replaces deviation 1)

The McGrew–Viega entries are **removed**. Revision 3.1 uses six NIST CAVP known-answer entries, all from one published NIST file:

| Item | Value |
|---|---|
| Source | NIST Cryptographic Algorithm Validation Program (CAVP), GCM test vectors |
| Archive URL | https://csrc.nist.gov/CSRC/media/Projects/Cryptographic-Algorithm-Validation-Program/documents/mac/gcmtestvectors.zip |
| Archive SHA-256 (downloaded 2026-11-07) | `f9fc479e134cde2980b3bb7cddbcb567b2cd96fd753835243ed067699f26a023` |
| File | `gcmEncryptExtIV256.rsp`, SHA-256 `4448b4998c3f58cd9f5542ddf7c573189a721ff3d3ac24cd5177bb4910a787f8` |
| File header | # CAVS 14.0 / # GCM Encrypt with keysize 256 test information / # Generated on Fri Aug 31 11:26:26 2012 |
| Selection | For each section listed below, the first entry (`Count = 0`). All have a 96-bit IV and a 128-bit tag, as CryptoKit requires |

Verification for every entry:
- **(a)** The values were parsed from the file and compared byte-for-byte with the file's text block: **6/6 identical**.
- **(b)** Node.js `crypto` (`aes-256-gcm`) independently reproduced the ciphertext and tag: **6/6 match**.
- **(c)** `SpikeVectors.swift` is generated from the same parsed data, never typed by hand.

Whether the **Swift** implementation passes is shown only by the launch self-tests on a device.

| # | Exact test-case identifier in `gcmEncryptExtIV256.rsp` | Key | Nonce (IV) | Plaintext | AAD | Ciphertext | Tag | Node.js |
|---|---|---|---|---|---|---|---|---|
| G1 | [Keylen = 256][IVlen = 96][PTlen = 0][AADlen = 0][Taglen = 128] Count = 0 | `b52c505a37d78eda5dd34f20c22540ea1b58963cf8e5bf8ffa85f9f2492505b4` | `516c33929df5a3284ff463d7` | (empty) | (empty) | (empty) | `bdc1ac884d332457a1d2664f168c76f0` | match |
| G2 | [Keylen = 256][IVlen = 96][PTlen = 0][AADlen = 128][Taglen = 128] Count = 0 | `78dc4e0aaf52d935c3c01eea57428f00ca1fd475f5da86a49c8dd73d68c8e223` | `d79cf22d504cc793c3fb6c8a` | (empty) | `b96baa8c1c75a671bfb2d08d06be5f36` | (empty) | `3e5d486aa2e30b22e040b85723a06e76` | match |
| G3 | [Keylen = 256][IVlen = 96][PTlen = 128][AADlen = 0][Taglen = 128] Count = 0 | `31bdadd96698c204aa9ce1448ea94ae1fb4a9a0b3c9d773b51bb1822666b8f22` | `0d18e06c7c725ac9e362e1ce` | `2db5168e932556f8089a0622981d017d` | (empty) | `fa4362189661d163fcd6a56d8bf0405a` | `d636ac1bbedd5cc3ee727dc2ab4a9489` | match |
| G4 | [Keylen = 256][IVlen = 96][PTlen = 128][AADlen = 128][Taglen = 128] Count = 0 | `92e11dcdaa866f5ce790fd24501f92509aacf4cb8b1339d50c9c1240935dd08b` | `ac93a1a6145299bde902f21a` | `2d71bcfa914e4ac045b2aa60955fad24` | `1e0889016f67601c8ebea4943bc23ad6` | `8995ae2e6df3dbf96fac7b7137bae67f` | `eca5aa77d51d4a0a14d9c51e1da474ab` | match |
| G5 | [Keylen = 256][IVlen = 96][PTlen = 256][AADlen = 720][Taglen = 128] Count = 0 | `26bf255bee60ef0f653769e7034db95b8c791752754e575c761059e9ee8dcf78` | `cecd97ab07ce57c1612744f5` | `96983917a036650763aca2b4e927d95ffc74339519ed40c4336dba91edfbf9ad` | `afebbe9f260f8c118e52b84d8880a34622675faef334cdb41be9385b7d059b79c0f8a432d25f8b71e781b177fce4d4c57ac5734543e85d7513f96382ff4b2d4b95b2f1fdbaf9e78bbd1db13a7dd26e8a4ac83a3e8ab42d1d545f` | `e34b1540a769f7913331d66796e00bdc3ee0f258cf244eb7663375cc5ad6c658` | `3841f02beb7a7fca7e578922d0a2f80c` | match |
| G6 | [Keylen = 256][IVlen = 96][PTlen = 408][AADlen = 160][Taglen = 128] Count = 0 | `24501ad384e473963d476edcfe08205237acfd49b5b8f33857f8114e863fec7f` | `9ff18563b978ec281b3f2794` | `27f348f9cdc0c5bd5e66b1ccb63ad920ff2219d14e8d631b3872265cf117ee86757accb158bd9abb3868fdc0d0b074b5f01b2c` | `adb5ec720ccf9898500028bf34afccbcaca126ef` | `eb7cb754c824e8d96f7c6d9b76c7d26fb874ffbf1d65c6f64a698d839b0b06145dae82057ad55994cf59ad7f67c0fa5e85fab8` | `bc95c532fecc594c36d1550286a7a3f0` | match |

- **Coverage:** empty plaintext with empty AAD (G1), AAD only (G2), plaintext only (G3), both (G4), long AAD (G5), and a non-block-aligned plaintext (G6).
- **Negative tests:** the five authentication tests are kept unchanged: modified ciphertext, tag, nonce or AAD, and a wrong key. They use G4 (the first entry with non-empty plaintext and AAD).
- **Other known-answer sources, unchanged since revision 3 and already traceable:**
  - HKDF: RFC 5869 Appendix A.1–A.3, parsed from the rfc-editor.org text.
  - BIP-39: trezor/python-mnemonic `vectors.json`, all 8 English 256-bit entries.
  - The spike's own derivations: generated from fixed inputs with Node.js.

### 7.2 K6 (deviation 2, approved): explicit and verified per item

- **UI:**
  - The button reads "K6 (DESTRUCTIVE)…" and is styled as destructive.
  - A confirmation dialog states the purpose and the consequences: the original Secure Enclave key can never be used again, only a new key can be enrolled afterwards, and the wallet files are not touched.
  - The phrase sheet repeats this.
- **Verification:** for each generation in the manifest, the log records:
  1. before: how many SE key references and whether the wrap item are returned;
  2. the delete status of the SE key and of the wrap item;
  3. after: both must be **not returned**.

  A sweep over all candidate tags follows. The manifest (the app-level reference) is **kept on purpose**, so the log shows deletion happened in the Keychain and Secure Enclave, not only in the app's bookkeeping.
- **Limit of the evidence:** "delete succeeded and the item is no longer returned" is the strongest proof the public API offers. The log says so.
- **Template:** a new §5.5 records one row per generation with before, delete status and after.

### 7.3 Locked probe (deviation 3, conditionally approved): result rules

- **The 15 s delay is kept, with no background-execution workaround.**
- **Recorded:**
  - lock-notification time;
  - actual execution time;
  - elapsed seconds;
  - app state (active, inactive or background);
  - `isProtectedDataAvailable`.
- **Inconclusive, never Pass, never "protection failed":**
  - iOS ends background execution before the probe runs (expiration handler);
  - the probe runs more than 20 s after the lock notification, or while the app is active (it was suspended and resumed, probably after unlock). No file reads are logged in this case;
  - at the next launch, a probe was armed or notified but no execution was recorded, meaning the app was suspended or terminated.
- **Template and README:** the S-1/S-9 rows and a new §5.6 carry these rules.

### 7.4 Packaging

- Revision 3.1: `_packages/PasscodeProbe-rev3.1.zip` + `.zip.sha256` + `PasscodeProbe-rev3.1.SHA256SUMS` + `PasscodeProbe-rev3.1-source.md`.
- Revisions 1, 2 and 3 remain unchanged next to it.

## 8. Revision 3.2: deeper review and CI compile check (2026-11-15)

The owner asked for a deeper check of everything written so far. Two things were done.

### 8.1 Real compilation, for the first time

A GitHub Actions macOS runner (macOS 26.7.2, Xcode 26.6, iOS SDK 26.5) now builds the spike and runs it in the Simulator (`.github/workflows/passcodeprobe-build.yml`, logs on the `ci-logs` branch).

| Revision | Checksums on runner | Device SDK build (unsigned) | Simulator build | KATs in the iOS 26.2 Simulator |
|---|---|---|---|---|
| 3.1 (frozen, unmodified) | all OK | exit 0, no errors, no Swift warnings | exit 0 | 28/28 pass, ALL PASS |
| 3.2 | all OK | exit 0, no errors, no Swift warnings | exit 0 | 28/28 pass, ALL PASS |

This is a pre-check. The Simulator has no Secure Enclave, so no SPIKE-01 case (S-1…S-10, K6) has a result, and the device milestone in `docs/spikes/SPIKE-01-MAC-VALIDATION.md` is unchanged.

### 8.2 Findings from a line-by-line read of revision 3.1, fixed in 3.2

| # | Finding | Fix in 3.2 |
|---|---|---|
| R1 | After a failed KAT run the automatic launch probe still ran, and `quickProbe` / `armLockedProbe` were gated only in the UI (milestone criterion M6) | `start()` skips the launch probe and logs "LAUNCH PROBE skipped"; both functions call `requireSelfTests` |
| R2 | The gate checked only that no test failed, not that all tests ran | `SpikeSelfTests.expectedCount = 28`; a different count fails the gate |
| R3 | Secure Enclave key lookup used only a match-all query. Whether such a query can skip access-controlled keys is not documented | If match-all returns nothing, a single-match query is tried before reporting "not returned" |
| R4 | Paste was blocked for `paste` only | `pasteAndMatchStyle` is blocked too, and `paste(_:)` is overridden to do nothing |
| R5 | Each log truncation added another marker line with a misleading count | Exactly one marker line is kept |

No change was made to protection classes, access-control flags, algorithms, HKDF labels, `SpikeVectors.swift`, the wordlist, the recovery chain or the S-10 logic. Changed files: `ProbeModel.swift`, `SpikeSelfTests.swift`, `SpikeKeychain.swift`, `SpikeSupport.swift`, `ContentView.swift`, `README.md`, `RESULTS_TEMPLATE.md`.

### 8.3 What the review could not settle

- The fail-closed path (R1, R2) was read, not executed: CI has no way to make a KAT fail without changing the code.
- Everything involving the Secure Enclave, Keychain accessibility, file protection, the lock notification and backup restore can only be observed on physical iPhones.
- A second, independent reviewer was started but stopped on a usage limit before reporting. The compiler and the Simulator run took its place for compile and vector correctness; they don't replace a second human or model read of the logic.

### 8.4 Packaging

- `_packages/PasscodeProbe-rev3.2.zip`, SHA-256 `982677a94a59496785851cd1ad0e2539a0779f82c29a98f506f7937915d8d4c8`, with `.zip.sha256` and `PasscodeProbe-rev3.2.SHA256SUMS`.
- Revisions 1, 2, 3 and 3.1 are unchanged.
- Revision 3.1 was accepted by the owner for the Mac build on 2026-11-07. Revision 3.2 was produced on the owner's instruction of 2026-11-15 to review and continue; it has not had a separate acceptance review.
