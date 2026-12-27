import Foundation
import SwiftData

/// Value snapshot of one logged slot, so last-time and record rules stay pure.
struct LoggedSlotSnapshot: Equatable {
    var resultId: String
    var workoutId: String
    var movementKey: String
    var loggedAt: Date
    var gymId: String?
    var sets: [SetEntry]
    var loadText: String
}

struct LastTimeHint: Equatable {
    /// `3×5 @ 185 lb`, or the person’s own text on older logs.
    var summary: String
    /// Sets for **Fill from last time** (estimated from text on older logs).
    var sets: [SetEntry]
    var isEstimated: Bool
    /// Set only when the earlier log was at a different gym than the active one.
    var gymName: String?
    var date: Date

    /// `Last time: 3×5 @ 185 lb · Home Garage · Dec 19`
    func line(locale: Locale = .current, timeZone: TimeZone = .current) -> String {
        var parts = ["Last time: \(summary)"]
        if let gymName, !gymName.isEmpty { parts.append(gymName) }
        parts.append(Self.dateText(date, locale: locale, timeZone: timeZone))
        return parts.joined(separator: " · ")
    }

    /// Short form for the Watch slot row.
    var watchLine: String { "Last: \(summary)" }

    static func dateText(_ date: Date, locale: Locale, timeZone: TimeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate("MMMd")
        return formatter.string(from: date)
    }
}

/// Most recent log of the same performed movement, at any gym.
enum LastTimeService {
    static func hint(
        movementKey: String,
        history: [LoggedSlotSnapshot],
        activeGymId: String?,
        gymNames: [String: String],
        excludingWorkoutId: String? = nil
    ) -> LastTimeHint? {
        let candidates = history
            .filter { $0.movementKey == movementKey && $0.workoutId != excludingWorkoutId }
            .sorted { $0.loggedAt > $1.loggedAt }

        for candidate in candidates {
            let effective = EffectiveSets.resolve(sets: candidate.sets, loadText: candidate.loadText)
            let text = candidate.loadText.trimmingCharacters(in: .whitespacesAndNewlines)
            let summary: String
            if effective.isEstimated {
                guard !text.isEmpty else { continue }
                summary = text
            } else {
                summary = SetSummaryFormatter.summary(effective.sets)
            }
            guard !summary.isEmpty else { continue }

            let gymName: String? = {
                guard let gymId = candidate.gymId, gymId != activeGymId else { return nil }
                return gymNames[gymId]
            }()
            return LastTimeHint(
                summary: summary,
                sets: effective.sets,
                isEstimated: effective.isEstimated,
                gymName: gymName,
                date: candidate.loggedAt
            )
        }
        return nil
    }

    @MainActor
    static func history(context: ModelContext) -> [LoggedSlotSnapshot] {
        let results = (try? context.fetch(FetchDescriptor<SessionResult>())) ?? []
        return results.flatMap { result in
            result.slotResults.map { slot in
                LoggedSlotSnapshot(
                    resultId: result.id,
                    workoutId: result.workoutId,
                    movementKey: slot.movementKey,
                    loggedAt: result.loggedAt,
                    gymId: result.gymId,
                    sets: slot.setEntries,
                    loadText: slot.loadText
                )
            }
        }
    }

    @MainActor
    static func gymNames(context: ModelContext) -> [String: String] {
        let gyms = (try? context.fetch(FetchDescriptor<Gym>())) ?? []
        return Dictionary(gyms.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
    }

    /// Hints keyed by slot position for a workout’s rendered slots.
    @MainActor
    static func hints(
        for slots: [(position: Int, movementKey: String)],
        workoutId: String,
        context: ModelContext
    ) -> [Int: LastTimeHint] {
        let history = history(context: context)
        guard !history.isEmpty else { return [:] }
        let names = gymNames(context: context)
        let activeGymId = (try? GymFactory.activeGym(context: context))?.id
        var hints: [Int: LastTimeHint] = [:]
        for slot in slots {
            hints[slot.position] = hint(
                movementKey: slot.movementKey,
                history: history,
                activeGymId: activeGymId,
                gymNames: names,
                excludingWorkoutId: workoutId
            )
        }
        return hints
    }
}
