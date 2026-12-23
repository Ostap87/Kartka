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
        // The card number if it is long enough, otherwise the primary barcode:
        // a card with a short or empty printed number is still found by the
        // end of its barcode, as it is when whole items are searched.
        for source in [item.cardNumber, item.primaryBarcode?.payloadString] {
            guard let source else { continue }
            let normalized = number(source)
            if normalized.count >= 8 { return String(normalized.suffix(4)) }
        }
        return nil
    }

    /// Apostrophe forms that people and keyboards use for the same sign
    /// ("Комп'ютер", "Комп’ютер", "Компʼютер").
    static let apostrophes: Set<Character> = ["\u{2019}", "\u{2018}", "\u{02BC}", "`"]

    /// The comparison form of a name, used for search, sorting and duplicate
    /// detection (SPEC FR-007): Unicode NFKC, case-insensitive, accents removed
    /// from LATIN letters only, apostrophe forms unified, surrounding
    /// whitespace removed and inner whitespace runs collapsed to one space.
    public static func organization(_ value: String) -> String {
        let folded = foldLatinDiacritics(value.precomposedStringWithCompatibilityMapping.lowercased())
        let unified = String(folded.map { apostrophes.contains($0) ? "'" : $0 })
        return unified.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
    }

    /// Removes combining marks that follow a basic Latin letter ("é" → "e").
    ///
    /// Marks on any other letter are kept. This matters for Ukrainian: Unicode
    /// describes "й" as "и" plus a breve and "ї" as "і" plus a diaeresis, so a
    /// general accent-removing fold would make them equal to "и" and "і",
    /// which are different letters.
    /// Latin letters that Unicode does not describe as "letter plus accent",
    /// with what people type instead of them ("Łódź" is searched as "lodz",
    /// "Straße" as "strasse"). Lowercase only: the input is already lowercased.
    static let latinSpecials: [Unicode.Scalar: String] = [
        "ł": "l", "ø": "o", "đ": "d", "ħ": "h", "ı": "i", "ß": "ss", "æ": "ae", "œ": "oe", "þ": "th", "ð": "d"
    ]

    static func foldLatinDiacritics(_ value: String) -> String {
        var scalars = String.UnicodeScalarView()
        var baseIsLatin = false
        for scalar in value.decomposedStringWithCanonicalMapping.unicodeScalars {
            if let replacement = latinSpecials[scalar] {
                scalars.append(contentsOf: replacement.unicodeScalars)
                baseIsLatin = true
                continue
            }
            if scalar.properties.generalCategory == .nonspacingMark {
                if baseIsLatin { continue }
            } else {
                baseIsLatin = (scalar.value >= 0x61 && scalar.value <= 0x7A) || (scalar.value >= 0x41 && scalar.value <= 0x5A)
            }
            scalars.append(scalar)
        }
        return String(scalars).precomposedStringWithCanonicalMapping
    }
}
