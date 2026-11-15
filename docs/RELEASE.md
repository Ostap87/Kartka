# Card Wallet — Release & App Store Readiness

| | |
|---|---|
| Document | RELEASE.md |
| Version | 1.0 (Stage 0 baseline, approved 2026-11-07) |
| Date | 2026-11-07 |
| Status | Planning document; items marked **[re-verify]** must be checked against Apple's live documentation at Stage 3 start |

Apple changes requirements frequently. This plan reflects the Stage 0 research (ARCHITECTURE §25, F-01, F-15, F-16). Nothing here substitutes for reading the current App Review Guidelines and App Store Connect Help at submission time.

---

## 1. Apple Developer Program

| Item | Plan |
|---|---|
| Membership | Apple Developer Program, annual fee (USD 99 at time of writing **[re-verify]**) |
| Enrollment type | **Organization** (requires D-U-N-S number; seller name = legal entity) vs **Individual** (seller name = personal name). Decision (OQ-25, 2026-11-07): **Organization, conditional on a legal entity existing**; otherwise the owner explicitly chooses Individual. Must be settled before the first TestFlight upload |
| Account holder | Product owner; 2FA mandatory; at least one Admin backup user |
| EU DSA trader status | Must be declared to distribute in the EU; a trader's address, phone, email are shown on the EU product page [F-16]. Decide trader/non-trader with the account type (OQ-25) |
| Agreements | Free Apps agreement only (no paid apps/IAP) — no banking/tax forms required for a free app **[re-verify]** |

## 2. App Store Connect setup

| Item | Value / plan |
|---|---|
| Bundle ID | `com.<org-reverse-domain>.cardwallet` (OQ-25, **not yet chosen**); explicit App ID. Permanent: it scopes Keychain items, so changing it after users exist strands their device keys |
| Capabilities (R1) | none beyond default; Associated Domains: no; App Groups: only if the Share Extension ships (OQ-14) |
| Capabilities (later) | iCloud/CloudKit (R2), Push Notifications for CloudKit silent pushes (R2), Wallet/Pass Type ID (F) |
| SKU | `CARDWALLET-IOS` |
| Primary language | English (U.S.); localization: Ukrainian |
| Category | Primary: Utilities; Secondary: Lifestyle (OQ-26 Finance is inappropriate — no payments) |
| Price | Free, no IAP in R1 |
| Availability | All territories except where legal review says otherwise (export rules, France declaration only relevant if non-OS crypto ships [F-15]) |
| Age rating | Complete the updated questionnaire (new 13+/16+/18+ tiers) [F-16]; expected rating 4+ |
| Support URL | Required — static page (e.g. GitHub Pages) with FAQ, contact email, recovery-phrase guidance |
| Marketing URL | Optional |
| Privacy Policy URL | Required — same static site, uk + en |

## 3. Signing

| Asset | Owner | Storage |
|---|---|---|
| Apple Development certificate(s) | Each developer | Login keychain; Xcode automatic signing for Debug |
| Apple Distribution certificate | Account holder/Admin | Exported `.p12` in password manager; **CI**: App Store Connect API key + Xcode cloud signing, or encrypted secret in CI |
| App Store Connect API key | Admin | CI secret store; role "App Manager" minimum |
| Pass Type ID certificate (F) | Never on developer laptops; HSM/KMS in signing service | ARCHITECTURE §19 |

Policy: Release builds signed only in CI from a tagged commit; local machines build Debug only.

## 4. Provisioning

| Profile | Use | Notes **[re-verify limits]** |
|---|---|---|
| Development (automatic) | Daily development on registered devices | Up to 100 devices per device type per membership year |
| Ad Hoc | Rarely; prefer TestFlight | Counts against the same device limit |
| App Store | TestFlight + App Store | Created by Xcode/CI |

**Personal-device installation workflow** (prompt §17.5):
- With the paid program: install Debug builds via Xcode on registered devices; profiles valid for one year. Prefer TestFlight internal testing for day-to-day use on personal phones — no device registration, builds valid 90 days.
- With a free Apple ID ("Personal Team"): builds expire after 7 days and capabilities such as iCloud are unavailable **[re-verify]** — acceptable only for early Stage 1 experiments, not for anyone's real wallet data.
- **Warning for dogfooding:** a Debug build and a Release build share the bundle ID only if configured so; we use a separate bundle ID suffix `.dev` for Debug so a developer's real wallet (TestFlight/App Store build) is never touched by Debug builds or test hooks.

## 5. Build configurations

| Config | Bundle ID | Test hooks | Optimization | Logging | Use |
|---|---|---|---|---|---|
| Debug | `…cardwallet.dev` | `CW_TEST_HOOKS` on | -Onone | verbose, still private | Development |
| UITest | `…cardwallet.dev` | on (software key store, seeding) | -O | private | CI UI tests |
| Release | `…cardwallet` | **off** (CI verifies absence) | -O, whole module, dead-strip | private, minimal | TestFlight, App Store |

Settings: Swift 6 language mode, strict concurrency complete, warnings as errors in CI, `ENABLE_USER_SCRIPT_SANDBOXING = YES`, bitcode N/A, `DEAD_CODE_STRIPPING = YES`, asset catalog compiler optimization "space". Build with Xcode 26+ / iOS 26 SDK minimum as required for uploads since 2026-04-28; use the current Xcode (27) once stable for the team [F-01].

Versioning: `CFBundleShortVersionString` semantic (1.0.0); `CFBundleVersion` = monotonically increasing CI build number.

## 6. Export compliance

Assessment basis [F-15, **legal review required — OQ-27**]:
- The app uses encryption to protect user data (AES-256-GCM, HKDF, PBKDF2, ECIES, SHA-256).
- **All cryptography is provided by Apple's operating system** (CryptoKit, CommonCrypto, Security framework). No cryptographic library is bundled (ADR-001 chose system SQLite + CryptoKit rather than SQLCipher, partly for this reason).
- Apple's current guidance treats encryption that is limited to what is built into the OS as exempt from documentation upload; the expected answer path is "uses only encryption within Apple's operating system", with `ITSAppUsesNonExemptEncryption` set accordingly in Info.plist so each upload doesn't prompt **[re-verify exact key value and questionnaire wording]**.
- If a non-OS crypto library is ever added (e.g. SQLCipher for Stage 8, libsodium for Argon2), the answers change: `ITSAppUsesNonExemptEncryption = YES`, possible French encryption declaration for distribution in France, and a BIS self-classification analysis (mass-market 5D992.c; annual report likely not required for a complete end-user app under 15 CFR 740.17(e)(3), but Apple/BIS pages still say "might") [F-15].
- Record the decision and the questionnaire answers in this file at Stage 3 (AC-307).

## 7. Privacy declarations

### 7.1 App Privacy ("nutrition label")
- R1 target: **"Data Not Collected"** — the developer receives no data: no analytics, no crash SDK, no accounts, no network. Apple's opt-in diagnostics are Apple's, not ours **[re-verify how Apple treats Organizer crash logs for the label]**.
- R2+: CloudKit data lives in the user's own iCloud and is E2E encrypted; Google Drive/WebDAV are user-chosen destinations — re-evaluate the label wording at each stage. Relay/sharing (F) likely requires declaring identifiers/user content as "not linked"/"linked" — reassess then.

### 7.2 Privacy manifest (`PrivacyInfo.xcprivacy`)
Required for required-reason API usage [F-16]. Expected R1 entries **[verify reason codes against Apple's list at implementation]**:

| API category | Our use | Reason (to confirm) |
|---|---|---|
| `NSPrivacyAccessedAPICategoryUserDefaults` | Lock timeout, layout prefs | App-only access |
| `NSPrivacyAccessedAPICategorySystemBootTime` | Monotonic time for auto-lock (`systemUptime`) | Measuring elapsed time within the app |
| `NSPrivacyAccessedAPICategoryFileTimestamp` | Snapshot retention by date | Files in app container |
| `NSPrivacyAccessedAPICategoryDiskSpace` | Check free space before backup/restore | Write-before-check |

`NSPrivacyTracking = false`, `NSPrivacyTrackingDomains = []`, `NSPrivacyCollectedDataTypes = []`.

### 7.3 Permission usage strings (uk + en)

| Key | Release | Text (en draft) |
|---|---|---|
| `NSCameraUsageDescription` | R1 | "Card Wallet uses the camera to scan barcodes and card numbers. Images are processed on your iPhone and are not uploaded." |
| `NSFaceIDUsageDescription` | R1 | "Face ID unlocks your encrypted wallet." |
| Photos | — | **Not requested**: `PhotosPicker` runs out of process |
| Notifications | R1 | Runtime prompt, shown only when the user enables an expiry reminder (no Info.plist string) |
| `NSLocalNetworkUsageDescription` | R2 | "Needed to back up to a NAS on your local network." |
| Location | F | Only for nearby-store feature; when-in-use + region monitoring per Apple rules |

### 7.4 Privacy policy (draft outline, uk + en)
What is stored (card data, images, notes — on device, encrypted); what stays local (everything in R1); encryption (algorithms, user-held keys, recovery phrase, no escrow); external providers (R2: iCloud/Google/WebDAV only if the user enables them; they see encrypted files and account metadata); transmitted information (none in R1); backups (user-chosen location, encrypted); deletion (in-app delete, Reset; cloud copies must be deleted in the provider too); third-party limitations (Apple/Google policies apply to their services); contact; children (not directed at children); changes to the policy.

## 8. App Review readiness

- **Review notes:** "No account or login is required. On first launch tap 'Create wallet'. The recovery phrase screen can be skipped with 'Remind me later' for review. To populate sample data: Settings → Help → Add sample cards (adds clearly fictional cards, e.g. 'Demo Grocery'). Scanning can be tested with the barcodes on the attached PDF. The app makes no network connections."
- **Demo data:** built-in fictional sample set; numbers are synthetic with valid checksums; logos are monograms; no real retailer names (avoids 5.2 trademark issues) — e.g. "Demo Market", "Sample Pharmacy".
- **Test sheet:** PDF attachment with each symbology for the reviewer.
- **Permission explanations:** pre-permission screens before camera and notifications.
- **Guideline risk areas** (RISK-15/16): 4.3 Spam (crowded category — emphasize privacy/offline differentiation in metadata), 5.2 Intellectual Property (no third-party logos/names in screenshots or bundled assets), 2.1 completeness (no placeholder "coming soon" features in 1.0 UI — storage options other than "On this iPhone" are hidden, not disabled; OQ-05), 5.1.1 data collection (consistent with label), 2.5.x use of public APIs only.

## 9. TestFlight

- Internal testing (team, up to 100 testers **[re-verify]**) from Stage 1 for dogfooding — note the 90-day build expiry.
- External testing (Stage 3): beta review required for the first build; public link with tester cap; ≥ 2 weeks and ≥ 20 testers before submission (AC-308). Feedback via TestFlight screenshots (warn testers to avoid real card numbers in screenshots).
- TestFlight is beta distribution, not production; data in TestFlight builds uses the production bundle ID so testers keep their wallet when moving to the App Store release — format compatibility from the first external build is therefore **mandatory** (no "beta format" resets).

## 10. App Store metadata & assets

| Asset | Requirement |
|---|---|
| App name | "Card Wallet" availability to be checked; fallback names (OQ-28) |
| Subtitle, keywords, description, promotional text | uk + en; no competitor names in keywords (guideline) |
| Screenshots | Required sizes for current iPhones **[re-verify sizes]**; fictional demo data; light + dark; uk + en sets |
| App icon | 1024×1024, no transparency; light/dark/tinted variants for iOS 18+ |
| App preview video | Optional, recommended (checkout in 1 tap) |
| What's New | Per release |
| Copyright | Legal entity/year |

## 11. Production release checklist

**Code & quality**
- [ ] All Stage 1–2 acceptance criteria pass on RC build (AC-301)
- [ ] Physical device matrix complete (AC-302); retail scanner tests (AC-303)
- [ ] Zero open P0/P1; P2 triaged
- [ ] Performance budgets met (AC-114); install size measured (AC-309)
- [ ] Accessibility audit + VoiceOver journeys (AC-112)
- [ ] uk/en complete, reviewed by native speakers (AC-113)

**Security & privacy**
- [ ] MASVS checklist with evidence (AC-304); external review findings closed (OQ-23)
- [ ] Network inspection: zero unexpected connections (AC-305)
- [ ] Container extraction test (AC-111), log sentinel scan, binary has no test hooks
- [ ] Privacy manifest accurate; App Privacy label "Data Not Collected"; privacy policy live (AC-306)
- [ ] Export compliance answers recorded (AC-307)
- [ ] Dependency scan clean; THIRD_PARTY_NOTICES complete

**Store**
- [ ] Metadata, screenshots, icon (uk/en); support + privacy URLs live
- [ ] Age rating questionnaire; DSA trader status; availability
- [ ] Review notes + demo data + test sheet (AC-310)
- [ ] TestFlight external beta completed (AC-308)

**Operations**
- [ ] Release tagged in git; build number recorded; dSYMs archived
- [ ] Phased release enabled (7-day rollout) with pause criteria: any data-loss report, crash rate > 0.5% sessions
- [ ] Rollback plan: no server ⇒ "rollback" = expedited bug-fix release; data formats must remain readable by the previous version for at least one release (no format bumps in x.y.z patches)
- [ ] Support inbox monitored; FAQ for recovery phrase published
