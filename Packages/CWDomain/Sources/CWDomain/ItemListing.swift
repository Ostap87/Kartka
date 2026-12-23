// Kartka — CWDomain. Which items are shown, in what order, and search.
// Pure functions; no storage and no UI.
//
// Filtering and sorting work on anything listable: whole items or headers.
// The app lists and searches headers only (ARCHITECTURE §5.3), so bodies and
// secrets stay closed until an item is opened.

import Foundation

public enum ItemFilter: Sendable {
    /// Not archived and not deleted: the normal wallet.
    case active
    case archived
    /// Recently Deleted.
    case deleted
}

public enum ItemSort: Sendable {
    /// Most recently used first; never-used items last, newest first.
    case recentlyUsed
    /// By organization, then display name, ignoring case.
    case name
    /// Newest first.
    case created
    /// The user's own order (`customRank`); items without a rank come last by name.
    case custom
    /// Soonest expiration first; items that never expire come last by name (FR-005).
    case expiration
}

/// What the home screen may narrow the list by (SPEC FR-006). Every set
/// condition must hold; a nil condition is not applied.
public struct ItemCriteria: Equatable, Sendable {
    public var kinds: Set<ItemKind>?
    public var categoryID: UUID?
    /// true = only expired items; false = only items that are not expired.
    public var expired: Bool?
    /// true = only used coupons; false = only unused coupons. Either value
    /// leaves out every item that is not a coupon.
    public var used: Bool?

    public init(kinds: Set<ItemKind>? = nil, categoryID: UUID? = nil, expired: Bool? = nil, used: Bool? = nil) {
        self.kinds = kinds
        self.categoryID = categoryID
        self.expired = expired
        self.used = used
    }
}

public enum ItemListing {
    /// At most this many items may be pinned (SPEC FR-002).
    public static let maximumPinned = 8

    public static func filter<Item: ListableItem>(_ items: [Item], _ filter: ItemFilter) -> [Item] {
        items.filter { item in
            switch filter {
            case .active: return item.deletedAt == nil && item.archivedAt == nil
            case .archived: return item.deletedAt == nil && item.archivedAt != nil
            case .deleted: return item.deletedAt != nil
            }
        }
    }

    /// Headers that meet every set condition, in their original order.
    public static func filter(_ headers: [ItemHeader], matching criteria: ItemCriteria, today: LocalDate) -> [ItemHeader] {
        headers.filter { header in
            if let kinds = criteria.kinds, !kinds.contains(header.kind) { return false }
            if let categoryID = criteria.categoryID, header.categoryID != categoryID { return false }
            if let expired = criteria.expired {
                let isExpired = header.expiresOn.map { $0 < today } ?? false
                if isExpired != expired { return false }
            }
            if let used = criteria.used {
                guard header.kind == .coupon, (header.usedAt != nil) == used else { return false }
            }
            return true
        }
    }

    /// The "Recent" section (FR-003): active items that were used, most
    /// recently used first.
    public static func recent<Item: ListableItem>(_ items: [Item], limit: Int = 6) -> [Item] {
        let used = items.filter { $0.lastUsedAt != nil && $0.deletedAt == nil && $0.archivedAt == nil }
        let ordered = used.sorted { a, b in
            if a.lastUsedAt != b.lastUsedAt { return (a.lastUsedAt ?? .distantPast) > (b.lastUsedAt ?? .distantPast) }
            return a.id.uuidString < b.id.uuidString
        }
        return Array(ordered.prefix(max(0, limit)))
    }

    /// True when one more item may be pinned. Deleted items do not count.
    public static func canPinAnother<Item: ListableItem>(in items: [Item]) -> Bool {
        items.filter { $0.pinnedRank != nil && $0.deletedAt == nil }.count < maximumPinned
    }

    /// Pinned items always come first, in pin order. The rest follow in the
    /// chosen order. The result is fully deterministic: ties end on the item ID.
    ///
    /// - Parameter compareNames: how two names are ordered. The app passes a
    ///   comparison for the user's language (so that Ukrainian і, ї, є, ґ sort
    ///   where a reader expects them). Without it, names are ordered by their
    ///   Unicode code points, which is stable but not a dictionary order.
    ///   Names are given to it as stored (not folded), so that a language's own
    ///   order for accented letters applies; names it calls equal are then
    ///   ordered by their comparison form.
    public static func sorted<Item: ListableItem>(_ items: [Item], by sort: ItemSort,
                                                  compareNames: ((String, String) -> ComparisonResult)? = nil) -> [Item] {
        // Name keys are computed once per item, not once per comparison.
        let keyed = items.map { item in
            (item: item,
             organization: Normalization.organization(item.organization),
             name: Normalization.organization(item.displayName ?? ""),
             rawOrganization: item.organization,
             rawName: item.displayName ?? "",
             id: item.id.uuidString)
        }
        func order(_ x: String, _ y: String, raw rawX: String, _ rawY: String) -> ComparisonResult {
            if let compareNames {
                let result = compareNames(rawX, rawY)
                if result != .orderedSame { return result }
            }
            if x == y { return .orderedSame }
            return x < y ? .orderedAscending : .orderedDescending
        }
        let result = keyed.sorted { a, b in
            switch (a.item.pinnedRank, b.item.pinnedRank) {
            case (let x?, let y?): if x != y { return x < y }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            switch sort {
            case .recentlyUsed:
                switch (a.item.lastUsedAt, b.item.lastUsedAt) {
                case (let x?, let y?): if x != y { return x > y }
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): if a.item.createdAt != b.item.createdAt { return a.item.createdAt > b.item.createdAt }
                }
            case .name:
                break
            case .created:
                if a.item.createdAt != b.item.createdAt { return a.item.createdAt > b.item.createdAt }
            case .custom:
                switch (a.item.customRank, b.item.customRank) {
                case (let x?, let y?): if x != y { return x < y }
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): break
                }
            case .expiration:
                switch (a.item.expiresOn, b.item.expiresOn) {
                case (let x?, let y?): if x != y { return x < y }
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): break
                }
            }
            let byOrganization = order(a.organization, b.organization, raw: a.rawOrganization, b.rawOrganization)
            if byOrganization != .orderedSame { return byOrganization == .orderedAscending }
            let byName = order(a.name, b.name, raw: a.rawName, b.rawName)
            if byName != .orderedSame { return byName == .orderedAscending }
            return a.id < b.id
        }
        return result.map { $0.item }
    }

    /// Whole items that match every word of the query, in their original order.
    ///
    /// A word matches if it is part of the organization or display name
    /// (ignoring case), or, when `includeNotes` is on, the notes; or if its
    /// normalized form is part of the card number or a barcode's text, so
    /// "1234 56" finds "0012-3456". An empty query matches everything.
    ///
    /// This needs opened bodies. The home screen uses the header search below.
    public static func search(_ items: [WalletItem], query: String, includeNotes: Bool = false) -> [WalletItem] {
        let words = Normalization.organization(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return items }
        return items.filter { item in
            var texts = [Normalization.organization(item.organization)]
            if let name = item.displayName { texts.append(Normalization.organization(name)) }
            if includeNotes, let notes = item.notes { texts.append(Normalization.organization(notes)) }
            var numbers: [String] = []
            if let number = item.cardNumber { numbers.append(Normalization.number(number)) }
            for barcode in item.barcodes {
                if let payload = barcode.payloadString { numbers.append(Normalization.number(payload)) }
            }
            return words.allSatisfy { word in
                if texts.contains(where: { $0.contains(word) }) { return true }
                let numberWord = Normalization.number(word)
                return !numberWord.isEmpty && numbers.contains(where: { $0.contains(numberWord) })
            }
        }
    }

    /// Headers that match every word of the query, in their original order
    /// (SPEC FR-007). Nothing but headers is read.
    ///
    /// A word matches if it is part of the organization, the display name, the
    /// category name or a tag name (ignoring case); or if it is at least 4
    /// characters of a number that ends with the item's stored suffix, so
    /// "3456" and "0012-3456" both find a card whose number ends in 3456.
    /// The suffix is all a header knows about the number, so a longer query
    /// is checked against its last 4 characters only.
    public static func search(_ headers: [ItemHeader], query: String,
                              categoryNames: [UUID: String] = [:], tagNames: [UUID: String] = [:]) -> [ItemHeader] {
        let words = Normalization.organization(query).split(separator: " ").map(String.init)
        guard !words.isEmpty else { return headers }
        let numberWords = words.map(Normalization.number)
        return headers.filter { header in
            var texts = [Normalization.organization(header.organization)]
            if let name = header.displayName { texts.append(Normalization.organization(name)) }
            if let category = header.categoryID.flatMap({ categoryNames[$0] }) {
                texts.append(Normalization.organization(category))
            }
            for tag in header.tagIDs {
                if let name = tagNames[tag] { texts.append(Normalization.organization(name)) }
            }
            for (index, word) in words.enumerated() {
                if texts.contains(where: { $0.contains(word) }) { continue }
                let numberWord = numberWords[index]
                if let suffix = header.numberSuffix, numberWord.count >= 4, numberWord.hasSuffix(suffix) { continue }
                return false
            }
            return true
        }
    }
}
