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

    /// Code 128 payloads longer than this do not fit a phone screen (DATA_MODEL §10).
    public static let maximumCode128Length = 80

    static let code39Alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")
    static let codabarAlphabet = Set("0123456789-$:/.+ABCD")
    static let codabarStartStop = Set("ABCD")

    /// True only for a character that is exactly one ASCII code point and is
    /// in the set. Swift compares characters by canonical equivalence, so
    /// without the ASCII test U+212A KELVIN SIGN would count as the letter K
    /// and be drawn as K: a silent change of the stored value.
    static func isExactly(_ character: Character, in alphabet: Set<Character>) -> Bool {
        character.asciiValue != nil && alphabet.contains(character)
    }

    static let code39Set = Set(code39Alphabet)

    /// Nil if `payload` can be encoded exactly as given.
    /// The check character that belongs after `body` (the payload without its
    /// last character), for the symbologies whose check character this code
    /// verifies; nil for the others and for a body that is not valid.
    ///
    /// Used for the manual-entry hint (SPEC FR-047). It only reports: nothing
    /// the user typed is ever changed by it.
    public func checkCharacter(forBody body: String) -> Character? {
        switch self {
        case .ean13: return Symbology.gs1CheckDigit(body, bodyLength: 12)
        case .ean8: return Symbology.gs1CheckDigit(body, bodyLength: 7)
        case .itf14: return Symbology.gs1CheckDigit(body, bodyLength: 13)
        case .code39Mod43:
            guard !body.isEmpty, body.allSatisfy({ Symbology.isExactly($0, in: Symbology.code39Set) }) else { return nil }
            var sum = 0
            for character in body { sum += Symbology.code39Alphabet.firstIndex(of: character) ?? 0 }
            return Symbology.code39Alphabet[sum % 43]
        default:
            return nil
        }
    }

    /// When `payload` is exactly one character short and everything typed is
    /// valid, the complete payload with its check character; otherwise nil.
    /// A person copying a number from a card often leaves out the last,
    /// smaller-printed digit.
    public func completedPayload(_ payload: String) -> String? {
        let expectedBodyLength: Int
        switch self {
        case .ean13: expectedBodyLength = 12
        case .ean8: expectedBodyLength = 7
        case .itf14: expectedBodyLength = 13
        default: return nil
        }
        guard payload.count == expectedBodyLength, let check = checkCharacter(forBody: payload) else { return nil }
        // Twelve digits with a valid check digit are a complete UPC-A number,
        // not an EAN-13 with its last digit missing: its EAN-13 form has a
        // leading zero (DATA_MODEL §10).
        if self == .ean13, Symbology.gs1(payload, length: 12) == nil { return "0" + payload }
        return payload + String(check)
    }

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
            if let bad = payload.first(where: { !Symbology.isExactly($0, in: Symbology.code39Set) }) { return .invalidCharacter(bad) }
            return nil
        case .code39Mod43:
            if let bad = payload.first(where: { !Symbology.isExactly($0, in: Symbology.code39Set) }) { return .invalidCharacter(bad) }
            guard payload.count >= 2 else { return .invalidLength(actual: payload.count) }
            let characters = Array(payload)
            var sum = 0
            for character in characters.dropLast() {
                sum += Symbology.code39Alphabet.firstIndex(of: character) ?? 0
            }
            let expected = Symbology.code39Alphabet[sum % 43]
            return characters[characters.count - 1] == expected ? nil : .wrongCheckCharacter(expected: expected)
        case .code128:
            if let bad = payload.first(where: { $0.asciiValue == nil }) { return .invalidCharacter(bad) }
            return payload.count <= Symbology.maximumCode128Length ? nil : .tooLong(limit: Symbology.maximumCode128Length)
        case .code39FullASCII:
            if let bad = payload.first(where: { $0.asciiValue == nil }) { return .invalidCharacter(bad) }
            return nil
        case .codabar:
            if let bad = payload.first(where: { !Symbology.isExactly($0, in: Symbology.codabarAlphabet) }) { return .invalidCharacter(bad) }
            // A–D are start and stop characters: they may only be the first and
            // the last character, and only as a pair.
            let characters = Array(payload)
            for (index, character) in characters.enumerated() where Symbology.codabarStartStop.contains(character) {
                if index != 0 && index != characters.count - 1 { return .invalidCharacter(character) }
            }
            let startsWithLetter = Symbology.codabarStartStop.contains(characters[0])
            let endsWithLetter = Symbology.codabarStartStop.contains(characters[characters.count - 1])
            if startsWithLetter != endsWithLetter || (startsWithLetter && characters.count < 2) {
                return .invalidLength(actual: characters.count)
            }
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

    /// The GS1 mod-10 check digit of a body of exactly `bodyLength` ASCII digits.
    static func gs1CheckDigit(_ body: String, bodyLength: Int) -> Character? {
        guard firstNonDigit(body) == nil, body.count == bodyLength else { return nil }
        let digits = body.compactMap { $0.asciiValue.map { Int($0) - 48 } }
        var sum = 0
        for (offset, digit) in digits.reversed().enumerated() {
            sum += digit * (offset % 2 == 0 ? 3 : 1)
        }
        return Character(String((10 - sum % 10) % 10))
    }

    /// Digits only, exact length, valid GS1 mod-10 check digit.
    static func gs1(_ payload: String, length: Int) -> PayloadIssue? {
        if let bad = firstNonDigit(payload) { return .invalidCharacter(bad) }
        guard payload.count == length else { return .invalidLength(actual: payload.count) }
        guard let expected = gs1CheckDigit(String(payload.dropLast()), bodyLength: length - 1) else {
            return .invalidLength(actual: payload.count)
        }
        guard payload.last == expected else { return .wrongCheckCharacter(expected: expected) }
        return nil
    }
}
