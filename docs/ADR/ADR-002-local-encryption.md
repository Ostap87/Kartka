# ADR-002 — Local encryption

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0)
- **Related:** SECURITY §3–§5, ADR-001, ADR-003

## Context

ADR-001 stores sensitive data as ciphertext blobs. We need an encryption scheme that is standard, implemented by a vetted library, platform-neutral (web app via WebCrypto), detects tampering and record swapping, and avoids nonce misuse.

## Problem

Which algorithms, envelope structure, nonce policy and AAD binding should all at-rest encryption use?

## Alternatives

1. **AES-256-GCM (CryptoKit) with a versioned envelope and context-bound AAD**, random 96-bit nonces, per-key usage counter; STREAM segmentation for files.
2. **ChaCha20-Poly1305 (CryptoKit)** — equally secure; not available in WebCrypto.
3. **AES-GCM-SIV / XChaCha20** (nonce-misuse resistant / large nonces) — not in CryptoKit or WebCrypto; would require libsodium or similar.
4. **Rely on iOS Data Protection only** — rejected by the prompt and by threat model (T-02): not independent of OS state, no portable format.

## Decision

Option 1. Envelope `CWE1` (single-shot) and `CWS1` (streaming) as specified in SECURITY §4; AAD = header ‖ caller context (wallet ID, record ID, part, schema version); plaintext = canonical CBOR + ISO 7816-4 padding to 256-byte buckets; DEK rotation at 2³⁰ seals; per-file HKDF-derived keys for streams.

## Rationale

- AES-GCM is hardware accelerated on all supported devices and native in CryptoKit and WebCrypto.
- Random 96-bit nonces are safe far beyond our volumes; the enforced counter makes the NIST bound a checked invariant.
- AAD binding prevents ciphertext substitution between rows/items/wallets (an attack plain "encrypt each column" schemes miss).
- STREAM construction (as in Tink) gives authenticated, truncation-resistant large-file encryption with constant memory.
- Canonical CBOR is compact, deterministic, and has mature decoders in TypeScript.

## Consequences

- (+) One audited code path; cross-platform vectors; tamper evidence per record.
- (−) We must implement CBOR canonical encoding and envelope framing carefully (in-house, ≈ 600 LOC), with exhaustive tests and vectors.
- (−) Nonce-misuse is catastrophic for GCM; mitigated by a single sealing API and code review rule (CLAUDE.md).
- Future algorithm changes (e.g. post-quantum KEM for sharing, available in CryptoKit on iOS 26+ [F-10]) are new envelope versions, not edits.
