# Architecture Decision Records

| ADR | Title | Status |
|---|---|---|
| [ADR-001](ADR-001-database-technology.md) | Database technology: system SQLite + application-layer AEAD records | Accepted |
| [ADR-002](ADR-002-local-encryption.md) | Local encryption: AES-256-GCM envelopes via CryptoKit with context-bound AAD | Accepted |
| [ADR-003](ADR-003-key-hierarchy-and-recovery.md) | Key hierarchy and recovery: Secure Enclave device wrap + BIP-39-encoded 256-bit recovery key | Accepted; recovery part superseded by ADR-008 |
| [ADR-004](ADR-004-storage-strategy.md) | Storage strategy: local-first; Files-based backup in 1.0; CloudKit sync later; Drive/WebDAV as backup destinations only | Accepted |
| [ADR-005](ADR-005-synchronization-strategy.md) | Synchronization: state-based encrypted CRDT records with version vectors (not an op log) | Accepted |
| [ADR-006](ADR-006-minimum-ios-version.md) | Minimum iOS version: iOS 18.0 | Accepted |
| [ADR-007](ADR-007-third-party-dependencies.md) | Third-party dependencies: zero by default; admission policy | Accepted |
| [ADR-008](ADR-008-recovery-model.md) | Recovery model: the phrase encodes the root key (partly supersedes ADR-003) | Accepted (2026-11-07, with amendments a–c) |
| [ADR-009](ADR-009-device-lock-only-mode.md) | Optional "protected by the iPhone lock only" mode (amends the access-control part of ADR-003/ADR-008) | Accepted as a product decision (2026-12-23); implementation gated by a device check |

Format: Context · Problem · Alternatives · Decision · Rationale · Consequences. Status values: Proposed → Accepted (owner approval) → Amended/Superseded/Deprecated. ADRs are immutable once accepted. A change creates a new ADR that either supersedes the old one or amends it (adds to it without replacing it); the old ADR's status line links to the new one.
