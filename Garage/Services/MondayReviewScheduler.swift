import Foundation
import UserNotifications

/// Optional local Monday-morning reminder. Permission is requested only after the person
/// opens a review and taps Remind me, never on first launch.
@MainActor
enum MondayReviewScheduler {
    static let identifier = "sweat-buddy-monday-review"

    static func enableIfAllowed(hasCompletedOnboarding: Bool) async -> Bool {
        guard MondayReviewService.shouldAskNotificationPermission(
            hasCompletedOnboarding: hasCompletedOnboarding,
            hasOpenedReview: MondayReviewStore.hasOpenedReview
        ) else { return false }

        let center = UNUserNotificationCenter.current()
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            MondayReviewStore.askedPermission = true
            _ = try? await center.requestAuthorization(options: [.alert, .sound])
            status = await center.notificationSettings().authorizationStatus
        }
        guard status == .authorized || status == .provisional || status == .ephemeral else {
            MondayReviewStore.reminderEnabled = false
            return false
        }
        MondayReviewStore.reminderEnabled = true
        await schedule()
        return true
    }

    static func disable() {
        MondayReviewStore.reminderEnabled = false
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }

    static func rescheduleIfEnabled() async {
        guard MondayReviewStore.reminderEnabled else { return }
        await schedule()
    }

    private static func schedule() async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        let content = UNMutableNotificationContent()
        content.title = "Monday review"
        content.body = "Last week's sessions, sets, and one adjustment for this week are ready."
        content.sound = .default
        var components = DateComponents()
        components.weekday = 2
        components.hour = 8
        components.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: true)
        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)
        try? await center.add(request)
    }
}
