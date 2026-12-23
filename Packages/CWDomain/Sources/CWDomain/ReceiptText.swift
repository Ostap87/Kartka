// Kartka — CWDomain. Finding a purchase date, a total and a currency in the
// text recognized on a receipt photo (SPEC FR-151).
//
// Everything found here is a SUGGESTION. The user confirms or corrects it
// before anything is saved (FR-051, FR-152). The rules are simple heuristics
// for Ukrainian and English receipts; they prefer to return nothing rather
// than a doubtful value. Recognition quality on real receipts is unverified
// (PENDING V-17).

import Foundation

public struct ReceiptDateCandidate: Equatable, Sendable {
    public var date: LocalDate
    /// True for "a/b/yyyy" where a and b could each be the day or the month.
    /// The day-first reading is the one returned.
    public var isAmbiguous: Bool
    /// Index of the text line the date was found on.
    public var line: Int

    public init(date: LocalDate, isAmbiguous: Bool, line: Int) {
        self.date = date
        self.isAmbiguous = isAmbiguous
        self.line = line
    }
}

public struct ReceiptAmountCandidate: Equatable, Sendable {
    public var amount: Decimal
    /// 2 for an "amount due" line, 1 for a "total" line.
    public var rank: Int
    public var line: Int

    public init(amount: Decimal, rank: Int, line: Int) {
        self.amount = amount
        self.rank = rank
        self.line = line
    }
}

public struct ReceiptSuggestion: Equatable, Sendable {
    public var purchasedOn: LocalDate?
    public var dateIsAmbiguous: Bool
    public var total: Decimal?
    public var currency: String?

    public init(purchasedOn: LocalDate? = nil, dateIsAmbiguous: Bool, total: Decimal? = nil, currency: String? = nil) {
        self.purchasedOn = purchasedOn
        self.dateIsAmbiguous = dateIsAmbiguous
        self.total = total
        self.currency = currency
    }
}

public enum ReceiptTextScanner {
    /// Longest text looked at; anything beyond is ignored.
    public static let maximumCharacters = 20_000

    // MARK: Suggestion

    public static func suggestion(from text: String, today: LocalDate) -> ReceiptSuggestion {
        // The purchase date is the latest date on the receipt that is not in the
        // future: "return until" and "valid until" dates lie ahead, and other
        // printed dates (for example a registration date) lie further back.
        let date = dates(in: text).filter { $0.date <= today }.max { $0.date < $1.date }
        // The best total is the highest-ranked line; among equals, the last one printed.
        let amounts = totals(in: text)
        let total = amounts.filter { $0.rank == amounts.map(\.rank).max() }.last
        return ReceiptSuggestion(purchasedOn: date?.date, dateIsAmbiguous: date?.isAmbiguous ?? false,
                                 total: total?.amount, currency: currency(in: text))
    }

    // MARK: Dates

    /// Every valid date in the text, in reading order, without repeats.
    ///
    /// Accepted forms: `dd.mm.yyyy`, `dd/mm/yyyy`, `dd-mm-yyyy`, `yyyy-mm-dd`
    /// (also with `.` or `/`), and `dd.mm.yy` or `dd/mm/yy` (read as 20yy).
    /// Years 1990…2099 only. The day comes first, as on Ukrainian and other
    /// European receipts.
    public static func dates(in text: String) -> [ReceiptDateCandidate] {
        var found: [ReceiptDateCandidate] = []
        for (index, line) in lines(of: text).enumerated() {
            for run in runs(in: line, where: { $0.isASCIIDigit || $0 == "." || $0 == "/" || $0 == "-" }) {
                guard let candidate = date(fromRun: run, line: index),
                      !found.contains(where: { $0.date == candidate.date }) else { continue }
                found.append(candidate)
            }
        }
        return found
    }

    static func date(fromRun run: String, line: Int) -> ReceiptDateCandidate? {
        let trimmed = run.trimmingCharacters(in: CharacterSet(charactersIn: "./-"))
        let separators = Set(trimmed.filter { !$0.isASCIIDigit })
        guard separators.count == 1, let separator = separators.first else { return nil }
        let parts = trimmed.split(separator: separator, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }),
              let a = Int(parts[0]), let b = Int(parts[1]), let c = Int(parts[2]) else { return nil }
        let lengths = parts.map(\.count)

        let year: Int, month: Int, day: Int
        var ambiguous = false
        if lengths[0] == 4, lengths[1] <= 2, lengths[2] <= 2 {
            year = a; month = b; day = c
        } else if lengths[0] <= 2, lengths[1] <= 2, lengths[2] == 4 {
            day = a; month = b; year = c
            ambiguous = separator == "/" && a <= 12 && b <= 12 && a != b
        } else if lengths[0] <= 2, lengths[1] <= 2, lengths[2] == 2, separator != "-" {
            day = a; month = b; year = 2000 + c
            ambiguous = separator == "/" && a <= 12 && b <= 12 && a != b
        } else {
            return nil
        }
        guard (1990...2099).contains(year), let date = LocalDate(year: year, month: month, day: day) else { return nil }
        return ReceiptDateCandidate(date: date, isAmbiguous: ambiguous, line: line)
    }

    // MARK: Totals

    static let dueKeywords: [[String]] = [["ДО", "СПЛАТИ"], ["ДО", "ОПЛАТИ"], ["AMOUNT", "DUE"], ["TOTAL", "DUE"],
                                          ["GRAND", "TOTAL"]]
    static let totalKeywords: [[String]] = [["СУМА"], ["ВСЬОГО"], ["УСЬОГО"], ["РАЗОМ"], ["TOTAL"]]
    /// A line with one of these words is not the total (tax, discount, change, payment).
    static let excludedWords: Set<String> = ["ПДВ", "VAT", "TAX", "DISCOUNT", "РЕШТА", "CHANGE", "CASH", "SUBTOTAL",
                                             "ЗАОКРУГЛЕННЯ", "ROUNDING", "БОНУС", "БОНУСИ", "BONUS"]
    static let excludedPrefixes = ["ЗНИЖК", "ГОТІВК", "ПІДСУМ"]

    /// Amounts on lines that name a total, in reading order.
    public static func totals(in text: String) -> [ReceiptAmountCandidate] {
        let allLines = lines(of: text)
        var found: [ReceiptAmountCandidate] = []
        for (index, line) in allLines.enumerated() {
            let lineWords = words(of: line)
            guard !lineWords.contains(where: { word in
                excludedWords.contains(word) || excludedPrefixes.contains(where: { word.hasPrefix($0) })
            }) else { continue }
            let rank: Int
            if dueKeywords.contains(where: { contains(lineWords, sequence: $0) }) {
                rank = 2
            } else if totalKeywords.contains(where: { contains(lineWords, sequence: $0) }) {
                rank = 1
            } else {
                continue
            }
            if let value = amount(inLine: line) {
                found.append(ReceiptAmountCandidate(amount: value, rank: rank, line: index))
            } else if index + 1 < allLines.count, isAmountOnly(allLines[index + 1]),
                      let value = amount(inLine: allLines[index + 1]) {
                // Recognition often puts the right-hand column on the next line.
                found.append(ReceiptAmountCandidate(amount: value, rank: rank, line: index + 1))
            }
        }
        return found
    }

    /// The last positive amount on the line.
    static func amount(inLine line: String) -> Decimal? {
        let segments = runs(in: line, where: { $0.isASCIIDigit || $0 == "," || $0 == "." || $0 == " " })
        for segment in segments.reversed() {
            let chunks = segment.split(separator: " ")
                .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",.")) }
                .filter { !$0.isEmpty }
            guard let last = chunks.last, var value = amount(fromChunk: last) else { continue }
            // "1 234,56": groups of thousands written with spaces. Joined only when the
            // last part starts with exactly three digits and has no grouping of its own.
            let leadingDigits = last.prefix(while: { $0.isASCIIDigit }).count
            let separatorCount = last.filter { !$0.isASCIIDigit }.count
            if leadingDigits == 3, separatorCount <= 1 {
                var multiplier = Decimal(1000)
                // At most four leading groups (up to 10^15): more is not a price.
                for group in chunks.dropLast().reversed().prefix(4) {
                    guard (1...3).contains(group.count), group.allSatisfy({ $0.isASCIIDigit }),
                          let number = Int(group) else { break }
                    value += Decimal(number) * multiplier
                    multiplier *= 1000
                    if group.count != 3 { break }   // a shorter group is the leading one
                }
            }
            if value > 0 { return value }
        }
        return nil
    }

    /// One number without spaces. The last separator followed by one or two
    /// digits is the decimal separator; the other separator may group
    /// thousands. Anything doubtful ("1,234", "1.234.56") gives nil.
    static func amount(fromChunk chunk: String) -> Decimal? {
        let characters = Array(chunk)
        guard let first = characters.first, first.isASCIIDigit, let last = characters.last, last.isASCIIDigit,
              characters.filter({ $0.isASCIIDigit }).count <= 12 else { return nil }
        guard let separatorIndex = characters.lastIndex(where: { !$0.isASCIIDigit }) else {
            return DecimalText.parse(chunk)
        }
        let decimalSeparator = characters[separatorIndex]
        let fraction = String(characters[(separatorIndex + 1)...])
        let integerPart = Array(characters[..<separatorIndex])
        guard fraction.count <= 2, !integerPart.contains(decimalSeparator) else { return nil }
        let groups = String(integerPart).split(omittingEmptySubsequences: false, whereSeparator: { !$0.isASCIIDigit })
        guard let leading = groups.first, (1...3).contains(leading.count) || groups.count == 1, !leading.isEmpty,
              groups.dropFirst().allSatisfy({ $0.count == 3 }) else { return nil }
        return DecimalText.parse(groups.joined() + "." + fraction)
    }

    /// True when the line holds only a number and, at most, a currency mark.
    static func isAmountOnly(_ line: String) -> Bool {
        let leftover = words(of: line).filter { currencyWords[$0] == nil }
        return leftover.isEmpty && line.contains(where: { $0.isASCIIDigit })
    }

    // MARK: Currency

    static let currencyWords: [String: String] = ["ГРН": "UAH", "UAH": "UAH", "EUR": "EUR", "ЄВРО": "EUR", "USD": "USD",
                                                  "PLN": "PLN", "ZŁ": "PLN", "GBP": "GBP"]
    static let currencySymbols: [Character: String] = ["₴": "UAH", "€": "EUR", "$": "USD", "£": "GBP"]

    /// The ISO 4217 code of the only currency named in the text; nil if none or several.
    public static func currency(in text: String) -> String? {
        var codes = Set<String>()
        let limited = String(text.prefix(maximumCharacters))
        for word in words(of: limited) {
            if let code = currencyWords[word] { codes.insert(code) }
        }
        for character in limited {
            if let code = currencySymbols[character] { codes.insert(code) }
        }
        return codes.count == 1 ? codes.first : nil
    }

    // MARK: Text helpers

    static func lines(of text: String) -> [String] {
        String(text.prefix(maximumCharacters))
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .split(omittingEmptySubsequences: false, whereSeparator: { $0.isNewline })
            .map(String.init)
    }

    /// Upper-case words made of letters only.
    static func words(of line: String) -> [String] {
        line.uppercased().split(whereSeparator: { !$0.isLetter }).map(String.init)
    }

    static func contains(_ words: [String], sequence: [String]) -> Bool {
        guard !sequence.isEmpty, words.count >= sequence.count else { return false }
        return (0...(words.count - sequence.count)).contains { Array(words[$0..<$0 + sequence.count]) == sequence }
    }

    /// Maximal runs of characters that satisfy the test, trimmed of spaces.
    static func runs(in line: String, where test: (Character) -> Bool) -> [String] {
        line.split(whereSeparator: { !test($0) }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
}

private extension Character {
    /// Exactly one ASCII digit. A range test on `Character` would also accept
    /// a digit followed by a combining mark.
    var isASCIIDigit: Bool {
        guard let value = asciiValue else { return false }
        return value >= 48 && value <= 57
    }
}
