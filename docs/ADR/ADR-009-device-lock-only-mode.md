# ADR-009 — Optional "protected by the iPhone lock only" mode

| | |
|---|---|
| Status | **Accepted as a product decision** by the owner on 2026-12-23 (REVIEW-2026-12-23 R-10, OQ-21). **Implementation is gated:** the platform behaviour assumed below has not been run on a device (PENDING V-18) and the mode must not ship before that check and the Stage 1 security review |
| Amends | The access-control part of ADR-003 and ADR-008 (it adds a second, optional profile; the default is unchanged) |
| Related | SPEC FR-112, FR-118 · SECURITY §8.1, §8.1a, §14 item 12 · THREAT_MODEL T-03, RR-12 |

## Context

Kartka is used at a till. In the default design (ADR-008) the wallet root key is wrapped by a Secure Enclave key whose access control is `[.privateKeyUsage, .userPresence]`, so every unlock of the app is a Face ID, Touch ID or passcode check enforced by the key itself.

## Problem

Face ID fails often enough at a till (mask, hat, sunglasses, wet hands, phone held low) to make the app slower than a plastic card. For most people a loyalty number is a low-value secret, and they already accept that Photos, Notes and Mail open on an unlocked phone. A wallet that is slow at the till is not used. OQ-21 had recommended not allowing the lock to be turned off.

## Alternatives

| Option | Speed at the till | Security | Cost |
|---|---|---|---|
| A. Lock always on; longest timeout 15 min | Slowest | Strongest: presence enforced by the key on every unlock | None |
| **B. Opt-in mode: device key without `.userPresence`** | Fast | Root key still device-bound and passcode-bound; an unlocked phone opens the wallet; step-up checks become app-level | Second access-control profile, re-wrap on switch, one more spike case |
| C. Per-card "quick" flag with a second key class | Fast for chosen cards | Best of both in theory | A second key hierarchy for part of the data: much more design, more ways to get it wrong |
| D. Keep the key as it is and cache the unwrapped root key for a long time | Fast | Root key in memory for hours; lost on app termination anyway, so unreliable | Small, but neither safe nor dependable |

## Decision

Option **B**, off by default.

1. A setting "Protected by the iPhone lock only" in Settings → Security. Turning it **on or off** requires device authentication. Turning it on shows a warning: anyone holding this iPhone unlocked can open the wallet.
2. When on, `WRK⟨device⟩` is re-wrapped to a second Secure Enclave P-256 key created with `[.privateKeyUsage]` only, accessibility still `kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly`. The first key and its wrap are deleted in the same step. Turning the mode off creates a key with `.userPresence` again and deletes the second one. There is never a moment with no valid wrap: the new wrap is written and verified (`root_id` check, SECURITY §6.2) before the old one is removed.
3. These still require `LAContext` device-owner authentication in both modes: revealing a PIN, showing or replacing the recovery phrase, the printable sheet, plaintext export and share, Delete All Data, Reset, and changing this setting.
4. Nothing else changes: the recovery phrase, backups, the database, file protection and the envelope formats are the same in both modes.

## Rationale

- The property that matters most, that data at rest cannot be read without this device and its passcode, is kept: the accessibility class is unchanged and the key never leaves the Secure Enclave.
- The loss is limited to threat T-03 (a person holding the unlocked phone) and only for users who choose it.
- It is one more key profile, not a second key hierarchy.

## Consequences

- **Weaker step-up in this mode.** In the default mode a PIN or the phrase cannot be reached without the key's own presence check. In this mode the check before those operations is made by the app. Code that runs as the app on an unlocked device (A-4, a compromised OS) can skip it. This is stated in SECURITY §8.1a and accepted as RR-12.
- **Unverified platform behaviour (PENDING V-18).** Taken from Apple's description of the accessibility classes, not from a device run: that a Secure Enclave key without `.userPresence` in this class is unusable while the device is locked, is lost when the passcode is removed, and is not restored to another device. The next spike revision adds a case for it. Frozen spike revisions are not edited.
- A wallet in this mode has no app-lock timeout; the timeout setting (FR-112) is hidden while the mode is on.
- The App Store privacy text and the in-app security page must describe the mode honestly (SECURITY §14 item 12).
- If V-18 shows a different behaviour, this ADR is superseded and the feature is withdrawn; no data format depends on it.
