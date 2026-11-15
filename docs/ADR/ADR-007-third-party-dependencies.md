# ADR-007 — Third-party dependencies

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0)
- **Related:** SECURITY §11, OQ-15, OQ-16

## Context

Principles: minimize dependencies, prefer Apple frameworks, < 20 MB install, no analytics/ads/tracking SDKs, no unvetted crypto. Candidate needs identified in Stage 0:

| Need | Apple coverage | Candidate | Assessment |
|---|---|---|---|
| Encrypted DB | — | SQLCipher 4.20 (BSD-3) | Not needed (ADR-001) |
| SQL toolkit | libsqlite3 C API | GRDB 7.12 (MIT) | Nice-to-have; thin wrapper suffices (OQ-15) |
| Barcode rendering EAN/UPC/Code39/ITF | None (Core Image lacks them) [F-06] | zxing-cpp 3.1.1 (Apache-2.0 + zint) [F-07] | In-house encoders (simple, specified) |
| Data Matrix rendering | Unconfirmed (`CIDataMatrixCodeDescriptor`) [F-06] | zxing-cpp | Stage 1 spike decides (OQ-16) |
| ZIP reading (pkpass) | No public unzip API; `Compression` supports raw DEFLATE | ZIPFoundation (MIT) | In-house minimal, hardened reader (stored + deflate only, strict limits) — security-critical parser, fuzzed |
| CBOR | None | SwiftCBOR etc. | In-house canonical subset (≈ 300 LOC) — must be deterministic and vector-tested |
| BIP-39 | None | Various | In-house (≈ 100 LOC) + MIT wordlist |
| PBKDF2 | CommonCrypto | — | Apple |
| Argon2id | None | libsodium | Deferred (OQ-11) |
| Google OAuth | `ASWebAuthenticationSession` | GoogleSignIn / AppAuth | Not needed (R2: PKCE by hand) |
| Analytics / crash | — | any | **Prohibited** |

## Problem

What is the admission policy for dependencies, and which (if any) are admitted for R1?

## Decision

1. **R1 admits zero third-party runtime dependencies**, with one possible exception decided by the Stage 1 spike: zxing-cpp for Data Matrix rendering (OQ-16).
2. Admission criteria for any future dependency (all required, documented in a new ADR): clear need not met by Apple frameworks or ≤ 500 LOC in-house; OSI license compatible with App Store distribution and attribution recorded; active maintenance (release or commit within 6 months, responsive security process); no network I/O, telemetry or dynamic code loading; source available (no binary-only); privacy manifest if it uses required-reason APIs; measured binary size impact; exact version pin; owner approval.
3. Dev-only tools (SwiftLint, swift-format, fuzzing harnesses) are allowed via SPM plugins/Mint, never linked into the app.

## Rationale

Every dependency adds supply-chain risk (T-25), review burden, size, and possibly export-compliance implications (non-OS crypto). The in-house items above are small, fully specified, and testable with published vectors; the ZIP reader and CBOR codec are security-relevant and therefore get fuzzing.

## Consequences

- (+) Minimal attack surface and size; simple licensing and compliance.
- (−) We maintain encoders, CBOR, ZIP reader, BIP-39 (≈ 1.5k LOC) — test cost accepted.
- (−) If a dependency is added later, CI must add license/advisory scanning (already planned).
