# CLAUDE.md — Kartka

Privacy-first, offline-first iPhone wallet for loyalty/membership/gift cards, coupons and boarding passes. Native Swift + SwiftUI. No server, no account, no analytics. All wallet data is AES-256-GCM encrypted on device with user-held keys.

**Continuing the project in a new session:** read `docs/HANDOFF.md` first (full state, decisions, rules, evidence, next steps) and keep it current.

**Source of truth:** `docs/SPEC.md` (requirements, IDs), `docs/ARCHITECTURE.md`, `docs/SECURITY.md` (normative crypto formats), `docs/DATA_MODEL.md`, `docs/TEST_PLAN.md`, `docs/ADR/`. If code and docs disagree, stop and ask — do not silently pick one.

## Current stage

**Stage 0 approved by the product owner on 2026-11-07** (ADR-001…007 Accepted; P0 open questions decided as recommended, with OQ-25 conditional; see `docs/OPEN_QUESTIONS.md`). **ADR-008 (recovery model: the phrase encodes the root key) Accepted 2026-11-07 with amendments (a)–(c).** Normative recovery spec: `docs/SECURITY.md` §6.

**Stage 1 approved (2026-11-07). First task: [SPIKE-01](docs/spikes/SPIKE-01-passcode-removal.md)**, an isolated throwaway platform spike on physical iPhones. Its source is in `Spikes/PasscodeProbe/` (standalone app; it compiles in CI and passes its launch self-tests in the Simulator, but has **never run on a device**). Revision 3.2 (`Spikes/_packages/PasscodeProbe-rev3.2.zip`) is the current package for the Mac build; do not edit packaged files. Every push that touches `Spikes/PasscodeProbe/` is built by GitHub Actions (results on the `ci-logs` branch); CI is a pre-check, not device evidence. Any change needs a new revision with new checksums. Build fixes on the Mac must not touch security settings or `SpikeVectors.swift`. Mac and device runs follow `docs/spikes/SPIKE-01-MAC-VALIDATION.md`. Next milestone: clean Xcode build + `KAT summary | ALL PASS` on both iPhones; no device experiment before that. Never copy spike code into the product.
- Do **not** implement the recovery mechanism (phrase recovery, re-enrolment, phrase replacement) until SPIKE-01 results are recorded and F-22…F-24 in `docs/ARCHITECTURE.md` §25 are updated.
- Never weaken iOS file protection or Keychain accessibility to make a recovery path work.
- Approval of an ADR never waives a security test in `docs/TEST_PLAN.md`.

**While SPIKE-01 waits for a Mac or a Developer account (owner, 2026-11-23):** work continues on code that needs no device evidence and no key handling: `Packages/CWBarcode` (1D encoders, check digits), `Packages/CWDomain` (models, validation, canonical CBOR, item record codec, listing and search, vCard contact card, receipt model and receipt text scanner) and `Packages/CWImportExport` (CSV and JSON exchange, hardened ZIP reader, DEFLATE decoder, `pass.json` parsing). Everything still to verify on devices, with accounts or by specialists is listed in `docs/PENDING_VERIFICATION.md`; keep it up to date. They are pure Swift, have no dependencies, and are tested by GitHub Actions (`.github/workflows/packages-test.yml`, results on the `ci-logs-packages` branch). Encryption, key storage, recovery, persistence of real data and anything that needs the spike results stay blocked.

Every later stage needs explicit approval before it starts (see `docs/SPEC.md §18`, prompt §19).

## Technology stack

- Swift 6 language mode, strict concurrency = complete, warnings as errors.
- SwiftUI + Observation (`@Observable`); UIKit only via small representables (scanner, document picker).
- Minimum iOS: 18.0 (proposed, ADR-006). Build with the current Xcode (≥ 26 SDK required for uploads).
- Persistence: system SQLite via thin internal wrapper; app-layer AEAD records (ADR-001). No SwiftData/Core Data.
- Crypto: CryptoKit, CommonCrypto (PBKDF2 only), Security framework (Secure Enclave, Keychain). Nothing else.
- Vision / VisionKit (DataScanner) / AVFoundation for scanning; Core Image + in-house encoders for rendering.
- Tests: Swift Testing for unit/integration, XCTest/XCUITest for UI and performance.
- Third-party dependencies: **none** without an ADR and owner approval (ADR-007).

## Module boundaries

Local Swift packages: `CWDomain` → `CWCrypto` → `CWSecurity`, `CWPersistence`, `CWBarcode`, `CWCapture`, `CWImportExport`, `CWPlatform`, (`CWSync` later) → `CWUI` → app target (composition root).
- `CWDomain` imports Foundation only. No package except `CWUI`/app imports SwiftUI.
- UI talks to protocols, never to SQLite, Keychain or CryptoKit directly.
- Only `CWCrypto` calls CryptoKit/CommonCrypto. Only `CWSecurity` touches Keychain, Secure Enclave, LocalAuthentication.

## Coding conventions

- Value types for the domain (`struct`, `Sendable`, `Codable`); `final class`/`actor` for services.
- Naming: Swift API Design Guidelines; types `UpperCamelCase`, protocols describe capability (`BarcodeDetecting`, `RecordStoring`); test files `<Type>Tests.swift`; requirement IDs referenced in test names where applicable (`@Test("FR-042 leading zeros preserved")`).
- Card numbers and barcode payloads are `String`/`Data` — never `Int`/`Double`. Money is `Decimal` + ISO 4217.
- Date-only values use `LocalDate`, not `Date`.
- All user-facing strings in String Catalogs (uk + en). No literal UI strings.
- `fatalError`/`precondition` only for programmer errors.

## Dependency injection

Initializer injection from `AppEnvironment` (composition root). No singletons, no service locators, no global mutable state. Apple singletons are wrapped behind protocols. Clocks, randomness, UUIDs and key stores are injected so tests are deterministic.

## Concurrency

Swift 6 strict concurrency. View models `@MainActor @Observable`. Mutable shared state lives in actors (`RecordStore`, `WalletIndex`, `KeyManager`). No `DispatchQueue` in new code except where an Apple API requires it. No `@unchecked Sendable` without a comment justifying it and a reviewer sign-off.

## Error handling

Typed error enums per module; errors never contain sensitive values. Map to localized `UserFacingError` at the application layer. Record-level decrypt failure ⇒ quarantine, not crash. Imports are transactional. Restores validate fully before writing.

## Security requirements (non-negotiable)

- Never log S1–S3 data (card numbers, payloads, PINs, names, notes, organizations, keys, recovery words, tokens). `os.Logger` with `privacy: .private` by default.
- Never write plaintext wallet data to disk, temp files, `UserDefaults`, caches, Spotlight, notifications, or the pasteboard (except explicit user copy with `.localOnly` + expiry).
- Never invent crypto. Formats, labels and parameters are defined in `docs/SECURITY.md`; changing them requires a format version bump and an ADR.
- Never reuse an AES-GCM nonce with a key; use the envelope APIs, not raw `AES.GCM.seal` elsewhere.
- Unlock must remain cryptographic (Secure Enclave unwrap), never a boolean check.
- R1 makes **zero network requests**. Do not add `URLSession` or networking code without an approved stage.
- No analytics, ads, tracking, crash-reporting SDKs. Ever.

## Testing requirements

- Every change ships with tests at the lowest sensible layer; bug fixes start with a failing test.
- Coverage floors: Domain/Crypto/Persistence/ImportExport ≥ 85%, overall ≥ 70%.
- Crypto changes must pass `TestVectors/crypto-v1.json`.
- UI changes: check Dark Mode, Dynamic Type AX sizes, VoiceOver labels, uk + en.
- Test data is synthetic; never commit real card numbers.

## Documentation requirements

- Architecture-relevant decisions get an ADR in `docs/ADR/` (Context, Problem, Alternatives, Decision, Rationale, Consequences).
- Update `docs/DATA_MODEL.md` with any schema/field change (field numbers are never reused).
- Never claim a feature works or is verified without evidence (test output, device run).

## Git conventions

- Branches: `stage-N/<short-topic>`; never commit directly to `main`.
- Conventional commits (`feat:`, `fix:`, `test:`, `docs:`, `refactor:`, `chore:`), referencing requirement IDs (`feat(scan): FR-042 preserve leading zeros`).
- Small PRs; CI green before merge; `Package.resolved` committed.

## Build and test commands

To be established in Stage 1 (Xcode workspace + `xcodebuild`/`swift test` invocations). Do not guess commands before the project exists.

## Prohibited shortcuts

- Skipping the approval gate for a stage.
- Storing keys in `UserDefaults`/files, or plaintext "for now".
- Disabling ATS, strict concurrency, or tests to make a build pass.
- `try!`, force unwraps on external input, numeric parsing of card numbers.
- Adding a dependency "temporarily".
- Shipping test hooks (`CW_TEST_HOOKS`) in Release.
- Auto-accepting OCR results, silently overwriting cards on import/merge, or silently discarding sync conflicts.
- Claiming App Store/Apple API behavior without checking current documentation.
