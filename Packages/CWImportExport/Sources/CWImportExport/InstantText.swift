// Kartka — CWImportExport. Date-time text (RFC 3339 / W3C date-time).
//
// Written out by hand instead of with ISO8601DateFormatter: the rules are
// short, the result does not depend on the platform's Foundation, and no
// formatter object is created for every value of a large import.
import CWDomain
import Foundation

public enum InstantText {
    /// "2026-12-23T10:00:00.123Z": UTC, always three fraction digits.
    public static func text(_ date: Date) -> String {
        let total = (date.timeIntervalSince1970 * 1000).rounded()
        guard total.isFinite, abs(total) < 9.0e15 else { return "" }
        let milliseconds = Int64(total)
        let dayLength: Int64 = 86_400_000
        var days = milliseconds / dayLength
        var rest = milliseconds % dayLength
        if rest < 0 { rest += dayLength; days -= 1 }
        let (year, month, day) = civil(fromDays: days)
        func pad(_ value: Int64, _ width: Int) -> String {
            let digits = String(value)
            return String(repeating: "0", count: max(0, width - digits.count)) + digits
        }
        return "\(pad(year, 4))-\(pad(month, 2))-\(pad(day, 2))T\(pad(rest / 3_600_000, 2)):\(pad(rest / 60_000 % 60, 2)):"
            + "\(pad(rest / 1000 % 60, 2)).\(pad(rest % 1000, 3))Z"
    }

    /// Reads `YYYY-MM-DDThh:mm[:ss[.fraction]]` followed by `Z` or `±hh:mm`
    /// (`±hhmm` is accepted too). Seconds may be left out, as W3C date-time
    /// allows and pass files do. A time without a zone is refused: it does not
    /// name a moment. Nil for anything else; nothing is guessed.
    public static func date(from text: String) -> Date? {
        let bytes = Array(text.utf8)
        var position = 0
        func digits(_ count: Int) -> Int? {
            guard position + count <= bytes.count else { return nil }
            var value = 0
            for byte in bytes[position..<position + count] {
                guard byte >= 0x30, byte <= 0x39 else { return nil }
                value = value * 10 + Int(byte - 0x30)
            }
            position += count
            return value
        }
        func skip(_ allowed: [UInt8]) -> Bool {
            guard position < bytes.count, allowed.contains(bytes[position]) else { return false }
            position += 1
            return true
        }
        guard let year = digits(4), skip([0x2D]), let month = digits(2), skip([0x2D]), let day = digits(2),
              LocalDate(year: year, month: month, day: day) != nil,
              skip([0x54, 0x74]), let hour = digits(2), hour <= 23, skip([0x3A]), let minute = digits(2), minute <= 59 else {
            return nil
        }
        var second = 0
        var fraction = 0.0
        if skip([0x3A]) {
            guard let value = digits(2), value <= 59 else { return nil }
            second = value
            if skip([0x2E]) {
                // Read as a whole number and divided once, so ".250" is exactly a quarter.
                var number = 0
                var divisor = 1
                var count = 0
                while position < bytes.count, bytes[position] >= 0x30, bytes[position] <= 0x39, count < 10 {
                    number = number * 10 + Int(bytes[position] - 0x30)
                    divisor *= 10
                    count += 1
                    position += 1
                }
                guard count >= 1, count <= 9 else { return nil }
                fraction = Double(number) / Double(divisor)
            }
        }
        var offsetSeconds = 0
        if skip([0x5A, 0x7A]) {
            // UTC
        } else {
            guard position < bytes.count, bytes[position] == 0x2B || bytes[position] == 0x2D else { return nil }
            let sign = bytes[position] == 0x2B ? 1 : -1
            position += 1
            guard let offsetHour = digits(2), offsetHour <= 23 else { return nil }
            _ = skip([0x3A])
            guard let offsetMinute = digits(2), offsetMinute <= 59 else { return nil }
            offsetSeconds = sign * (offsetHour * 3600 + offsetMinute * 60)
        }
        guard position == bytes.count else { return nil }
        let seconds = days(fromCivil: Int64(year), Int64(month), Int64(day)) * 86_400
            + Int64(hour * 3600 + minute * 60 + second - offsetSeconds)
        return Date(timeIntervalSince1970: Double(seconds) + fraction)
    }

    // Days since 1970-01-01 in the proleptic Gregorian calendar, and back
    // (the well-known "days from civil" arithmetic; no tables, no calendar object).

    static func days(fromCivil year: Int64, _ month: Int64, _ day: Int64) -> Int64 {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    static func civil(fromDays days: Int64) -> (year: Int64, month: Int64, day: Int64) {
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36_524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthPart = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthPart + 2) / 5 + 1
        let month = monthPart < 10 ? monthPart + 3 : monthPart - 9
        return (yearOfEra + era * 400 + (month <= 2 ? 1 : 0), month, day)
    }
}
