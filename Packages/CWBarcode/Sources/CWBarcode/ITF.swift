// Kartka — CWBarcode. Interleaved 2 of 5 (ISO/IEC 16390), including ITF-14.
//
// Digits are encoded in pairs: the first digit of a pair in the bars, the
// second in the spaces, interleaved. Each digit is 5 elements, 2 of them wide.
// Start: narrow bar, narrow space, narrow bar, narrow space.
// Stop: wide bar, narrow space, narrow bar. Wide = 3 modules (ratio 3:1).

public enum ITF {
    static let wideModules = 3
    static let quietZone = 10

    static let patterns = ["nnwwn", "wnnnw", "nwnnw", "wwnnn", "nnwnw",
                           "wnwnn", "nwwnn", "nnnww", "wnnwn", "nwnwn"]

    /// Encodes an even number (at least 2) of ASCII digits exactly as given.
    /// No check digit is added or verified here; see `encodeITF14`.
    public static func encode(_ value: String) throws -> LinearPattern {
        let digits = try Digits.parse(value)
        guard digits.count >= 2, digits.count % 2 == 0 else {
            throw BarcodeError.invalidLength(actual: digits.count)
        }
        var modules: [Bool] = []
        modules.append(bits: "1010")
        var index = 0
        while index < digits.count {
            let bars = Array(patterns[digits[index]])
            let spaces = Array(patterns[digits[index + 1]])
            for element in 0..<5 {
                modules.append(bar: true, count: bars[element] == "w" ? wideModules : 1)
                modules.append(bar: false, count: spaces[element] == "w" ? wideModules : 1)
            }
            index += 2
        }
        modules.append(bar: true, count: wideModules)
        modules.append(bar: false, count: 1)
        modules.append(bar: true, count: 1)
        return LinearPattern(modules: modules, quietZoneModules: quietZone)
    }

    /// ITF-14: exactly 14 digits with a valid GS1 check digit.
    public static func encodeITF14(_ value: String) throws -> LinearPattern {
        let digits = try Digits.parse(value)
        guard digits.count == 14 else { throw BarcodeError.invalidLength(actual: digits.count) }
        try GS1.requireValidCheckDigit(digits)
        return try encode(value)
    }
}
