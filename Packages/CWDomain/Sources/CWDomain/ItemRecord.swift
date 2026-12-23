// Kartka — CWDomain. Item ↔ stored record (DATA_MODEL §3 and §7).
//
// An item is stored as three canonical CBOR maps keyed by field number:
//   header  (#1–#18)  listing and search data, decrypted at unlock
//   body    (#30–#37) card number, barcodes, notes, details
//   secrets (#50)     PIN, decrypted only on explicit reveal
// This file only builds and reads the plaintext maps. Encryption is a separate
// layer and is not part of this package.
//
// Forward compatibility: top-level fields this version does not know are kept
// and written back unchanged (DATA_MODEL §7). Nested maps (a barcode, the
// kind details) do not keep unknown fields, so adding a field there requires
// a new schema version.

import Foundation

public enum RecordPart: String, Sendable {
    case header, body, secrets, barcode, details, balanceEntry
}

public enum RecordError: Error, Equatable, Sendable {
    case notAMap(RecordPart)
    case nonIntegerKey(RecordPart)
    case missing(RecordPart, field: UInt64)
    case wrongType(RecordPart, field: UInt64)
    case invalidValue(RecordPart, field: UInt64)
}

/// An item plus any top-level fields a newer app version wrote.
public struct ItemRecord: Equatable, Sendable {
    public var item: WalletItem
    public var unknownHeader: [CBORPair]
    public var unknownBody: [CBORPair]
    public var unknownSecrets: [CBORPair]

    public init(item: WalletItem, unknownHeader: [CBORPair] = [], unknownBody: [CBORPair] = [], unknownSecrets: [CBORPair] = []) {
        self.item = item
        self.unknownHeader = unknownHeader
        self.unknownBody = unknownBody
        self.unknownSecrets = unknownSecrets
    }
}

/// The three plaintext parts, each a canonical CBOR map.
public struct EncodedItemRecord: Equatable, Sendable {
    public var header: Data
    public var body: Data
    public var secrets: Data

    public init(header: Data, body: Data, secrets: Data) {
        self.header = header
        self.body = body
        self.secrets = secrets
    }
}

public enum ItemRecordCodec {
    public static let schemaVersion = 1

    // MARK: Encode

    public static func encode(_ record: ItemRecord) throws -> EncodedItemRecord {
        let item = record.item

        var header = Writer(part: .header)
        header.put(1, .unsigned(UInt64(item.kind.rawValue)))
        header.put(2, .text(item.organization))
        header.put(3, item.displayName.map(CBORValue.text))
        header.put(4, item.colorRGBA.map { .unsigned(UInt64($0)) })
        header.put(5, item.categoryID.map(uuidValue))
        header.put(6, .array(item.tagIDs.map(uuidValue)))
        header.put(7, .bool(item.isFavorite))
        header.put(8, item.pinnedRank.map { .unsigned(UInt64($0)) })
        header.put(9, item.customRank.map(CBORValue.text))
        header.put(10, item.expiresOn.map { .text($0.description) })
        header.put(11, try instant(item.createdAt, .header, 11))
        header.put(12, try instant(item.updatedAt, .header, 12))
        header.put(13, try item.lastUsedAt.map { try instant($0, .header, 13) })
        header.put(14, try item.archivedAt.map { try instant($0, .header, 14) })
        header.put(15, try item.deletedAt.map { try instant($0, .header, 15) })
        // #16 is derived from the number on every write; it is never read back into the item.
        header.put(16, Normalization.numberSuffix(of: item).map(CBORValue.text))
        header.put(18, item.thumbnailAttachmentID.map(uuidValue))
        // #19 is derived from the coupon details on every write, like #16.
        header.put(19, try ItemHeader.usedAt(of: item).map { try instant($0, .header, 19) })
        // #20 and #21: the card's own reminder choice. Nothing is written for the usual case.
        switch item.reminder {
        case .standard:
            break
        case .off:
            header.put(20, .bool(true))
        case .daysBefore(let days):
            guard ItemReminder.allowedDays.contains(days) else { throw RecordError.invalidValue(.header, field: 21) }
            header.put(21, .unsigned(UInt64(days)))
        }

        var body = Writer(part: .body)
        body.put(30, item.cardNumber.map(CBORValue.text))
        body.put(31, .array(try item.barcodes.map(encodeBarcode)))
        body.put(32, item.notes.map(CBORValue.text))
        body.put(33, .array(item.attachmentIDs.map(uuidValue)))
        body.put(34, try encodeDetails(item.details))
        body.put(35, .unsigned(sourceCode(item.source)))
        body.put(36, .bool(item.validationOverride))

        var secrets = Writer(part: .secrets)
        secrets.put(50, item.pin.map(CBORValue.text))

        return EncodedItemRecord(
            header: try header.finish(adding: record.unknownHeader),
            body: try body.finish(adding: record.unknownBody),
            secrets: try secrets.finish(adding: record.unknownSecrets))
    }

    private static func encodeBarcode(_ barcode: Barcode) throws -> CBORValue {
        var writer = Writer(part: .barcode)
        writer.put(1, uuidValue(barcode.id))
        writer.put(2, .text(barcode.symbology.rawValue))
        writer.put(3, barcode.payloadString.map(CBORValue.text))
        writer.put(4, barcode.payloadBytes.map(CBORValue.bytes))
        writer.put(5, .unsigned(displayHintCode(barcode.displayHint)))
        writer.put(6, .bool(barcode.isPrimary))
        writer.put(7, barcode.label.map(CBORValue.text))
        writer.put(8, .unsigned(checksumCode(barcode.checksumState)))
        return .map(writer.pairs)
    }

    private static func encodeDetails(_ details: KindDetails) throws -> CBORValue {
        var writer = Writer(part: .details)
        switch details {
        case .loyaltyCard(let value):
            // #2 is reserved for a tier name and is not used.
            writer.put(1, try value.pointsBalance.map { try decimalValue($0, .details, 1) })
            if !value.pointsHistory.isEmpty {
                writer.put(3, .array(try value.pointsHistory.map(encodeBalanceEntry)))
            }
        case .membership(let value):
            writer.put(1, value.memberName.map(CBORValue.text))
            writer.put(2, value.membershipID.map(CBORValue.text))
            writer.put(3, value.level.map(CBORValue.text))
            writer.put(4, value.issuingOrganization.map(CBORValue.text))
            writer.put(5, value.validFrom.map { .text($0.description) })
        case .giftCard(let value):
            writer.put(1, try value.balance.map { try decimalValue($0, .details, 1) })
            writer.put(2, value.currency.map(CBORValue.text))
            writer.put(3, value.purchasedOn.map { .text($0.description) })
            writer.put(4, try value.initialValue.map { try decimalValue($0, .details, 4) })
            if !value.balanceHistory.isEmpty {
                writer.put(5, .array(try value.balanceHistory.map(encodeBalanceEntry)))
            }
        case .coupon(let value):
            writer.put(1, .text(value.title))
            writer.put(2, value.descriptionText.map(CBORValue.text))
            writer.put(3, value.discountText.map(CBORValue.text))
            writer.put(4, value.promoCode.map(CBORValue.text))
            writer.put(5, .bool(value.singleUse))
            writer.put(6, try value.usedAt.map { try instant($0, .details, 6) })
            writer.put(7, value.validFrom.map { .text($0.description) })
        case .boardingPass(let value):
            let info = value.info
            writer.put(1, info.airline.map(CBORValue.text))
            writer.put(2, info.passengerName.map(CBORValue.text))
            writer.put(3, info.flightNumber.map(CBORValue.text))
            writer.put(4, info.originCode.map(CBORValue.text))
            writer.put(5, info.destinationCode.map(CBORValue.text))
            writer.put(6, try info.departureAt.map { try instant($0, .details, 6) })
            writer.put(7, info.departureTimeZone.map(CBORValue.text))
            writer.put(8, try info.boardingAt.map { try instant($0, .details, 8) })
            writer.put(9, info.seat.map(CBORValue.text))
            writer.put(10, info.gate.map(CBORValue.text))
            writer.put(11, info.terminal.map(CBORValue.text))
            writer.put(12, info.boardingGroup.map(CBORValue.text))
            writer.put(13, .text(value.passTypeIdentifier))
            writer.put(14, .text(value.serialNumber))
            writer.put(15, .unsigned(UInt64(info.signatureStatus.rawValue)))
            writer.put(16, info.pkpassAttachmentID.map(uuidValue))
            writer.put(17, try info.expirationDate.map { try instant($0, .details, 17) })
            // #18: written only when true; absent means not voided.
            if value.voided { writer.put(18, .bool(true)) }
            if !info.rawFields.isEmpty {
                writer.put(19, .array(info.rawFields.map { field -> CBORValue in
                    var pairs = [CBORPair(.unsigned(1), .text(field.key))]
                    if let label = field.label { pairs.append(CBORPair(.unsigned(2), .text(label))) }
                    pairs.append(CBORPair(.unsigned(3), .text(field.value)))
                    return .map(pairs)
                }))
            }
            writer.put(20, try info.importedAt.map { try instant($0, .details, 20) })
        }
        return .map(writer.pairs)
    }

    private static func encodeBalanceEntry(_ entry: BalanceEntry) throws -> CBORValue {
        var writer = Writer(part: .balanceEntry)
        writer.put(1, uuidValue(entry.id))
        writer.put(2, try instant(entry.at, .balanceEntry, 2))
        writer.put(3, try entry.previous.map { try decimalValue($0, .balanceEntry, 3) })
        writer.put(4, try decimalValue(entry.new, .balanceEntry, 4))
        writer.put(5, entry.note.map(CBORValue.text))
        return .map(writer.pairs)
    }

    private static func decodeBalanceEntry(_ value: CBORValue) throws -> BalanceEntry {
        var reader = try Reader(value, part: .balanceEntry)
        guard let id = try reader.uuid(1) else { throw RecordError.missing(.balanceEntry, field: 1) }
        let at = try reader.requiredInstant(2)
        let previous = try reader.decimal(3)
        guard let new = try reader.decimal(4) else { throw RecordError.missing(.balanceEntry, field: 4) }
        return BalanceEntry(id: id, at: at, previous: previous, new: new, note: try reader.text(5))
    }

    // MARK: Decode

    /// `id` comes from the row the record is stored in; it is not inside the record.
    public static func decode(id: UUID, _ encoded: EncodedItemRecord) throws -> ItemRecord {
        var header = try Reader(try CBOR.decode(encoded.header), part: .header)
        var body = try Reader(try CBOR.decode(encoded.body), part: .body)
        var secrets = try Reader(try CBOR.decode(encoded.secrets), part: .secrets)

        let listing = try readHeader(id: id, &header)

        let cardNumber = try body.text(30)
        var barcodes: [Barcode] = []
        if let list = body.take(31) {
            guard case .array(let values) = list else { throw RecordError.wrongType(.body, field: 31) }
            barcodes = try values.map(decodeBarcode)
        }
        let notes = try body.text(32)
        var attachmentIDs: [UUID] = []
        if let list = body.take(33) {
            guard case .array(let values) = list else { throw RecordError.wrongType(.body, field: 33) }
            attachmentIDs = try values.map { try uuid(from: $0, .body, 33) }
        }
        guard let detailsValue = body.take(34) else { throw RecordError.missing(.body, field: 34) }
        let details = try decodeDetails(detailsValue, kind: listing.kind)
        let source = try sourceValue(try body.requiredUnsigned(35))
        let validationOverride = try body.bool(36) ?? false

        let pin = try secrets.text(50)

        let item = WalletItem(
            id: id, organization: listing.organization, displayName: listing.displayName, cardNumber: cardNumber,
            barcodes: barcodes, notes: notes, expiresOn: listing.expiresOn, details: details, source: source,
            validationOverride: validationOverride, pin: pin, categoryID: listing.categoryID, tagIDs: listing.tagIDs,
            isFavorite: listing.isFavorite, colorRGBA: listing.colorRGBA, pinnedRank: listing.pinnedRank,
            customRank: listing.customRank, reminder: listing.reminder, thumbnailAttachmentID: listing.thumbnailAttachmentID,
            attachmentIDs: attachmentIDs, createdAt: listing.createdAt, updatedAt: listing.updatedAt,
            lastUsedAt: listing.lastUsedAt, archivedAt: listing.archivedAt, deletedAt: listing.deletedAt)
        return ItemRecord(item: item, unknownHeader: header.rest, unknownBody: body.rest, unknownSecrets: secrets.rest)
    }

    /// Reads the header part alone. This is what listing and search use, so a
    /// body or a secret is never opened just to show the wallet.
    public static func decodeHeader(id: UUID, _ header: Data) throws -> ItemHeader {
        var reader = try Reader(try CBOR.decode(header), part: .header)
        return try readHeader(id: id, &reader)
    }

    /// Reads the PIN from the secrets part alone (explicit reveal, FR-035).
    public static func decodePIN(_ secrets: Data) throws -> String? {
        var reader = try Reader(try CBOR.decode(secrets), part: .secrets)
        return try reader.text(50)
    }

    private static func readHeader(id: UUID, _ header: inout Reader) throws -> ItemHeader {
        let kindCode = try header.requiredUnsigned(1)
        guard kindCode <= UInt64(Int.max), let kind = ItemKind(rawValue: Int(kindCode)) else {
            throw RecordError.invalidValue(.header, field: 1)
        }
        let organization = try header.requiredText(2)
        let displayName = try header.text(3)
        var colorRGBA: UInt32?
        if let raw = try header.unsigned(4) {
            guard raw <= UInt64(UInt32.max) else { throw RecordError.invalidValue(.header, field: 4) }
            colorRGBA = UInt32(raw)
        }
        let categoryID = try header.uuid(5)
        var tagIDs: [UUID] = []
        if let tags = header.take(6) {
            guard case .array(let values) = tags else { throw RecordError.wrongType(.header, field: 6) }
            tagIDs = try values.map { try uuid(from: $0, .header, 6) }
        }
        let isFavorite = try header.bool(7) ?? false
        var pinnedRank: UInt16?
        if let raw = try header.unsigned(8) {
            guard raw <= UInt64(UInt16.max) else { throw RecordError.invalidValue(.header, field: 8) }
            pinnedRank = UInt16(raw)
        }
        let customRank = try header.text(9)
        let expiresOn = try header.localDate(10)
        let createdAt = try header.requiredInstant(11)
        let updatedAt = try header.requiredInstant(12)
        let lastUsedAt = try header.instant(13)
        let archivedAt = try header.instant(14)
        let deletedAt = try header.instant(15)
        // #16 is derived data. A whole item recomputes it from the number; a
        // header read alone has nothing else to go by, so it is kept there.
        let numberSuffix = try header.text(16)
        let thumbnailAttachmentID = try header.uuid(18)
        // #19 is derived data too: a whole item reads the value from its details.
        let usedAt = try header.instant(19)
        var reminder = ItemReminder.standard
        let reminderOff = try header.bool(20) ?? false
        let reminderDays = try header.unsigned(21)
        if reminderOff {
            reminder = .off
        } else if let days = reminderDays {
            guard days <= UInt64(ItemReminder.allowedDays.upperBound) else { throw RecordError.invalidValue(.header, field: 21) }
            reminder = .daysBefore(Int(days))
        }

        return ItemHeader(
            id: id, kind: kind, organization: organization, displayName: displayName, colorRGBA: colorRGBA,
            categoryID: categoryID, tagIDs: tagIDs, isFavorite: isFavorite, pinnedRank: pinnedRank,
            customRank: customRank, expiresOn: expiresOn, createdAt: createdAt, updatedAt: updatedAt,
            lastUsedAt: lastUsedAt, archivedAt: archivedAt, deletedAt: deletedAt,
            numberSuffix: numberSuffix, thumbnailAttachmentID: thumbnailAttachmentID, usedAt: usedAt,
            reminder: reminder)
    }

    private static func decodeBarcode(_ value: CBORValue) throws -> Barcode {
        var reader = try Reader(value, part: .barcode)
        guard let id = try reader.uuid(1) else { throw RecordError.missing(.barcode, field: 1) }
        guard let symbology = Symbology(rawValue: try reader.requiredText(2)) else {
            throw RecordError.invalidValue(.barcode, field: 2)
        }
        let payloadString = try reader.text(3)
        var payloadBytes: Data?
        if let raw = reader.take(4) {
            guard case .bytes(let data) = raw else { throw RecordError.wrongType(.barcode, field: 4) }
            payloadBytes = data
        }
        let hint = try displayHintValue(try reader.requiredUnsigned(5))
        let isPrimary = try reader.bool(6) ?? false
        let label = try reader.text(7)
        let checksum = try checksumValue(try reader.requiredUnsigned(8))
        return Barcode(id: id, symbology: symbology, payloadString: payloadString, payloadBytes: payloadBytes,
                       displayHint: hint, isPrimary: isPrimary, label: label, checksumState: checksum)
    }

    private static func decodeDetails(_ value: CBORValue, kind: ItemKind) throws -> KindDetails {
        var reader = try Reader(value, part: .details)
        switch kind {
        case .loyalty:
            var history: [BalanceEntry] = []
            if let list = reader.take(3) {
                guard case .array(let values) = list else { throw RecordError.wrongType(.details, field: 3) }
                history = try values.map(decodeBalanceEntry)
            }
            return .loyaltyCard(LoyaltyDetails(pointsBalance: try reader.decimal(1), pointsHistory: history))
        case .membership:
            return .membership(MembershipDetails(
                memberName: try reader.text(1), membershipID: try reader.text(2), level: try reader.text(3),
                issuingOrganization: try reader.text(4), validFrom: try reader.localDate(5)))
        case .giftCard:
            var history: [BalanceEntry] = []
            if let list = reader.take(5) {
                guard case .array(let values) = list else { throw RecordError.wrongType(.details, field: 5) }
                history = try values.map(decodeBalanceEntry)
            }
            return .giftCard(GiftCardDetails(
                balance: try reader.decimal(1), currency: try reader.text(2),
                purchasedOn: try reader.localDate(3), initialValue: try reader.decimal(4),
                balanceHistory: history))
        case .coupon:
            return .coupon(CouponDetails(
                title: try reader.requiredText(1), descriptionText: try reader.text(2), discountText: try reader.text(3),
                promoCode: try reader.text(4), singleUse: try reader.bool(5) ?? false,
                usedAt: try reader.instant(6), validFrom: try reader.localDate(7)))
        case .boardingPass:
            var info = BoardingPassInfo()
            info.airline = try reader.text(1)
            info.passengerName = try reader.text(2)
            info.flightNumber = try reader.text(3)
            info.originCode = try reader.text(4)
            info.destinationCode = try reader.text(5)
            info.departureAt = try reader.instant(6)
            info.departureTimeZone = try reader.text(7)
            info.boardingAt = try reader.instant(8)
            info.seat = try reader.text(9)
            info.gate = try reader.text(10)
            info.terminal = try reader.text(11)
            info.boardingGroup = try reader.text(12)
            let passType = try reader.requiredText(13)
            let serial = try reader.requiredText(14)
            // Absent in a record written before the field existed: nothing was checked.
            if let raw = try reader.unsigned(15) {
                guard raw <= 3, let status = PassSignatureStatus(rawValue: Int(raw)) else {
                    throw RecordError.invalidValue(.details, field: 15)
                }
                info.signatureStatus = status
            }
            info.pkpassAttachmentID = try reader.uuid(16)
            info.expirationDate = try reader.instant(17)
            let voided = try reader.bool(18) ?? false
            if let list = reader.take(19) {
                guard case .array(let values) = list else { throw RecordError.wrongType(.details, field: 19) }
                info.rawFields = try values.map { value -> PassFieldValue in
                    var field = try Reader(value, part: .details)
                    guard let key = try field.text(1), let text = try field.text(3) else {
                        throw RecordError.invalidValue(.details, field: 19)
                    }
                    return PassFieldValue(key: key, label: try field.text(2), value: text)
                }
            }
            info.importedAt = try reader.instant(20)
            return .boardingPass(BoardingPassIdentity(passTypeIdentifier: passType, serialNumber: serial,
                                                      voided: voided, info: info))
        }
    }

    // MARK: Enumeration codes (recorded in DATA_MODEL §3; never renumber)

    static func sourceCode(_ source: ItemSource) -> UInt64 {
        switch source {
        case .manual: return 1
        case .camera: return 2
        case .photo: return 3
        case .importFile: return 4
        case .pkpass: return 5
        case .restore: return 6
        case .duplicate: return 7
        }
    }

    static func sourceValue(_ code: UInt64) throws -> ItemSource {
        switch code {
        case 1: return .manual
        case 2: return .camera
        case 3: return .photo
        case 4: return .importFile
        case 5: return .pkpass
        case 6: return .restore
        case 7: return .duplicate
        default: throw RecordError.invalidValue(.body, field: 35)
        }
    }

    static func displayHintCode(_ hint: DisplayHint) -> UInt64 {
        switch hint {
        case .none: return 0
        case .upcA: return 1
        case .groupedDigits: return 2
        case .hidden: return 3
        }
    }

    static func displayHintValue(_ code: UInt64) throws -> DisplayHint {
        switch code {
        case 0: return DisplayHint.none
        case 1: return .upcA
        case 2: return .groupedDigits
        case 3: return .hidden
        default: throw RecordError.invalidValue(.barcode, field: 5)
        }
    }

    static func checksumCode(_ state: ChecksumState) -> UInt64 {
        switch state {
        case .notApplicable: return 0
        case .valid: return 1
        case .overridden: return 2
        }
    }

    static func checksumValue(_ code: UInt64) throws -> ChecksumState {
        switch code {
        case 0: return .notApplicable
        case 1: return .valid
        case 2: return .overridden
        default: throw RecordError.invalidValue(.barcode, field: 8)
        }
    }

    // MARK: Value helpers

    static func uuidValue(_ id: UUID) -> CBORValue {
        .bytes(withUnsafeBytes(of: id.uuid) { Data($0) })
    }

    static func uuid(from value: CBORValue, _ part: RecordPart, _ field: UInt64) throws -> UUID {
        guard case .bytes(let data) = value else { throw RecordError.wrongType(part, field: field) }
        guard data.count == 16 else { throw RecordError.invalidValue(part, field: field) }
        let b = Array(data)
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7],
                           b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    /// Milliseconds since the Unix epoch; dates before 1970 are not valid here.
    /// True when a record can hold this time (whole milliseconds since 1970).
    static func isStorable(_ date: Date) -> Bool {
        let milliseconds = (date.timeIntervalSince1970 * 1000).rounded()
        return milliseconds.isFinite && milliseconds >= 0 && milliseconds < 9.0e15
    }

    static func instant(_ date: Date, _ part: RecordPart, _ field: UInt64) throws -> CBORValue {
        guard isStorable(date) else { throw RecordError.invalidValue(part, field: field) }
        return .unsigned(UInt64((date.timeIntervalSince1970 * 1000).rounded()))
    }

    /// Canonical decimal text: no exponent, no trailing fraction zeros ("150.5", "200").
    static func decimalText(_ value: Decimal) -> String {
        var text = NSDecimalNumber(decimal: value).stringValue
        if text.contains(".") {
            while text.hasSuffix("0") { text.removeLast() }
            if text.hasSuffix(".") { text.removeLast() }
        }
        return text
    }

    /// A decimal as record text. Throws for a value the reader would refuse
    /// (not a number, or more digits than a `Decimal` holds), so nothing is
    /// ever written that cannot be read back.
    static func decimalValue(_ value: Decimal, _ part: RecordPart, _ field: UInt64) throws -> CBORValue {
        let text = decimalText(value)
        guard decimal(from: text) != nil else { throw RecordError.invalidValue(part, field: field) }
        return .text(text)
    }

    /// Most digits a `Decimal` keeps exactly.
    static let maximumDecimalDigits = 38

    /// Plain decimal text only: optional minus, digits, optional fraction.
    /// More than 38 digits are refused rather than silently rounded.
    static func decimal(from text: String) -> Decimal? {
        var characters = Substring(text)
        if characters.first == "-" { characters = characters.dropFirst() }
        let pieces = characters.split(separator: ".", omittingEmptySubsequences: false)
        guard pieces.count == 1 || pieces.count == 2, text.count <= 40 else { return nil }
        guard pieces.reduce(0, { $0 + $1.count }) <= maximumDecimalDigits else { return nil }
        for piece in pieces {
            guard !piece.isEmpty, piece.allSatisfy({ ($0.asciiValue ?? 0) >= 48 && ($0.asciiValue ?? 0) <= 57 }) else { return nil }
        }
        return Decimal(string: text, locale: Locale(identifier: "en_US_POSIX"))
    }

    // MARK: Map writer and reader

    struct Writer {
        let part: RecordPart
        var pairs: [CBORPair] = []

        init(part: RecordPart) { self.part = part }

        /// Absent values are left out; a field is never written as null.
        mutating func put(_ field: UInt64, _ value: CBORValue?) {
            if let value { pairs.append(CBORPair(.unsigned(field), value)) }
        }

        func finish(adding unknown: [CBORPair]) throws -> Data {
            try CBOR.encode(.map(pairs + unknown))
        }
    }

    struct Reader {
        let part: RecordPart
        var values: [UInt64: CBORValue] = [:]

        init(_ value: CBORValue, part: RecordPart) throws {
            self.part = part
            guard case .map(let pairs) = value else { throw RecordError.notAMap(part) }
            for pair in pairs {
                guard case .unsigned(let key) = pair.key else { throw RecordError.nonIntegerKey(part) }
                values[key] = pair.value
            }
        }

        mutating func take(_ field: UInt64) -> CBORValue? { values.removeValue(forKey: field) }

        /// Fields that were not read, in key order.
        var rest: [CBORPair] {
            values.keys.sorted().map { CBORPair(.unsigned($0), values[$0]!) }
        }

        mutating func text(_ field: UInt64) throws -> String? {
            guard let value = take(field) else { return nil }
            guard case .text(let text) = value else { throw RecordError.wrongType(part, field: field) }
            return text
        }

        mutating func requiredText(_ field: UInt64) throws -> String {
            guard let text = try text(field) else { throw RecordError.missing(part, field: field) }
            return text
        }

        mutating func bool(_ field: UInt64) throws -> Bool? {
            guard let value = take(field) else { return nil }
            guard case .bool(let flag) = value else { throw RecordError.wrongType(part, field: field) }
            return flag
        }

        mutating func unsigned(_ field: UInt64) throws -> UInt64? {
            guard let value = take(field) else { return nil }
            guard case .unsigned(let number) = value else { throw RecordError.wrongType(part, field: field) }
            return number
        }

        mutating func requiredUnsigned(_ field: UInt64) throws -> UInt64 {
            guard let value = take(field) else { throw RecordError.missing(part, field: field) }
            guard case .unsigned(let number) = value else { throw RecordError.wrongType(part, field: field) }
            return number
        }

        mutating func instant(_ field: UInt64) throws -> Date? {
            guard let value = take(field) else { return nil }
            guard case .unsigned(let milliseconds) = value else { throw RecordError.wrongType(part, field: field) }
            guard milliseconds < 9_000_000_000_000_000 else { throw RecordError.invalidValue(part, field: field) }
            return Date(timeIntervalSince1970: Double(milliseconds) / 1000)
        }

        mutating func requiredInstant(_ field: UInt64) throws -> Date {
            guard let date = try instant(field) else { throw RecordError.missing(part, field: field) }
            return date
        }

        mutating func localDate(_ field: UInt64) throws -> LocalDate? {
            guard let text = try text(field) else { return nil }
            guard let date = LocalDate(iso: text) else { throw RecordError.invalidValue(part, field: field) }
            return date
        }

        mutating func uuid(_ field: UInt64) throws -> UUID? {
            guard let value = take(field) else { return nil }
            return try ItemRecordCodec.uuid(from: value, part, field)
        }

        mutating func decimal(_ field: UInt64) throws -> Decimal? {
            guard let text = try text(field) else { return nil }
            guard let number = ItemRecordCodec.decimal(from: text) else { throw RecordError.invalidValue(part, field: field) }
            return number
        }
    }
}
