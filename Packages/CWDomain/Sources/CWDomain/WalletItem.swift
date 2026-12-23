// Kartka — CWDomain. Wallet items (DATA_MODEL §3). Plain values: no storage,
// no encryption, no UI. Field names follow DATA_MODEL.
//
// Not modelled yet (added with the stages that need them): full boarding pass
// details (Stage 2) and sync conflicts (Stage 4).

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

/// What a loyalty card adds to the common fields (SPEC FR-039).
public struct LoyaltyDetails: Equatable, Sendable {
    /// Points as typed by the user: a plain number with no currency. Exact
    /// decimal; never a floating-point number.
    public var pointsBalance: Decimal?
    /// Manual changes of the points balance, oldest first.
    public var pointsHistory: [BalanceEntry]

    public init(pointsBalance: Decimal? = nil, pointsHistory: [BalanceEntry] = []) {
        self.pointsBalance = pointsBalance
        self.pointsHistory = pointsHistory
    }

    /// Sets a new points balance and records the change. Nothing is fetched
    /// from the shop: the number is always typed by the user.
    public mutating func updatePoints(to newBalance: Decimal, at date: Date, note: String? = nil, id: UUID = UUID()) {
        pointsHistory.append(BalanceEntry(id: id, at: date, previous: pointsBalance, new: newBalance, note: note))
        if pointsHistory.count > BalanceEntry.maximumHistory {
            pointsHistory.removeFirst(pointsHistory.count - BalanceEntry.maximumHistory)
        }
        pointsBalance = newBalance
    }
}

public struct GiftCardDetails: Equatable, Sendable {
    /// Exact decimal; never a floating-point number.
    public var balance: Decimal?
    /// ISO 4217 alpha code, required when `balance` is set.
    public var currency: String?
    public var purchasedOn: LocalDate?
    public var initialValue: Decimal?
    /// Manual balance updates, oldest first (FR-036).
    public var balanceHistory: [BalanceEntry]

    public init(balance: Decimal? = nil, currency: String? = nil, purchasedOn: LocalDate? = nil, initialValue: Decimal? = nil,
                balanceHistory: [BalanceEntry] = []) {
        self.balance = balance
        self.currency = currency
        self.purchasedOn = purchasedOn
        self.initialValue = initialValue
        self.balanceHistory = balanceHistory
    }

    /// Sets a new balance and records the change. Nothing is fetched from a
    /// server: balance updates are always typed by the user (FR-036).
    public mutating func updateBalance(to newBalance: Decimal, at date: Date, note: String? = nil, id: UUID = UUID()) {
        balanceHistory.append(BalanceEntry(id: id, at: date, previous: balance, new: newBalance, note: note))
        if balanceHistory.count > BalanceEntry.maximumHistory {
            balanceHistory.removeFirst(balanceHistory.count - BalanceEntry.maximumHistory)
        }
        balance = newBalance
    }
}

/// One manual change of a gift card balance or of a loyalty points balance.
public struct BalanceEntry: Equatable, Sendable {
    public static let maximumHistory = 500

    public var id: UUID
    public var at: Date
    public var previous: Decimal?
    public var new: Decimal
    public var note: String?

    public init(id: UUID = UUID(), at: Date, previous: Decimal? = nil, new: Decimal, note: String? = nil) {
        self.id = id
        self.at = at
        self.previous = previous
        self.new = new
        self.note = note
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
/// One field of a pass as the issuer wrote it, kept for display.
public struct PassFieldValue: Equatable, Hashable, Sendable {
    public var key: String
    public var label: String?
    public var value: String

    public init(key: String, label: String? = nil, value: String) {
        self.key = key
        self.label = label
        self.value = value
    }
}

/// What the device's own check of the pass signature said. Only PassKit on the
/// device can say "valid"; anything read from a file is `unknown`.
public enum PassSignatureStatus: Int, Sendable {
    case valid = 1, invalid = 2, unknown = 3
}

/// What a boarding pass said when it was imported (DATA_MODEL §3.6). A copy of
/// the pass at that moment: never current flight information.
public struct BoardingPassInfo: Equatable, Hashable, Sendable {
    public var airline: String?
    public var passengerName: String?
    public var flightNumber: String?
    public var originCode: String?
    public var destinationCode: String?
    public var departureAt: Date?
    /// IANA name, when the pass states one. A pass date carries only an offset,
    /// so this is usually absent.
    public var departureTimeZone: String?
    public var boardingAt: Date?
    public var seat: String?
    public var gate: String?
    public var terminal: String?
    public var boardingGroup: String?
    public var signatureStatus: PassSignatureStatus = .unknown
    /// The original .pkpass, stored as an encrypted attachment.
    public var pkpassAttachmentID: UUID?
    public var expirationDate: Date?
    public var rawFields: [PassFieldValue] = []
    public var importedAt: Date?

    public init() {}
}

public struct BoardingPassIdentity: Equatable, Hashable, Sendable {
    public var passTypeIdentifier: String
    public var serialNumber: String
    /// The issuer marked the pass as no longer valid (pass.json `voided`).
    /// The app shows it; it does not hide or delete the pass.
    public var voided: Bool
    public var info: BoardingPassInfo

    public init(passTypeIdentifier: String, serialNumber: String, voided: Bool = false,
                info: BoardingPassInfo = BoardingPassInfo()) {
        self.passTypeIdentifier = passTypeIdentifier
        self.serialNumber = serialNumber
        self.voided = voided
        self.info = info
    }

    /// What makes two passes the same pass: type and serial number only.
    var sameAs: BoardingPassIdentity {
        BoardingPassIdentity(passTypeIdentifier: passTypeIdentifier, serialNumber: serialNumber)
    }
}

/// Kind-specific fields. The kind is derived from this value, so an item can
/// never carry details of another kind.
public enum KindDetails: Equatable, Sendable {
    case loyaltyCard(LoyaltyDetails)
    case membership(MembershipDetails)
    case giftCard(GiftCardDetails)
    case coupon(CouponDetails)
    case boardingPass(BoardingPassIdentity)

    /// A loyalty card with no points recorded.
    public static let loyalty = KindDetails.loyaltyCard(LoyaltyDetails())

    public var kind: ItemKind {
        switch self {
        case .loyaltyCard: return .loyalty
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
    /// sRGB colour as 0xRRGGBBAA. Nil means the default derived from the organization.
    public var colorRGBA: UInt32?
    /// Position among pinned items; nil means not pinned.
    public var pinnedRank: UInt16?
    /// Fractional index for the user's custom order; nil until the user reorders.
    public var customRank: String?
    /// This card's own choice for its expiration reminder.
    public var reminder: ItemReminder
    public var thumbnailAttachmentID: UUID?
    public var attachmentIDs: [UUID]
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
                colorRGBA: UInt32? = nil, pinnedRank: UInt16? = nil, customRank: String? = nil,
                reminder: ItemReminder = .standard, thumbnailAttachmentID: UUID? = nil, attachmentIDs: [UUID] = [],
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
        self.colorRGBA = colorRGBA
        self.pinnedRank = pinnedRank
        self.customRank = customRank
        self.reminder = reminder
        self.thumbnailAttachmentID = thumbnailAttachmentID
        self.attachmentIDs = attachmentIDs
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
