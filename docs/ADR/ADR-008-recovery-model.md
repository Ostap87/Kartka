# ADR-008 — Recovery model: the phrase encodes the root key

- **Status:** **Accepted (2026-11-07)** with amendments (a)–(c) below, by product-owner approval of revision 2. Acceptance covers the architecture decision only. It does **not** authorize implementing the recovery mechanism before SPIKE-01 has validated the platform assumptions, and it does not waive any security test.
- **Changes to ADR-003 (accepted):** this ADR **supersedes** ADR-003's recovery KDF step (recovery entropy → recovery KEK → wrapped root key) and alternative C1's recovery wrap. It keeps A1 (Secure Enclave device wrap), the BIP-39 encoding from B1, and the separate DEK layer. It also revises the *mechanism* of OQ-04; the *outcome* is unchanged.
- **Normative specification:** SECURITY §6.2–§6.6 (keys, recovery paths, failures, rotation) and §7.1–§7.2 (backup header, validation, malformed backups).
- **Related:** ARCHITECTURE §8–§10, §25 (F-22…F-24), DATA_MODEL §8, THREAT_MODEL T-23, T-34…T-39, RR-8, RR-9, TEST_PLAN 5.3, 5.4, §9, SPIKE-01, OQ-02, OQ-03, OQ-04, OQ-06.

## Context

**Revision 1** of this ADR stored two extra copies of recovery material in the local database:
- the root key wrapped by a phrase-derived key;
- the phrase entropy wrapped by the root key, so the phrase could be shown again.

The owner asked for the following:
1. Prefer reconstructing the phrase over storing a copy, unless there is a documented technical reason not to.
2. Specify the full key hierarchy exactly.
3. Define recovery behavior for four device situations.
4. Never assume Secure Enclave keys survive migration or restore.
5. Document phrase replacement, rotation, failed recovery and malformed backups.

Reviewing revision 1 against these requirements found an additional flaw. Revision 1 allowed a root-key rotation that kept the phrase. But the phrase entropy was stored under the root key, so anyone who obtained the old root key could also read the phrase. That phrase still opened every backup made *after* the rotation. A rotation that keeps the phrase therefore protected nothing.

## Problem

Can the phrase be reconstructed instead of stored, without weakening recovery, rotation or the cryptographic structure? And what is the complete recovery lifecycle?

## Alternatives

| | Option | Phrase can be reconstructed | Extra stored secret material | Root rotation without new phrase | Notes |
|---|---|---|---|---|---|
| **P1** | **Phrase = BIP-39 encoding of WRK itself** ✔ | Yes, trivially | None | No (see rationale: not needed) | No circular encryption; simplest |
| P2 | Separate entropy E, stored encrypted under WRK (revision 1) | By decrypting a stored copy | E under WRK, plus WRK under the phrase key | Appeared yes, but unsound (see Context) | Two extra stored blobs; rotation weakness |
| P3 | E derived from WRK (E = HKDF(WRK)); WRK also wrapped under a key derived from E | Yes | WRK under a phrase key | No | Encrypts WRK under a key derived from WRK itself (key-dependent message); AES-GCM security proofs don't cover that case. Rejected for that reason |
| P4 | Phrase shown once, never re-displayable | n/a | Recovery wrap only | Yes | Contradicts the approved OQ-04 outcome |

## Decision

**P1, recovery scheme 1.**

1. **WRK is the phrase.** The 24 BIP-39 words are WRK (256 bits) plus an 8-bit checksum. To show the phrase again, the app unlocks with fresh device authentication, gets WRK from the Secure Enclave unwrap, and encodes it. **No copy of the phrase or of any recovery entropy is stored anywhere, encrypted or not.**
2. **Hierarchy.** All derivations are HKDF-SHA-256 (RFC 5869) with salt = walletID:
   - `root_id = HKDF(WRK, "cw/v1/root-id", L=16)`: public; stored in `meta` and backups; used as the key ID of wrapped DEKs.
   - `KEK_dek = HKDF(WRK, "cw/v1/dek-kek", L=32)`: wraps the random DEKs.
   - Backup payload and MAC keys: `HKDF(WRK, salt=backupID, "cw/v1/backup-key" | "cw/v1/backup-mac")`.
   - WRK is never used directly as a cipher key and is never encrypted under a key derived from itself.
3. **Envelope and AAD.** Wrapped DEKs use CWE1 (AES-256-GCM, 96-bit random nonce, 128-bit tag). The AAD is the 33-byte header ‖ `"cw/v1/dek"` ‖ walletID ‖ DEK key ID ‖ purpose ‖ key version ‖ `root_id` ‖ `root_generation`.
4. **Device wrap.** `WRK⟨device⟩` is ECIES under a Secure Enclave P-256 key (`.privateKeyUsage + .userPresence`), stored in the Keychain as `WhenPasscodeSetThisDeviceOnly`. Apple's ECIES has no caller AAD, so after every unwrap the app recomputes `root_id` and compares it with `meta.root_id`. A mismatch is handled like a missing key.
5. **Versioning.**
   - `recovery_scheme = 1` in `meta` and every backup header.
   - `root_generation`: a u32 counter, incremented on each phrase replacement.
   - `cw/v1/` labels.
   - CWE1, CWS1 and the backup container each carry a version byte.
   - Readers support scheme 1 forever.
6. **Device-bound vs portable.**
   - **Device-bound:** the SE key and `WRK⟨device⟩`. The design never relies on them surviving passcode removal, erase, migration or any restore.
   - **Portable:** the database ciphertext, `.cwbackup` files and the phrase.
7. **Recovery behavior.**

   | # | Situation | Behavior |
   |---|---|---|
   | R-1 | Original device with Face ID / passcode | Normal SE unlock |
   | R-2 | Original device after passcode removal | Require a new passcode → phrase → check `root_id` → open the local database → new SE key |
   | R-3 | Encrypted iPhone backup restored to a new device (or the same device after erase) | Same as R-2 on the restored database |
   | R-4 | `.cwbackup` on a new device | Phrase + file → full validation → restore → new SE key |
   | R-5 | No copy of the database | Unrecoverable even with the phrase |

8. **Failures.**
   - Unknown word, bad checksum, wrong wallet or wrong generation: each gets a distinct message, and no state changes.
   - There is no attempt limit and no wipe.
   - Malformed backups map to BK-01…BK-08 and never touch the live wallet.
9. **Phrase replacement is the only root rotation.** It requires:
   - fresh device authentication;
   - a new WRK′;
   - **mandatory confirmation before commit**;
   - one transaction that re-wraps the DEKs and updates `root_id` / `root_generation`;
   - a two-phase Keychain swap with relaunch repair;
   - **background rotation of all DEKs**, so data written afterwards can't be read with keys an attacker may already hold.
10. **Unchanged:** at onboarding, phrase confirmation may be postponed (OQ-03), and `.cwbackup` creation stays blocked until confirmation (FR-111).

## Rationale

- **Reconstruction is possible and simpler.** P1 removes both stored blobs from revision 1, `key_purpose 6`, and the recovery-wrap format. There is less to implement, test and get wrong.
- **There is no technical reason to store a copy.**
  - The only thing P1 gives up is rotating the root while keeping the phrase. The Context shows that such a rotation is unsound whenever the phrase can be recovered from the root.
  - Every real trigger for rotation (phrase exposed, device compromised, R2 device removed) already requires a new phrase.
  - P3, the variant that would keep a separate entropy value, introduces key-dependent encryption.
- **Security is equivalent to before:**
  - The phrase (256 bits) is still the only thing needed besides a copy of the data, as in every design considered.
  - Offline guessing stays infeasible (T-10).
  - The local database never contains anything that opens it without the phrase or the Secure Enclave.
- **Portability is explicit.** Every recovery path depends only on portable material (phrase plus database). The design does not rely on Secure Enclave or Keychain behavior after restore. Apple's documentation confirms that `WhenPasscodeSetThisDeviceOnly` items are not backed up and become useless when the passcode is removed (F-22).

## Consequences

- (+) **One rule:** phrase + any copy of the database = wallet. No stored phrase, no stored recovery wrap.
- (+) Third parties (for example the Stage 6 web app) can reimplement recovery from SECURITY §6.2 alone.
- (−) **Every root rotation shows a new phrase.** R2 device removal therefore forces a new phrase. That cost is inherent, not introduced by this ADR.
- (−) Copies made before a phrase replacement stay openable with the old phrase (RR-8). Users are told and advised to delete them.
- (−) Phrase + any copy of the database = full access, including a forensic extraction of the phone (T-34, RR-9). Onboarding tells users to keep the phrase away from the phone.
- (−) **Unverified platform behavior (F-24), Stage 1 first task (SPIKE-01):**
  - whether the database stays readable after passcode removal;
  - whether its protection class is kept after an encrypted device-backup restore.

  If either fails, that path falls back to `.cwbackup` + phrase (R-4), and the onboarding wording and SECURITY §14 change. File protection is not weakened.
- (−) Format changes before any release, so there is no migration cost:
  - backup header field 7 becomes `root_id`, and fields 11 and 12 are added;
  - `key_purpose 1` is reserved;
  - DEKs are wrapped under `KEK_dek` instead of WRK.

## Approval (2026-11-07)

- [x] P1 (the phrase is the root key, reconstructed for display, never stored) accepted.
- [x] "Every root rotation = new phrase + background DEK rotation" accepted.
- [x] Mandatory confirmation for phrase *replacement* accepted. Onboarding postponement unchanged.
- [x] RR-8 and RR-9 accepted as residual risks.
- [x] The platform check is the first Stage 1 task (SPIKE-01).

Owner's rationale for RR-9: the phrase is meant to be an independent recovery credential. An attacker holding both the phrase and an extracted copy of the encrypted wallet holds both recovery components. Making recovery depend on a backup that users may not have is the larger availability and data-loss risk.

## Amendments (conditions of acceptance)

**(a) Residual risk documented.** THREAT_MODEL T-34 / RR-9 describe the exact scenario:
1. the attacker obtains the phrase;
2. the attacker obtains an offline copy of the database and encrypted files by forensic extraction (or from a device backup);
3. the attacker decodes the phrase to WRK, derives `KEK_dek` and unwraps the stored DEKs;
4. the attacker reads the wallet.

The listed mitigations (explicit `NSFileProtectionComplete`, app-layer AES-256-GCM, no persisted phrase or root key, nothing sensitive in logs, crash reports, temporary files, WAL or journal, and user guidance) reduce likelihood only. It is marked **accepted residual risk, not mitigated**.

*Terminology note:* the owner's wording referred to "the locally stored recovery copy of the WRK", which comes from revision 1. In revision 2 no recovery copy of WRK is stored; the phrase *is* WRK. The attack is the same in substance, and step 3 is written for revision 2.

**(b) Old-phrase limitation.** SECURITY §6.6 and §14, SPEC FR-116, and THREAT_MODEL T-35 / RR-8 state:
- new backups use the new phrase;
- existing `.cwbackup` files may still require the previous phrase;
- existing iPhone device backups may contain data protected by the previous root key;
- the user should create a new backup;
- the app cannot guarantee that earlier device backups no longer hold recoverable old key material.

The UI must never imply that replacement revokes old backups. Required wording: SECURITY §6.6.

**(c) Platform spike first.** [SPIKE-01](../spikes/SPIKE-01-passcode-removal.md) is an isolated throwaway app, run before any recovery code. It tests:
- database readability after passcode removal;
- Keychain item access;
- Secure Enclave key availability and invalidation;
- relaunch and recovery;
- restore from an encrypted iPhone backup on another device.

If the database is unreadable after passcode removal, the documented fallback applies: **recovery on the original device requires a `.cwbackup` and the phrase.** File protection is never weakened to make that path work (SECURITY §6.5 R-2).
