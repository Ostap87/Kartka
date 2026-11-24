// Kartka — CWDomain. Which items are shown, in what order, and search.
// Pure functions over decrypted items; no storage and no UI.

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
}

public enum ItemListing {
    public static func filter(_ items: [WalletItem], _ filter: ItemFilter) -> [WalletItem] {
        items.filter { item in
            switch filter {
            case .active: return item.deletedAt == nil && item.archivedAt == nil
            case .archived: return item.deletedAt == nil && item.archivedAt != nil
            case .deleted: return item.deletedAt != nil
            }
        }
    }

    /// Pinned items always come first, in pin order. The rest follow in the
    /// chosen order. The result is fully deterministic: ties end on the item ID.
    public static func sorted(_ items: [WalletItem], by sort: ItemSort) -> [WalletItem] {
        items.sorted { a, b in
            switch (a.pinnedRank, b.pinnedRank) {
            case (let x?, let y?): if x != y { return x < y }
            case (_?, nil): return true
            case (nil, _?): return false
            case (nil, nil): break
            }
            switch sort {
            case .recentlyUsed:
                switch (a.lastUsedAt, b.lastUsedAt) {
                case (let x?, let y?): if x != y { return x > y }
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
                }
            case .name:
                break
            case .created:
                if a.createdAt != b.createdAt { return a.createdAt > b.createdAt }
            case .custom:
                switch (a.customRank, b.customRank) {
                case (let x?, let y?): if x != y { return x < y }
                case (_?, nil): return true
                case (nil, _?): return false
                case (nil, nil): break
                }
            }
            return nameKey(a).lexicographicallyPrecedes(nameKey(b))
        }
    }

    static func nameKey(_ item: WalletItem) -> [String] {
        [Normalization.organization(item.organization), Normalization.organization(item.displayName ?? ""), item.id.uuidString]
    }

    /// Items that match every word of the query, in their original order.
    ///
    /// A word matches if it is part of the organization or display name
    /// (ignoring case), or, when `includeNotes` is on, the notes; or if its
    /// normalized form is part of the card number or a barcode's text, so
    /// "1234 56" finds "0012-3456". An empty query matches everything.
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
}
