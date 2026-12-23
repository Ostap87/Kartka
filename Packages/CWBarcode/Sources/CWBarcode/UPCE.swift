// Kartka — CWBarcode. UPC-E (GS1 General Specifications): the zero-suppressed
// form of a UPC-A number.
//
// The value is 8 digits: number system (0 or 1), six digits, check digit.
// Only the six middle digits are drawn. The number system and the check digit
// are carried by which of the six digits use set A and which set B.
// 51 modules: 3 + 6×7 + 6.

public enum UPCE {
    static let endGuard = "010101"

    /// Which set encodes each of the six digits for number system 0, by check
    /// digit. For 1–9 this is `EANTables.leftParity` with A and B exchanged; number
    /// system 1 exchanges them back. The tests check that relation.
    static let parityForNumberSystem0 = ["BBBAAA", "BBABAA", "BBAABA", "BBAAAB", "BABBAA",
                                         "BAABBA", "BAAABB", "BABABA", "BABAAB", "BAABAB"]

    /// The 11 digits of the UPC-A number (without its check digit) that the
    /// number system and six UPC-E digits stand for.
    static func expanded(numberSystem: Int, digits d: [Int]) -> [Int] {
        switch d[5] {
        case 0, 1, 2: return [numberSystem, d[0], d[1], d[5], 0, 0, 0, 0, d[2], d[3], d[4]]
        case 3: return [numberSystem, d[0], d[1], d[2], 0, 0, 0, 0, 0, d[3], d[4]]
        case 4: return [numberSystem, d[0], d[1], d[2], d[3], 0, 0, 0, 0, 0, d[4]]
        default: return [numberSystem, d[0], d[1], d[2], d[3], d[4], 0, 0, 0, 0, d[5]]
        }
    }

    /// The 12-digit UPC-A number that an 8-digit UPC-E value stands for.
    public static func upcA(for value: String) throws -> String {
        let digits = try Digits.parse(value)
        guard digits.count == 8 else { throw BarcodeError.invalidLength(actual: digits.count) }
        guard digits[0] <= 1 else { throw BarcodeError.invalidCharacter(Character(String(digits[0]))) }
        let body = expanded(numberSystem: digits[0], digits: Array(digits[1...6]))
        let expected = GS1.checkDigit(forBodyDigits: body)
        guard expected == digits[7] else { throw BarcodeError.wrongCheckDigit(expected: expected, actual: digits[7]) }
        return (body + [expected]).map(String.init).joined()
    }

    /// Encodes exactly 8 ASCII digits: number system 0 or 1, six digits, and
    /// the check digit of the UPC-A number they stand for.
    public static func encode(_ value: String) throws -> LinearPattern {
        _ = try upcA(for: value)
        let digits = try Digits.parse(value)
        var parity = Array(parityForNumberSystem0[digits[7]])
        if digits[0] == 1 { parity = parity.map { $0 == "A" ? "B" : "A" } }

        var modules: [Bool] = []
        modules.reserveCapacity(51)
        modules.append(bits: EANTables.sideGuard)
        for position in 0..<6 {
            let digit = digits[1 + position]
            modules.append(bits: parity[position] == "A" ? EANTables.setA[digit] : EANTables.setB[digit])
        }
        modules.append(bits: endGuard)
        return LinearPattern(modules: modules, quietZoneModules: EANTables.quietZone)
    }
}
