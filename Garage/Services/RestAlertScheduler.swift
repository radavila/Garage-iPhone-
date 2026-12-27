import Foundation
import UserNotifications

/// One local notification for the end of the current guided rest, so it still alerts when the phone is
/// locked or the app is in the background. Permission is asked the first time rest starts.
@MainActor
enum RestAlertScheduler {
    static let identifier = "sweat-buddy-guided-rest-end"
    /// Bumped on every schedule or cancel so a request still waiting on permission is not added late.
    private static var generation = 0

    static func schedule(endsAt: Date, nextMovementName: String?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        generation += 1
        let scheduled = generation
        guard endsAt.timeIntervalSinceNow > 1 else { return }

        Task {
            var status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
                status = await center.notificationSettings().authorizationStatus
            }
            guard status == .authorized || status == .provisional || status == .ephemeral else { return }
            let interval = endsAt.timeIntervalSinceNow
            guard interval > 1, scheduled == generation else { return }

            let content = UNMutableNotificationContent()
            content.title = "Rest done"
            content.body = nextMovementName.map { "Next set: \($0)" } ?? "Time for your next set."
            content.sound = .default
            let request = UNNotificationRequest(
                identifier: identifier,
                content: content,
                trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
            )
            try? await center.add(request)
        }
    }

    static func cancel() {
        generation += 1
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}
