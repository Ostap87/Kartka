// Kartka — CWBarcode. Codabar (NW-7; EN 798), without a check character.
//
// Each character is 7 elements (bar, space, bar, space, bar, space, bar);
// "n" = narrow (1 module), "w" = wide (3 modules). Characters are separated
// by one narrow space. A symbol starts and ends with one of A, B, C, D, and
// those two letters are part of the value Kartka stores: some systems give
// them a meaning, so they are never chosen or replaced here.

public enum Codabar {
    static let wideModules = 3
    static let quietZone = 10

    static let patterns: [Character: String] = [
        "0": "nnnnnww", "1": "nnnnwwn", "2": "nnnwnnw", "3": "wwnnnnn", "4": "nnwnnwn",
        "5": "wnnnnwn", "6": "nwnnnnw", "7": "nwnnwnn", "8": "nwwnnnn", "9": "wnnwnnn",
        "-": "nnnwwnn", "$": "nnwwnnn", ":": "wnnnwnw", "/": "wnwnnnw", ".": "wnwnwnn",
        "+": "nnwnwnw", "A": "nnwwnwn", "B": "nwnwnnw", "C": "nnnwnww", "D": "nnnwwwn"
    ]
    static let startStop: Set<Character> = ["A", "B", "C", "D"]

    /// Encodes the value exactly as given. It must begin and end with one of
    /// the uppercase letters A–D and hold only 0–9 - $ : / . + between them.
    public static func encode(_ value: String) throws -> LinearPattern {
        var characters: [Character] = []
        for scalar in value.unicodeScalars {
            // Code points, not characters: only exact ASCII is accepted.
            guard scalar.isASCII, patterns[Character(scalar)] != nil else {
                throw BarcodeError.invalidCharacter(Character(scalar))
            }
            characters.append(Character(scalar))
        }
        guard characters.count >= 2 else { throw BarcodeError.invalidLength(actual: characters.count) }
        for (index, character) in characters.enumerated() {
            let isEnd = index == 0 || index == characters.count - 1
            guard startStop.contains(character) == isEnd else { throw BarcodeError.invalidCharacter(character) }
        }
        var modules: [Bool] = []
        for (index, character) in characters.enumerated() {
            if index > 0 { modules.append(bar: false, count: 1) }
            var bar = true
            for element in patterns[character]! {
                modules.append(bar: bar, count: element == "w" ? wideModules : 1)
                bar.toggle()
            }
        }
        return LinearPattern(modules: modules, quietZoneModules: quietZone)
    }
}
