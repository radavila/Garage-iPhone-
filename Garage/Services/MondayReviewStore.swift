import Foundation

/// On-device Monday review decisions and reminder preference. Nothing is sent to a server.
enum MondayReviewStore {
    static let decisionPrefix = "sweatbuddy.mondayReview.decision."
    static let openedKey = "sweatbuddy.mondayReview.opened"
    static let reminderKey = "sweatbuddy.mondayReview.reminder"
    static let askedKey = "sweatbuddy.mondayReview.askedPermission"

    static func weekKey(_ weekStart: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: weekStart)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    static func decision(for weekStart: Date, defaults: UserDefaults = .standard, calendar: Calendar = .current) -> MondayReviewDecision? {
        guard let raw = defaults.string(forKey: decisionPrefix + weekKey(weekStart, calendar: calendar)) else { return nil }
        return MondayReviewDecision(rawValue: raw)
    }

    static func save(_ decision: MondayReviewDecision, for weekStart: Date, defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        defaults.set(decision.rawValue, forKey: decisionPrefix + weekKey(weekStart, calendar: calendar))
    }

    static var hasOpenedReview: Bool {
        get { UserDefaults.standard.bool(forKey: openedKey) }
        set { UserDefaults.standard.set(newValue, forKey: openedKey) }
    }

    static var reminderEnabled: Bool {
        get { UserDefaults.standard.bool(forKey: reminderKey) }
        set { UserDefaults.standard.set(newValue, forKey: reminderKey) }
    }

    static var askedPermission: Bool {
        get { UserDefaults.standard.bool(forKey: askedKey) }
        set { UserDefaults.standard.set(newValue, forKey: askedKey) }
    }
}
