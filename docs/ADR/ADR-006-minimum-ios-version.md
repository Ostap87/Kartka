# ADR-006 — Minimum supported iOS version

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0)
- **Related:** ARCHITECTURE §6.2, §25 (F-01…F-04, F-10, F-11)

## Context (verified 2026-11-07)

- Current release: iOS 27 (Sept 2026). App Store uploads require the iOS 26 SDK (since 2026-04-28) [F-01].
- iOS 17 and iOS 18 support the same hardware (A12+: iPhone XS/XR, SE 2 and later). iOS 26 dropped XS/XS Max/XR (A13 floor); iOS 27 dropped none [F-02].
- Apple usage (2026-06-07): iOS 26 on 79% of all iPhones [F-03] ⇒ roughly a fifth on iOS 18 or older.
- APIs we need and their minimums: DataScanner iOS 16 (A12+) [F-04]; HKDF iOS 14, AES.KeyWrap iOS 15, HPKE iOS 17 [F-10]; `CKSyncEngine` iOS 17 [F-11]; Observation / `@Observable` iOS 17; String Catalogs (build-time); `performAccessibilityAudit` iOS 17; Swift Vision API (`DetectBarcodesRequest`) iOS 18.
- Realistic 1.0 date: 2027, when iOS 28 is likely announced.

## Problem

Which minimum iOS maximizes reach for a privacy wallet while keeping test/maintenance cost reasonable?

## Alternatives

| Option | Devices | API fit | Cost |
|---|---|---|---|
| iOS 17 | A12+ | All required APIs | Three OS generations to test at launch (17, 18, 26/27); 17 share is tiny by 2027 |
| **iOS 18** | A12+ (same as 17) | All required + modern SwiftUI/Vision APIs | Two design eras (pre-/post-Liquid Glass) to verify |
| iOS 26 | A13+ (drops XS/XR) | All + post-quantum CryptoKit | Smallest test matrix; excludes ~2018 devices and users who didn't update |

## Decision

**iOS 18.0.**

## Rationale

- Same device reach as iOS 17 at lower test cost; iOS 17-only users are a small minority by 2027 and gain nothing hardware-wise.
- Keeps iPhone XS/XR owners (privacy-minded users often keep phones longer) — the iOS 26 floor would exclude them.
- Every API we need exists on iOS 18; post-quantum primitives (iOS 26) are not needed until group sharing (Stage 7), which can raise its own floor.

## Consequences

- (+) A12 baseline ⇒ DataScanner available on every supported device; AVFoundation remains a fallback.
- (−) UI must be verified on iOS 18 (non-Liquid-Glass) and iOS 26/27 appearances.
- (−) Re-evaluate at Stage 3 with fresh adoption numbers; raising to iOS 26 is a one-line change if adoption shifts.
