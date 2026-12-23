// Kartka — CWDomain. Receipt archive (SPEC §5.12b, FR-150…163; DATA_MODEL §5.1).
//
// A receipt is proof of purchase: a photo plus a few typed fields. It is its
// own record type, not a wallet item kind: it has no barcode to present and
// never appears among the cards. Line items and statistics are Stage 8.
//
// The record codec (field numbers) is written when Stage 2 starts.

import Foundation

public struct Receipt: Equatable, Sendable {
    public var id: UUID
    /// The date printed on the receipt, as a calendar date. Required (FR-152).
    public var purchasedOn: LocalDate
    public var merchant: String?
    /// What was bought, in the user's words.
    public var title: String?
    /// Exact decimal; never a floating-point number.
    public var total: Decimal?
    /// ISO 4217 alpha code, required when `total` is set.
    public var currency: String?
    public var notes: String?
    public var categoryID: UUID?
    public var tagIDs: [UUID]
    /// One of the user's cards, if the purchase belongs to it.
    public var linkedItemID: UUID?
    public var returnUntil: LocalDate?
    public var warrantyUntil: LocalDate?
    /// Text of a QR code printed on the receipt, exactly as scanned. Never opened automatically (FR-158).
    public var qrText: String?
    /// Encrypted images of the receipt, in page order. At least one (FR-154).
    public var pageAttachmentIDs: [UUID]
    public var createdAt: Date
    public var updatedAt: Date
    public var archivedAt: Date?
    public var deletedAt: Date?

    public init(id: UUID = UUID(), purchasedOn: LocalDate, merchant: String? = nil, title: String? = nil,
                total: Decimal? = nil, currency: String? = nil, notes: String? = nil, categoryID: UUID? = nil,
                tagIDs: [UUID] = [], linkedItemID: UUID? = nil, returnUntil: LocalDate? = nil,
                warrantyUntil: LocalDate? = nil, qrText: String? = nil, pageAttachmentIDs: [UUID],
                createdAt: Date, updatedAt: Date, archivedAt: Date? = nil, deletedAt: Date? = nil) {
        self.id = id
        self.purchasedOn = purchasedOn
        self.merchant = merchant
        self.title = title
        self.total = total
        self.currency = currency
        self.notes = notes
        self.categoryID = categoryID
        self.tagIDs = tagIDs
        self.linkedItemID = linkedItemID
        self.returnUntil = returnUntil
        self.warrantyUntil = warrantyUntil
        self.qrText = qrText
        self.pageAttachmentIDs = pageAttachmentIDs
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.archivedAt = archivedAt
        self.deletedAt = deletedAt
    }

    /// True while goods can still be returned; nil when no return date was entered.
    public func isReturnOpen(today: LocalDate) -> Bool? {
        returnUntil.map { today <= $0 }
    }

    /// True while the warranty runs; nil when no warranty date was entered.
    public func isUnderWarranty(today: LocalDate) -> Bool? {
        warrantyUntil.map { today <= $0 }
    }
}

public enum ReceiptIssue: Equatable, Sendable {
    /// The image is the evidence: a receipt without one is not saved.
    case noPages
    case tooManyPages(limit: Int)
    case duplicatePages
    case textTooLong(field: String, limit: Int)
    case purchaseInFuture
    case totalNegative
    case totalTooLarge
    case totalTooPrecise(maximumFractionDigits: Int)
    case currencyMissing
    case currencyInvalid
    case returnBeforePurchase
    case warrantyBeforePurchase
    case tooManyTags(limit: Int)
    case duplicateTags
    case updatedBeforeCreated
}

/// Reports problems; never repairs or changes a receipt.
public enum ReceiptValidator {
    public enum Limits {
        public static let pages = 10
        public static let merchant = 80
        public static let title = 80
        public static let notes = 4000
        public static let qrText = 2048
        public static let tags = 20
        public static let maximumTotal = Decimal(1_000_000_000)
    }

    /// `today` is passed in so results do not depend on the clock.
    public static func issues(in receipt: Receipt, today: LocalDate) -> [ReceiptIssue] {
        var issues: [ReceiptIssue] = []
        func limit(_ text: String?, _ field: String, _ maximum: Int) {
            // Characters and bytes, as for wallet items: one "character" can be an
            // unbounded run of combining marks.
            if let text, text.count > maximum || text.utf8.count > maximum * ItemValidator.Limits.bytesPerCharacter {
                issues.append(.textTooLong(field: field, limit: maximum))
            }
        }

        if receipt.pageAttachmentIDs.isEmpty { issues.append(.noPages) }
        if receipt.pageAttachmentIDs.count > Limits.pages { issues.append(.tooManyPages(limit: Limits.pages)) }
        if Set(receipt.pageAttachmentIDs).count != receipt.pageAttachmentIDs.count { issues.append(.duplicatePages) }

        limit(receipt.merchant, "merchant", Limits.merchant)
        limit(receipt.title, "title", Limits.title)
        limit(receipt.notes, "notes", Limits.notes)
        limit(receipt.qrText, "qrText", Limits.qrText)

        if receipt.purchasedOn > today { issues.append(.purchaseInFuture) }
        if let date = receipt.returnUntil, date < receipt.purchasedOn { issues.append(.returnBeforePurchase) }
        if let date = receipt.warrantyUntil, date < receipt.purchasedOn { issues.append(.warrantyBeforePurchase) }

        if let currency = receipt.currency, !ItemValidator.isCurrencyCode(currency) { issues.append(.currencyInvalid) }
        if let total = receipt.total {
            if total < 0 { issues.append(.totalNegative) }
            if total > Limits.maximumTotal { issues.append(.totalTooLarge) }
            if let currency = receipt.currency {
                let allowed = ItemValidator.fractionDigits(for: currency)
                if ItemValidator.isCurrencyCode(currency), ItemValidator.fractionDigitCount(total) > allowed {
                    issues.append(.totalTooPrecise(maximumFractionDigits: allowed))
                }
            } else {
                issues.append(.currencyMissing)
            }
        }

        if receipt.tagIDs.count > Limits.tags { issues.append(.tooManyTags(limit: Limits.tags)) }
        if Set(receipt.tagIDs).count != receipt.tagIDs.count { issues.append(.duplicateTags) }
        if receipt.updatedAt < receipt.createdAt { issues.append(.updatedBeforeCreated) }
        return issues
    }
}

/// Which receipts are shown and in what order (FR-157). Pure functions.
public enum ReceiptListing {
    public static func filter(_ receipts: [Receipt], _ filter: ItemFilter) -> [Receipt] {
        receipts.filter { receipt in
            switch filter {
            case .active: return receipt.deletedAt == nil && receipt.archivedAt == nil
            case .archived: return receipt.deletedAt == nil && receipt.archivedAt != nil
            case .deleted: return receipt.deletedAt != nil
            }
        }
    }

    /// Newest purchase first; the same day by time added, newest first. Ties end on the ID.
    public static func sorted(_ receipts: [Receipt]) -> [Receipt] {
        receipts.sorted { a, b in
            if a.purchasedOn != b.purchasedOn { return a.purchasedOn > b.purchasedOn }
            if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            return a.id.uuidString < b.id.uuidString
        }
    }

    /// Receipts bought on or between the two dates. A nil bound is open.
    public static func purchased(_ receipts: [Receipt], from: LocalDate? = nil, through: LocalDate? = nil) -> [Receipt] {
        receipts.filter { receipt in
            if let from, receipt.purchasedOn < from { return false }
            if let through, receipt.purchasedOn > through { return false }
            return true
        }
    }

    /// Receipts that match every word of the query in the shop name, title or
    /// notes, ignoring case, in their original order. An empty query matches all.
    public static func search(_ receipts: [Receipt], query: String) -> [Receipt] {
        let words = Normalization.organization(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return receipts }
        return receipts.filter { receipt in
            let texts = [receipt.merchant, receipt.title, receipt.notes].compactMap { $0 }.map(Normalization.organization)
            return words.allSatisfy { word in texts.contains(where: { $0.contains(word) }) }
        }
    }
}
