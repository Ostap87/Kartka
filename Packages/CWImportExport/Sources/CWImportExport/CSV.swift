// Kartka — CWImportExport. CSV reading and writing (RFC 4180), pure Swift.
//
// The reader treats the file as untrusted (T-15): it is bounded in total size,
// rows, columns and field length, and it never interprets field contents.
// Field text is returned exactly as written: no trimming, no number parsing,
// leading zeros kept.

public enum CSVError: Error, Equatable, Sendable {
    case tooLarge(limit: Int)
    case tooManyRows(limit: Int)
    case tooManyColumns(row: Int, limit: Int)
    case fieldTooLong(row: Int, limit: Int)
    /// A quoted field was not closed before the end of the file.
    case unterminatedQuote(row: Int)
    /// Text followed a closing quote without a delimiter in between.
    case textAfterClosingQuote(row: Int)
}

public struct CSVLimits: Equatable, Sendable {
    public var maximumBytes: Int
    public var maximumRows: Int
    public var maximumColumns: Int
    public var maximumFieldCharacters: Int

    public init(maximumBytes: Int = 5 * 1024 * 1024, maximumRows: Int = 10_000,
                maximumColumns: Int = 100, maximumFieldCharacters: Int = 8_192) {
        self.maximumBytes = maximumBytes
        self.maximumRows = maximumRows
        self.maximumColumns = maximumColumns
        self.maximumFieldCharacters = maximumFieldCharacters
    }
}

/// One field to write, with its own quoting and formula rules.
public struct CSVField: Equatable, Sendable {
    public var text: String
    public var neutralizeFormulas: Bool
    public var alwaysQuote: Bool

    public init(_ text: String, neutralizeFormulas: Bool = true, alwaysQuote: Bool = false) {
        self.text = text
        self.neutralizeFormulas = neutralizeFormulas
        self.alwaysQuote = alwaysQuote
    }

    /// A value that must reach the file unchanged (card number, barcode value):
    /// never prefixed, always quoted.
    public static func exact(_ text: String) -> CSVField {
        CSVField(text, neutralizeFormulas: false, alwaysQuote: true)
    }
}

public enum CSV {
    // MARK: Read

    /// Parses CSV text into rows of fields.
    /// - Rows end with CRLF, LF or CR. A final line break does not add an empty row.
    /// - A field in double quotes may contain delimiters, line breaks and `""` for a quote.
    /// - A leading byte-order mark is ignored.
    /// - Rows are numbered from 1 in errors.
    public static func parse(_ text: String, delimiter: Character = ",", limits: CSVLimits = CSVLimits()) throws -> [[String]] {
        guard text.utf8.count <= limits.maximumBytes else { throw CSVError.tooLarge(limit: limits.maximumBytes) }
        let separator = delimiter.unicodeScalars.first ?? ","
        var scalars = Array(text.unicodeScalars)
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }

        var rows: [[String]] = []
        var row: [String] = []
        var field = String.UnicodeScalarView()
        var fieldLength = 0
        var inQuotes = false
        var afterClosingQuote = false
        var rowHasContent = false

        func currentRow() -> Int { rows.count + 1 }

        func appendScalar(_ scalar: Unicode.Scalar) throws {
            fieldLength += 1
            guard fieldLength <= limits.maximumFieldCharacters else {
                throw CSVError.fieldTooLong(row: currentRow(), limit: limits.maximumFieldCharacters)
            }
            field.append(scalar)
        }

        func endField() throws {
            row.append(String(field))
            guard row.count <= limits.maximumColumns else {
                throw CSVError.tooManyColumns(row: currentRow(), limit: limits.maximumColumns)
            }
            field = String.UnicodeScalarView()
            fieldLength = 0
            afterClosingQuote = false
        }

        func endRow() throws {
            try endField()
            rows.append(row)
            guard rows.count <= limits.maximumRows else { throw CSVError.tooManyRows(limit: limits.maximumRows) }
            row = []
            rowHasContent = false
        }

        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if inQuotes {
                if scalar == "\"" {
                    if index < scalars.count, scalars[index] == "\"" {
                        try appendScalar("\"")
                        index += 1
                    } else {
                        inQuotes = false
                        afterClosingQuote = true
                    }
                } else {
                    try appendScalar(scalar)
                }
                continue
            }
            if scalar == separator {
                try endField()
                rowHasContent = true
            } else if scalar == "\n" || scalar == "\r" {
                if scalar == "\r", index < scalars.count, scalars[index] == "\n" { index += 1 }
                try endRow()
            } else if afterClosingQuote {
                throw CSVError.textAfterClosingQuote(row: currentRow())
            } else if scalar == "\"" && fieldLength == 0 {
                inQuotes = true
                rowHasContent = true
            } else {
                // A quote in the middle of an unquoted field is kept as text.
                try appendScalar(scalar)
                rowHasContent = true
            }
        }
        if inQuotes { throw CSVError.unterminatedQuote(row: currentRow()) }
        // The last row may end without a line break.
        if rowHasContent || fieldLength > 0 || afterClosingQuote || !row.isEmpty { try endRow() }
        return rows
    }

    // MARK: Write

    /// Characters that make a spreadsheet treat a cell as a formula.
    /// Compared by code point, so "=" followed by a combining mark is caught too.
    static let formulaStarts: Set<Unicode.Scalar> = ["=", "+", "-", "@", "\t", "\r"]

    /// Writes rows as CSV with CRLF line ends.
    ///
    /// - Parameter neutralizeFormulas: when true (the default for files meant to
    ///   be opened in a spreadsheet), a field that starts with `=`, `+`, `-`,
    ///   `@`, tab or CR gets a leading apostrophe so it is shown as text, not
    ///   run as a formula (T-15). This changes such values, so it must be OFF
    ///   for any file that Kartka will read back: lossless export uses JSON.
    public static func write(_ rows: [[String]], delimiter: Character = ",", neutralizeFormulas: Bool = true) -> String {
        write(fields: rows.map { row in row.map { CSVField($0, neutralizeFormulas: neutralizeFormulas) } }, delimiter: delimiter)
    }

    /// Writes rows where each field carries its own rules; used when some
    /// columns (card numbers, barcode values) must be written exactly as they are.
    public static func write(fields rows: [[CSVField]], delimiter: Character = ",") -> String {
        var out = ""
        for row in rows {
            var first = true
            for original in row {
                if !first { out.append(delimiter) }
                first = false
                var field = original.text
                if original.neutralizeFormulas, let start = field.unicodeScalars.first, formulaStarts.contains(start) {
                    field = "'" + field
                }
                let needsQuotes = original.alwaysQuote || field.contains(where: { character in
                    character == delimiter || character == "\"" || character.isNewline
                }) || field.first == " " || field.last == " "
                if needsQuotes {
                    out.append("\"")
                    for character in field {
                        if character == "\"" { out.append("\"\"") } else { out.append(character) }
                    }
                    out.append("\"")
                } else {
                    out.append(field)
                }
            }
            out.append("\r\n")
        }
        return out
    }
}
