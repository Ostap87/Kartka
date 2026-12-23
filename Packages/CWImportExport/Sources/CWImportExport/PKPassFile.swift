// Kartka — CWImportExport. Reading an Apple Wallet pass file (.pkpass).
//
// A .pkpass is a ZIP archive with a `pass.json` inside. This file extracts the
// fields Kartka shows. It does NOT check the pass's signature: that is done on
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
    /// A boarding pass as a wallet item, for the import preview. Other pass
    /// styles are not converted yet (SPEC FR-034 covers boarding passes).
    /// Dates are not copied: a pass's dates carry time zones and must not be
    /// reduced to a calendar day by guesswork.
    public func boardingPassItem(now: Date, makeID: () -> UUID = { UUID() }) -> WalletItem? {
        guard style == .boardingPass, !organizationName.isEmpty else { return nil }
        var itemBarcodes: [Barcode] = []
        for barcode in barcodes {
            guard let symbology = barcode.symbology else { continue }
            itemBarcodes.append(Barcode(id: makeID(), symbology: symbology, payloadString: barcode.message,
                                        isPrimary: itemBarcodes.isEmpty, label: barcode.altText))
        }
        return WalletItem(
            id: makeID(), organization: organizationName, displayName: passDescription, barcodes: itemBarcodes,
            details: .boardingPass(BoardingPassIdentity(passTypeIdentifier: passTypeIdentifier, serialNumber: serialNumber)),
            source: .pkpass, createdAt: now, updatedAt: now)
    }
}
