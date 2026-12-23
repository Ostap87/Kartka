// Kartka — CWBarcode. Code 39 Full ASCII (ISO/IEC 16388 Annex) and the
// optional mod-43 check character.
//
// Full ASCII is ordinary Code 39 in which a character outside the 43-character
// set is written as a pair: one of $ % / + followed by a letter. The bars are
// plain Code 39; only the reader's setting decides whether pairs are read back
// as one character. A value that is already plain Code 39 is drawn unchanged,
// except that a literal $ % / + needs its own pair.
//
// Mod 43: the stored value already ends with its check character (the domain
// validates it, CWDomain `Symbology.code39Mod43`), so such a value is drawn
// with `Code39.encode` as it is. `mod43CheckCharacter` only computes it.

extension Code39 {
    static let alphabet = Array("0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ-. $/+%")

    /// The Code 39 characters that stand for one ASCII character (0–127) in
    /// Full ASCII mode.
    static func fullASCIIPair(for code: UInt8) -> String {
        func letter(_ offset: UInt8) -> String { String(Character(Unicode.Scalar(65 + offset))) }
        switch code {
        case 0: return "%U"
        case 1...26: return "$" + letter(code - 1)
        case 27...31: return "%" + letter(code - 27)                 // ESC FS GS RS US → %A…%E
        case 32: return " "
        case 33...44: return "/" + letter(code - 33)                 // ! … , → /A…/L
        case 45, 46: return String(Character(Unicode.Scalar(code)))  // - .
        case 47: return "/O"
        case 48...57: return String(Character(Unicode.Scalar(code)))
        case 58: return "/Z"
        case 59...63: return "%" + letter(code - 59 + 5)             // ; < = > ? → %F…%J
        case 64: return "%V"
        case 65...90: return String(Character(Unicode.Scalar(code)))
        case 91...95: return "%" + letter(code - 91 + 10)            // [ \ ] ^ _ → %K…%O
        case 96: return "%W"
        case 97...122: return "+" + letter(code - 97)
        default: return "%" + letter(code - 123 + 15)                // { | } ~ DEL → %P…%T
        }
    }

    /// The plain Code 39 text that is drawn for `value` in Full ASCII mode.
    public static func fullASCIIExpansion(_ value: String) throws -> String {
        guard !value.isEmpty else { throw BarcodeError.invalidLength(actual: 0) }
        var out = ""
        for scalar in value.unicodeScalars {
            guard scalar.isASCII else { throw BarcodeError.invalidCharacter(Character(scalar)) }
            out += fullASCIIPair(for: UInt8(scalar.value))
        }
        return out
    }

    /// Encodes any ASCII text (0–127) as Code 39 Full ASCII.
    public static func encodeFullASCII(_ value: String) throws -> LinearPattern {
        try encode(try fullASCIIExpansion(value))
    }

    /// The mod-43 check character for a plain Code 39 body: the sum of the
    /// characters' positions in the 43-character set, modulo 43.
    public static func mod43CheckCharacter(forBody body: String) throws -> Character {
        guard !body.isEmpty else { throw BarcodeError.invalidLength(actual: 0) }
        var sum = 0
        for scalar in body.unicodeScalars {
            guard scalar.isASCII, let index = alphabet.firstIndex(of: Character(scalar)) else {
                throw BarcodeError.invalidCharacter(Character(scalar))
            }
            sum += index
        }
        return alphabet[sum % 43]
    }
}
