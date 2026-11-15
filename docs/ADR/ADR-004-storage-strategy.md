# ADR-004 — Storage strategy

- **Status:** Accepted (2026-11-07, product-owner approval of Stage 0)
- **Related:** ARCHITECTURE §11, §14, §15, SPEC FR-100…FR-106, FR-110, OQ-05, OQ-06

## Context

The prompt asks for an onboarding choice between Local only, iCloud and Google Drive, plus secondary backups (iCloud, Google Drive, WebDAV/Synology), while recommending that 1.0 ship with local storage and manual encrypted backup only. CloudKit and Google Drive differ fundamentally: CloudKit is a structured, per-record database with change tracking (`CKSyncEngine`, iOS 17+), Google Drive appDataFolder is a hidden file store (scope `drive.appdata`, non-sensitive) [F-11, F-12].

## Problem

What storage/backup capabilities ship when, and which provider plays which role?

## Alternatives

1. Ship all three onboarding choices in 1.0 — large scope, two cloud integrations, OAuth project, more review risk; contradicts "don't delay the core wallet".
2. **Local-only 1.0 with Files-based encrypted backup; R2 adds CloudKit sync + iCloud Drive/WebDAV automatic backup; Google Drive as a backup destination only if justified.** ✔
3. Use Google Drive as a second sync engine — rejected: needs our own concurrency control on files (ETags), duplicates CloudKit work, doubles the conflict surface.

## Decision

Option 2.
- **R1:** local encrypted DB is the source of truth; manual `.cwbackup` export through the system document picker to any location (including iCloud Drive and Google Drive *via Files providers*, without any SDK); restore from file + phrase. Onboarding storage step shows only "On this iPhone" (OQ-05: hide vs. "coming soon").
- **R2:** CloudKit private DB = the only sync transport. Backup destinations (iCloud Drive folder, WebDAV, optionally Google Drive appDataFolder) implement `BackupDestination` only.
- Device (iCloud/Finder) backups include the ciphertext wallet by default (OQ-06).

## Rationale

- Delivers a genuinely complete, private, offline 1.0 without accounts or SDKs.
- The Files picker already reaches iCloud Drive, Google Drive and NAS apps that expose File Provider extensions — users get "cloud backup" in 1.0 at zero integration cost.
- One sync engine keeps conflict semantics single-sourced.

## Consequences

- (+) Small 1.0 scope; no network code in R1; "Data Not Collected" label.
- (−) No automatic backup in 1.0 → risk of users never backing up (mitigated by reminders, FR-104; RISK-05).
- (−) Prompt's onboarding provider choice is deferred — **owner approval needed** (OQ-05).
- (−) Google Drive users get automatic backup only if R2 justifies it.
