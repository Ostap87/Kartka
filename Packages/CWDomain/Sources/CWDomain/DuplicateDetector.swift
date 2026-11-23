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
}

public enum DuplicateDetector {
    /// A number an item can be recognized by: its card number (no symbology) or
    /// the text of one of its barcodes.
    struct NumberEntry: Hashable {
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
    /// The candidate itself and items in Recently Deleted are ignored; archived
    /// items are still compared.
    public static func duplicates(of candidate: WalletItem, in existing: [WalletItem]) -> [DuplicateMatch] {
        let organization = Normalization.organization(candidate.organization)
        let candidateEntries = entries(of: candidate)
        var matches: [DuplicateMatch] = []

        for item in existing where item.id != candidate.id && item.deletedAt == nil {
            if case .boardingPass(let mine) = candidate.details, case .boardingPass(let theirs) = item.details,
               mine == theirs, !mine.passTypeIdentifier.isEmpty, !mine.serialNumber.isEmpty {
                matches.append(DuplicateMatch(itemID: item.id, reason: .sameSourceIdentifier))
                continue
            }
            guard !candidateEntries.isEmpty, Normalization.organization(item.organization) == organization else { continue }
            let itemEntries = entries(of: item)
            if candidateEntries.contains(where: { entry in itemEntries.contains(where: { entry.matches($0) }) }) {
                matches.append(DuplicateMatch(itemID: item.id, reason: .sameNumberAndOrganization))
            }
        }
        return matches
    }
}
