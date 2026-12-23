# Kartka

**Kartka** (Ukrainian *картка*, "card") is a free, private, offline-first wallet for iPhone that stores loyalty cards, gift cards, coupons and boarding passes. All card data is encrypted on the device with keys only the user holds. No server, account, ads or tracking.

*Working name until 2026-11-15: "Card Wallet". The original Stage 0 prompt and the frozen SPIKE-01 packages still use that name as historical documents.*

> **Status: Stage 0 (specification and architecture) approved. Stage 1 has started with a platform spike only. The first product packages (barcodes, contact card) exist; there is no app, encryption or storage code yet.**

## Where things are

| Path | What it is |
|---|---|
| [`docs/HANDOFF.md`](docs/HANDOFF.md) | **Start here to continue the project**: full state, decisions, rules, evidence and next steps, with a prompt for a new AI session |
| [`docs/REVIEW-2026-12-23.md`](docs/REVIEW-2026-12-23.md) | Product, architecture and code review of 2026-12-23, with the owner's decisions and what was done (§0) |
| [`TestVectors/`](TestVectors/) | Crypto test vectors for the formats of `docs/SECURITY.md` and their generator (Node.js, independent of the Swift code). Test values only |
| [`CLAUDE.md`](CLAUDE.md) | Engineering rules, current stage, approval gates |
| [`docs/SPEC.md`](docs/SPEC.md) | Requirements, user journeys, acceptance criteria |
| [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md) | Modules, persistence, barcodes, crypto, sync, verified platform facts |
| [`docs/SECURITY.md`](docs/SECURITY.md) | Normative crypto formats and the recovery model (§6) |
| [`docs/THREAT_MODEL.md`](docs/THREAT_MODEL.md) | Assets, attackers, threats, accepted residual risks |
| [`docs/DATA_MODEL.md`](docs/DATA_MODEL.md) | Fields, SQLite schema, export formats |
| [`docs/TEST_PLAN.md`](docs/TEST_PLAN.md) | Unit, UI, security and device tests |
| [`docs/RELEASE.md`](docs/RELEASE.md) | Signing, TestFlight, App Store readiness |
| [`docs/ADR/`](docs/ADR/README.md) | Architecture decision records ADR-001…ADR-008 |
| [`docs/OPEN_QUESTIONS.md`](docs/OPEN_QUESTIONS.md), [`docs/RISK_REGISTER.md`](docs/RISK_REGISTER.md) | Open decisions and risks |
| [`docs/spikes/`](docs/spikes/SPIKE-01-passcode-removal.md) | SPIKE-01 protocol and the Mac/device validation procedure |
| [`docs/PROMPT-stage0-v2.md`](docs/PROMPT-stage0-v2.md), [`docs/source/`](docs/source/) | The original Stage 0 prompt and product description (PDF, Ukrainian) |
| `Packages/CWBarcode/` | Product code: EAN-13, EAN-8, UPC-A, Code 39 and ITF encoders with check digits. Pure Swift, tested in CI, decoded back by an independent reader (zbar) |
| `Packages/CWImportExport/` | Product code: bounded CSV reader and writer (RFC 4180), JSON and CSV item exchange, and reading of Apple Wallet pass files: a hardened in-memory ZIP reader, a DEFLATE decoder checked against zlib, and `pass.json` parsing (the pass signature is not checked here; that needs PassKit on a device). Pure Swift, tested in CI |
| `Packages/CWDomain/` | Product code: canonical CBOR codec (checked against the RFC 8949 examples), wallet item model, payload validation, normalization, duplicate detection, and the contact card with its vCard codec (SPEC §5.12a). Pure Swift, tested in CI; item filtering, sorting and search; the receipt model and the scanner that finds a date and a total in recognized receipt text (SPEC §5.12b) |
| [`Spikes/PasscodeProbe/`](Spikes/PasscodeProbe/README.md) | SPIKE-01 throwaway test app (revision 3.2). Not product code |
| `Spikes/_packages/` | Frozen, checksummed packages of every spike revision |
| [`Spikes/REVISION-3-CHANGE-LIST.md`](Spikes/REVISION-3-CHANGE-LIST.md) | Spike review, changes and known-answer-vector provenance |

## Current gate

| Gate | Status |
|---|---|
| Architecture and ADR-001…008 | Accepted |
| SPIKE-01 revision 3.2 | Current package (ZIP SHA-256 `982677a94a59496785851cd1ad0e2539a0779f82c29a98f506f7937915d8d4c8`). Builds in CI with Xcode 26 and passes its 28 launch self-tests in the Simulator |
| Mac build + all known-answer tests on two iPhones | Pending |
| Physical-device experiments | Blocked until the build and test results are reviewed |
| Production cryptography | Blocked |

## Integrity

The files under `Spikes/` are checked by SHA-256 lists. `.gitattributes` keeps LF line endings and treats the archives and wordlist as binary, so checksums stay valid after a clone on any OS.

## License

No license has been chosen yet; see `docs/OPEN_QUESTIONS.md`, OQ-22. Until one is added, all rights are reserved.
