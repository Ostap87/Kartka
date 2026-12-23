// Kartka — CWDomain. Which local reminders are handed to the system (SPEC FR-127).
//
// iOS keeps at most 64 pending local notification requests per app and gives
// no error for the rest. The app therefore schedules only the soonest ones
// and rebuilds the schedule on every launch and after every relevant change.
// This file only chooses; scheduling itself belongs to the app.

import Foundation

/// What a reminder is about. The numbers are part of the notification
/// identifier and are never renumbered.
public enum ReminderKind: Int, Sendable, CaseIterable {
    /// A card, coupon or membership expires (FR-120).
    case expiration = 1
    /// The last day to return a purchase (FR-159).
    case returnUntil = 2
    /// The last day of a warranty (FR-159).
    case warrantyUntil = 3
}

/// What one card says about its own expiration reminder (FR-120).
public enum ItemReminder: Equatable, Sendable {
    /// Follow the wallet's setting.
    case standard
    /// No reminder for this card.
    case off
    /// This many days before the date instead of the wallet's setting; 0 is
    /// the day itself. The time of day always comes from the wallet's setting.
    case daysBefore(Int)

    public static let allowedDays = 0...365

    public var isValid: Bool {
        if case .daysBefore(let days) = self { return ItemReminder.allowedDays.contains(days) }
        return true
    }
}

/// One reminder that could be scheduled.
public struct PlannedReminder: Equatable, Sendable, Identifiable {
    /// The wallet item or receipt the reminder belongs to.
    public var ownerID: UUID
    public var kind: ReminderKind
    public var fireAt: Date

    /// Stable for the same owner and kind, so a rebuilt schedule replaces the
    /// old request instead of adding a second one. Contains no user data.
    public var id: String { "\(ownerID.uuidString)/\(kind.rawValue)" }

    public init(ownerID: UUID, kind: ReminderKind, fireAt: Date) {
        self.ownerID = ownerID
        self.kind = kind
        self.fireAt = fireAt
    }
}

/// When a reminder fires relative to its date (FR-120: by default three days
/// before, at 09:00 local time).
public struct ReminderRule: Equatable, Sendable {
    public var daysBefore: Int
    public var hour: Int
    public var minute: Int

    public init(daysBefore: Int = 3, hour: Int = 9, minute: Int = 0) {
        self.daysBefore = daysBefore
        self.hour = hour
        self.minute = minute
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
            return a.id < b.id
        }
        return Array(ordered.prefix(max(0, min(limit, systemLimit))))
    }

    /// The moment a reminder for `date` fires: `rule.daysBefore` days earlier
    /// at the rule's local time, in the calendar's time zone. Nil if the
    /// calendar cannot build the date.
    public static func fireDate(for date: LocalDate, rule: ReminderRule, calendar: Calendar) -> Date? {
        var components = DateComponents()
        components.year = date.year
        components.month = date.month
        components.day = date.day
        components.hour = rule.hour
        components.minute = rule.minute
        guard let onTheDay = calendar.date(from: components) else { return nil }
        return calendar.date(byAdding: .day, value: -rule.daysBefore, to: onTheDay)
    }

    /// Every reminder the wallet could have: one per active item with an
    /// expiration date, and up to two per active receipt. Deleted and archived
    /// records have none. Pass the result to `select`.
    ///
    /// `rule` is the wallet's setting. A card may turn its reminder off or
    /// choose its own number of days (`ItemReminder`); receipts follow the rule.
    ///
    /// When the usual moment has already passed (something added two days
    /// before it expires), the reminder moves to the rule's time on the date
    /// itself, so a late addition still gets one reminder if any time is left.
    public static func candidates(items: [ItemHeader], receipts: [Receipt], rule: ReminderRule,
                                  calendar: Calendar, now: Date) -> [PlannedReminder] {
        var out: [PlannedReminder] = []
        func add(_ owner: UUID, _ kind: ReminderKind, _ date: LocalDate?, _ rule: ReminderRule) {
            guard let date, var fireAt = fireDate(for: date, rule: rule, calendar: calendar) else { return }
            if fireAt <= now, let onTheDay = fireDate(for: date, rule: ReminderRule(daysBefore: 0, hour: rule.hour, minute: rule.minute),
                                                      calendar: calendar) {
                fireAt = onTheDay
            }
            out.append(PlannedReminder(ownerID: owner, kind: kind, fireAt: fireAt))
        }
        for item in items where item.deletedAt == nil && item.archivedAt == nil {
            // Any card with an expiration date, loyalty cards included (FR-120).
            // A boarding pass has no reminder: its dates are not copied from the pass.
            guard item.kind != .boardingPass else { continue }
            // A used coupon no longer needs a reminder.
            if item.kind == .coupon && item.usedAt != nil { continue }
            let itemRule: ReminderRule
            switch item.reminder {
            case .off: continue
            case .standard: itemRule = rule
            case .daysBefore(let days):
                guard ItemReminder.allowedDays.contains(days) else { continue }
                itemRule = ReminderRule(daysBefore: days, hour: rule.hour, minute: rule.minute)
            }
            add(item.id, .expiration, item.expiresOn, itemRule)
        }
        for receipt in receipts where receipt.deletedAt == nil && receipt.archivedAt == nil {
            add(receipt.id, .returnUntil, receipt.returnUntil, rule)
            add(receipt.id, .warrantyUntil, receipt.warrantyUntil, rule)
        }
        return out
    }
}
