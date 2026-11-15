# ADR-001 — Database technology

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0)
- **Deciders:** Product owner (approval), lead architect
- **Related:** ARCHITECTURE §4–§5, SECURITY §5, ADR-002, ADR-007

## Context

The wallet needs durable local storage for up to ~10,000 items (typical < 300) plus images and pkpass packages. All sensitive data must be encrypted at rest independently of iOS Data Protection. The same data must later be backed up, exported, synced (CloudKit) and read by a web app. Install size target < 20 MB; minimal dependencies.

## Problem

Which storage technology provides encryption at rest, crash safety, migrations and adequate search, with the least security and maintenance risk?

## Alternatives

1. **SQLCipher Community 4.x** (BSD-3, official `SQLCipher.swift` SPM package; v4.20.0 current) — transparent page-level encryption (AES-256-CBC + HMAC-SHA512), full SQL/FTS on encrypted data. GRDB integration requires forking GRDB. SQLCipher 5.0 (beta, Oct 2026) changes to AES-GCM with a 4.x-incompatible format [ARCH F-08, F-09].
2. **SQLite3 Multiple Ciphers** or similar encrypted SQLite builds — similar properties, smaller community on iOS.
3. **System SQLite + application-layer AEAD records** — SQLite stores only ciphertext blobs + opaque IDs; search via an in-memory index built after unlock.
4. **SwiftData / Core Data + attribute encryption** — framework-managed indexes, history and metadata would hold plaintext unless every attribute is encrypted, at which point the framework offers little.

## Decision

**Option 3: system SQLite (WAL) through a thin internal wrapper, storing per-record AES-256-GCM envelopes (ADR-002); attachments as encrypted files.**

## Rationale

- Scale makes in-memory search cheap (5,000 headers ≈ 3 MB; search < 20 ms), removing SQLCipher's main advantage.
- No third-party code in the most sensitive path; CryptoKit is Apple-maintained.
- One envelope format for storage, backup, export, sync and web — specified once (SECURITY §4), tested with shared vectors.
- Per-record integrity enables quarantine of a single corrupt record rather than losing the database.
- Only OS-provided cryptography ⇒ simplest export-compliance position [ARCH F-15].
- Avoids the SQLCipher 4→5 format migration risk and the GRDB fork.
- Smaller binary.

## Consequences

- (+) Zero dependencies; portable format; strong tamper detection; simpler compliance.
- (−) Structural metadata (row counts, sizes, timing) visible on disk; mitigated by padding and Data Protection (accepted RR-6).
- (−) No SQL queries over sensitive fields; all filtering/sorting in memory. Acceptable up to the 10k item scale target; revisit if exceeded.
- (−) We own ≈ 1.5k LOC of storage code (wrapper, record store, index, migrations) — covered by tests and crash-injection.
- Revisit for Stage 8 (receipts, potentially millions of rows): SQLCipher for that separate store, with its export-compliance consequences.
