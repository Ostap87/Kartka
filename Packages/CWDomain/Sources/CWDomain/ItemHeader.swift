// Kartka — CWDomain. The listing part of an item (DATA_MODEL §3.1, part H).
//
// A header holds exactly what the record header stores: enough to list, sort
// and search items without opening a body or a secret (ARCHITECTURE §5.3).
// It never holds a card number, a barcode payload, notes or a PIN. The only
// number data is `numberSuffix`, the documented 4-character suffix.

import Foundation

public struct ItemHeader: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var kind: ItemKind
    public var organization: String
    public var displayName: String?
    public var colorRGBA: UInt32?
    public var categoryID: UUID?
    public var tagIDs: [UUID]
    public var isFavorite: Bool
    public var pinnedRank: UInt16?
    public var customRank: String?
    public var expiresOn: LocalDate?
    public var createdAt: Date
    public var updatedAt: Date
    public var lastUsedAt: Date?
    public var archivedAt: Date?
    public var deletedAt: Date?
    /// Last 4 characters of the normalized primary number, when it has at least 8.
    public var numberSuffix: String?
    public var thumbnailAttachmentID: UUID?
    /// When a coupon was marked as used; nil for an unused coupon and for
    /// every other kind. Copied from the coupon details on every write so the
    /// "used / unused" filter (FR-006) works without opening bodies.
    public var usedAt: Date?
    /// This card's own choice for its expiration reminder.
    public var reminder: ItemReminder

    public init(id: UUID, kind: ItemKind, organization: String, displayName: String? = nil, colorRGBA: UInt32? = nil,
                categoryID: UUID? = nil, tagIDs: [UUID] = [], isFavorite: Bool = false, pinnedRank: UInt16? = nil,
                customRank: String? = nil, expiresOn: LocalDate? = nil, createdAt: Date, updatedAt: Date,
                lastUsedAt: Date? = nil, archivedAt: Date? = nil, deletedAt: Date? = nil,
                numberSuffix: String? = nil, thumbnailAttachmentID: UUID? = nil, usedAt: Date? = nil,
                reminder: ItemReminder = .standard) {
        self.id = id
        self.kind = kind
        self.organization = organization
        self.displayName = displayName
        self.colorRGBA = colorRGBA
        self.categoryID = categoryID
        self.tagIDs = tagIDs
        self.isFavorite = isFavorite
        self.pinnedRank = pinnedRank
        self.customRank = customRank
        self.expiresOn = expiresOn
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastUsedAt = lastUsedAt
        self.archivedAt = archivedAt
        self.deletedAt = deletedAt
        self.numberSuffix = numberSuffix
        self.thumbnailAttachmentID = thumbnailAttachmentID
        self.usedAt = usedAt
        self.reminder = reminder
    }

    /// The "used" time a header carries for an item: only coupons have one.
    public static func usedAt(of item: WalletItem) -> Date? {
        if case .coupon(let details) = item.details { return details.usedAt }
        return nil
    }

    /// The header of a whole item, with the suffix derived the same way the
    /// record codec derives it.
    public init(item: WalletItem) {
        self.init(id: item.id, kind: item.kind, organization: item.organization, displayName: item.displayName,
                  colorRGBA: item.colorRGBA, categoryID: item.categoryID, tagIDs: item.tagIDs,
                  isFavorite: item.isFavorite, pinnedRank: item.pinnedRank, customRank: item.customRank,
                  expiresOn: item.expiresOn, createdAt: item.createdAt, updatedAt: item.updatedAt,
                  lastUsedAt: item.lastUsedAt, archivedAt: item.archivedAt, deletedAt: item.deletedAt,
                  numberSuffix: Normalization.numberSuffix(of: item),
                  thumbnailAttachmentID: item.thumbnailAttachmentID, usedAt: ItemHeader.usedAt(of: item), reminder: item.reminder)
    }
}

/// What filtering and sorting need. Both a whole item and a header have it,
/// so the same rules apply to either.
public protocol ListableItem {
    var id: UUID { get }
    var organization: String { get }
    var displayName: String? { get }
    var pinnedRank: UInt16? { get }
    var customRank: String? { get }
    var expiresOn: LocalDate? { get }
    var createdAt: Date { get }
    var lastUsedAt: Date? { get }
    var archivedAt: Date? { get }
    var deletedAt: Date? { get }
}

extension WalletItem: ListableItem {}
extension ItemHeader: ListableItem {}

extension WalletItem: Identifiable {}
extension Barcode: Identifiable {}
extension BalanceEntry: Identifiable {}

public extension Date {
    /// The value a record stores: whole milliseconds (DATA_MODEL §1, `Instant`).
    /// Round dates with this where they enter the model, so that an item read
    /// back from storage is equal to the item that was written.
    public var roundedToMilliseconds: Date {
        Date(timeIntervalSince1970: (timeIntervalSince1970 * 1000).rounded() / 1000)
    }
}
