// Kartka — CWDomain. Duplicate detection (SPEC FR-083).
//
// The detector only reports possible duplicates. What happens next (Merge,
// Skip or Keep Both) is always the user's choice (FR-084); nothing here
// changes or removes an item.

import Foundation

public enum DuplicateReason: Equatable, Sendable {
    /// Same organization and the same number (and symbology, where both have one).
    case sameNumberAndOrganization
    /// Same source identifier, for example a boarding pass's type and serial number.
    case sameSourceIdentifier
}

public struct DuplicateMatch: Equatable, Sendable {
    public let itemID: UUID
    public let reason: DuplicateReason

    public init(itemID: UUID, reason: DuplicateReason) {
        self.itemID = itemID
        self.reason = reason
    }
}

public enum DuplicateDetector {
    /// A number an item can be recognized by: its card number (no symbology) or
    /// the text of one of its barcodes.
    struct NumberEntry: Hashable, Sendable {
        let number: String
        let symbology: Symbology?

        func matches(_ other: NumberEntry) -> Bool {
            guard number == other.number else { return false }
            // A typed card number matches a barcode with the same digits. Two
            // barcodes match only if their symbologies are the same too.
            guard let mine = symbology, let theirs = other.symbology else { return true }
            return mine == theirs
        }
    }

    static func entries(of item: WalletItem) -> [NumberEntry] {
        var out: [NumberEntry] = []
        if let cardNumber = item.cardNumber {
            let number = Normalization.number(cardNumber)
            if !number.isEmpty { out.append(NumberEntry(number: number, symbology: nil)) }
        }
        for barcode in item.barcodes {
            guard let payload = barcode.payloadString else { continue }
            let number = Normalization.number(payload)
            if !number.isEmpty { out.append(NumberEntry(number: number, symbology: barcode.symbology)) }
        }
        return out
    }

    /// Possible duplicates of `candidate` among `existing`, in the order given.
    /// The candidate itself (same ID) and items in Recently Deleted are
    /// ignored; archived items are still compared.
    ///
    /// For many candidates against the same wallet (an import), build one
    /// `DuplicateIndex` and reuse it.
    public static func duplicates(of candidate: WalletItem, in existing: [WalletItem]) -> [DuplicateMatch] {
        DuplicateIndex(existing).duplicates(of: candidate)
    }
}

/// The comparison forms of a set of items, computed once.
public struct DuplicateIndex: Sendable {
    struct NumberedItem: Sendable {
        let position: Int
        let id: UUID
        let numbers: [DuplicateDetector.NumberEntry]
    }

    struct PassItem: Sendable {
        let position: Int
        let id: UUID
    }

    private var byOrganization: [String: [NumberedItem]] = [:]
    private var byPass: [BoardingPassIdentity: [PassItem]] = [:]

    /// Items in Recently Deleted are left out.
    public init(_ existing: [WalletItem]) {
        for (position, item) in existing.enumerated() where item.deletedAt == nil {
            if case .boardingPass(let identity) = item.details,
               !identity.passTypeIdentifier.isEmpty, !identity.serialNumber.isEmpty {
                byPass[identity.sameAs, default: []].append(PassItem(position: position, id: item.id))
            }
            let numbers = DuplicateDetector.entries(of: item)
            if !numbers.isEmpty {
                byOrganization[Normalization.organization(item.organization), default: []]
                    .append(NumberedItem(position: position, id: item.id, numbers: numbers))
            }
        }
    }

    /// Possible duplicates of `candidate`, in the order the items were given.
    public func duplicates(of candidate: WalletItem) -> [DuplicateMatch] {
        var found: [(position: Int, match: DuplicateMatch)] = []
        var samePass = Set<UUID>()

        if case .boardingPass(let identity) = candidate.details {
            for entry in byPass[identity.sameAs] ?? [] where entry.id != candidate.id {
                found.append((entry.position, DuplicateMatch(itemID: entry.id, reason: .sameSourceIdentifier)))
                samePass.insert(entry.id)
            }
        }

        let numbers = DuplicateDetector.entries(of: candidate)
        if !numbers.isEmpty {
            let sameOrganization = byOrganization[Normalization.organization(candidate.organization)] ?? []
            for entry in sameOrganization where entry.id != candidate.id && !samePass.contains(entry.id) {
                if numbers.contains(where: { number in entry.numbers.contains(where: { number.matches($0) }) }) {
                    found.append((entry.position, DuplicateMatch(itemID: entry.id, reason: .sameNumberAndOrganization)))
                }
            }
        }
        return found.sorted { $0.position < $1.position }.map { $0.match }
    }
}
