// Kartka — CWDomain. Item validation (SPEC FR-080, FR-082; limits from DATA_MODEL §3).
// The validator reports problems; it never repairs or changes an item.

import Foundation

public enum ValidationIssue: Equatable, Sendable {
    case organizationEmpty
    case textTooLong(field: String, limit: Int)
    case tooManyBarcodes(limit: Int)
    /// A non-empty barcode list must have exactly one primary barcode.
    case primaryBarcodeCount(actual: Int)
    case barcodePayloadMissing(index: Int)
    /// A barcode holds either text or bytes, never both.
    case barcodePayloadAmbiguous(index: Int)
    case barcodeBytesTooLong(index: Int, limit: Int)
    case barcodePayload(index: Int, issue: PayloadIssue)
    /// The UPC-A display hint is only valid for an EAN-13 payload that starts with "0".
    case upcAHintNotAllowed(index: Int)
    case tooManyTags(limit: Int)
    case duplicateTags
    case updatedBeforeCreated
    case tooManyPassFields(limit: Int)
    /// The card's own reminder asks for a number of days outside 0…365.
    case reminderDaysOutOfRange
    /// A time before 1970 or absurdly far in the future: the record cannot hold it.
    case timeOutOfRange(field: String)
    case expiresBeforePurchase
    /// `validFrom` is after `expiresOn` (DATA_MODEL §10).
    case expiresBeforeValidFrom
    /// An amount is not a number.
    case amountInvalid
    case purchaseInFuture
    case balanceNegative
    case balanceTooLarge
    case balanceTooPrecise(maximumFractionDigits: Int)
    case currencyMissing
    case currencyInvalid
    case couponTitleEmpty
    /// A coupon needs a promo code, a barcode or a description.
    case couponHasNoContent
    case boardingPassIdentityMissing
    case tooManyAttachments(limit: Int)
    case duplicateAttachments
    case balanceHistoryTooLong(limit: Int)
}

public enum ItemValidator {
    public enum Limits {
        public static let organization = 120
        public static let displayName = 120
        public static let cardNumber = 128
        public static let notes = 4000
        public static let pin = 32
        public static let barcodes = 5
        public static let barcodeLabel = 40
        public static let barcodeBytes = 4096
        public static let tags = 20
        public static let attachments = 10
        public static let balanceNote = 200
        public static let customRank = 64
        public static let passText = 120
        /// Flight number, airport code, seat, gate, terminal, boarding group.
        public static let passShortText = 16
        public static let passTimeZone = 64
        public static let passFields = 100
        public static let passFieldKey = 64
        public static let passFieldLabel = 200
        public static let passFieldValue = 2000
        public static let maximumBalance = Decimal(1_000_000_000)
        /// UTF-8 bytes allowed per character of a text limit.
        public static let bytesPerCharacter = 4
        /// Points are usually whole; some programmes show two or three decimals.
        public static let pointsFractionDigits = 3
    }

    /// ISO 4217 currencies whose minor unit is not 2 decimal places. Compared
    /// on 2026-12-23 with the maintenance agency's List One (SIX Group,
    /// `list-one.xml`, published 2026-09-17): every code with a minor unit
    /// other than 2 is in one of these three sets. The table changes a few
    /// times a year, so the comparison is repeated before each release.
    static let zeroDecimalCurrencies: Set<String> = ["BIF", "CLP", "DJF", "GNF", "ISK", "JPY", "KMF", "KRW", "PYG",
                                                     "RWF", "UGX", "UYI", "VND", "VUV", "XAF", "XOF", "XPF"]
    static let fourDecimalCurrencies: Set<String> = ["CLF", "UYW"]
    static let threeDecimalCurrencies: Set<String> = ["BHD", "IQD", "JOD", "KWD", "LYD", "OMR", "TND"]

    static func fractionDigits(for currency: String) -> Int {
        if zeroDecimalCurrencies.contains(currency) { return 0 }
        if threeDecimalCurrencies.contains(currency) { return 3 }
        if fourDecimalCurrencies.contains(currency) { return 4 }
        return 2
    }

    /// Every problem found. `today` is injected so results do not depend on the clock.
    public static func issues(in item: WalletItem, today: LocalDate) -> [ValidationIssue] {
        var issues: [ValidationIssue] = []

        // A limit counts characters as a person sees them, and also bytes: one
        // visible character can carry any number of combining marks, and a
        // record that grows past the codec's size limit could not be read back.
        func limit(_ value: String?, _ field: String, _ maximum: Int) {
            if let value, value.count > maximum || value.utf8.count > maximum * Limits.bytesPerCharacter {
                issues.append(.textTooLong(field: field, limit: maximum))
            }
        }

        if item.organization.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append(.organizationEmpty)
        }
        limit(item.organization, "organization", Limits.organization)
        limit(item.displayName, "displayName", Limits.displayName)
        limit(item.cardNumber, "cardNumber", Limits.cardNumber)
        limit(item.notes, "notes", Limits.notes)
        limit(item.pin, "pin", Limits.pin)

        // Barcodes
        if item.barcodes.count > Limits.barcodes { issues.append(.tooManyBarcodes(limit: Limits.barcodes)) }
        if !item.barcodes.isEmpty {
            let primaries = item.barcodes.filter { $0.isPrimary }.count
            if primaries != 1 { issues.append(.primaryBarcodeCount(actual: primaries)) }
        }
        for (index, barcode) in item.barcodes.enumerated() {
            if barcode.payloadString == nil && barcode.payloadBytes == nil {
                issues.append(.barcodePayloadMissing(index: index))
            }
            if barcode.payloadString != nil && barcode.payloadBytes != nil {
                issues.append(.barcodePayloadAmbiguous(index: index))
            }
            if let bytes = barcode.payloadBytes, bytes.count > Limits.barcodeBytes {
                issues.append(.barcodeBytesTooLong(index: index, limit: Limits.barcodeBytes))
            }
            if let payload = barcode.payloadString, let issue = barcode.symbology.validate(payload) {
                issues.append(.barcodePayload(index: index, issue: issue))
            }
            if barcode.displayHint == .upcA,
               !(barcode.symbology == .ean13 && (barcode.payloadString ?? "").hasPrefix("0")) {
                issues.append(.upcAHintNotAllowed(index: index))
            }
            limit(barcode.label, "barcodes[\(index)].label", Limits.barcodeLabel)
        }

        // Tags and timestamps
        if item.tagIDs.count > Limits.tags { issues.append(.tooManyTags(limit: Limits.tags)) }
        if Set(item.tagIDs).count != item.tagIDs.count { issues.append(.duplicateTags) }
        if item.updatedAt < item.createdAt { issues.append(.updatedBeforeCreated) }
        // The record keeps times as whole milliseconds since 1970 and refuses
        // anything else, so the same range is reported here, before saving.
        var moments: [(String, Date?)] = [("createdAt", item.createdAt), ("updatedAt", item.updatedAt),
                                          ("lastUsedAt", item.lastUsedAt), ("archivedAt", item.archivedAt),
                                          ("deletedAt", item.deletedAt)]
        switch item.details {
        case .coupon(let details): moments.append(("usedAt", details.usedAt))
        case .giftCard(let details): moments += details.balanceHistory.map { ("balanceHistory.at", $0.at) }
        case .loyaltyCard(let details): moments += details.pointsHistory.map { ("pointsHistory.at", $0.at) }
        case .boardingPass(let identity):
            moments += [("departureAt", identity.info.departureAt), ("boardingAt", identity.info.boardingAt),
                        ("passExpirationDate", identity.info.expirationDate), ("importedAt", identity.info.importedAt)]
        case .membership: break
        }
        var reported = Set<String>()
        for (field, date) in moments {
            guard let date, !ItemRecordCodec.isStorable(date), reported.insert(field).inserted else { continue }
            issues.append(.timeOutOfRange(field: field))
        }
        if item.attachmentIDs.count > Limits.attachments { issues.append(.tooManyAttachments(limit: Limits.attachments)) }
        if Set(item.attachmentIDs).count != item.attachmentIDs.count { issues.append(.duplicateAttachments) }
        limit(item.customRank, "customRank", Limits.customRank)
        if !item.reminder.isValid { issues.append(.reminderDaysOutOfRange) }

        // Kind-specific rules
        switch item.details {
        case .loyaltyCard(let details):
            if details.pointsHistory.count > BalanceEntry.maximumHistory {
                issues.append(.balanceHistoryTooLong(limit: BalanceEntry.maximumHistory))
            }
            for (index, entry) in details.pointsHistory.enumerated() {
                limit(entry.note, "pointsHistory[\(index)].note", Limits.balanceNote)
            }
            let historyPoints = details.pointsHistory.flatMap { entry -> [Decimal] in
                if let previous = entry.previous { return [previous, entry.new] }
                return [entry.new]
            }
            if ([details.pointsBalance].compactMap({ $0 }) + historyPoints).contains(where: { $0.isNaN }) {
                issues.append(.amountInvalid)
            }
            if let points = details.pointsBalance, !points.isNaN {
                if points < 0 { issues.append(.balanceNegative) }
                if points > Limits.maximumBalance { issues.append(.balanceTooLarge) }
                if fractionDigitCount(points) > Limits.pointsFractionDigits {
                    issues.append(.balanceTooPrecise(maximumFractionDigits: Limits.pointsFractionDigits))
                }
            }
        case .membership(let details):
            limit(details.memberName, "memberName", 120)
            limit(details.membershipID, "membershipID", 128)
            limit(details.level, "level", 60)
            limit(details.issuingOrganization, "issuingOrganization", 120)
            if let validFrom = details.validFrom, let expiresOn = item.expiresOn, expiresOn < validFrom {
                issues.append(.expiresBeforeValidFrom)
            }
        case .giftCard(let details):
            if let purchasedOn = details.purchasedOn {
                if purchasedOn > today { issues.append(.purchaseInFuture) }
                if let expiresOn = item.expiresOn, expiresOn < purchasedOn { issues.append(.expiresBeforePurchase) }
            }
            if let currency = details.currency, !isCurrencyCode(currency) { issues.append(.currencyInvalid) }
            if details.balanceHistory.count > BalanceEntry.maximumHistory {
                issues.append(.balanceHistoryTooLong(limit: BalanceEntry.maximumHistory))
            }
            for (index, entry) in details.balanceHistory.enumerated() {
                limit(entry.note, "balanceHistory[\(index)].note", Limits.balanceNote)
            }
            let historyAmounts = details.balanceHistory.flatMap { entry -> [Decimal] in
                if let previous = entry.previous { return [previous, entry.new] }
                return [entry.new]
            }
            if ([details.balance, details.initialValue].compactMap({ $0 }) + historyAmounts).contains(where: { $0.isNaN }) {
                issues.append(.amountInvalid)
            }
            for amount in [details.balance, details.initialValue].compactMap({ $0 }) where !amount.isNaN {
                if amount < 0 { issues.append(.balanceNegative) }
                if amount > Limits.maximumBalance { issues.append(.balanceTooLarge) }
            }
            if let initialValue = details.initialValue, !initialValue.isNaN,
               let currency = details.currency, isCurrencyCode(currency),
               fractionDigitCount(initialValue) > fractionDigits(for: currency) {
                issues.append(.balanceTooPrecise(maximumFractionDigits: fractionDigits(for: currency)))
            }
            if let balance = details.balance, !balance.isNaN {
                if let currency = details.currency {
                    let allowed = fractionDigits(for: currency)
                    if isCurrencyCode(currency), fractionDigitCount(balance) > allowed {
                        issues.append(.balanceTooPrecise(maximumFractionDigits: allowed))
                    }
                } else {
                    issues.append(.currencyMissing)
                }
            }
        case .coupon(let details):
            if details.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append(.couponTitleEmpty) }
            limit(details.title, "title", 120)
            limit(details.descriptionText, "descriptionText", 2000)
            limit(details.discountText, "discountText", 60)
            limit(details.promoCode, "promoCode", 64)
            let hasPromo = !(details.promoCode ?? "").isEmpty
            let hasDescription = !(details.descriptionText ?? "").isEmpty
            if !hasPromo && !hasDescription && item.barcodes.isEmpty { issues.append(.couponHasNoContent) }
            if let validFrom = details.validFrom, let expiresOn = item.expiresOn, expiresOn < validFrom {
                issues.append(.expiresBeforeValidFrom)
            }
        case .boardingPass(let identity):
            if identity.passTypeIdentifier.isEmpty || identity.serialNumber.isEmpty {
                issues.append(.boardingPassIdentityMissing)
            }
            let info = identity.info
            limit(info.airline, "airline", Limits.passText)
            limit(info.passengerName, "passengerName", Limits.passText)
            limit(info.flightNumber, "flightNumber", Limits.passShortText)
            limit(info.originCode, "originCode", Limits.passShortText)
            limit(info.destinationCode, "destinationCode", Limits.passShortText)
            limit(info.departureTimeZone, "departureTimeZone", Limits.passTimeZone)
            limit(info.seat, "seat", Limits.passShortText)
            limit(info.gate, "gate", Limits.passShortText)
            limit(info.terminal, "terminal", Limits.passShortText)
            limit(info.boardingGroup, "boardingGroup", Limits.passShortText)
            if info.rawFields.count > Limits.passFields { issues.append(.tooManyPassFields(limit: Limits.passFields)) }
            // One report per kind of problem, however many fields have it.
            if info.rawFields.contains(where: { !PassFieldValue.fits($0) }) {
                issues.append(.textTooLong(field: "rawFields", limit: Limits.passFieldValue))
            }
        }
        return issues
    }

    /// Issues that prevent saving. A failed check digit does not block when the
    /// user has chosen to save anyway (`validationOverride`).
    public static func blockingIssues(in item: WalletItem, today: LocalDate) -> [ValidationIssue] {
        issues(in: item, today: today).filter { issue in
            if case .barcodePayload(_, let payloadIssue) = issue, payloadIssue.isOverridable, item.validationOverride {
                return false
            }
            return true
        }
    }

    /// Three ASCII uppercase letters. Whether the code is an assigned ISO 4217
    /// currency is not checked here.
    static func isCurrencyCode(_ code: String) -> Bool {
        code.count == 3 && code.allSatisfy { character in
            guard let ascii = character.asciiValue else { return false }
            return ascii >= 65 && ascii <= 90
        }
    }

    /// Number of significant digits after the decimal point (12.50 → 1, 12.345 → 3).
    static func fractionDigitCount(_ value: Decimal) -> Int {
        var rounded = Decimal()
        var source = value
        for digits in 0...9 {
            NSDecimalRound(&rounded, &source, digits, .plain)
            if rounded == value { return digits }
        }
        return 10
    }
}

extension PassFieldValue {
    /// Whether a pass field is within the limits a record accepts. The pass
    /// importer uses the same rule to leave out a field instead of cutting it.
    public static func fits(_ field: PassFieldValue) -> Bool {
        func within(_ text: String, _ maximum: Int) -> Bool {
            text.count <= maximum && text.utf8.count <= maximum * ItemValidator.Limits.bytesPerCharacter
        }
        return within(field.key, ItemValidator.Limits.passFieldKey)
            && within(field.label ?? "", ItemValidator.Limits.passFieldLabel)
            && within(field.value, ItemValidator.Limits.passFieldValue)
    }
}
