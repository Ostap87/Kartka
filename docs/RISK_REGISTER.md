# Card Wallet — Risk Register

| | |
|---|---|
| Version | 0.1 · 2026-11-07 |
| Scale | Probability (P) and Impact (I): 1 very low – 5 very high. Severity = P × I: **Critical ≥ 15**, High 10–14, Medium 5–9, Low ≤ 4 |
| Review | At each stage gate and before each App Store submission |

Sorted by severity.

| ID | Category | Risk | P | I | Sev | Mitigation | Owner decision |
|---|---|---|---|---|---|---|---|
| RISK-01 | Product / data | **Users lose recovery phrase and device ⇒ permanent data loss**, leading to bad reviews and support burden | 4 | 4 | **16 Critical** | Clear onboarding, phrase re-display (OQ-04), backup reminders, device-backup inclusion (OQ-06), phrase confirmation | OQ-03, OQ-04, OQ-06 |
| RISK-02 | Technical | **Barcode not readable by retail scanners** (screen glare, module width, 1D lasers on OLED) | 3 | 5 | **15 Critical** | Integer-pixel rendering, generous quiet zones, brightness boost, real-scanner test matrix (AC-303), "Show original" fallback | No |
| RISK-03 | Security | **Implementation flaw in in-house crypto framing / CBOR / ZIP parser** (nonce reuse, AAD omission, parser bug) | 2 | 5 | 10 High | Single sealing API, test vectors, fuzzing, code review rules, external review (OQ-23) | OQ-23 budget |
| RISK-04 | Product | **Scope creep from future modules** (sync, sharing, web, AI) delays 1.0 | 4 | 3 | 12 High | Stage gates; out-of-scope list; ADR-004 local-only 1.0 | OQ-05, OQ-13 |
| RISK-05 | Data | **Users never create a backup** (manual-only in 1.0) | 4 | 3 | 12 High | Reminders after N changes/days, last-backup indicator, device-backup inclusion, R2 automatic backup | OQ-06 |
| RISK-06 | Technical | **Data corruption / failed migration** loses wallet | 2 | 5 | 10 High | WAL + FULL sync, transactional migrations with snapshots, quarantine, kill-tests, fixture DBs per version | No |
| RISK-07 | UX | **Lock friction at checkout** (Face ID prompt every time with "Immediately") slows the 2-tap goal | 3 | 3 | 9 Medium | Default 1 min timeout; Face ID is near-instant; pinned/recents | OQ-21 |
| RISK-08 | Legal / App Store | **Trademark / IP issues** from brand logos, store names in screenshots, or Wallet passes impersonating brands (Guideline 5.2) | 3 | 3 | 9 Medium | No bundled logos (OQ-09), fictional demo data, Wallet export deferred (OQ-10) | OQ-09, OQ-10 |
| RISK-09 | Technical | **UPC-A/EAN-13 and Code 39 variants mis-handled** (format detection, leading zeros, checksum variants) | 3 | 3 | 9 Medium | Domain rules FR-041–043, leading-zero corpus, render→decode tests | No |
| RISK-10 | Platform | **Apple platform changes** (new SDK requirements, API deprecations, review rules) between Stage 0 and 1.0 | 3 | 3 | 9 Medium | Re-verify ARCH §25 facts at each stage start; track Apple "Upcoming requirements" | No |
| RISK-11 | Security / UX | **Secure Enclave key invalidation** (passcode removed, device restore, OS migration) locks users out | 2 | 4 | 8 Medium | `.userPresence` (not biometryCurrentSet), recovery flow, clear error screen, tests 5.3 | OQ-19 |
| RISK-12 | Technical (R2) | **Google Drive integration** cost: OAuth project, undocumented quota/cross-client behavior [F-12], token handling | 3 | 2 | 6 Medium | Backup-only role; spike before commitment; Files-provider route available in 1.0 | ADR-004 |
| RISK-13 | Technical (R2) | **Sync merge bugs** cause divergence or conflict floods | 2 | 4 | 8 Medium | CRDT with property-based tests, 3-device soak, conflict policies | No |
| RISK-14 | Performance | **Install size > 20 MB** (assets, zxing-cpp, localization) | 2 | 2 | 4 Low | No bundled fonts/logos, size check per RC, dependency size measurement | OQ-16 |
| RISK-15 | App Store | **Guideline 4.3 (spam / saturated category) rejection** — many wallet apps exist | 2 | 4 | 8 Medium | Clear differentiation (E2E, offline, no tracking) in metadata and review notes; original design | No |
| RISK-16 | App Store | **Guideline 2.1 incompleteness** from placeholder features ("coming soon" storage options) | 2 | 3 | 6 Medium | Hide unbuilt features (OQ-05) | OQ-05 |
| RISK-17 | Compliance | **Export compliance misclassification** | 2 | 3 | 6 Medium | OS-only crypto (ADR-001), legal review (OQ-27) | OQ-27 |
| RISK-18 | Privacy | **Privacy label/policy drift** from actual behavior (e.g. a later feature adds network calls) | 2 | 4 | 8 Medium | Network inspection every RC (AC-305), static no-network rule in R1, label review per stage | No |
| RISK-19 | Security | **Recovery phrase captured** by screenshots/photo backups during onboarding | 3 | 4 | 12 High | Capture detection, advice copy, phrase replacement + root rotation | No |
| RISK-20 | Product | **Competitor migration not possible** (no exports) reduces switching | 4 | 2 | 8 Medium | Fast manual/scan entry, CSV mapping, ask testers for real exports | OQ-08 |
| RISK-21 | Team / process | **Single-developer bus factor** and AI-generated code quality | 3 | 3 | 9 Medium | CLAUDE.md rules, ADRs, mandatory tests, small PRs, review before merge | No |
| RISK-22 | Technical | **DataScanner/Vision regressions** on specific iOS versions or symbologies | 2 | 3 | 6 Medium | AVFoundation fallback, device matrix, symbology test sheet | No |
| RISK-23 | Business | **Operating costs for future services** (relay, signing) contradict "free" | 2 | 3 | 6 Medium | Prefer CKShare (OQ-18), defer signing (OQ-10); any paid tier only for optional infrastructure | OQ-10, OQ-18 |
| RISK-24 | Security (F) | **Web app code-delivery trust** (T-31) | 2 | 5 | 10 High | CSP/SRI/reproducible builds; consider shipping web app only after review | Stage 6 |
| RISK-25 | Legal | **EU DSA trader disclosure** publishes personal contact data if individual account | 3 | 2 | 6 Medium | Organization account (OQ-25) | OQ-25 |
| RISK-26 | Technical | **SQLCipher 5 / dependency churn** if a later stage adopts SQLCipher | 2 | 2 | 4 Low | Not used in R1; pin major version if adopted | No |

## Top risks requiring owner attention now

1. **RISK-01 / RISK-05** — data-loss posture: decide OQ-03, OQ-04, OQ-06.
2. **RISK-02** — budget physical scanner testing (access to stores or used scanners) for Stage 1–3.
3. **RISK-04** — confirm local-only 1.0 (OQ-05) and that widgets/Watch stay out (OQ-13).
4. **RISK-03 / RISK-19** — approve external security review (OQ-23).
