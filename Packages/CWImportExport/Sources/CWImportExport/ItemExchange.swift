// Kartka — CWImportExport. Shared pieces of the plaintext exchange formats
// (DATA_MODEL §9.1 JSON and §9.2 CSV).

import CWDomain
import Foundation

/// Names for the IDs an item refers to. Export files carry names, not IDs.
public struct ItemLabels: Sendable {
    public var categoryNames: [UUID: String]
    public var tagNames: [UUID: String]

    public init(categoryNames: [UUID: String] = [:], tagNames: [UUID: String] = [:]) {
        self.categoryNames = categoryNames
        self.tagNames = tagNames
    }
}

/// An item read from a file. Category and tags arrive as names; the caller
/// maps them to existing or new categories and tags. Nothing is saved here.
public struct ImportedItem: Equatable, Sendable {
    public var item: WalletItem
    public var categoryName: String?
    public var tagNames: [String]
    /// Validation findings for the user to review before saving (FR-080).
    public var issues: [ValidationIssue]
    /// The `id` the file gave this entry, if any. `item.id` is always new:
    /// an imported item must never take the place of an existing one, and the
    /// duplicate check ignores an item with the candidate's own ID.
    public var originalID: UUID?

    public init(item: WalletItem, categoryName: String? = nil, tagNames: [String], issues: [ValidationIssue],
                originalID: UUID? = nil) {
        self.item = item
        self.categoryName = categoryName
        self.tagNames = tagNames
        self.issues = issues
        self.originalID = originalID
    }
}

enum ExchangeNames {
    static func kindName(_ kind: ItemKind) -> String {
        switch kind {
        case .loyalty: return "loyalty"
        case .membership: return "membership"
        case .giftCard: return "giftCard"
        case .coupon: return "coupon"
        case .boardingPass: return "boardingPass"
        }
    }

    static func kind(named name: String) -> ItemKind? {
        ItemKind.allCases.first(where: { kindName($0).lowercased() == name.lowercased() })
    }

    static func hintName(_ hint: DisplayHint) -> String {
        switch hint {
        case .none: return "none"
        case .upcA: return "upcA"
        case .groupedDigits: return "groupedDigits"
        case .hidden: return "hidden"
        }
    }

    static func hint(named name: String) -> DisplayHint? {
        switch name {
        case "none": return DisplayHint.none
        case "upcA": return .upcA
        case "groupedDigits": return .groupedDigits
        case "hidden": return .hidden
        default: return nil
        }
    }

    /// Barcode format names as people and other apps write them
    /// ("EAN-13", "ean_13", "QR Code", "UPC-A" …). Returns nil if unknown.
    static func symbology(named name: String) -> (symbology: Symbology, isUPCA: Bool)? {
        let key = String(name.uppercased().filter { $0.isLetter || $0.isNumber })
        switch key {
        case "EAN13": return (.ean13, false)
        case "UPCA": return (.ean13, true)
        case "EAN8": return (.ean8, false)
        case "UPCE": return (.upce, false)
        case "CODE128": return (.code128, false)
        case "CODE39": return (.code39, false)
        case "CODE39MOD43": return (.code39Mod43, false)
        case "CODE39FULLASCII": return (.code39FullASCII, false)
        case "ITF14": return (.itf14, false)
        case "ITF", "I2OF5", "INTERLEAVED2OF5": return (.i2of5, false)
        case "CODABAR": return (.codabar, false)
        case "QR", "QRCODE": return (.qr, false)
        case "MICROQR": return (.microQR, false)
        case "PDF417": return (.pdf417, false)
        case "MICROPDF417": return (.microPDF417, false)
        case "AZTEC": return (.aztec, false)
        case "DATAMATRIX": return (.dataMatrix, false)
        case "GS1DATABAR": return (.gs1DataBar, false)
        default: return nil
        }
    }

    /// Builds a barcode from a format name and a value. The only change ever
    /// made to a value is the documented UPC-A rule (DATA_MODEL §10): a 12-digit
    /// UPC-A is stored as EAN-13 with a leading "0" and shown as UPC-A.
    static func barcode(formatName: String, value: String, id: UUID) -> Barcode? {
        guard let match = symbology(named: formatName) else { return nil }
        var payload = value
        var hint = DisplayHint.none
        if match.isUPCA {
            let isDigits = !value.isEmpty && value.allSatisfy { ($0.asciiValue ?? 0) >= 48 && ($0.asciiValue ?? 0) <= 57 }
            if isDigits && value.count == 12 { payload = "0" + value }
            hint = .upcA
        }
        let state: ChecksumState
        switch match.symbology.validate(payload) {
        case nil:
            state = [.ean13, .ean8, .itf14, .code39Mod43].contains(match.symbology) ? .valid : .notApplicable
        default:
            state = .notApplicable
        }
        return Barcode(id: id, symbology: match.symbology, payloadString: payload, displayHint: hint,
                       isPrimary: true, checksumState: state)
    }

    static func colorText(_ rgba: UInt32) -> String {
        let hex = String(rgba, radix: 16, uppercase: true)
        return "#" + String(repeating: "0", count: 8 - hex.count) + hex
    }

    static func color(from text: String) -> UInt32? {
        guard text.count == 9, text.hasPrefix("#") else { return nil }
        // Hex digits only: the integer parser alone would also accept a sign.
        guard text.dropFirst().allSatisfy({ $0.isASCII && $0.isHexDigit }) else { return nil }
        return UInt32(text.dropFirst(), radix: 16)
    }

    static func instantText(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.string(from: date)
    }

    static func instant(from text: String) -> Date? {
        let withFraction = ISO8601DateFormatter()
        withFraction.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = withFraction.date(from: text) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: text)
    }
}
