# PROMPT-stage0-v2.md

# CARD WALLET
## Product Definition, Architecture & Engineering Specification

**Project:** Card Wallet  
**Document:** Stage 0 — Product & Architecture Definition  
**Version:** 2.0  
**Status:** Initial architecture proposal — requires product owner approval  
**Target platform:** Apple iOS  
**Primary language:** Swift  
**UI framework:** SwiftUI  
**Distribution:** Apple App Store, TestFlight  
**Development assistant:** Claude Code

---

# 1. YOUR ROLE AND WORKING PRINCIPLES

You are the Lead Software Architect, Principal iOS Engineer, Security Architect, and Technical Product Lead responsible for designing a production-grade digital wallet application.

You must approach this project as a real product intended for public distribution through the Apple App Store.

Your responsibility is not simply to implement features. You must design a secure, maintainable, reliable, intuitive, and scalable product that can be developed incrementally and maintained for years.

## Critical instruction: Stage 0 only

**DO NOT WRITE APPLICATION CODE YET.**

Do not:
- Create Swift source files.
- Implement UI screens.
- Implement database schemas in application code.
- Install dependencies.
- Generate a complete Xcode application.
- Start implementing any product functionality.
- Proceed to Stage 1 without explicit approval.

Your first responsibility is to analyze the requirements, identify architectural decisions, investigate technical limitations, resolve contradictions, and produce the documentation required to start development safely.

Do not blindly accept every technical decision in this document. Challenge assumptions when necessary and provide technically justified alternatives.

When a requirement is technically impossible, unsupported by Apple APIs, insecure, or incompatible with another requirement, explicitly identify the issue and propose a solution.

Do not silently remove or weaken requirements.

## Working principles

1. Security and data integrity take priority over implementation convenience.
2. Native iOS experience takes priority over cross-platform abstractions.
3. Offline functionality is a fundamental product requirement.
4. Avoid unnecessary backend infrastructure.
5. Minimize third-party dependencies.
6. Prefer stable, documented, well-maintained technologies.
7. Avoid overengineering the first release.
8. Every feature must have measurable acceptance criteria.
9. Every architectural decision must have documented reasoning.
10. Never claim a feature is implemented or supported without evidence.

The product owner must approve Stage 0 deliverables before implementation begins.

---

# 2. PRODUCT VISION

## 2.1 Product description

Card Wallet is a free, privacy-focused, offline-first digital wallet for iPhone.

It allows users to store, organize, scan, display, import, export, and securely back up:

- Loyalty cards.
- Membership cards.
- Gift cards.
- Coupons and promotional codes.
- Boarding passes.

Card Wallet is intended as an alternative to Stocard, SuperCards, and mobile-pocket.

The application should provide a significantly better experience in three areas:

1. Privacy: users retain control of their personal card data.
2. Reliability: cards remain available without an internet connection.
3. Simplicity: displaying a card at checkout requires minimal interaction.

The product should feel like a native Apple application rather than a web application wrapped in an iOS interface.

## 2.2 Product positioning

**A private digital wallet that belongs to the user.**

Core principles:
- No advertisements.
- No tracking.
- No mandatory account.
- No mandatory subscription.
- No mandatory cloud service.
- No mandatory internet connection.
- No selling or sharing personal data.
- No server-side access to plaintext card information.

The core product must remain free and fully functional without cloud services.

Optional infrastructure must not compromise the basic offline experience.

## 2.3 Target users

Primary:
- People who have many physical loyalty cards.
- People who frequently use gift cards and coupons.
- People who want to replace physical cards with digital copies.
- Users who value privacy and offline access.

Secondary:
- Families sharing selected loyalty cards.
- Users migrating from other wallet applications.
- Users who want access to their cards across multiple devices.

## 2.4 Supported platforms

### Initial release
- iPhone.
- Native Swift and SwiftUI.
- App Store distribution.
- TestFlight distribution.

### Future releases
- iPad.
- Lightweight web application.
- Android (not in scope for current implementation).

Keep the domain model, encrypted data format, and synchronization protocol platform-neutral where this does not compromise the native iOS architecture.

Do not introduce unnecessary cross-platform dependencies.

---

# 3. NON-NEGOTIABLE PRODUCT PRINCIPLES

## 3.1 Offline-first

The local encrypted database is the single source of truth for the core wallet.

The following operations must work without internet access:

- Open the application.
- Authenticate locally.
- Display cards.
- Scan and add cards.
- Manually add cards.
- Edit cards.
- Delete cards.
- Search and filter.
- Display barcodes.
- View gift card balances.
- View saved coupons.
- View imported boarding passes where their offline validity permits.
- Access locally stored purchase history.
- Export local data.
- Restore from a locally available backup.

Cloud services must never be required for these operations.

## 3.2 End-to-end encryption

The application must encrypt sensitive user data before it leaves the device.

No storage provider, relay server, synchronization service, or web application backend may access plaintext card data.

Use established cryptographic standards and vetted implementations.

Permitted cryptographic technologies include:

- Apple CryptoKit.
- WebCrypto.
- A maintained cryptographic library such as libsodium, when justified.

Never implement custom cryptographic algorithms.

Encryption formats and key derivation procedures must be documented and platform-neutral.

## 3.3 Privacy by design

- No analytics SDKs.
- No advertising SDKs.
- No tracking SDKs.
- No unnecessary network requests.
- No transmission of card numbers for diagnostics.
- No plaintext sensitive information in application logs.
- No unnecessary collection of personal information.
- No background location collection.
- No mandatory user account for local functionality.

## 3.4 Small and fast

Target application installation size: below 20 MB where technically achievable.

This is an optimization target, not a security or reliability constraint.

Avoid unnecessary dependencies and bundled resources.

Define measurable performance budgets during Stage 0.

## 3.5 Native iOS experience

Use native iOS capabilities and conventions.

Prioritize:
- SwiftUI.
- Swift Concurrency.
- Vision and VisionKit.
- AVFoundation where necessary.
- PhotosUI.
- LocalAuthentication.
- CryptoKit.
- Keychain Services.
- UserNotifications.
- Core Location.
- App Intents.
- Core Spotlight.

Use only APIs compatible with the selected minimum iOS version.

## 3.6 Fast checkout experience

The primary user journey is:

Open application → select card → display barcode.

Target: no more than two user interactions from application launch to barcode display, excluding initial device authentication.

Favorites, pinned cards, recently used cards, and optimized search must support this requirement.

---

# 4. PRODUCT SCOPE AND CARD TYPES

## 4.1 Loyalty cards

Fields:
- Unique identifier.
- Store or organization name.
- Card name.
- Card number.
- One or more barcode records.
- Barcode format.
- Optional logo or image.
- Card color.
- Category.
- Tags.
- Notes.
- Favorite status.
- Created date.
- Updated date.
- Last used date.

## 4.2 Membership cards

Support membership and identification cards that use barcodes or QR codes.

Additional optional fields:
- Membership identifier.
- Membership level.
- Member name.
- Organization.
- Expiration date.

## 4.3 Gift cards

All loyalty card fields plus:
- Current balance.
- Currency.
- Optional PIN.
- Expiration date.
- Purchase date.
- Notes.

PINs must be encrypted separately or protected by the encrypted record structure.

PINs must remain hidden by default.

Balance updates must be manual in the initial release.

Do not assume access to retailer APIs.

## 4.4 Coupons

Fields:
- Store or organization.
- Promotion title.
- Promotion description.
- Discount information.
- Promo code.
- Optional barcode or QR code.
- Expiration date.
- Single-use flag.
- Used status.
- Creation date.

Allow coupons to be marked as used.

## 4.5 Boarding passes

Support importing `.pkpass` files through:
- iOS Share Sheet.
- Files application.
- Supported file-opening mechanisms.

Extract available pass information:
- Airline.
- Passenger.
- Flight number.
- Origin.
- Destination.
- Departure date.
- Boarding time.
- Seat.
- Gate.
- Terminal.
- Barcode or QR representation.

Preserve the original pass package where necessary.

Investigate expiration, signature validation, pass updates, and offline availability.

Do not claim that an imported boarding pass will remain valid after airline or gate changes.

Do not attempt to read passes directly from Apple Wallet. iOS does not provide a general API for extracting another application's stored passes.

---

# 5. APPLICATION FUNCTIONAL REQUIREMENTS

## 5.1 Home screen

Design a modern, minimal home screen.

Required capabilities:
- Card grid view.
- Card list view.
- Search.
- Favorites.
- Pinned cards.
- Recently used cards.
- Categories.
- Sorting.
- Filtering.
- Add card action.
- Quick access to card details.

Card ordering options:
- Recently used.
- Recently added.
- Alphabetical.
- Expiration date.
- Custom ordering.

The interface must remain usable with hundreds or thousands of cards.

## 5.2 Card management

Users must be able to:
- Add cards manually.
- Add cards using the camera.
- Add cards from images.
- Edit all supported fields.
- Delete cards with confirmation.
- Duplicate cards intentionally.
- Mark cards as favorites.
- Change card colors and images.
- Assign categories and tags.
- Reorder cards.

Provide undo where practical for destructive operations.

## 5.3 Barcode scanning

Support barcode recognition for:

- EAN-13.
- EAN-8.
- UPC-A.
- UPC-E.
- Code 128.
- Code 39.
- ITF.
- QR.
- PDF417.
- Aztec.
- Data Matrix.

Investigate the exact symbology support of the selected Apple APIs for the minimum deployment target.

Do not assume that VisionKit DataScanner supports every required symbology on every supported iOS version.

Use an appropriate fallback, such as Vision barcode detection or AVFoundation, when required.

Requirements:
- Camera-based scanning.
- Manual barcode entry.
- Multiple barcodes per card.
- Correct barcode format detection.
- Preservation of leading zeros.
- Validation of supported checksums.
- Manual correction of recognized values.
- Clear feedback for unsupported or invalid codes.

The scanner must work without internet access.

## 5.4 OCR

Use Apple Vision for text recognition.

Extract:
- Card numbers.
- Store names where possible.
- Coupon codes.
- Expiration dates where possible.

OCR results must never be silently accepted as verified data.

Always allow manual correction and confirmation.

## 5.5 Add from Photos and screenshots

Use PhotosUI and supported image access mechanisms.

Requirements:
- Select an image from Photos.
- Detect supported barcodes.
- Extract printed numbers using OCR.
- Allow manual cropping where necessary.
- Preview extracted information.
- Confirm before creating the card.

Request only the minimum necessary Photos permissions.

## 5.6 Checkout Mode

Provide a dedicated barcode presentation screen.

Requirements:
- Large, high-contrast barcode.
- Correct barcode dimensions and quiet zones.
- Card number displayed as readable text.
- Optional full-screen presentation.
- Pinch-to-zoom.
- Appropriate screen brightness increase.
- Restore the original brightness when leaving the screen.
- Restore brightness correctly after interruption or backgrounding.
- Prevent unnecessary automatic screen dimming while presenting a code, where supported.
- Minimal navigation controls.

Do not assume that increasing brightness guarantees barcode scanner compatibility.

Test actual barcode readability with physical retail scanners.

The application must not modify the original barcode value when scaling or rendering it.

## 5.7 Card validation

Implement:
- Barcode format validation.
- Checksum validation where applicable.
- Card number normalization for duplicate detection.
- Expiration validation.
- Invalid data warnings.

Never modify the original stored card number as part of normalization.

## 5.8 Duplicate detection

On manual entry, scanning, and import:

Detect potential duplicates using:
- Normalized card number.
- Store or organization.
- Barcode type.
- Existing record identifiers where available.

Offer:
- Merge.
- Skip.
- Keep both.

Never automatically overwrite existing cards.

---

# 6. USER EXPERIENCE AND DESIGN

Create a consistent, premium-quality native iOS interface.

## 6.1 Design principles

- Minimalist.
- Clean.
- Modern.
- Fast.
- Intuitive.
- Consistent with Apple Human Interface Guidelines.
- No unnecessary visual complexity.

The application must not look like an enterprise administration tool.

## 6.2 Required visual behavior

- Light Mode.
- Dark Mode.
- Dynamic Type.
- VoiceOver support.
- Sufficient contrast.
- Haptic feedback where appropriate.
- Native navigation.
- Consistent loading, empty, error, and success states.
- Appropriate animations without compromising performance.

## 6.3 Accessibility

All critical workflows must support:
- VoiceOver.
- Dynamic Type.
- Accessibility labels and hints.
- Accessible controls.
- Adequate contrast.
- Reduced Motion settings.

Accessibility must be tested, not merely documented.

## 6.4 Localization

Prepare the application for localization from the beginning.

Initial languages:
- Ukrainian.
- English.

All user-facing strings must use localization resources.

Do not hardcode interface text.

Use locale-aware formatting for dates, numbers, and currencies.

---

# 7. SECURITY ARCHITECTURE

Security architecture must be designed and reviewed before implementation.

Target: OWASP MASVS Level 2 as an engineering objective.

Document which MASVS controls apply, how they will be tested, and any limitations.

Do not claim formal MASVS certification.

## 7.1 Local database encryption

The local database must be encrypted at rest.

Investigate and compare:
- SQLCipher.
- A vetted encrypted database solution.
- A native database with a separately encrypted storage layer.

Consider:
- Encryption of database pages.
- WAL and journal files.
- Temporary files.
- Indexes.
- Search functionality.
- Database migration.
- Backup and restore.
- Performance.
- Application size.
- Maintenance and dependency risks.

Do not assume that iOS Data Protection alone provides database-level encryption.

Select the solution based on documented security and engineering trade-offs.

## 7.2 Key hierarchy

Design an explicit key hierarchy.

At minimum, evaluate:

1. Randomly generated high-entropy root encryption key.
2. Separate data encryption keys.
3. Key-encryption keys for wrapping data keys.
4. Device-specific key protection through Keychain.
5. Recovery-based key wrapping.
6. Group-specific keys for future shared content.

Use established authenticated encryption algorithms such as AES-256-GCM.

Define:
- Nonce generation.
- Nonce uniqueness requirements.
- Authentication tag handling.
- Key versioning.
- Key rotation.
- Key wrapping.
- Recovery procedures.

Do not reuse nonces with the same AES-GCM key.

Use standard KDFs and vetted implementations.

Do not invent a custom password-based key derivation scheme.

## 7.3 Recovery phrase

A recovery phrase must allow a user to recover encrypted wallet data on a new device without trusting the server.

Requirements:
- Use a documented, standardized mnemonic format.
- Define entropy requirements.
- Define a compatible key derivation procedure.
- Define the KDF parameters and version.
- Show the phrase during initial setup.
- Require confirmation.
- Never transmit or log the phrase.
- Never store the plaintext phrase.
- Support recovery on another supported device.
- Support recovery format versioning.

Investigate BIP-39 or another appropriate standardized approach.

Do not assume CryptoKit alone provides every required mnemonic or KDF capability.

Select vetted libraries where necessary and document their maintenance and security implications.

Clearly explain that losing both the recovery phrase and all usable device keys may result in permanent loss of encrypted data.

No hidden server-side recovery mechanism is permitted.

## 7.4 Key rotation

Design support for:
- Data encryption key rotation.
- Root key rotation.
- Device key replacement.
- Recovery phrase replacement.
- Group key rotation.

Define migration and rollback behavior.

## 7.5 Device authentication

Support:
- Face ID.
- Touch ID.
- Device passcode fallback where appropriate.

Use LocalAuthentication and appropriate Keychain access-control policies.

Authentication must not expose encryption keys to application code unnecessarily.

Distinguish between authentication authorization and actual cryptographic key availability.

## 7.6 Automatic application lock

Provide configurable options:
- Immediately.
- After 30 seconds.
- After 1 minute.
- After 5 minutes.
- After 15 minutes.

Protect the application when:
- Moving to the background.
- Switching applications.
- Returning after the configured timeout.

Hide sensitive content in application switcher previews.

## 7.7 Screenshot and clipboard privacy

iOS does not provide a universal mechanism to completely prevent screenshots.

Do not claim otherwise.

Implement reasonable privacy measures:
- Hide sensitive content in background previews.
- Avoid unnecessary clipboard usage.
- Provide a warning when copying sensitive card information.
- Where practical, offer timed clipboard clearing without overwriting newer clipboard content.
- Document screenshot limitations.

## 7.8 Data deletion

Provide:
- Delete individual cards.
- Clear selected categories.
- Delete all local wallet data.
- Remove local encryption keys.
- Remove cached content.
- Reset the application.

Explain the distinction between local deletion and deletion from cloud backups or other devices.

---

# 8. BACKUP AND STORAGE ARCHITECTURE

Keep storage and synchronization independent from the core domain model.

Define clear interfaces and responsibilities.

## 8.1 Storage modes

During onboarding, allow the user to choose:

1. Local only.
2. iCloud.
3. Google Drive.

Local only must be fully functional without account creation.

## 8.2 Primary storage

The encrypted local database remains the primary operational source of truth on every device.

Cloud providers store encrypted payloads and synchronization metadata only.

Investigate:
- CloudKit private database.
- Google Drive appDataFolder.

Do not treat CloudKit and Google Drive as equivalent technologies.

Document authentication, quotas, limitations, conflict behavior, availability, and platform compatibility for each.

## 8.3 Recommended rollout

For the initial App Store release:
- Local encrypted database.
- Manual encrypted backup.
- Backup validation.
- Backup restoration.

For subsequent releases:
- CloudKit synchronization.
- Google Drive integration where justified.
- Additional storage providers.

CloudKit should be evaluated as the preferred native Apple synchronization option.

Google Drive should not be implemented as a second synchronization engine until its complexity and product value are justified.

## 8.4 Secondary backup

Allow an optional independent backup destination:

- iCloud.
- Google Drive.
- Self-hosted Synology NAS using WebDAV.

NAS requirements:
- User-configured server URL.
- Username and password stored in Keychain.
- TLS validation.
- Support for Tailscale-accessible NAS endpoints.
- Connection health checks.
- Retry after connectivity restoration.
- No assumption that the NAS is always available.

Do not implement custom VPN functionality.

The user must configure and maintain their own Tailscale connectivity.

## 8.5 Backup modes

Provide:
- Automatic.
- Ask before backup.
- Manual only.

Automatic mode:
- Attempt backup after successful data changes.
- Check connectivity.
- Check actual backup destination availability.
- Queue pending backup work.
- Retry using an appropriate background execution mechanism.
- Display last successful backup time.
- Display pending backup count.

Do not assume that NWPathMonitor proves that a particular backup server is reachable.

Use actual destination health checks.

Respect iOS background execution limitations.

## 8.6 Backup format

Define a documented encrypted backup format.

Include:
- Format version.
- Encryption algorithm.
- Key derivation metadata.
- Nonce.
- Authentication tag.
- Encrypted payload.
- Schema version.
- Backup creation timestamp.
- Integrity validation metadata.

Never include plaintext card data or recovery phrases.

A backup must be restorable without access to the original storage provider.

---

# 9. SYNCHRONIZATION ARCHITECTURE

Synchronization is a future capability and must not delay the initial local product release.

Design the protocol during Stage 0.

## 9.1 Requirements

Support:
- Multiple devices.
- Long offline periods.
- Concurrent edits.
- Repeated event delivery.
- Out-of-order delivery.
- Deleted records.
- Device replacement.
- Key rotation.
- Recovery.

## 9.2 Change log

Evaluate an encrypted append-only change log.

Each event should have:
- Event identifier.
- Device identifier.
- Record identifier.
- Operation type.
- Encrypted payload.
- Schema version.
- Causal or ordering metadata.
- Timestamp metadata.

The server must not be trusted as the source of plaintext data or cryptographic truth.

## 9.3 Conflict resolution

The original proposal uses field-level last-writer-wins.

Do not implement this blindly.

Evaluate:
- Hybrid Logical Clocks.
- Vector clocks.
- Per-field versioning.
- Causal ordering.
- Tombstones.
- Conflict preservation.

Define deterministic merge behavior.

Specific scenarios must be documented:
- Two devices edit different fields.
- Two devices edit the same field.
- One device deletes while another edits.
- One device remains offline for months.
- Device clocks are incorrect.
- Duplicate events arrive.
- Events arrive out of order.

Do not silently discard conflicting user data.

Where automatic merging is unsafe, preserve both versions and request user resolution.

---

# 10. IMPORT AND EXPORT

## 10.1 Import

Support:
- `.pkpass`.
- CSV.
- JSON.
- Generic documented CSV format.
- Existing wallet exports where publicly available.

Investigate migration support for:
- mobile-pocket.
- SuperCards.
- Stocard.

Do not assume that proprietary formats or exports are available.

Document supported import schemas and limitations.

Requirements:
- Preview before import.
- Field mapping.
- Validation.
- Duplicate detection.
- Error reporting.
- Partial import handling.
- Transactional behavior where possible.
- No destructive replacement without confirmation.

## 10.2 Export

Support:
- Single card export.
- Multiple card export.
- Full wallet export.
- Documented generic JSON format.
- CSV export where meaningful.
- Encrypted backup export.

Sensitive exports must be protected.

## 10.3 Apple Wallet export

Evaluate exporting supported cards as signed `.pkpass` files.

Signing requires:
- Pass Type Identifier.
- Appropriate Apple-issued signing certificate.
- Private signing key.
- Correct manifest generation.
- Valid PKCS #7 signature.

The signing private key must never be distributed inside the iOS application.

If server-side signing is implemented:
- Use a dedicated signing service.
- Keep signing credentials isolated.
- Define strict authorization.
- Prevent arbitrary signing requests.
- Implement rate limits and auditing without logging card data.
- Do not mix signing responsibilities with the general-purpose encrypted relay.

Document Apple requirements and any restrictions.

This feature is not a dependency for the initial release.

---

# 11. REMINDERS AND SYSTEM INTEGRATIONS

## 11.1 Expiration reminders

Use local notifications only.

Support:
- Coupon expiration.
- Gift card expiration.
- Boarding pass departure reminders where appropriate.

Allow users to configure reminders.

No server is required.

## 11.2 Siri and App Intents

Future implementation:
- "Show my [store] card."
- Open a selected card.
- Display the barcode immediately after authentication where supported.

Evaluate App Intents compatibility with the selected minimum iOS version.

## 11.3 Spotlight

Index only non-sensitive metadata, such as:
- Store name.
- Card display name.
- Category.

Never index:
- Card numbers.
- PINs.
- Recovery phrases.
- Sensitive notes.

Provide the ability to disable Spotlight indexing.

## 11.4 Nearby store suggestions

Optional feature.

Use Core Location region monitoring.

Requirements:
- Explicit user opt-in.
- User-defined store locations.
- On-device location processing.
- Local notifications.
- No transmission of location information.
- Configurable per-card behavior.

Document iOS region-monitoring limits, background behavior, authorization requirements, and battery considerations.

This feature must not be necessary for the main wallet experience.

## 11.5 Phone-to-phone transfer

Future capability:
- AirDrop.
- One-time QR transfer.

Use an authenticated encrypted export format.

Requirements:
- No server dependency.
- One-time transfer authorization.
- Expiration of temporary transfer data.
- No plaintext sensitive data in QR payloads.
- Recipient confirmation before importing.

For large payloads, prefer AirDrop or an encrypted file over QR.

---

# 12. FAMILY AND GROUP SHARING

This is a future product module.

Do not implement it during the initial release.

## 12.1 Group model

A user can create a group and invite others using:
- Universal Link.
- QR code.

Roles:
- Owner.
- Member.

The owner can:
- Create groups.
- Set member limits.
- Invite members.
- Remove members.
- Share cards.
- Stop sharing cards.

Members can:
- View shared cards.
- Use shared barcodes.
- View shared coupons.
- Access permitted shared information.

## 12.2 Sharing semantics

A shared card is a reference to the owner's card, not an independent copy in the product domain model.

Owner edits should propagate to authorized members.

Unsharing removes the shared card from the active group view.

However, explicitly document that previously downloaded data cannot be reliably erased from a member's device.

Do not promise retroactive revocation of information already received.

## 12.3 Group encryption

Evaluate:
- X25519 key agreement.
- Per-group encryption keys.
- Per-member key wrapping.
- Group key rotation.
- Member revocation.
- Device replacement.

Use established cryptographic implementations.

When a member is removed, rotate the group key to protect future shared data.

Document the limits of revocation for previously downloaded data.

## 12.4 Relay service

Propose a minimal backend architecture.

Possible stack:
- Cloudflare Workers.
- D1.
- R2.

Evaluate alternatives if more appropriate.

The relay must store only:
- Encrypted payloads.
- Minimal routing metadata.
- Required membership metadata.
- Opaque identifiers.

It must never store plaintext card numbers, PINs, or encryption keys.

Define:
- Authentication.
- Authorization.
- API contracts.
- Rate limiting.
- Data retention.
- Deletion.
- Abuse prevention.
- Backup and disaster recovery.

Do not implement the relay during Stage 0.

---

# 13. RECEIPTS AND PURCHASE ANALYTICS

Future optional module.

## 13.1 Receipt scanning

Support:
- Camera capture.
- OCR.
- Fiscal receipt QR recognition where supported.
- Manual correction.

Extract:
- Store.
- Purchase date.
- Items.
- Quantity.
- Price.
- Discounts.
- Total.
- Currency.

All data must be encrypted locally.

## 13.2 Analytics

Provide:
- Most frequently purchased products.
- Purchase frequency.
- Historical spending.
- Average purchase price.
- Price comparison across the user's own recorded purchases.

Do not claim to identify the cheapest retailer across the market without external, verified price data.

Define product normalization carefully.

For example, different product names, package sizes, and weights must not be treated as identical without appropriate matching logic.

All processing should be local by default.

---

# 14. OPTIONAL AI DEAL SEARCH

Future optional module.

Disabled by default.

Online-only.

Requirements:
- Explicit opt-in.
- Clear privacy explanation.
- User-controlled data sharing.
- Never send card numbers automatically.
- Never send PINs or recovery phrases.
- Never send purchase history without explicit separate consent.
- API keys must not be embedded in the application.
- Use a provider abstraction.
- Define rate limits and cost controls.
- Allow users to disable the feature permanently.

The AI provider must not receive data that is unnecessary to answer the user's query.

---

# 15. ARCHITECTURE AND TECHNOLOGY STACK

Propose a modular architecture.

Suggested logical layers:

1. Domain.
2. Data.
3. Persistence.
4. Crypto.
5. Security.
6. Sync.
7. ImportExport.
8. Platform.
9. UI.

Use dependency injection.

Avoid global mutable state and unnecessary singletons.

Keep business logic independent from SwiftUI.

## 15.1 iOS technology candidates

Evaluate:
- Swift.
- SwiftUI.
- Swift Concurrency.
- CryptoKit.
- Keychain Services.
- LocalAuthentication.
- Vision.
- VisionKit.
- AVFoundation.
- PhotosUI.
- UserNotifications.
- Core Location.
- Core Spotlight.
- App Intents.
- CloudKit.

Do not introduce additional dependencies without documented justification.

## 15.2 Minimum iOS version

Recommend the minimum supported iOS version based on:
- Required Apple APIs.
- Security capabilities.
- Device compatibility.
- Maintenance cost.
- Current Apple platform support.

Evaluate iOS 17+ as an initial candidate.

Do not select a version solely because it is convenient.

Document the final recommendation and its implications.

## 15.3 Web application

Future module.

Technology:
- TypeScript.
- Lightweight frontend framework.
- WebCrypto.
- Browser-based encrypted data processing.

The web application should be available only when a compatible cloud storage or synchronization configuration exists.

Requirements:
- Browser-side decryption.
- Key kept in memory only.
- Secure device pairing using a QR code or recovery phrase.
- Full CRUD where supported.
- Settings management.
- No plaintext server processing.
- Secure session handling.
- Clear logout and memory cleanup behavior.

Evaluate CloudKit JS limitations and Google Drive API capabilities.

Do not assume CloudKit JS automatically provides all native CloudKit functionality.

Document authentication and data-access limitations.

---

# 16. QUALITY ENGINEERING AND TEST STRATEGY

Quality must be built into the architecture.

Define a test strategy for every delivery stage.

## 16.1 Unit tests

Required coverage:
- Domain logic.
- Card validation.
- Barcode normalization.
- Duplicate detection.
- Date and expiration logic.
- Cryptographic operations.
- Key derivation and wrapping.
- Database operations.
- Import/export.
- Sync merge logic.
- Backup integrity.

## 16.2 Security tests

Include:
- Cryptographic test vectors.
- Authentication failure scenarios.
- Key loss scenarios.
- Tampered backup scenarios.
- Database extraction tests.
- Sensitive logging checks.
- File protection verification.
- Network traffic inspection.
- Dependency vulnerability review.

## 16.3 Integration tests

Test:
- Local database.
- Keychain.
- Camera scanning.
- Photos import.
- Notifications.
- Backup and restore.
- Cloud provider adapters.
- Import/export.

## 16.4 UI automation

Critical journeys:
1. First launch.
2. Initial security setup.
3. Add card manually.
4. Scan card.
5. Add from image.
6. Edit card.
7. Display barcode.
8. Search.
9. Favorite and pin.
10. Delete card.
11. Import cards.
12. Export backup.
13. Restore backup.
14. Handle authentication failure.

## 16.5 Physical-device testing

Simulator tests are not sufficient.

Test on real iPhones with:
- Face ID.
- Touch ID where supported.
- Different screen sizes.
- Camera permissions.
- Real barcode scanners where possible.
- Offline mode.
- Network interruptions.
- Background and foreground transitions.
- Low storage.
- Low battery.
- Application termination and restart.

## 16.6 Performance budgets

Define measurable targets for:
- Cold launch.
- Warm launch.
- Barcode presentation.
- Search latency.
- Database operations.
- Scanner startup.
- Memory usage.
- Battery consumption.
- Installation size.

Establish realistic targets during Stage 0 and document the measurement method.

---

# 17. APPLE APP STORE PRODUCTION READINESS

The product must be designed for public App Store distribution from the beginning.

## 17.1 App Store requirements

Investigate current Apple requirements for:
- Apple Developer Program.
- App Store Connect.
- Bundle identifier.
- Signing certificates.
- Provisioning profiles.
- Distribution builds.
- Privacy policy.
- App Privacy disclosures.
- Export Compliance.
- Required permission descriptions.
- App Review.
- TestFlight.
- App Store metadata.
- Screenshots.
- Application icon.
- Support URL.

Use current official Apple documentation when validating requirements.

Do not rely on outdated assumptions.

## 17.2 Privacy

Prepare a privacy policy draft.

The policy must explain:
- What information is stored.
- What remains local.
- What is encrypted.
- Which external providers may be used.
- What information is transmitted.
- How backups work.
- How data can be deleted.
- What limitations apply to third-party services.

Ensure actual application behavior matches privacy declarations.

## 17.3 Account management

The local wallet must not require an account.

If future features introduce account creation, implement the applicable Apple account-deletion requirements, including in-app account deletion where required.

Do not introduce mandatory registration merely to support optional sharing.

## 17.4 Review readiness

Prepare:
- Review instructions.
- Demo data.
- Test scenarios.
- Clear explanations of camera and other permissions.
- A reviewer-accessible way to test functionality without compromising real user data.

Do not expose real card information in demo environments.

## 17.5 Distribution strategy

Support:
- Local Xcode development builds.
- Physical-device installation.
- TestFlight.
- App Store distribution.

TestFlight is a beta distribution mechanism, not permanent production distribution.

Verify current Apple signing and provisioning limitations before recommending a personal-device installation workflow.

---

# 18. OUT OF SCOPE FOR INITIAL RELEASE

Do not implement during the initial App Store release:

- Bank cards.
- Payment processing.
- Credit or debit card storage.
- Apple Pay integration.
- NFC card emulation.
- Apple Watch application.
- Home-screen widgets.
- Retailer API integrations.
- Automatic gift card balance retrieval.
- Group sharing.
- Relay server.
- Web application.
- Receipt analytics.
- AI deal search.
- Nearby store suggestions.
- Complex multi-device synchronization.
- Server-side Apple Wallet pass signing.

These features may be considered in future stages.

Do not let out-of-scope features delay the core wallet.

---

# 19. DELIVERY ROADMAP

Work in the following stages.

**Every stage requires explicit product owner approval before proceeding.**

## Stage 0 — Product Specification and Architecture

Current task.

Deliver:
- Product specification.
- Architecture.
- Security architecture.
- Data model.
- Threat model.
- Test strategy.
- Delivery roadmap.
- App Store readiness plan.
- Open questions and risk register.

No application code.

Stop and wait for approval.

## Stage 1 — Core Wallet MVP

Implement:
- Native SwiftUI application.
- Local encrypted database.
- Domain model.
- Card CRUD.
- Barcode scanner.
- Manual card entry.
- OCR.
- Multiple barcodes.
- Home screen.
- Favorites.
- Search.
- Card categories.
- Checkout Mode.
- Brightness management.
- Face ID / Touch ID.
- Dark Mode and Light Mode.
- Ukrainian and English localization.

All core functionality must work offline.

## Stage 2 — Import, Export and Backup

Implement:
- CSV import.
- JSON import.
- Generic import format.
- Supported legacy importers.
- `.pkpass` import.
- Duplicate detection.
- Encrypted backup.
- Backup integrity validation.
- Backup restoration.
- Local export.
- Database migrations.

## Stage 3 — First Production Release (App Store 1.0)

Complete:
- Functional QA.
- Security review.
- Performance profiling.
- Accessibility review.
- Physical-device testing.
- Localization verification.
- Privacy policy.
- App Store assets.
- Signing and provisioning.
- Export Compliance assessment.
- TestFlight beta.
- App Review submission.

This stage must deliver a genuinely usable standalone wallet.

No cloud account or backend is required.

## Stage 4 — Cloud Storage and Synchronization

Implement after approval:
- CloudKit.
- Multi-device synchronization.
- Encrypted change log.
- Conflict resolution.
- Tombstones.
- Device management.
- Key recovery.
- Google Drive integration if justified.
- Optional Synology backup.

## Stage 5 — System Integrations

Implement:
- Siri.
- App Intents.
- Spotlight.
- Local expiration reminders.
- AirDrop transfer.
- QR transfer.
- Apple Wallet export where technically and legally supported.

## Stage 6 — Web Application

Implement:
- TypeScript frontend.
- Browser-side encryption.
- Device pairing.
- Recovery workflow.
- CRUD.
- Settings.
- Cloud storage integration.

## Stage 7 — Family and Group Sharing

Implement:
- Group management.
- Invitations.
- Membership roles.
- Shared cards.
- Key rotation.
- Relay backend.
- Access management.

## Stage 8 — Receipts and Purchase Analytics

Implement:
- Receipt capture.
- OCR.
- Fiscal QR parsing where supported.
- Purchase history.
- Product normalization.
- Spending statistics.
- Historical price comparison.

## Stage 9 — AI Deal Search

Implement only after explicit product approval.

## Stage 10 — Continuous Product Improvement

Ongoing:
- Security maintenance.
- OS compatibility.
- Performance.
- Regression.
- Dependency updates.
- Accessibility.
- App Store releases.

---

# 20. REQUIRED STAGE 0 DELIVERABLES

Create the following files in the project root or the appropriate documentation directory.

## 20.1 SPEC.md

Must include:

1. Product overview.
2. Product goals.
3. Target users.
4. Supported platforms.
5. Functional requirements.
6. Non-functional requirements.
7. Card types and data fields.
8. User journeys.
9. Navigation model.
10. UX requirements.
11. Accessibility.
12. Localization.
13. Security and privacy requirements.
14. Offline behavior.
15. Import/export.
16. Backup and restore.
17. Out-of-scope features.
18. Acceptance criteria for every delivery stage.

Use clear requirement identifiers, for example:
- FR-001.
- NFR-001.
- SEC-001.
- UX-001.
- AC-001.

Each requirement must be testable.

## 20.2 ARCHITECTURE.md

Must include:

1. High-level architecture.
2. Logical module structure.
3. Domain model.
4. Database technology evaluation.
5. Persistence architecture.
6. Crypto architecture.
7. Key hierarchy.
8. Recovery mechanism.
9. Key rotation.
10. Storage provider abstraction.
11. Backup architecture.
12. Synchronization protocol.
13. Conflict resolution.
14. CloudKit integration.
15. Google Drive integration.
16. Web application architecture.
17. Relay API proposal.
18. Group-sharing architecture.
19. Apple Wallet export architecture.
20. Dependency injection.
21. Error handling.
22. Logging.
23. Performance considerations.
24. Architectural trade-offs.

Include architecture diagrams using Mermaid where helpful.

## 20.3 CLAUDE.md

Create project-specific engineering instructions.

Must include:
- Project overview.
- Technology stack.
- Coding conventions.
- Naming conventions.
- Module boundaries.
- Dependency injection rules.
- Concurrency rules.
- Error handling.
- Security requirements.
- Testing requirements.
- Documentation requirements.
- Git conventions.
- Build and test commands once established.
- Stage-by-stage workflow.
- Approval requirements.
- Prohibited shortcuts.

CLAUDE.md must be concise enough to remain useful as persistent project guidance.

## 20.4 SECURITY.md

Must include:
- Security objectives.
- Security boundaries.
- Cryptographic algorithms.
- Key management.
- Local storage protection.
- Backup encryption.
- Recovery.
- Authentication.
- Sensitive data handling.
- Network security.
- Dependency security.
- Key rotation.
- Known limitations.

## 20.5 THREAT_MODEL.md

Use a structured threat model.

Identify:
- Assets.
- Threat actors.
- Attack surfaces.
- Trust boundaries.
- Entry points.
- Attack scenarios.
- Impact.
- Mitigations.
- Residual risks.

Evaluate relevant OWASP MASVS controls.

Consider:
- Lost or stolen device.
- Compromised device.
- Malicious application.
- Backup theft.
- Cloud account compromise.
- Relay compromise.
- Network interception.
- Key extraction.
- Malicious imported files.
- OCR manipulation.
- Unauthorized group access.
- Device clock manipulation.
- Application downgrade.
- Data corruption.

## 20.6 DATA_MODEL.md

Define:
- Card entities.
- Barcode entities.
- Categories.
- Tags.
- Attachments.
- Gift card information.
- Coupons.
- Boarding passes.
- Purchase history.
- Device metadata.
- Backup metadata.
- Future synchronization metadata.

Specify:
- Field types.
- Nullability.
- Identifiers.
- Relationships.
- Validation rules.
- Encryption boundaries.
- Versioning.
- Migration strategy.

Distinguish sensitive fields from non-sensitive metadata.

## 20.7 TEST_PLAN.md

Include:
- Unit testing.
- Integration testing.
- UI automation.
- Security testing.
- Physical-device testing.
- Offline testing.
- Performance testing.
- Backup/restore validation.
- Regression strategy.
- Acceptance criteria.

## 20.8 RELEASE.md

Include:
- Apple Developer Program requirements.
- App Store Connect setup.
- Signing.
- Provisioning.
- Build configurations.
- TestFlight.
- Export Compliance.
- Privacy declarations.
- App Review.
- Production release checklist.

## 20.9 ADR/

Create an Architecture Decision Records directory.

Each important decision must have:
- Context.
- Problem.
- Alternatives.
- Decision.
- Rationale.
- Consequences.

At minimum, create ADRs for:
1. Database technology.
2. Local encryption.
3. Key hierarchy and recovery.
4. Storage strategy.
5. Synchronization strategy.
6. Minimum supported iOS.
7. Third-party dependencies.

## 20.10 OPEN_QUESTIONS.md

List all unresolved product, engineering, security, and business decisions.

For each question include:
- Question.
- Why it matters.
- Available options.
- Recommended option.
- Consequences of each option.
- Whether owner approval is required.

## 20.11 RISK_REGISTER.md

Identify and prioritize technical, security, privacy, product, and App Store risks.

Use:
- Probability.
- Impact.
- Severity.
- Mitigation.
- Owner decision required.

---

# 21. ARCHITECTURAL DECISION REQUIREMENTS

The following areas require explicit comparison and justification.

Do not choose technologies only because they are popular.

## 21.1 Database

Compare at least:
- SQLCipher.
- Alternative vetted encrypted SQLite solutions.
- Native persistence with a separate encrypted storage layer.

Recommend one solution.

## 21.2 Cryptography

Define a concrete, versioned, platform-neutral encryption format.

Specify:
- Encryption algorithm.
- Nonce requirements.
- Authentication tags.
- KDF.
- Key hierarchy.
- Recovery phrase format.
- Key wrapping.
- Versioning.
- Rotation.

Do not invent algorithms or claim security without explaining the design.

## 21.3 Search

Encrypted database fields create trade-offs for indexing and searching.

Define how users can efficiently search cards without introducing unnecessary plaintext persistence.

Explain what metadata may remain visible to the local operating system.

## 21.4 Cloud architecture

Compare CloudKit and Google Drive.

Clarify:
- Which is intended for synchronization.
- Which is intended for backup.
- How authentication works.
- What the provider can observe.
- How encrypted payloads are structured.
- How conflict resolution works.

Do not implement two synchronization engines prematurely.

## 21.5 Group sharing

Define how card references, encrypted data, key rotation, member removal, and previously downloaded data interact.

Do not promise impossible revocation guarantees.

## 21.6 Apple Wallet export

Separate pass generation and signing from normal wallet storage and relay infrastructure.

Document the signing security model.

---

# 22. STAGE 0 INVESTIGATION REQUIREMENTS

Use current official documentation and primary technical sources.

Research the following before finalizing architecture:

1. Apple Swift and SwiftUI capabilities.
2. Apple minimum iOS version compatibility.
3. Vision and VisionKit barcode support.
4. AVFoundation barcode support.
5. Apple Keychain and LocalAuthentication.
6. CryptoKit supported algorithms.
7. CloudKit and CloudKit JS limitations.
8. Google Drive appDataFolder API.
9. iOS background execution constraints.
10. App Store Review Guidelines.
11. Apple Developer Program requirements.
12. Export Compliance requirements.
13. PassKit signing requirements.
14. OWASP MASVS Level 2.
15. SQLCipher licensing and integration.
16. BIP-39 or alternative recovery standards.
17. WebCrypto compatibility.

Prefer:
- Official Apple documentation.
- Official API documentation.
- OWASP documentation.
- RFCs and published cryptographic standards.
- Official library documentation.

For each important external dependency:
- Identify its version.
- Check maintenance status.
- Check license.
- Identify known limitations.
- Evaluate security implications.

Do not invent API capabilities, platform guarantees, or service quotas.

If current information cannot be verified, mark it as an open question.

---

# 23. STAGE 0 ACCEPTANCE CRITERIA

Stage 0 is complete only when all of the following are satisfied:

1. All required documentation files exist.
2. Product scope is clearly defined.
3. Initial release scope is separated from future capabilities.
4. Architecture is internally consistent.
5. Database technology has been evaluated.
6. Encryption and key hierarchy are documented.
7. Recovery behavior is defined.
8. Backup and restore architecture is documented.
9. Synchronization conflicts are addressed.
10. Threat model is complete.
11. Test strategy is defined.
12. App Store requirements are documented.
13. Technical dependencies and risks are identified.
14. Unresolved questions are explicitly listed.
15. Architectural decisions are documented as ADRs.
16. No application code has been written.
17. No unapproved dependencies have been installed.
18. No subsequent stage has been started.

Documentation must be specific enough that another senior iOS engineer could begin implementation without having to invent the architecture.

---

# 24. FINAL RESPONSE FORMAT

After completing Stage 0, provide a concise but informative report containing:

### 1. Deliverables
List every created document and its purpose.

### 2. Architecture summary
Explain the recommended:
- iOS architecture.
- Database.
- Encryption.
- Key management.
- Storage.
- Backup.
- Synchronization strategy.

### 3. Critical decisions
List decisions made and explain why.

### 4. Open questions
List decisions that require product owner approval.

Prioritize questions by importance.

### 5. Risks
List the most significant unresolved risks.

### 6. Recommended next steps
Explain what should happen in Stage 1.

### 7. Validation
Confirm:
- No application code was written.
- No features were implemented.
- No dependencies were installed.
- No unapproved stages were started.

Do not claim successful verification of anything that was not actually verified.

---

# 25. FINAL INSTRUCTION

Your task is to deliver a professional, production-oriented product specification and technical architecture for Card Wallet.

Think like a principal engineer building a real privacy-focused iOS product, not like an AI generating a quick application prototype.

Challenge weak assumptions.

Prefer simple, robust architecture over unnecessary complexity.

Protect user data above all other considerations.

Keep the initial product small, reliable, and genuinely useful.

Do not sacrifice the initial App Store release to implement speculative future features.

**Complete Stage 0 only.**

**Then stop, present your findings, and wait for explicit approval from the product owner before writing any application code.**