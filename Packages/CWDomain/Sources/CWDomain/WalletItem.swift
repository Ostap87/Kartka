// Kartka — CWDomain. Wallet items (DATA_MODEL §3). Plain values: no storage,
// no encryption, no UI. Field names follow DATA_MODEL.
//
// Not modelled yet (added with the stages that need them): colour, ranks,
// attachments, gift card balance history, full boarding pass details, sync
// conflicts.

import Foundation

public enum ItemKind: Int, CaseIterable, Sendable {
    case loyalty = 1, membership, giftCard, coupon, boardingPass
}

public enum DisplayHint: Sendable {
    case none, upcA, groupedDigits, hidden
}

public enum ChecksumState: Sendable {
    case valid, notApplicable, overridden
}

public enum ItemSource: Sendable {
    case manual, camera, photo, importFile, pkpass, restore, duplicate
}

public struct Barcode: Equatable, Sendable {
    public var id: UUID
    public var symbology: Symbology
    /// Stored exactly as decoded or typed. Never trimmed, padded or converted.
    public var payloadString: String?
    public var payloadBytes: Data?
    public var displayHint: DisplayHint
    public var isPrimary: Bool
    public var label: String?
    public var checksumState: ChecksumState

    public init(id: UUID = UUID(), symbology: Symbology, payloadString: String? = nil, payloadBytes: Data? = nil,
                displayHint: DisplayHint = .none, isPrimary: Bool = true, label: String? = nil,
                checksumState: ChecksumState = .notApplicable) {
        self.id = id
        self.symbology = symbology
        self.payloadString = payloadString
        self.payloadBytes = payloadBytes
        self.displayHint = displayHint
        self.isPrimary = isPrimary
        self.label = label
        self.checksumState = checksumState
    }
}

public struct MembershipDetails: Equatable, Sendable {
    public var memberName: String?
    public var membershipID: String?
    public var level: String?
    public var issuingOrganization: String?
    public var validFrom: LocalDate?

    public init(memberName: String? = nil, membershipID: String? = nil, level: String? = nil,
                issuingOrganization: String? = nil, validFrom: LocalDate? = nil) {
        self.memberName = memberName
        self.membershipID = membershipID
        self.level = level
        self.issuingOrganization = issuingOrganization
        self.validFrom = validFrom
    }
}

public struct GiftCardDetails: Equatable, Sendable {
    /// Exact decimal; never a floating-point number.
    public var balance: Decimal?
    /// ISO 4217 alpha code, required when `balance` is set.
    public var currency: String?
    public var purchasedOn: LocalDate?
    public var initialValue: Decimal?

    public init(balance: Decimal? = nil, currency: String? = nil, purchasedOn: LocalDate? = nil, initialValue: Decimal? = nil) {
        self.balance = balance
        self.currency = currency
        self.purchasedOn = purchasedOn
        self.initialValue = initialValue
    }
}

public struct CouponDetails: Equatable, Sendable {
    public var title: String
    public var descriptionText: String?
    public var discountText: String?
    public var promoCode: String?
    public var singleUse: Bool
    public var usedAt: Date?
    public var validFrom: LocalDate?

    public init(title: String, descriptionText: String? = nil, discountText: String? = nil, promoCode: String? = nil,
                singleUse: Bool = false, usedAt: Date? = nil, validFrom: LocalDate? = nil) {
        self.title = title
        self.descriptionText = descriptionText
        self.discountText = discountText
        self.promoCode = promoCode
        self.singleUse = singleUse
        self.usedAt = usedAt
        self.validFrom = validFrom
    }
}

/// Identity of an imported boarding pass; the rest of its fields arrive in Stage 2.
public struct BoardingPassIdentity: Equatable, Hashable, Sendable {
    public var passTypeIdentifier: String
    public var serialNumber: String

    public init(passTypeIdentifier: String, serialNumber: String) {
        self.passTypeIdentifier = passTypeIdentifier
        self.serialNumber = serialNumber
    }
}

/// Kind-specific fields. The kind is derived from this value, so an item can
/// never carry details of another kind.
public enum KindDetails: Equatable, Sendable {
    case loyalty
    case membership(MembershipDetails)
    case giftCard(GiftCardDetails)
    case coupon(CouponDetails)
    case boardingPass(BoardingPassIdentity)

    public var kind: ItemKind {
        switch self {
        case .loyalty: return .loyalty
        case .membership: return .membership
        case .giftCard: return .giftCard
        case .coupon: return .coupon
        case .boardingPass: return .boardingPass
        }
    }
}

public struct WalletItem: Equatable, Sendable {
    public var id: UUID
    public var organization: String
    public var displayName: String?
    /// Stored exactly as entered or decoded (leading zeros, spaces and case kept).
    public var cardNumber: String?
    public var barcodes: [Barcode]
    public var notes: String?
    public var expiresOn: LocalDate?
    public var details: KindDetails
    public var source: ItemSource
    /// The user chose to save despite a failed check digit.
    public var validationOverride: Bool
    /// Secret (S3): gift card PIN.
    public var pin: String?
    public var categoryID: UUID?
    public var tagIDs: [UUID]
    public var isFavorite: Bool
    public var createdAt: Date
    public var updatedAt: Date
    public var lastUsedAt: Date?
    public var archivedAt: Date?
    public var deletedAt: Date?

    public var kind: ItemKind { details.kind }

    public init(id: UUID = UUID(), organization: String, displayName: String? = nil, cardNumber: String? = nil,
                barcodes: [Barcode] = [], notes: String? = nil, expiresOn: LocalDate? = nil,
                details: KindDetails = .loyalty, source: ItemSource = .manual, validationOverride: Bool = false,
                pin: String? = nil, categoryID: UUID? = nil, tagIDs: [UUID] = [], isFavorite: Bool = false,
                createdAt: Date, updatedAt: Date, lastUsedAt: Date? = nil, archivedAt: Date? = nil, deletedAt: Date? = nil) {
        self.id = id
        self.organization = organization
        self.displayName = displayName
        self.cardNumber = cardNumber
        self.barcodes = barcodes
        self.notes = notes
        self.expiresOn = expiresOn
        self.details = details
        self.source = source
        self.validationOverride = validationOverride
        self.pin = pin
        self.categoryID = categoryID
        self.tagIDs = tagIDs
        self.isFavorite = isFavorite
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastUsedAt = lastUsedAt
        self.archivedAt = archivedAt
        self.deletedAt = deletedAt
    }

    /// The barcode shown at checkout, if any.
    public var primaryBarcode: Barcode? { barcodes.first(where: { $0.isPrimary }) }

    /// "Expired" when the expiration date is before today (FR-082). A date
    /// without a time lasts until the end of that day.
    public func isExpired(today: LocalDate) -> Bool {
        guard let expiresOn else { return false }
        return expiresOn < today
    }
}
