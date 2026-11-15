# ADR-005 — Synchronization strategy

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0) — design only; implementation in Stage 4
- **Related:** ARCHITECTURE §12–§14, DATA_MODEL §11, OQ-17

## Context

Multi-device sync must tolerate long offline periods, concurrent edits, duplicate/out-of-order delivery, deletions, wrong clocks, device replacement and key rotation — with an untrusted server that sees only ciphertext. The original proposal was field-level last-writer-wins (LWW) over an append-only encrypted change log.

## Problem

Which replication model and merge semantics guarantee convergence and no silent data loss under E2E encryption?

## Alternatives

1. **Field-level LWW by wall-clock timestamp** — rejected: wrong clocks silently discard edits; concurrent edits to card numbers lose data.
2. **Encrypted append-only op log + HLC ordering** — needs idempotency and causal buffering; log compaction is hard because the server cannot read the log; long-offline devices replay large logs.
3. **State-based CRDT per item (multi-value registers with version vectors; OR-sets for tags), encrypted per record; HLC only as display tiebreak.** ✔
4. **Operational transformation / central sequencer** — requires a trusted server.

## Decision

Option 3, using CloudKit private DB (`CKSyncEngine`) as transport: one encrypted CKRecord per item state; merge is a CRDT join performed on device. Field conflict policies: `autoLWW` (cosmetic), `preserve` (user data — conflicts kept and shown), `setUnion` (tags). Tombstones retained indefinitely (OQ-17). Device enrolment via recovery phrase or SAS-verified QR pairing.

## Rationale

- Join is idempotent, commutative and associative ⇒ duplicates and reordering are harmless by construction.
- Version vectors give exact causality independent of clocks ⇒ clock errors can't lose data.
- `preserve` policy satisfies "do not silently discard conflicting user data".
- No server-side compaction needed; long-offline devices merge current states once.
- Maps naturally to CloudKit records and change tokens.

## Consequences

- (+) Provable convergence (property-tested), no trusted server, offline-friendly.
- (−) Per-field metadata overhead (VVs; bounded by device count ≤ 16).
- (−) No server-side history/audit; local balance history covers the main user need.
- (−) Merge code is subtle ⇒ 100% coverage and property-based tests required (TEST_PLAN §2).
- (−) Tombstone growth (tiny records) accepted; GC policy deferred.
