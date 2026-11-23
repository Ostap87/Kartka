// Kartka — CWDomain. Contact card (SPEC §5.12a, FR-140…148).
// Pure Swift: no UI, no storage, no networking.

/// A link to a profile on a social service.
public struct SocialProfile: Equatable, Hashable, Sendable {
    /// Lowercase service identifier, for example "instagram". Free text for unknown services.
    public let service: String
    /// Full https URL of the profile.
    public let url: String

    public init(service: String, url: String) {
        self.service = service.lowercased()
        self.url = url
    }

    /// URL prefixes for services where the user usually knows only the handle.
    static let handleBases: [String: String] = [
        "instagram": "https://instagram.com/",
        "telegram": "https://t.me/",
        "facebook": "https://facebook.com/",
        "linkedin": "https://www.linkedin.com/in/",
        "x": "https://x.com/",
        "tiktok": "https://www.tiktok.com/@",
        "youtube": "https://www.youtube.com/@"
    ]

    public static var knownServices: [String] { handleBases.keys.sorted() }

    /// Builds a profile from what the user typed: a full link ("https://…") or a
    /// handle ("@name" or "name"). Returns nil if the input is empty, or if it
    /// is only a handle and the service is not one of `knownServices`.
    public static func make(service: String, handleOrURL: String) -> SocialProfile? {
        let service = service.lowercased()
        var text = String(handleOrURL.drop(while: { $0 == " " }))
        while text.hasSuffix(" ") { text.removeLast() }
        guard !text.isEmpty else { return nil }
        let lower = text.lowercased()
        if lower.hasPrefix("https://") || lower.hasPrefix("http://") {
            return SocialProfile(service: service, url: text)
        }
        guard let base = handleBases[service] else { return nil }
        if text.hasPrefix("@") { text.removeFirst() }
        // A handle is one token: no spaces or path separators.
        guard !text.isEmpty, !text.contains(where: { $0 == " " || $0 == "/" || $0 == "?" || $0 == "#" }) else { return nil }
        return SocialProfile(service: service, url: base + text)
    }
}

/// The details a user chooses to show to another person.
public struct ContactCard: Equatable, Sendable {
    public var givenName: String
    public var familyName: String
    public var organization: String?
    public var phones: [String]
    public var emails: [String]
    public var urls: [String]
    public var socialProfiles: [SocialProfile]
    public var note: String?

    public init(givenName: String = "", familyName: String = "", organization: String? = nil,
                phones: [String] = [], emails: [String] = [], urls: [String] = [],
                socialProfiles: [SocialProfile] = [], note: String? = nil) {
        self.givenName = givenName
        self.familyName = familyName
        self.organization = organization
        self.phones = phones
        self.emails = emails
        self.urls = urls
        self.socialProfiles = socialProfiles
        self.note = note
    }

    /// Name as shown to people: "Given Family", or the organization if there is no name.
    public var displayName: String {
        let name = [givenName, familyName].filter { !$0.isEmpty }.joined(separator: " ")
        return name.isEmpty ? (organization ?? "") : name
    }

    /// A card can be shared only if it has something to call the person by.
    public var isShareable: Bool { !displayName.isEmpty }
}
