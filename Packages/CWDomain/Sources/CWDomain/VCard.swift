// Kartka — CWDomain. vCard 3.0 (RFC 2426) text for a contact QR code (FR-142).
//
// The encoder writes a small, conservative subset. The decoder accepts that
// subset plus common variations from other apps (vCard 2.1/3.0/4.0 property
// names, groups such as "item1.URL", folded lines), ignores what it does not
// know, and is bounded in size (FR-146, T-41). Nothing here opens links.

public enum VCardError: Error, Equatable, Sendable {
    case notShareable
    case tooLarge(bytes: Int)
    case notAVCard
}

public enum VCard {
    /// Above this the QR code becomes dense and scans poorly; the UI warns.
    public static let recommendedMaximumBytes = 600
    /// Above this the app refuses to build or read a contact code.
    public static let maximumBytes = 1500

    // MARK: Encode

    public static func encode(_ card: ContactCard) throws -> String {
        guard card.isShareable else { throw VCardError.notShareable }
        var lines = ["BEGIN:VCARD", "VERSION:3.0"]
        lines.append("N:\(escape(card.familyName));\(escape(card.givenName));;;")
        lines.append("FN:\(escape(card.displayName))")
        if let organization = card.organization, !organization.isEmpty {
            lines.append("ORG:\(escape(organization))")
        }
        for phone in card.phones where !phone.isEmpty { lines.append("TEL;TYPE=CELL:\(singleLine(phone))") }
        for email in card.emails where !email.isEmpty { lines.append("EMAIL:\(singleLine(email))") }
        for url in card.urls where !url.isEmpty { lines.append("URL:\(singleLine(url))") }
        for profile in card.socialProfiles {
            // Apple's extension, plus a plain URL so other phones still get the link.
            lines.append("X-SOCIALPROFILE;TYPE=\(parameterValue(profile.service)):\(singleLine(profile.url))")
            lines.append("URL:\(singleLine(profile.url))")
        }
        if let note = card.note, !note.isEmpty { lines.append("NOTE:\(escape(note))") }
        lines.append("END:VCARD")
        let text = lines.joined(separator: "\r\n") + "\r\n"
        let bytes = text.utf8.count
        guard bytes <= maximumBytes else { throw VCardError.tooLarge(bytes: bytes) }
        return text
    }

    /// Size of the encoded card in bytes, or nil if it cannot be encoded.
    public static func encodedByteCount(_ card: ContactCard) -> Int? {
        (try? encode(card))?.utf8.count
    }

    // MARK: Decode

    /// True if the text looks like a vCard; used by the scanner to route a QR payload.
    public static func looksLikeVCard(_ text: String) -> Bool {
        text.uppercased().drop(while: { $0.isWhitespace }).hasPrefix("BEGIN:VCARD")
    }

    public static func decode(_ text: String) throws -> ContactCard {
        guard text.utf8.count <= maximumBytes else { throw VCardError.tooLarge(bytes: text.utf8.count) }
        guard looksLikeVCard(text) else { throw VCardError.notAVCard }

        var card = ContactCard()
        var formattedName = ""
        var sawEnd = false
        var socialURLs = Set<String>()
        var plainURLs: [String] = []

        let lines = unfold(text)
        var index = 0
        while index < lines.count {
            let line = lines[index]
            index += 1
            guard let colon = line.firstIndex(of: ":") else { continue }
            let head = line[line.startIndex..<colon]
            var value = String(line[line.index(after: colon)...])
            var parts = head.split(separator: ";", omittingEmptySubsequences: false).map(String.init)
            guard !parts.isEmpty else { continue }
            var name = parts.removeFirst().uppercased()
            // vCard 2.1 (older phones) writes non-ASCII text as quoted-printable
            // bytes; a value that ends with "=" continues on the next line.
            if isQuotedPrintable(parts) {
                while value.hasSuffix("="), index < lines.count {
                    value.removeLast()
                    value += lines[index]
                    index += 1
                }
                value = decodeQuotedPrintable(value) ?? value
            }
            // Drop a group prefix such as "item1.".
            if let dot = name.lastIndex(of: ".") { name = String(name[name.index(after: dot)...]) }

            switch name {
            case "END":
                if value.uppercased() == "VCARD" { sawEnd = true }
            case "N":
                let components = splitUnescaped(value, separator: ";").map(unescape)
                card.familyName = components.count > 0 ? components[0] : ""
                card.givenName = components.count > 1 ? components[1] : ""
            case "FN":
                formattedName = unescape(value)
            case "ORG":
                let organization = splitUnescaped(value, separator: ";").map(unescape).first ?? ""
                card.organization = organization.isEmpty ? nil : organization
            case "TEL":
                let phone = unescapeSeparators(value)
                if !phone.isEmpty { card.phones.append(phone) }
            case "EMAIL":
                let email = unescapeSeparators(value)
                if !email.isEmpty { card.emails.append(email) }
            case "URL":
                let link = unescapeSeparators(value)
                if !link.isEmpty { plainURLs.append(link) }
            case "X-SOCIALPROFILE":
                let value = unescapeSeparators(value)
                guard !value.isEmpty else { break }
                card.socialProfiles.append(SocialProfile(service: serviceName(from: parts), url: value))
                socialURLs.insert(value)
            case "NOTE":
                let note = unescape(value)
                card.note = note.isEmpty ? nil : note
            default:
                break
            }
            if sawEnd { break }
        }
        guard sawEnd else { throw VCardError.notAVCard }

        // A plain URL that only repeats a social profile is not a separate web page.
        card.urls = plainURLs.filter { !socialURLs.contains($0) }
        // Some apps write only FN. Keep it as the given name rather than lose it,
        // unless it only repeats the organization (a card without a personal name).
        if card.givenName.isEmpty && card.familyName.isEmpty && !formattedName.isEmpty
            && formattedName != (card.organization ?? "") {
            card.givenName = formattedName
        }
        return card
    }

    // MARK: Helpers

    /// TEXT value escaping (RFC 2426 §4): backslash, semicolon, comma, newline.
    static func escape(_ value: String) -> String {
        var out = ""
        for character in value {
            switch character {
            case "\\": out += "\\\\"
            case ";": out += "\\;"
            case ",": out += "\\,"
            case "\n", "\r\n", "\r": out += "\\n"
            // Other Unicode line breaks (U+2028, U+0085 …) are written as a line
            // break too: some readers end a line at them, which would let text
            // after one be read as a new property.
            default:
                if character.isNewline { out += "\\n" } else { out.append(character) }
            }
        }
        return out
    }

    static func unescape(_ value: String) -> String {
        var out = ""
        var escaped = false
        for character in value {
            if escaped {
                switch character {
                case "n", "N": out.append("\n")
                default: out.append(character)
                }
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else {
                out.append(character)
            }
        }
        if escaped { out.append("\\") }
        return out
    }

    /// Phone, email and link values: some writers escape `:`, `,` and `;`
    /// with a backslash ("http\\://…"). Only those three escapes are undone;
    /// every other character, including any other backslash, is kept.
    static func unescapeSeparators(_ value: String) -> String {
        var out = ""
        var pending = false
        for character in value {
            if pending {
                if character != ":" && character != "," && character != ";" { out.append("\\") }
                pending = false
                if character == "\\" { pending = true } else { out.append(character) }
            } else if character == "\\" {
                pending = true
            } else {
                out.append(character)
            }
        }
        if pending { out.append("\\") }
        return out
    }

    static func isQuotedPrintable(_ parameters: [String]) -> Bool {
        parameters.contains { parameter in
            let upper = parameter.uppercased()
            return upper == "QUOTED-PRINTABLE" || upper == "ENCODING=QUOTED-PRINTABLE"
        }
    }

    /// Decodes "=D0=9E…" to text, reading the bytes as UTF-8. Returns nil when
    /// the value is not valid quoted-printable or not valid UTF-8; the caller
    /// then keeps the value as it is rather than guess another charset.
    ///
    /// A decoded backslash, semicolon, comma or line break is returned in its
    /// escaped form ("\\;"), so that the code that splits and unescapes values
    /// treats it as text and not as a separator.
    static func decodeQuotedPrintable(_ value: String) -> String? {
        func hexDigit(_ byte: UInt8) -> UInt8? {
            switch byte {
            case 0x30...0x39: return byte - 0x30
            case 0x41...0x46: return byte - 0x41 + 10
            case 0x61...0x66: return byte - 0x61 + 10
            default: return nil
            }
        }
        let input = Array(value.utf8)
        var bytes: [UInt8] = []
        bytes.reserveCapacity(input.count)
        var position = 0
        while position < input.count {
            let byte = input[position]
            guard byte == 0x3D else {
                bytes.append(byte)
                position += 1
                continue
            }
            if position == input.count - 1 { break }     // a soft line break with nothing after it
            guard position + 2 < input.count, let high = hexDigit(input[position + 1]),
                  let low = hexDigit(input[position + 2]) else { return nil }
            let decoded = high << 4 | low
            switch decoded {
            case 0x5C, 0x3B, 0x2C: bytes += [0x5C, decoded]
            case 0x0A: bytes += [0x5C, 0x6E]
            case 0x0D: break
            default: bytes.append(decoded)
            }
            position += 3
        }
        return String(bytes: bytes, encoding: .utf8)
    }

    /// Splits on a separator that is not preceded by a backslash.
    static func splitUnescaped(_ value: String, separator: Character) -> [String] {
        var parts: [String] = []
        var current = ""
        var escaped = false
        for character in value {
            if escaped {
                current.append("\\")
                current.append(character)
                escaped = false
            } else if character == "\\" {
                escaped = true
            } else if character == separator {
                parts.append(current)
                current = ""
            } else {
                current.append(character)
            }
        }
        if escaped { current.append("\\") }
        parts.append(current)
        return parts
    }

    /// Values that are not TEXT (phone, email, link) must stay on one line:
    /// a line break inside them could inject another property.
    static func singleLine(_ value: String) -> String {
        String(value.filter { !$0.isNewline })
    }

    /// Parameter values may not contain separators or control characters.
    static func parameterValue(_ value: String) -> String {
        String(value.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" || $0 == "." })
    }

    /// Splits into lines and joins continuation lines (a line that starts with space or tab).
    static func unfold(_ text: String) -> [String] {
        var lines: [String] = []
        // A vCard line ends with CR, LF or CRLF only. Other Unicode line breaks
        // are ordinary text inside a value and must not start a new property.
        for raw in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }) {
            if let first = raw.first, first == " " || first == "\t", !lines.isEmpty {
                lines[lines.count - 1] += raw.dropFirst()
            } else {
                lines.append(String(raw))
            }
        }
        return lines
    }

    /// "TYPE=instagram" (or a bare "instagram" parameter) → "instagram".
    static func serviceName(from parameters: [String]) -> String {
        for parameter in parameters {
            let pieces = parameter.split(separator: "=", maxSplits: 1).map(String.init)
            if pieces.count == 2, pieces[0].uppercased() == "TYPE" { return pieces[1].lowercased() }
        }
        return parameters.first(where: { !$0.contains("=") })?.lowercased() ?? "other"
    }
}
