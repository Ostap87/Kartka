// Kartka — CWImportExport. Reading an Apple Wallet pass file (.pkpass).
//
// A .pkpass is a ZIP archive with a `pass.json` inside. This file extracts the
// fields Kartka shows and offers the pass as a wallet item. It does NOT check the pass's signature: that is done on
// the device with PassKit, and the result is shown to the user (T-16). Nothing
// here contacts a server, and pass contents are never treated as current
// flight or account information.

import CWDomain
import Foundation

public enum PKPassError: Error, Equatable, Sendable {
    case noPassJSON
    case passJSONTooLarge(limit: Int)
    case invalidPassJSON
    case missingIdentifier
}

public struct PassBarcode: Equatable, Sendable {
    /// Nil when the pass uses a format Kartka does not know.
    public var symbology: Symbology?
    public var formatName: String
    /// The text to encode, exactly as written in the pass.
    public var message: String
    public var messageEncoding: String?
    public var altText: String?

    public init(symbology: Symbology?, formatName: String, message: String, messageEncoding: String? = nil, altText: String? = nil) {
        self.symbology = symbology
        self.formatName = formatName
        self.message = message
        self.messageEncoding = messageEncoding
        self.altText = altText
    }
}

/// What a pass barcode holds once its `messageEncoding` is applied: the bytes
/// a scanner will read. Plain ASCII is kept as text; anything else is bytes,
/// because the same text gives different bytes in different encodings.
public enum PassPayload: Equatable, Sendable {
    case text(String)
    case bytes(Data)
}

extension PassBarcode {
    /// Nil when the declared encoding is not one this code can apply exactly,
    /// or cannot represent the message. Nothing is guessed: such a barcode is
    /// not imported, and the import screen says so.
    ///
    /// Supported: ISO-8859-1 (the default when the pass names none), UTF-8,
    /// US-ASCII, and for ASCII-only messages also Windows-1252 and the other
    /// ISO-8859 parts, where ASCII text has the same bytes.
    public var payload: PassPayload? {
        let name = String((messageEncoding ?? "iso-8859-1").lowercased().unicodeScalars
            .filter { ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39) })
        let isASCII = message.utf8.allSatisfy { $0 < 0x80 }
        let latin1 = ["iso88591", "latin1", "l1", "cp819", "ibm819", "isoir100"].contains(name)
        let utf8 = name == "utf8"
        let asciiCompatible = latin1 || utf8 || ["usascii", "ascii", "windows1252", "cp1252"].contains(name)
            || (name.hasPrefix("iso8859") && name.count <= 9)
        if isASCII { return asciiCompatible ? .text(message) : nil }
        if utf8 { return .bytes(Data(message.utf8)) }
        guard latin1 else { return nil }
        var bytes: [UInt8] = []
        for scalar in message.unicodeScalars {
            guard scalar.value <= 0xFF else { return nil }
            bytes.append(UInt8(scalar.value))
        }
        return .bytes(Data(bytes))
    }
}

public struct PassField: Equatable, Sendable {
    /// headerFields, primaryFields, secondaryFields, auxiliaryFields or backFields.
    public var section: String
    public var key: String
    public var label: String?
    public var value: String

    public init(section: String, key: String, label: String? = nil, value: String) {
        self.section = section
        self.key = key
        self.label = label
        self.value = value
    }
}

public struct ParsedPass: Equatable, Sendable {
    public enum Style: String, CaseIterable, Sendable {
        case boardingPass, coupon, eventTicket, storeCard, generic
    }

    public var passTypeIdentifier: String
    public var serialNumber: String
    public var organizationName: String
    public var passDescription: String?
    public var style: Style?
    public var barcodes: [PassBarcode]
    public var fields: [PassField]
    /// W3C date-time text exactly as written in the pass; not interpreted here.
    public var expirationDate: String?
    public var relevantDate: String?
    public var voided: Bool

    public init(passTypeIdentifier: String, serialNumber: String, organizationName: String, passDescription: String? = nil,
                style: Style? = nil, barcodes: [PassBarcode], fields: [PassField], expirationDate: String? = nil,
                relevantDate: String? = nil, voided: Bool) {
        self.passTypeIdentifier = passTypeIdentifier
        self.serialNumber = serialNumber
        self.organizationName = organizationName
        self.passDescription = passDescription
        self.style = style
        self.barcodes = barcodes
        self.fields = fields
        self.expirationDate = expirationDate
        self.relevantDate = relevantDate
        self.voided = voided
    }
}

public enum PKPassFile {
    public static let maximumFields = 100
    /// A real pass.json is a few kilobytes. It is parsed into memory whole, so
    /// it is limited far below the archive's entry limit.
    public static let maximumPassJSONBytes = 1024 * 1024

    /// Opens the archive in memory and reads `pass.json`.
    public static func parse(_ data: Data, limits: ZIPLimits = ZIPLimits()) throws -> ParsedPass {
        let archive = try ZIPArchive(data: data, limits: limits)
        guard archive.entries.contains(where: { $0.name == "pass.json" }) else { throw PKPassError.noPassJSON }
        return try parse(passJSON: try archive.contents(of: "pass.json"))
    }

    public static func parse(passJSON: Data) throws -> ParsedPass {
        guard passJSON.count <= maximumPassJSONBytes else {
            throw PKPassError.passJSONTooLarge(limit: maximumPassJSONBytes)
        }
        guard let root = (try? JSONSerialization.jsonObject(with: passJSON)) as? [String: Any] else {
            throw PKPassError.invalidPassJSON
        }
        guard let passType = root["passTypeIdentifier"] as? String, !passType.isEmpty,
              let serial = root["serialNumber"] as? String, !serial.isEmpty else {
            throw PKPassError.missingIdentifier
        }

        var style: ParsedPass.Style?
        var fields: [PassField] = []
        for candidate in ParsedPass.Style.allCases {
            guard let section = root[candidate.rawValue] as? [String: Any] else { continue }
            style = candidate
            for name in ["headerFields", "primaryFields", "secondaryFields", "auxiliaryFields", "backFields"] {
                for entry in (section[name] as? [[String: Any]]) ?? [] {
                    guard fields.count < maximumFields, let key = entry["key"] as? String else { continue }
                    fields.append(PassField(section: name, key: key, label: entry["label"] as? String,
                                            value: text(entry["value"])))
                }
            }
            break
        }

        var barcodeObjects = (root["barcodes"] as? [[String: Any]]) ?? []
        if barcodeObjects.isEmpty, let legacy = root["barcode"] as? [String: Any] { barcodeObjects = [legacy] }
        let barcodes = barcodeObjects.prefix(5).compactMap { object -> PassBarcode? in
            guard let message = object["message"] as? String, let format = object["format"] as? String else { return nil }
            return PassBarcode(symbology: symbology(forFormat: format), formatName: format, message: message,
                               messageEncoding: object["messageEncoding"] as? String, altText: object["altText"] as? String)
        }

        return ParsedPass(
            passTypeIdentifier: passType, serialNumber: serial,
            organizationName: (root["organizationName"] as? String) ?? "",
            passDescription: root["description"] as? String, style: style, barcodes: Array(barcodes), fields: fields,
            expirationDate: root["expirationDate"] as? String, relevantDate: root["relevantDate"] as? String,
            voided: (root["voided"] as? Bool) ?? (root["voided"] as? NSNumber)?.boolValue ?? false)
    }

    static func symbology(forFormat format: String) -> Symbology? {
        switch format {
        case "PKBarcodeFormatQR": return .qr
        case "PKBarcodeFormatPDF417": return .pdf417
        case "PKBarcodeFormatAztec": return .aztec
        case "PKBarcodeFormatCode128": return .code128
        default: return nil
        }
    }

    /// Field values may be text or numbers; both are shown as text.
    static func text(_ value: Any?) -> String {
        switch value {
        case let text as String: return text
        case let number as Int: return String(number)
        case let number as NSNumber: return number.stringValue
        case let number as Double: return String(number)
        default: return ""
        }
    }
}

extension ParsedPass {
    /// The pass fields an item can hold, in pass order: at most 100, each
    /// within the record's length limits. A longer field is left out whole,
    /// never cut (see `omittedFieldIndexes`).
    var storableFields: [PassFieldValue] {
        var out: [PassFieldValue] = []
        for field in fields where out.count < ItemValidator.Limits.passFields {
            let value = PassFieldValue(key: field.key, label: field.label, value: field.value)
            if PassFieldValue.fits(value) { out.append(value) }
        }
        return out
    }

    /// Positions in `fields` that the item does not keep because the field is
    /// too long. The import screen must say so.
    public var omittedFieldIndexes: [Int] {
        fields.indices.filter {
            !PassFieldValue.fits(PassFieldValue(key: fields[$0].key, label: fields[$0].label, value: fields[$0].value))
        }
    }

    /// The value of the first front-side field whose key is one of `keys`
    /// (letters and digits compared, case ignored). Issuers choose their own
    /// keys, so this finds the common ones only; every field is also kept in
    /// `rawFields`. The value is taken exactly as written. With
    /// `airportCode`, only three ASCII capital letters count.
    func firstValue(keys: Set<String>, limit: Int = ItemValidator.Limits.passShortText, airportCode: Bool = false) -> String? {
        for field in fields where field.section != "backFields" {
            let key = String(field.key.lowercased().unicodeScalars.filter {
                ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39)
            })
            // A value too long for its place is not this field; it stays in rawFields.
            guard keys.contains(key), !field.value.isEmpty, field.value.count <= limit else { continue }
            if airportCode {
                let bytes = Array(field.value.utf8)
                guard bytes.count == 3, bytes.allSatisfy({ $0 >= 0x41 && $0 <= 0x5A }) else { continue }
            }
            return field.value
        }
        return nil
    }

    /// The moment named by the first front-side field whose key is one of
    /// `keys` and whose value is a full date-time (date, time and offset).
    /// Issuers that write the boarding time as plain text ("10:30") give no
    /// moment: that text has no date and no zone, so nothing is derived from
    /// it and the field stays in `rawFields` only.
    func firstInstant(keys: Set<String>) -> Date? {
        for field in fields where field.section != "backFields" {
            let key = String(field.key.lowercased().unicodeScalars.filter {
                ($0.value >= 0x61 && $0.value <= 0x7A) || ($0.value >= 0x30 && $0.value <= 0x39)
            })
            guard keys.contains(key), let moment = InstantText.date(from: field.value) else { continue }
            return moment.roundedToMilliseconds
        }
        return nil
    }

    /// Positions in `barcodes` that cannot become a barcode of the item: an
    /// unknown format, or a message its encoding cannot be applied to. The
    /// import screen must show these instead of dropping them silently.
    public var unconvertedBarcodeIndexes: [Int] {
        barcodes.indices.filter { barcodes[$0].symbology == nil || barcodes[$0].payload == nil }
    }

    /// The kind of wallet item this pass is offered as in the import preview
    /// (SPEC FR-090); the user can still choose another. An event ticket has
    /// no matching kind in Kartka and is not imported.
    public var suggestedKind: ItemKind? {
        switch style {
        case .boardingPass: return .boardingPass
        case .storeCard: return .loyalty
        case .coupon: return .coupon
        case .generic: return .membership
        case .eventTicket, nil: return nil
        }
    }

    /// The pass as a wallet item for the import preview, or nil when the pass
    /// has no organization name or is of a style Kartka has no kind for.
    ///
    /// For a store card, a coupon and a generic pass only the organization,
    /// the description and the barcodes are taken. Nothing else is derived:
    /// the card number stays empty (a pass does not say which of its texts is
    /// the number), no balance or points are read from the fields (the pass
    /// is a snapshot and its field keys are the issuer's own), and the expiry
    /// day stays empty because a pass gives a moment with an offset, not a
    /// calendar day. The import screen shows the pass's fields and dates from
    /// this `ParsedPass` so the user can copy what matters.
    public func walletItem(now: Date, makeID: () -> UUID = { UUID() }) -> WalletItem? {
        guard !organizationName.isEmpty, let kind = suggestedKind else { return nil }
        let details: KindDetails
        switch kind {
        case .boardingPass: return boardingPassItem(now: now, makeID: makeID)
        case .loyalty: details = .loyalty
        case .membership: details = .membership(MembershipDetails())
        case .coupon:
            // A coupon needs a title: the pass's description, else the organization.
            let title = passDescription.flatMap { $0.isEmpty ? nil : $0 } ?? organizationName
            details = .coupon(CouponDetails(title: title))
        case .giftCard: return nil
        }
        return WalletItem(id: makeID(), organization: organizationName, displayName: passDescription,
                          barcodes: itemBarcodes(makeID: makeID), details: details, source: .pkpass,
                          createdAt: now, updatedAt: now)
    }

    /// The pass's barcodes as item barcodes; the first one is the primary.
    /// Barcodes listed in `unconvertedBarcodeIndexes` are left out.
    func itemBarcodes(makeID: () -> UUID) -> [Barcode] {
        var itemBarcodes: [Barcode] = []
        for barcode in barcodes {
            guard let symbology = barcode.symbology, let payload = barcode.payload else { continue }
            switch payload {
            case .text(let text):
                itemBarcodes.append(Barcode(id: makeID(), symbology: symbology, payloadString: text,
                                            isPrimary: itemBarcodes.isEmpty, label: barcode.altText))
            case .bytes(let bytes):
                itemBarcodes.append(Barcode(id: makeID(), symbology: symbology, payloadBytes: bytes,
                                            isPrimary: itemBarcodes.isEmpty, label: barcode.altText))
            }
        }
        return itemBarcodes
    }

    /// A boarding pass as a wallet item, for the import preview.
    /// Dates are not copied into `expiresOn`: a pass's dates carry offsets and
    /// must not be reduced to a calendar day by guesswork.
    public func boardingPassItem(now: Date, makeID: () -> UUID = { UUID() }) -> WalletItem? {
        guard style == .boardingPass, !organizationName.isEmpty else { return nil }
        let itemBarcodes = itemBarcodes(makeID: makeID)
        var info = BoardingPassInfo()
        info.airline = organizationName
        info.passengerName = firstValue(keys: ["passenger", "passengername", "name", "pax"], limit: ItemValidator.Limits.passText)
        info.flightNumber = firstValue(keys: ["flight", "flightnumber", "flightno", "flightnr"])
        info.originCode = firstValue(keys: ["origin", "from", "depart", "departureairport"], airportCode: true)
        info.destinationCode = firstValue(keys: ["destination", "dest", "to", "arrive", "arrivalairport"], airportCode: true)
        info.seat = firstValue(keys: ["seat", "seatnumber"])
        info.gate = firstValue(keys: ["gate"])
        info.terminal = firstValue(keys: ["terminal"])
        info.boardingGroup = firstValue(keys: ["group", "boardinggroup", "zone", "boardingzone"])
        // A pass date names a moment with an offset, not a time zone, so the
        // zone name stays empty and the app shows the time with its offset.
        info.departureAt = relevantDate.flatMap(InstantText.date(from:))?.roundedToMilliseconds
        info.boardingAt = firstInstant(keys: ["boarding", "boardingtime", "boardingat", "boards", "boardtime"])
        info.expirationDate = expirationDate.flatMap(InstantText.date(from:))?.roundedToMilliseconds
        info.rawFields = storableFields
        info.importedAt = now.roundedToMilliseconds
        return WalletItem(
            id: makeID(), organization: organizationName, displayName: passDescription, barcodes: itemBarcodes,
            details: .boardingPass(BoardingPassIdentity(passTypeIdentifier: passTypeIdentifier, serialNumber: serialNumber,
                                                         voided: voided, info: info)),
            source: .pkpass, createdAt: now, updatedAt: now)
    }
}
