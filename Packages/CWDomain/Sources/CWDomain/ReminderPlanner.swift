// Kartka — CWDomain. Which local reminders are handed to the system (SPEC FR-127).
//
// iOS keeps at most 64 pending local notification requests per app and gives
// no error for the rest. The app therefore schedules only the soonest ones
// and rebuilds the schedule on every launch and after every relevant change.
// This file only chooses; scheduling itself belongs to the app.

import Foundation

/// One reminder that could be scheduled. `id` identifies the reminder itself
/// (an item may have several), so a rebuilt schedule can replace the old one.
public struct PlannedReminder: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var fireAt: Date

    public init(id: UUID, fireAt: Date) {
        self.id = id
        self.fireAt = fireAt
    }
}

public enum ReminderPlanner {
    /// Pending requests iOS keeps per app.
    public static let systemLimit = 64
    /// What the app uses, leaving a few places free.
    public static let defaultLimit = 60

    /// The reminders to schedule now: those still in the future, soonest
    /// first, at most `limit` (never more than the system keeps). The order
    /// is deterministic: equal times are ordered by ID.
    public static func select(_ candidates: [PlannedReminder], now: Date, limit: Int = defaultLimit) -> [PlannedReminder] {
        let future = candidates.filter { $0.fireAt > now }
        let ordered = future.sorted { a, b in
            if a.fireAt != b.fireAt { return a.fireAt < b.fireAt }
            return a.id.uuidString < b.id.uuidString
        }
        return Array(ordered.prefix(max(0, min(limit, systemLimit))))
    }
}
