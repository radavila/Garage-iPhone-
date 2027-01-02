import Foundation
import UserNotifications

/// Local notification when a conditioning phase or clock ends, so a locked phone still hears the change.
@MainActor
enum ConditioningAlertScheduler {
    static let identifier = "sweat-buddy-conditioning-phase-end"
    private static var generation = 0

    static func schedule(run: ConditioningRun?) {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        generation += 1
        let scheduled = generation
        guard let run, run.isActive, let endsAt = run.phaseEndsAt else { return }
        let date = Date(timeIntervalSince1970: endsAt)
        guard date.timeIntervalSinceNow > 1 else { return }

        Task {
            var status = await center.notificationSettings().authorizationStatus
            if status == .notDetermined {
                _ = try? await center.requestAuthorization(options: [.alert, .sound])
                status = await center.notificationSettings().authorizationStatus
            }
            guard status == .authorized || status == .provisional || status == .ephemeral else { return }
            let interval = date.timeIntervalSinceNow
            guard interval > 1, scheduled == generation else { return }

            let content = UNMutableNotificationContent()
            content.title = title(for: run)
            content.body = body(for: run)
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

    private static func title(for run: ConditioningRun) -> String {
        switch (run.mode, run.phase) {
        case (_, .countdown): return "Get ready"
        case (.intervals, .work), (.stationRotation, .work): return "Work done"
        case (.intervals, .rest), (.stationRotation, .rest): return "Rest done"
        case (.asManyRounds, _): return "Clock done"
        default: return "Timer"
        }
    }

    private static func body(for run: ConditioningRun) -> String {
        if run.phase == .countdown {
            return "The clock starts now."
        }
        switch run.mode {
        case .intervals:
            return run.phase == .work
                ? "Round \(run.currentRound) work is done."
                : "Round \(min(run.currentRound + 1, run.rounds)) starts now."
        case .stationRotation:
            if run.phase == .countdown { return "The station-rotation clock starts now." }
            if run.phase == .work {
                let next = run.stationIndex + 1
                if next < ConditioningTimer.stationCount(run) {
                    return "Next: \(ConditioningTimer.stationName(run, index: next))"
                }
                return "Round \(run.currentRound) stations are done."
            }
            return "Round \(min(run.currentRound + 1, run.rounds)) starts now."
        case .asManyRounds:
            return "Enter leftover reps, then save the score."
        case .forTime:
            return run.phase == .countdown ? "The clock starts now." : "Open Sweat Buddy to finish."
        }
    }
}
