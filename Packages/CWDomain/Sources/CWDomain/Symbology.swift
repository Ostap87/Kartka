// Kartka — CWDomain. Barcode symbologies and payload format validation (SPEC FR-080).
//
// Validation never changes a payload. It only says whether the exact value is
// encodable in the symbology. The GS1 mod-10 rule is repeated here in a few
// lines so the domain has no dependency on the renderer package (CWBarcode),
// which has its own copy for encoding; both are covered by tests.

public enum Symbology: String, CaseIterable, Sendable {
    case ean13, ean8, upce
    case code128, code39, code39Mod43, code39FullASCII
    case itf14, i2of5, codabar
    case qr, microQR, pdf417, microPDF417, aztec, dataMatrix, gs1DataBar
}

public enum PayloadIssue: Equatable, Sendable {
    case empty
    case tooLong(limit: Int)
    case invalidLength(actual: Int)
    case invalidCharacter(Character)
    /// The last character is not the check character of the others.
    case wrongCheckCharacter(expected: Character)

    /// A failed check digit can be saved anyway if the user insists
    /// (DATA_MODEL `validationOverride`); other issues cannot.
    public var isOverridable: Bool {
        if case .wrongCheckCharacter = self { return true }
        return false
    }
}

extension Symbology {
    public static let maximumPayloadLength = 4096

    static let code39Alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")
    static let codabarAlphabet = Set("0123456789-$:/.+ABCD")

    /// Nil if `payload` can be encoded exactly as given.
    public func validate(_ payload: String) -> PayloadIssue? {
        guard !payload.isEmpty else { return .empty }
        guard payload.count <= Symbology.maximumPayloadLength else {
            return .tooLong(limit: Symbology.maximumPayloadLength)
        }
        switch self {
        case .ean13: return Symbology.gs1(payload, length: 13)
        case .ean8: return Symbology.gs1(payload, length: 8)
        case .itf14: return Symbology.gs1(payload, length: 14)
        case .upce:
            // 8 digits (number system, 6 data, check). The check digit belongs to
            // the expanded UPC-A number and is not verified here.
            if let bad = Symbology.firstNonDigit(payload) { return .invalidCharacter(bad) }
            return payload.count == 8 ? nil : .invalidLength(actual: payload.count)
        case .i2of5:
            if let bad = Symbology.firstNonDigit(payload) { return .invalidCharacter(bad) }
            return payload.count % 2 == 0 ? nil : .invalidLength(actual: payload.count)
        case .code39:
            if let bad = payload.first(where: { !Symbology.code39Alphabet.contains($0) }) { return .invalidCharacter(bad) }
            return nil
        case .code39Mod43:
            if let bad = payload.first(where: { !Symbology.code39Alphabet.contains($0) }) { return .invalidCharacter(bad) }
            guard payload.count >= 2 else { return .invalidLength(actual: payload.count) }
            let characters = Array(payload)
            var sum = 0
            for character in characters.dropLast() {
                sum += Symbology.code39Alphabet.firstIndex(of: character) ?? 0
            }
            let expected = Symbology.code39Alphabet[sum % 43]
            return characters[characters.count - 1] == expected ? nil : .wrongCheckCharacter(expected: expected)
        case .code128, .code39FullASCII:
            if let bad = payload.first(where: { !$0.isASCII }) { return .invalidCharacter(bad) }
            return nil
        case .codabar:
            if let bad = payload.first(where: { !Symbology.codabarAlphabet.contains($0) }) { return .invalidCharacter(bad) }
            return nil
        case .qr, .microQR, .pdf417, .microPDF417, .aztec, .dataMatrix, .gs1DataBar:
            return nil
        }
    }

    static func firstNonDigit(_ text: String) -> Character? {
        text.first(where: { character in
            guard let ascii = character.asciiValue else { return true }
            return ascii < 48 || ascii > 57
        })
    }

    /// Digits only, exact length, valid GS1 mod-10 check digit.
    static func gs1(_ payload: String, length: Int) -> PayloadIssue? {
        if let bad = firstNonDigit(payload) { return .invalidCharacter(bad) }
        guard payload.count == length else { return .invalidLength(actual: payload.count) }
        let digits = payload.compactMap { $0.asciiValue.map { Int($0) - 48 } }
        var sum = 0
        for (offset, digit) in digits.dropLast().reversed().enumerated() {
            sum += digit * (offset % 2 == 0 ? 3 : 1)
        }
        let expected = (10 - sum % 10) % 10
        guard digits[digits.count - 1] == expected else {
            return .wrongCheckCharacter(expected: Character(String(expected)))
        }
        return nil
    }
}
