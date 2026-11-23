// Kartka — CWBarcode. EAN-13, UPC-A and EAN-8 (GS1 General Specifications, EAN/UPC symbology).
//
// Tables: each digit is 7 modules. Set A ("L", odd parity) is given below;
// set C ("R") is its bitwise complement and set B ("G") is set C reversed.
// The tests check these relations, and CI decodes the output with zbar.

enum EANTables {
    /// Set A (L codes).
    static let setA = ["0001101", "0011001", "0010011", "0111101", "0100011",
                       "0110001", "0101111", "0111011", "0110111", "0001011"]
    /// Set C (R codes) = complement of set A.
    static let setC: [String] = setA.map { code in
        String(code.map { $0 == "1" ? Character("0") : Character("1") })
    }
    /// Set B (G codes) = set C reversed.
    static let setB: [String] = setC.map { String($0.reversed()) }

    /// Which set (A or B) encodes each of the six left-half digits of EAN-13,
    /// chosen by the first digit. "A" = set A, "B" = set B.
    static let leftParity = ["AAAAAA", "AABABB", "AABBAB", "AABBBA", "ABAABB",
                             "ABBAAB", "ABBBAA", "ABABAB", "ABABBA", "ABBABA"]

    static let sideGuard = "101"
    static let centreGuard = "01010"
    /// Quiet zone used for every EAN/UPC symbol (SPEC FR-071: at least 10X).
    static let quietZone = 11
}

public enum EAN13 {
    /// Encodes exactly 13 ASCII digits whose last digit is a valid check digit.
    /// 95 modules: 3 + 6×7 + 5 + 6×7 + 3.
    public static func encode(_ value: String) throws -> LinearPattern {
        let digits = try Digits.parse(value)
        guard digits.count == 13 else { throw BarcodeError.invalidLength(actual: digits.count) }
        try GS1.requireValidCheckDigit(digits)

        var modules: [Bool] = []
        modules.reserveCapacity(95)
        modules.append(bits: EANTables.sideGuard)
        let parity = Array(EANTables.leftParity[digits[0]])
        for position in 0..<6 {
            let digit = digits[1 + position]
            modules.append(bits: parity[position] == "A" ? EANTables.setA[digit] : EANTables.setB[digit])
        }
        modules.append(bits: EANTables.centreGuard)
        for position in 0..<6 {
            modules.append(bits: EANTables.setC[digits[7 + position]])
        }
        modules.append(bits: EANTables.sideGuard)
        return LinearPattern(modules: modules, quietZoneModules: EANTables.quietZone)
    }
}

public enum UPCA {
    /// Encodes exactly 12 ASCII digits whose last digit is a valid check digit.
    /// A UPC-A symbol is the EAN-13 symbol of the same digits with a leading 0
    /// (SPEC FR-041), so the bars are identical.
    public static func encode(_ value: String) throws -> LinearPattern {
        let digits = try Digits.parse(value)
        guard digits.count == 12 else { throw BarcodeError.invalidLength(actual: digits.count) }
        return try EAN13.encode("0" + value)
    }
}

public enum EAN8 {
    /// Encodes exactly 8 ASCII digits whose last digit is a valid check digit.
    /// 67 modules: 3 + 4×7 + 5 + 4×7 + 3.
    public static func encode(_ value: String) throws -> LinearPattern {
        let digits = try Digits.parse(value)
        guard digits.count == 8 else { throw BarcodeError.invalidLength(actual: digits.count) }
        try GS1.requireValidCheckDigit(digits)

        var modules: [Bool] = []
        modules.reserveCapacity(67)
        modules.append(bits: EANTables.sideGuard)
        for position in 0..<4 { modules.append(bits: EANTables.setA[digits[position]]) }
        modules.append(bits: EANTables.centreGuard)
        for position in 4..<8 { modules.append(bits: EANTables.setC[digits[position]]) }
        modules.append(bits: EANTables.sideGuard)
        return LinearPattern(modules: modules, quietZoneModules: EANTables.quietZone)
    }
}
