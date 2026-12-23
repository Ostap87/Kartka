// Kartka — CWBarcode. Code 39 (ISO/IEC 16388), without the optional mod-43 check character.
//
// Each character is 9 elements (bar, space, bar, … bar); exactly 3 are wide.
// "n" = narrow, "w" = wide. Wide is 3 modules, narrow is 1 (ratio 3:1).
// Characters are separated by one narrow space. The symbol starts and ends
// with "*", which is not part of the value.

public enum Code39 {
    static let wideModules = 3
    static let quietZone = 10

    static let patterns: [Character: String] = [
        "0": "nnnwwnwnn", "1": "wnnwnnnnw", "2": "nnwwnnnnw", "3": "wnwwnnnnn", "4": "nnnwwnnnw",
        "5": "wnnwwnnnn", "6": "nnwwwnnnn", "7": "nnnwnnwnw", "8": "wnnwnnwnn", "9": "nnwwnnwnn",
        "A": "wnnnnwnnw", "B": "nnwnnwnnw", "C": "wnwnnwnnn", "D": "nnnnwwnnw", "E": "wnnnwwnnn",
        "F": "nnwnwwnnn", "G": "nnnnnwwnw", "H": "wnnnnwwnn", "I": "nnwnnwwnn", "J": "nnnnwwwnn",
        "K": "wnnnnnnww", "L": "nnwnnnnww", "M": "wnwnnnnwn", "N": "nnnnwnnww", "O": "wnnnwnnwn",
        "P": "nnwnwnnwn", "Q": "nnnnnnwww", "R": "wnnnnnwwn", "S": "nnwnnnwwn", "T": "nnnnwnwwn",
        "U": "wwnnnnnnw", "V": "nwwnnnnnw", "W": "wwwnnnnnn", "X": "nwnnwnnnw", "Y": "wwnnwnnnn",
        "Z": "nwwnwnnnn", "-": "nwnnnnwnw", ".": "wwnnnnwnn", " ": "nwwnnnwnn", "$": "nwnwnwnnn",
        "/": "nwnwnnnwn", "+": "nwnnnwnwn", "%": "nnnwnwnwn"
    ]
    static let startStop = "nwnnwnwnn"

    /// The 43 characters Code 39 can encode: 0–9, A–Z (uppercase only), and - . space $ / + %
    public static func canEncode(_ value: String) -> Bool {
        // Code points, not characters: Swift treats U+212A KELVIN SIGN as equal
        // to "K", and it would be drawn as K. Only exact ASCII is accepted.
        !value.isEmpty && value.unicodeScalars.allSatisfy { $0.isASCII && patterns[Character($0)] != nil }
    }

    /// Encodes the value exactly as given. Lowercase letters are an error;
    /// the caller decides whether to offer an uppercase version to the user.
    public static func encode(_ value: String) throws -> LinearPattern {
        guard !value.isEmpty else { throw BarcodeError.invalidLength(actual: 0) }
        var modules: [Bool] = []
        func appendCharacter(_ pattern: String) {
            var bar = true
            for element in pattern {
                modules.append(bar: bar, count: element == "w" ? wideModules : 1)
                bar.toggle()
            }
        }
        appendCharacter(startStop)
        for scalar in value.unicodeScalars {
            guard scalar.isASCII, let pattern = patterns[Character(scalar)] else {
                throw BarcodeError.invalidCharacter(Character(scalar))
            }
            modules.append(bar: false, count: 1)
            appendCharacter(pattern)
        }
        modules.append(bar: false, count: 1)
        appendCharacter(startStop)
        return LinearPattern(modules: modules, quietZoneModules: quietZone)
    }
}
