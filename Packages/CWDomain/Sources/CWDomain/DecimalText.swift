// Kartka — CWDomain. Exact decimal numbers as text (DATA_MODEL §1, `Decimal`).
// Money is never a floating-point number in storage or in export files.

import Foundation

public enum DecimalText {
    /// Plain decimal text only: optional minus, digits, optional fraction
    /// ("12", "-0.05", "150.50"). No exponent, no grouping, no spaces.
    public static func parse(_ text: String) -> Decimal? {
        ItemRecordCodec.decimal(from: text)
    }

    /// Canonical text: no exponent and no trailing fraction zeros ("150.5", "200").
    public static func format(_ value: Decimal) -> String {
        ItemRecordCodec.decimalText(value)
    }
}
