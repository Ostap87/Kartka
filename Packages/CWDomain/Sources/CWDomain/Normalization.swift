// Kartka — CWDomain. Comparison forms (SPEC FR-081). These are used ONLY to
// compare values (duplicates, search). They are never written back to an item.

import Foundation

public enum Normalization {
    /// Hyphen-like characters removed from numbers: ASCII hyphen, Unicode
    /// hyphens and dashes (U+2010…U+2015) and the minus sign (U+2212).
    static let hyphens: Set<Character> = ["-", "\u{2010}", "\u{2011}", "\u{2012}", "\u{2013}", "\u{2014}", "\u{2015}", "\u{2212}"]

    /// Unicode NFKC, then remove spaces, hyphens and dots, then uppercase.
    /// Leading zeros are kept: "0012" and "12" are different numbers.
    public static func number(_ value: String) -> String {
        let folded = value.precomposedStringWithCompatibilityMapping
        return String(folded.filter { !$0.isWhitespace && !hyphens.contains($0) && $0 != "." }).uppercased()
    }

    /// Header field #16 (DATA_MODEL): the last 4 characters of the normalized
    /// primary number, so search can match a number's ending without opening the
    /// item body. This is a deliberate, documented leak into the header. Numbers
    /// shorter than 8 characters get no suffix, so half of a short number is
    /// never exposed.
    public static func numberSuffix(of item: WalletItem) -> String? {
        guard let source = item.cardNumber ?? item.primaryBarcode?.payloadString else { return nil }
        let normalized = number(source)
        return normalized.count >= 8 ? String(normalized.suffix(4)) : nil
    }

    /// Unicode NFKC, case-insensitive, surrounding whitespace removed and inner
    /// whitespace runs collapsed to one space.
    public static func organization(_ value: String) -> String {
        let folded = value.precomposedStringWithCompatibilityMapping.lowercased()
        return folded.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }
}
