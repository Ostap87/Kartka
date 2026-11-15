# Kartka

**Kartka** (Ukrainian *картка*, "card") is a free, private, offline-first wallet for iPhone that stores loyalty cards, gift cards, coupons and boarding passes. All card data is encrypted on the device with keys only the user holds. No server, account, ads or tracking.

*Working name until 2026-11-15: "Card Wallet". The original Stage 0 prompt and the frozen SPIKE-01 packages still use that name as historical documents.*

> **Status: Stage 0 (specification and architecture) approved. Stage 1 has started with a platform spike only. No production app code exists yet.**

## Where things are

| Path | What it is |
|---|---|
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
| [`Spikes/PasscodeProbe/`](Spikes/PasscodeProbe/README.md) | SPIKE-01 throwaway test app (revision 3.1). Not product code |
| `Spikes/_packages/` | Frozen, checksummed packages of every spike revision |
| [`Spikes/REVISION-3-CHANGE-LIST.md`](Spikes/REVISION-3-CHANGE-LIST.md) | Spike review, changes and known-answer-vector provenance |

## Current gate

| Gate | Status |
|---|---|
| Architecture and ADR-001…008 | Accepted |
| SPIKE-01 revision 3.1 | Accepted for Mac build; package frozen (ZIP SHA-256 `cc99f8aa6b7d9d201ba54d5bac19f7b0e650afeb467530c6822d8d370b5ee229`) |
| Mac build + all known-answer tests on two iPhones | Pending |
| Physical-device experiments | Blocked until the build and test results are reviewed |
| Production cryptography | Blocked |

## Integrity

The files under `Spikes/` are checked by SHA-256 lists. `.gitattributes` keeps LF line endings and treats the archives and wordlist as binary, so checksums stay valid after a clone on any OS.

## License

No license has been chosen yet; see `docs/OPEN_QUESTIONS.md`, OQ-22. Until one is added, all rights are reserved.
