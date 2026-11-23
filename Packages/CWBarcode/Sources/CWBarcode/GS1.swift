// Kartka — CWBarcode. GS1 mod-10 check digit (EAN-8, UPC-A, EAN-13, ITF-14).

public enum GS1 {
    /// Check digit for the digits that come before it.
    /// Weights alternate 3, 1, 3, … starting from the rightmost body digit.
    public static func checkDigit(forBody body: String) throws -> Int {
        let digits = try Digits.parse(body)
        guard !digits.isEmpty else { throw BarcodeError.invalidLength(actual: 0) }
        return checkDigit(forBodyDigits: digits)
    }

    static func checkDigit(forBodyDigits digits: [Int]) -> Int {
        var sum = 0
        for (offset, digit) in digits.reversed().enumerated() {
            sum += digit * (offset % 2 == 0 ? 3 : 1)
        }
        return (10 - sum % 10) % 10
    }

    /// True if `value` is all ASCII digits and its last digit is the check digit.
    public static func hasValidCheckDigit(_ value: String) -> Bool {
        guard let digits = try? Digits.parse(value), digits.count >= 2 else { return false }
        return checkDigit(forBodyDigits: Array(digits.dropLast())) == digits[digits.count - 1]
    }

    static func requireValidCheckDigit(_ digits: [Int]) throws {
        let expected = checkDigit(forBodyDigits: Array(digits.dropLast()))
        let actual = digits[digits.count - 1]
        guard expected == actual else { throw BarcodeError.wrongCheckDigit(expected: expected, actual: actual) }
    }
}
