// Kartka — CWImportExport. What can be wrong with an entry of an import file.
//
// The app shows these on the review screen in the user's language, so a
// problem is a code plus the pieces a translated sentence needs. The English
// `message` is for logs and tests only and must never be shown as the
// only text.

public struct ImportProblem: Equatable, Sendable {
    public enum Code: String, Sendable, CaseIterable {
        /// The entry is not a JSON object.
        case notAnObject
        /// The same `id` appeared earlier in the file.
        case repeatedID
        case notText, notBoolean, notNumber, notDate, notInstant, notDecimal
        case kindUnknown, organizationMissing
        case barcodesMalformed, symbologyUnknown, barcodeFormatMissing, notBase64, displayHintUnknown
        case colorInvalid, tagsMalformed, detailsMalformed
        /// Anything else that stopped the entry from being read.
        case unreadable
    }

    public var code: Code
    /// The field or column the problem is about, as written in the file.
    public var field: String?
    /// The offending text from the file, when showing it helps. It comes from
    /// an untrusted file: show it as plain text only.
    public var value: String?
    public var message: String

    public init(_ code: Code, field: String? = nil, value: String? = nil, message: String) {
        self.code = code
        self.field = field
        self.value = value
        self.message = message
    }
}
