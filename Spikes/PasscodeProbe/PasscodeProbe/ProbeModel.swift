// PasscodeProbe — SPIKE-01 throwaway test app. NOT production code. Revision 3.2.
//
// Log step codes (docs/spikes/SPIKE-01-passcode-removal.md):
//   KAT    known-answer self-tests (BIP-39, HKDF, AES-GCM, spike derivations);
//          any failure disables every experiment
//   P1-P2  passcode / biometrics / protected-data status
//   B      file protection per file and per directory (wallet, staging, D1 control,
//          tmp, Caches); B runs before P7
//   P7     SQLite read-only open + query of the wallet under test
//   C1     Keychain item: returned or not (not returned != deleted)
//   C2     Keychain item: data accessible or not
//   C3     Secure Enclave key reference(s): count, ORIGINAL / DIFFERENT / ERROR
//   C4     per generation: references, key round trip (the key itself), wrap decrypt
//   C5     a new Secure Enclave key can be generated (temporary key, deleted)
//   R1     wallet recoverable from the 24-word phrase WITHOUT any device key
//          (Security-framework call counter must not change)
//   R2     new device key generated after recovery (always RECREATED)
//   K6     recovery after deleting all device-bound material
//   P9     locked probe, timed from iOS's lock notification
//   S-10   negative recovery-integrity tests
//
// The 24-word test phrase is a real BIP-39 encoding of the random 256-bit test
// root key (WRK). It is test data only and is never stored or logged.

import CryptoKit
import Foundation
import LocalAuthentication
import Observation
import Security
import UIKit

@MainActor
@Observable
final class ProbeModel {
    private(set) var lines: [String] = SpikeLog.load()
    private(set) var manifest: Manifest? = Manifest.load()
    /// True only when every known-answer test passed; gates all experiments.
    private(set) var selfTestsPassed = false
    private(set) var lockedProbeArmed = false
    /// Shown once after Setup so the tester can write it on paper.
    /// Never persisted, never logged; cleared when the sheet is dismissed.
    var revealedPhrase: [String]?

    @ObservationIgnored private var bip39: BIP39?
    @ObservationIgnored private var started = false
    @ObservationIgnored private var lockObserver: NSObjectProtocol?
    @ObservationIgnored private var lockBackgroundTask = BackgroundTaskBox()

    /// Generation tags that may exist; used for counting and cleanup.
    private static let candidateTags = (1...20).map { "PasscodeProbe.se.gen\($0)" } + ["PasscodeProbe.se.creatability"]

    // Nothing happens in init: launch work runs from the first scene's .task (F11).
    init() {}

    var exportText: String { lines.joined(separator: "\n") }
    var experimentsEnabled: Bool { selfTestsPassed }

    /// Called once from ContentView's `.task`.
    func start() {
        guard !started else { return }
        started = true
        log("LAUNCH", "info", deviceSummary() + " app=PasscodeProbe rev3.2")
        reportUnfinishedLockedProbe()
        loadWordlist()
        runSelfTests()
        // Fail closed: after a failed known-answer run nothing else executes,
        // not even the read-only launch probe.
        guard selfTestsPassed else {
            log("LAUNCH PROBE", "skipped", "known-answer tests did not pass; no probe or experiment runs")
            return
        }
        quickProbe(trigger: "launch")
    }

    // MARK: - Logging

    func log(_ step: String, _ result: String, _ detail: String = "") {
        var line = "\(SpikeLog.timestamp()) | \(step) | \(result)"
        if !detail.isEmpty { line += " | \(detail)" }
        lines.append(line)
        lines = SpikeLog.save(lines)
    }

    func clearLog() {
        lines = []
        SpikeLog.clear()
    }

    func deviceSummary() -> String {
        var info = utsname()
        uname(&info)
        let machine = withUnsafeBytes(of: info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
        return "model=\(machine) iOS=\(UIDevice.current.systemVersion)"
    }

    private func loadWordlist() {
        do {
            bip39 = try BIP39.loadFromBundle()
            log("BIP39", "ok", "wordlist SHA-256 verified (2048 words)")
        } catch {
            bip39 = nil
            log("BIP39", "unavailable", "\(error)")
        }
    }

    private func runSelfTests() {
        let results = SpikeSelfTests.runAll(bip39: bip39)
        for result in results {
            log("KAT \(result.name)", result.passed ? "pass" : "FAIL", result.detail)
        }
        let failed = results.filter { !$0.passed }.count
        // A missing or extra test is a failure too: nothing may be skipped silently.
        let countOK = results.count == SpikeSelfTests.expectedCount
        selfTestsPassed = failed == 0 && countOK && bip39 != nil
        log("KAT summary", selfTestsPassed ? "ALL PASS" : "FAILED",
            selfTestsPassed ? "\(results.count) known-answer tests passed; experiments enabled"
                            : "\(failed)/\(results.count) failed (expected \(SpikeSelfTests.expectedCount) tests); ALL experiments disabled")
    }

    private func requireSelfTests(_ step: String) -> Bool {
        if !selfTestsPassed { log(step, "refused", "known-answer tests did not pass") }
        return selfTestsPassed
    }

    private func passcodeStatus() -> (hasPasscode: Bool, detail: String) {
        var error: NSError?
        let hasPasscode = LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: &error)
        var bioError: NSError?
        let biometrics = LAContext().canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &bioError)
        let errText = error.map { "\($0.domain)#\($0.code)" } ?? "none"
        let bioText = bioError.map { "\($0.domain)#\($0.code)" } ?? "none"
        let detail = "deviceOwnerAuth=\(hasPasscode) err=\(errText) biometrics=\(biometrics) bioErr=\(bioText) " +
            "protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)"
        return (hasPasscode, detail)
    }

    // MARK: - S-1 Setup (transactional)

    func setup() {
        guard requireSelfTests("SETUP") else { return }
        guard manifest == nil else {
            log("SETUP", "refused", "already set up on this install; use Reset first")
            return
        }
        guard let bip39 else { return }
        let status = passcodeStatus()
        guard status.hasPasscode else {
            log("SETUP", "refused", "a device passcode is required (product rule SEC-011). \(status.detail)")
            return
        }
        let leftovers = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
        if leftovers.keys > 0 || leftovers.items > 0 {
            log("SETUP", "refused", "device material from an earlier run is still returned (keys=\(leftovers.keys) items=\(leftovers.items)); use Reset first")
            return
        }
        do {
            let walletID = try SpikeCrypto.randomBytes(16)
            var testKey = try SpikeCrypto.randomBytes(32)
            defer { testKey.resetBytes(in: 0..<testKey.count) }
            let phrase = try bip39.encode(testKey)

            try SpikeFiles.createDirectory()
            let rootID = try SpikeWallet.create(testKey: testKey, walletID: walletID, files: SpikeFiles.wallet)
            try createRollbackJournalDatabase()
            // D1 control: same SQLite flag, directory without explicit protection.
            try SpikeFiles.createControlDirectory()
            try SpikeWallet.createControlDatabases()
            // What the SQLite open flag / write option produced, before any explicit set:
            probeFiles(trigger: "setup, before explicit protection")
            // Explicit Complete on the wallet files only (never on control files).
            try SpikeFiles.applyCompleteProtection(to: SpikeFiles.expectedURLs)

            let generation = try enrolDeviceKey(testKey: testKey, number: 1, origin: .setup)
            let newManifest = Manifest(
                setupAt: SpikeLog.timestamp(),
                setupDevice: deviceSummary(),
                walletIDHex: walletID.hex,
                rootIDHex: rootID.hex,
                testKeyHashHex: SpikeCrypto.sha256Hex(testKey),
                generations: [generation],
                originalKnown: true)
            newManifest.save()
            manifest = newManifest
            revealedPhrase = phrase
            log("SETUP", "ok", "walletID=\(walletID.hex) rootID=\(rootID.hex) recoveryScheme=1 \(generation.label) seFingerprint=\(generation.publicKeyFingerprint.prefix(16))")
            probeFiles(trigger: "setup, after explicit protection")
        } catch {
            log("SETUP", "error", "\(error); cleaning up everything Setup created")
            cleanUpAfterFailedSetup()
        }
    }

    private func cleanUpAfterFailedSetup() {
        for line in SpikeKeychain.deleteAll(keyTags: Self.candidateTags) { log("SETUP cleanup", "info", line) }
        for failure in SpikeFiles.deleteAll() { log("SETUP cleanup", "FILE NOT DELETED", failure) }
        Manifest.clear()
        manifest = nil
        revealedPhrase = nil
        let remaining = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
        log("SETUP cleanup", remaining.keys == 0 && remaining.items == 0 ? "clean" : "LEFTOVERS",
            "keys returned=\(remaining.keys) items returned=\(remaining.items)")
    }

    private func createRollbackJournalDatabase() throws {
        let db = try SpikeDatabase(path: SpikeFiles.rollbackDatabaseURL.path, create: true)
        try db.exec("PRAGMA journal_mode=PERSIST;")
        try db.exec("CREATE TABLE IF NOT EXISTS t(x BLOB);")
        try db.exec("INSERT INTO t(x) VALUES (randomblob(64));")
    }

    private func enrolDeviceKey(testKey: Data, number: Int, origin: GenerationOrigin) throws -> Generation {
        let tag = "PasscodeProbe.se.gen\(number)"
        let account = "wrap.gen\(number)"
        let privateKey = try SpikeKeychain.createSecureEnclaveKey(tag: tag)
        do {
            let fingerprint = try SpikeKeychain.publicKeyFingerprint(privateKey)
            let wrapped = try SpikeKeychain.wrap(testKey, with: privateKey)
            let status = SpikeKeychain.storeDeviceWrap(wrapped, account: account)
            guard status == errSecSuccess else { throw SpikeError.keychain("SecItemAdd \(account)", status) }
            return Generation(number: number, origin: origin, keyTag: tag, itemAccount: account,
                              publicKeyFingerprint: fingerprint, createdAt: SpikeLog.timestamp())
        } catch {
            SpikeKeychain.deleteKey(tag: tag)
            SpikeKeychain.deleteDeviceWrap(account: account)
            throw error
        }
    }

    // MARK: - Quick probe (no authentication prompt)

    func quickProbe(trigger: String) {
        guard requireSelfTests("QUICK PROBE") else { return }
        log("P1-P2 [\(trigger)]", "info", passcodeStatus().detail)
        if let manifest {
            log("MANIFEST", "present", "setupOn=[\(manifest.setupDevice)] originalKnown=\(manifest.originalKnown) generations=\(manifest.generations.map(\.label))")
            for generation in manifest.generations { probeGenerationWithoutAuth(generation) }
        } else {
            log("MANIFEST", "absent", "no setup recorded for this install")
        }
        probeNewKeyCreation()
        probeFiles(trigger: trigger)
    }

    private func probeGenerationWithoutAuth(_ generation: Generation) {
        let id = generation.label

        let attributes = SpikeKeychain.readDeviceWrapAttributes(account: generation.itemAccount)
        log("C1 Keychain item returned? \(id)",
            attributes.status == errSecSuccess ? "RETURNED" : "NOT RETURNED",
            "\(SpikeKeychain.describe(attributes.status)) accessible=\(attributes.accessible ?? "-")")

        let (data, dataStatus) = SpikeKeychain.readDeviceWrap(account: generation.itemAccount)
        log("C2 Keychain item data accessible? \(id)",
            data != nil ? "YES" : "NO",
            "\(SpikeKeychain.describe(dataStatus)) bytes=\(data?.count ?? 0)")

        let (keys, keyStatus) = SpikeKeychain.findPrivateKeys(tag: generation.keyTag)
        guard !keys.isEmpty else {
            log("C3 SE key reference \(id)", "NOT RETURNED", SpikeKeychain.describe(keyStatus))
            return
        }
        let countNote = keys.count > 1 ? "WARNING \(keys.count) keys under one tag" : "1 key"
        do {
            let fingerprint = try SpikeKeychain.publicKeyFingerprint(keys[0])
            let same = fingerprint == generation.publicKeyFingerprint
            log("C3 SE key reference \(id)", same ? "SAME key as enrolled" : "DIFFERENT key under same tag",
                "\(countNote); fingerprint=\(fingerprint.prefix(16)) enrolled=\(generation.publicKeyFingerprint.prefix(16)); a returned reference does not prove the key is usable (see C4)")
        } catch {
            log("C3 SE key reference \(id)", "ERROR", "\(countNote); fingerprint could not be computed: \(error)")
        }
    }

    private func probeNewKeyCreation() {
        let tag = "PasscodeProbe.se.creatability"
        do {
            _ = try SpikeKeychain.createSecureEnclaveKey(tag: tag)
            let deleted = SpikeKeychain.deleteKey(tag: tag)
            log("C5 new SE key can be generated?", "YES", "temporary key with the product ACL created; delete \(SpikeKeychain.describe(deleted))")
        } catch {
            log("C5 new SE key can be generated?", "NO", "\(error)")
        }
    }

    /// B scan first (directories, expected files, every file), then P7 read-only.
    func probeFiles(trigger: String) {
        let fm = FileManager.default
        for dir in SpikeFiles.directoriesUnderTest where fm.fileExists(atPath: dir.path) {
            log("B dir \(SpikeFiles.displayName(dir)) [\(trigger)]", "info", "protection=\(SpikeFiles.protection(of: dir))")
        }
        for url in SpikeFiles.expectedURLs + SpikeFiles.controlURLs where !fm.fileExists(atPath: url.path) {
            log("B \(url.lastPathComponent) [\(trigger)]", "absent")
        }
        let scan = SpikeFiles.allFiles()
        for url in scan.urls {
            let owner = SpikeFiles.isAppOwned(url) ? "" : " (system file, record only)"
            let name = SpikeFiles.displayName(url) + owner
            let protection = SpikeFiles.protection(of: url)
            do {
                let data = try Data(contentsOf: url)
                log("B \(name) [\(trigger)]", "readable", "bytes=\(data.count) protection=\(protection)")
            } catch {
                let ns = error as NSError
                log("B \(name) [\(trigger)]", "UNREADABLE", "\(ns.domain)#\(ns.code) protection=\(protection)")
            }
        }
        for root in scan.truncatedRoots {
            log("B scan [\(trigger)]", "TRUNCATED", "\(root) has more files than the scan limit")
        }
        guard fm.fileExists(atPath: SpikeFiles.wallet.database.path) else { return }
        do {
            let db = try SpikeDatabase(path: SpikeFiles.wallet.database.path, create: false, readOnly: true)
            let count = try db.recordCount()
            log("P7 sqlite read-only [\(trigger)]", "ok", "records=\(count)")
        } catch {
            log("P7 sqlite read-only [\(trigger)]", "error", "\(error)")
        }
    }

    // MARK: - Full probe: C4 per generation, off the main actor

    func fullProbe() async {
        guard requireSelfTests("C4") else { return }
        guard let manifest else {
            log("C4", "skipped", "no manifest")
            return
        }
        let context = LAContext()
        var authenticated = false
        do {
            _ = try await context.evaluatePolicy(.deviceOwnerAuthentication,
                                                 localizedReason: "Unlock the PasscodeProbe test key")
            authenticated = true
            log("C4 device authentication", "ok")
        } catch {
            let ns = error as NSError
            log("C4 device authentication", "FAILED", "\(ns.domain)#\(ns.code); keys are still tested below (the failure is the measurement)")
        }
        let generations = manifest.generations
        let expectedHash = manifest.testKeyHashHex
        let usedContext = authenticated ? context : nil
        let results = await Task.detached(priority: .userInitiated) { () -> [KeyUsabilityResult] in
            generations.map { SpikeKeychain.evaluate($0, context: usedContext, expectedKeyHash: expectedHash) }
        }.value
        for result in results {
            log("C4 private key usable? \(result.label)", result.keyUsable ? "YES" : "NO",
                "references=\(result.referencesFound) (\(result.referenceStatus)); key round trip: \(result.keyRoundTrip); wrap: \(result.wrapResult); wallet: \(result.walletCheck)")
        }
    }

    // MARK: - S-5 Recovery from the phrase, then re-enrolment

    func recover(phrase: String) {
        guard requireSelfTests("R1"), let bip39 else { return }
        let before = SpikeKeychain.calls.value
        let outcome = SpikeWallet.attemptRecovery(phrase: phrase, bip39: bip39, files: SpikeFiles.wallet)
        let securityCalls = SpikeKeychain.calls.value - before
        log("R1 wallet recoverable without original device key?", outcome.isRecovered ? "YES" : "NO",
            "\(outcome); Security-framework calls during recovery=\(securityCalls) (must be 0)")
        guard outcome.isRecovered else {
            log("R2 new device key generated?", "NOT ATTEMPTED", "recovery failed; nothing was changed")
            return
        }
        let status = passcodeStatus()
        guard status.hasPasscode else {
            log("R2 new device key generated?", "NOT ATTEMPTED", "no device passcode; set one first. \(status.detail)")
            return
        }
        do {
            var testKey = try bip39.decode(phrase)
            defer { testKey.resetBytes(in: 0..<testKey.count) }
            if manifest == nil {
                let identity = SpikeWallet.identity(of: SpikeFiles.wallet)
                manifest = Manifest(setupAt: "unknown (rebuilt during recovery)", setupDevice: "unknown",
                                    walletIDHex: identity?.walletID.hex ?? "-", rootIDHex: identity?.rootID.hex ?? "-",
                                    testKeyHashHex: SpikeCrypto.sha256Hex(testKey), generations: [],
                                    originalKnown: false)
                log("MANIFEST", "rebuilt", "the original key's identity is unknown on this install")
            }
            let next = (manifest?.generations.map(\.number).max() ?? 0) + 1
            let generation = try enrolDeviceKey(testKey: testKey, number: next, origin: .recreated)
            manifest?.generations.append(generation)
            manifest?.save()
            let original = manifest?.generations.first(where: { $0.origin == .setup })
                .map { String($0.publicKeyFingerprint.prefix(16)) } ?? "unknown (no Setup generation on this install)"
            log("R2 new device key generated?", "YES: \(generation.label)",
                "new fingerprint=\(generation.publicKeyFingerprint.prefix(16)) original fingerprint=\(original)")
        } catch {
            log("R2 new device key generated?", "NO", "\(error)")
        }
    }

    // MARK: - K6 Recovery with all device-bound material deleted

    /// DESTRUCTIVE (owner-approved as a separate, explicit test). Deletes the
    /// original Secure Enclave key and Keychain item of every generation AT THE
    /// KEYCHAIN/SECURE ENCLAVE LAYER, verifies per generation that neither is
    /// returned any more, and only then recovers from the phrase. The manifest
    /// (the app-level reference) is deliberately kept, so the log proves the
    /// deletion happened in the system, not just in the app's own bookkeeping.
    func recoverAfterDeletingDeviceMaterial(phrase: String) {
        guard requireSelfTests("K6"), let bip39 else { return }
        log("K6", "started", "DESTRUCTIVE: deleting every PasscodeProbe SE key and Keychain item; the original key cannot be recovered afterwards")
        let generations = manifest?.generations ?? []
        if generations.isEmpty { log("K6", "warning", "no manifest generations; only tag-based deletion is possible") }
        var allRemoved = true
        for generation in generations {
            let keysBefore = SpikeKeychain.findPrivateKeys(tag: generation.keyTag)
            let itemBefore = SpikeKeychain.readDeviceWrapAttributes(account: generation.itemAccount)
            log("K6 before \(generation.label)", "info",
                "SE key references returned=\(keysBefore.keys.count) (\(SpikeKeychain.describe(keysBefore.status))); wrap item: \(SpikeKeychain.describe(itemBefore.status))")
            let keyDelete = SpikeKeychain.deleteKey(tag: generation.keyTag)
            let itemDelete = SpikeKeychain.deleteDeviceWrap(account: generation.itemAccount)
            log("K6 delete \(generation.label)", "info",
                "SE key delete: \(SpikeKeychain.describe(keyDelete)); wrap item delete: \(SpikeKeychain.describe(itemDelete))")
            let keysAfter = SpikeKeychain.findPrivateKeys(tag: generation.keyTag)
            let itemAfter = SpikeKeychain.readDeviceWrapAttributes(account: generation.itemAccount)
            let keyGone = keysAfter.keys.isEmpty
            let itemGone = itemAfter.status != errSecSuccess
            if !(keyGone && itemGone) { allRemoved = false }
            log("K6 after \(generation.label)", keyGone && itemGone ? "REMOVED (neither returned)" : "STILL RETURNED",
                "SE key references returned=\(keysAfter.keys.count) (\(SpikeKeychain.describe(keysAfter.status))); wrap item: \(SpikeKeychain.describe(itemAfter.status)). Evidence = delete status + not returned afterwards; the public API offers no stronger proof")
        }
        for line in SpikeKeychain.deleteAll(keyTags: Self.candidateTags) { log("K6 sweep", "info", line) }
        let remaining = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
        if remaining.keys != 0 || remaining.items != 0 { allRemoved = false }
        log("K6 device material returned after delete", allRemoved ? "none" : "STILL RETURNED",
            "keys=\(remaining.keys) items=\(remaining.items); manifest (app-level reference) intentionally kept: \(generations.count) generation(s)")
        let before = SpikeKeychain.calls.value
        let outcome = SpikeWallet.attemptRecovery(phrase: phrase, bip39: bip39, files: SpikeFiles.wallet)
        let securityCalls = SpikeKeychain.calls.value - before
        log("K6 R1 recoverable with no device key present?", outcome.isRecovered ? "YES" : "NO",
            "\(outcome); Security-framework calls during recovery=\(securityCalls) (must be 0). Use Recover to enrol a new key.")
    }

    // MARK: - S-10 Negative recovery-integrity tests

    func runNegativeTests(correctPhrase: String) {
        guard requireSelfTests("S-10"), let bip39 else { return }
        let wallet = SpikeFiles.wallet

        // Baselines are taken BEFORE anything opens the wallet (F9).
        let fingerprintBefore = SpikeWallet.fingerprint(wallet)
        let materialBefore = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
        let callsBefore = SpikeKeychain.calls.value

        let control = SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: wallet)
        guard control.isRecovered else {
            log("S-10 positive control", "ABORTED", "the entered phrase does not open the wallet (\(control)); enter the correct phrase")
            return
        }
        log("S-10 positive control", "ok", "the correct phrase opens the wallet")

        var results: [Bool] = []
        var anyRecovered = false

        func expect(_ name: String, _ outcome: RecoveryOutcome, stage: String) {
            if outcome.isRecovered { anyRecovered = true }
            let ok = !outcome.isRecovered && outcome.failedStage == stage
            results.append(ok)
            log("S-10 \(name)", ok ? "FAILED SAFELY (expected)" : "UNEXPECTED", "expected failure at stage=\(stage); got: \(outcome)")
        }

        do {
            SpikeFiles.deleteStaging()
            try SpikeFiles.createDirectory(SpikeFiles.stagingDirectory)
            let correctTokens = BIP39.tokens(correctPhrase)

            // N1: a valid 24-word phrase that is not this wallet's.
            var randomKey = try SpikeCrypto.randomBytes(32)
            defer { randomKey.resetBytes(in: 0..<randomKey.count) }
            let randomPhrase = try bip39.encode(randomKey).joined(separator: " ")
            expect("N1 valid but incorrect phrase (normal path)",
                   SpikeWallet.attemptRecovery(phrase: randomPhrase, bip39: bip39, files: wallet), stage: "root-id")
            expect("N1 diagnostic: wrong key at AES-GCM layer",
                   SpikeWallet.diagnosticUnwrapIgnoringRootID(testKey: randomKey, files: wallet), stage: "dek-unwrap-authentication")

            // N2: the phrase of another, real wallet (and vice versa).
            var otherKey = try SpikeCrypto.randomBytes(32)
            defer { otherKey.resetBytes(in: 0..<otherKey.count) }
            try SpikeWallet.create(testKey: otherKey, walletID: try SpikeCrypto.randomBytes(16), files: SpikeFiles.otherWallet)
            let otherPhrase = try bip39.encode(otherKey).joined(separator: " ")
            let otherControl = SpikeWallet.attemptRecovery(phrase: otherPhrase, bip39: bip39, files: SpikeFiles.otherWallet)
            log("S-10 N2 control", otherControl.isRecovered ? "ok" : "UNEXPECTED", "the other wallet opens with its own phrase: \(otherControl)")
            expect("N2 phrase of another wallet (normal path)",
                   SpikeWallet.attemptRecovery(phrase: otherPhrase, bip39: bip39, files: wallet), stage: "root-id")
            expect("N2 diagnostic: other wallet's key at AES-GCM layer",
                   SpikeWallet.diagnosticUnwrapIgnoringRootID(testKey: otherKey, files: wallet), stage: "dek-unwrap-authentication")
            expect("N2b this phrase on the other wallet",
                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.otherWallet), stage: "root-id")

            // N3: one byte changed in the encrypted record (fresh staging copy).
            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
            logStagingProtection("after copy, before explicit protection")
            try SpikeFiles.applyCompleteProtection(to: SpikeFiles.files(in: SpikeFiles.stagingDirectory))
            logStagingProtection("after explicit protection")
            try SpikeWallet.tamperRecord(SpikeFiles.stagingWallet)
            expect("N3 one byte changed in encrypted record",
                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "record-decrypt")

            // N4: one byte changed in the wrapped DEK (fresh staging copy).
            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
            try SpikeWallet.tamperWrappedDEK(SpikeFiles.stagingWallet)
            expect("N4 one byte changed in wrapped DEK",
                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "dek-unwrap")

            // N5: unsupported recovery-scheme version (fresh staging copy).
            try SpikeWallet.copy(wallet, to: SpikeFiles.stagingWallet)
            try SpikeWallet.setRecoveryScheme(SpikeFiles.stagingWallet, to: 99)
            expect("N5 unsupported recovery scheme",
                   SpikeWallet.attemptRecovery(phrase: correctPhrase, bip39: bip39, files: SpikeFiles.stagingWallet), stage: "scheme")

            // N6: typo that breaks the checksum (flip the lowest index bit of word 24 = a checksum bit).
            if correctTokens.count == 24, let last = bip39.wordIndex(correctTokens[23]) {
                var tokens = correctTokens
                tokens[23] = bip39.words[last ^ 1]
                expect("N6 checksum typo",
                       SpikeWallet.attemptRecovery(phrase: tokens.joined(separator: " "), bip39: bip39, files: wallet), stage: "phrase")
            }

            // N7: a word that is not in the BIP-39 list.
            if correctTokens.count == 24 {
                var tokens = correctTokens
                tokens[4] = "notaword"
                expect("N7 unknown word",
                       SpikeWallet.attemptRecovery(phrase: tokens.joined(separator: " "), bip39: bip39, files: wallet), stage: "phrase")
            }
        } catch {
            log("S-10", "error", "\(error)")
        }

        let securityCalls = SpikeKeychain.calls.value - callsBefore
        logStagingProtection("before cleanup")
        SpikeFiles.deleteStaging()

        let unchanged = SpikeWallet.fingerprint(wallet) == fingerprintBefore
        let materialAfter = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
        let noKeyCreated = materialAfter.keys == materialBefore.keys && materialAfter.items == materialBefore.items
        let passed = results.filter { $0 }.count
        let allSafe = !results.isEmpty && passed == results.count && !anyRecovered && unchanged && noKeyCreated && securityCalls == 0
        log("S-10 summary", allSafe ? "ALL FAILED SAFELY" : "CHECK THE LINES ABOVE",
            "\(passed)/\(results.count) failed at the expected stage; any reported as recovered=\(anyRecovered); wallet files unchanged=\(unchanged); device material unchanged=\(noKeyCreated) (keys \(materialBefore.keys)→\(materialAfter.keys), items \(materialBefore.items)→\(materialAfter.items)); Security-framework calls during the checks=\(securityCalls) (must be 0)")
    }

    private func logStagingProtection(_ when: String) {
        log("B dir Staging [\(when)]", "info", "protection=\(SpikeFiles.protection(of: SpikeFiles.stagingDirectory))")
        for url in SpikeFiles.files(in: SpikeFiles.stagingDirectory) {
            log("B staging \(url.lastPathComponent) [\(when)]", "info", "protection=\(SpikeFiles.protection(of: url))")
        }
    }

    // MARK: - S-9 Locked probe, timed from iOS's lock notification

    /// Apple discards the Complete class key about 10 s after the device locks.
    /// The probe waits for protectedDataWillBecomeUnavailable, then probes 15 s
    /// later. iOS does not guarantee background execution, so the probe records
    /// the lock-notification time and the actual execution time, and reports
    /// INCONCLUSIVE (never a pass, never "protection failed") when it did not
    /// run in time. No background-execution workaround is used.
    private enum P9Key {
        static let armedAt = "probe.p9.armedAt"
        static let lockedAt = "probe.p9.lockedAt"
    }

    /// Latest acceptable execution, in seconds after the lock notification.
    /// Later means the app was suspended and resumed (probably after unlock).
    private static let lockedProbeDelay: UInt64 = 15
    private static let lockedProbeLatestOnTime: Double = 20

    func armLockedProbe() {
        guard requireSelfTests("P9") else { return }
        guard lockObserver == nil else { return }
        lockedProbeArmed = true
        UserDefaults.standard.set(SpikeLog.timestamp(), forKey: P9Key.armedAt)
        UserDefaults.standard.removeObject(forKey: P9Key.lockedAt)
        log("P9", "armed", "lock the device now and leave it locked for at least 60 s")
        lockObserver = NotificationCenter.default.addObserver(
            forName: UIApplication.protectedDataWillBecomeUnavailableNotification, object: nil, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.lockNotificationReceived() }
        }
    }

    /// At launch: a locked probe that was armed or notified but never recorded
    /// an execution did not run. That is INCONCLUSIVE.
    private func reportUnfinishedLockedProbe() {
        let defaults = UserDefaults.standard
        guard let armedAt = defaults.string(forKey: P9Key.armedAt) else { return }
        if let lockedAt = defaults.string(forKey: P9Key.lockedAt) {
            log("P9 previous run", "INCONCLUSIVE",
                "lock notification at \(lockedAt) was recorded but no probe execution was recorded: the app was suspended or terminated first. Not a pass; not evidence that file protection failed")
        } else {
            log("P9 previous run", "INCONCLUSIVE",
                "armed at \(armedAt) but no lock notification was recorded before the app stopped")
        }
        clearLockedProbeState()
    }

    private func clearLockedProbeState() {
        UserDefaults.standard.removeObject(forKey: P9Key.armedAt)
        UserDefaults.standard.removeObject(forKey: P9Key.lockedAt)
        lockedProbeArmed = false
    }

    private func lockNotificationReceived() {
        if let observer = lockObserver { NotificationCenter.default.removeObserver(observer) }
        lockObserver = nil
        let lockedAt = Date()
        let lockedStamp = SpikeLog.timestamp()
        UserDefaults.standard.set(lockedStamp, forKey: P9Key.lockedAt)
        log("P9 lock notification", "received",
            "at=\(lockedStamp) protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable) appState=\(Self.appStateName())")
        let run = LockedProbeRun()
        let box = BackgroundTaskBox()
        lockBackgroundTask = box
        box.id = UIApplication.shared.beginBackgroundTask(withName: "PasscodeProbe.locked") { [weak self] in
            // The expiration handler is called on the main thread.
            MainActor.assumeIsolated {
                if !run.executed {
                    run.expired = true
                    self?.log("P9 background time expired", "INCONCLUSIVE",
                              "iOS ended background execution before the probe ran (lock notification at \(lockedStamp)). Not a pass; not evidence that file protection failed")
                    self?.clearLockedProbeState()
                }
                box.end()
            }
        }
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: Self.lockedProbeDelay * 1_000_000_000)
            guard !run.expired else { return }
            run.executed = true
            let executedStamp = SpikeLog.timestamp()
            let elapsedSeconds = Date().timeIntervalSince(lockedAt)
            let elapsed = String(format: "%.1f", elapsedSeconds)
            let state = Self.appStateName()
            let timing = "lockNotification=\(lockedStamp) executed=\(executedStamp) elapsed=\(elapsed)s appState=\(state) protectedDataAvailable=\(UIApplication.shared.isProtectedDataAvailable)"
            if elapsedSeconds > Self.lockedProbeLatestOnTime || UIApplication.shared.applicationState == .active {
                // The app was suspended and resumed (probably after unlock): the
                // files would be read in the unlocked state, which says nothing
                // about protection while locked. No file reads are logged.
                self.log("P9 locked probe", "INCONCLUSIVE (executed late or after unlock)",
                         "\(timing). Not a pass; not evidence that file protection failed")
            } else {
                self.log("P9 locked probe", "EXECUTED on time", timing)
                self.probeFiles(trigger: "locked +\(elapsed)s")
            }
            self.clearLockedProbeState()
            box.end()
        }
    }

    private static func appStateName() -> String {
        switch UIApplication.shared.applicationState {
        case .active: return "active"
        case .inactive: return "inactive"
        case .background: return "background"
        @unknown default: return "unknown"
        }
    }

    // MARK: - Reset (verified)

    func reset() {
        for line in SpikeKeychain.deleteAll(keyTags: Self.candidateTags + (manifest?.generations.map(\.keyTag) ?? [])) {
            log("RESET keychain", "info", line)
        }
        let fileFailures = SpikeFiles.deleteAll()
        for failure in fileFailures { log("RESET files", "NOT DELETED", failure) }
        Manifest.clear()
        manifest = nil
        revealedPhrase = nil
        let remaining = SpikeKeychain.countDeviceMaterial(keyTags: Self.candidateTags)
        let clean = remaining.keys == 0 && remaining.items == 0 && fileFailures.isEmpty
        log("RESET", clean ? "verified clean" : "INCOMPLETE",
            "keys returned=\(remaining.keys) items returned=\(remaining.items) file failures=\(fileFailures.count); log kept")
    }
}

/// Holds a background-task identifier; main-actor isolated, so it is safe to
/// share between the expiration handler and the delayed task.
@MainActor
final class BackgroundTaskBox {
    var id: UIBackgroundTaskIdentifier = .invalid

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}

/// Shared state of one locked-probe run (main-actor isolated).
@MainActor
final class LockedProbeRun {
    var executed = false
    var expired = false
}
