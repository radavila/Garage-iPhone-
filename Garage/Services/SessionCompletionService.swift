import Foundation
import SwiftData

/// Shared completion path for phone Log UI and WatchConnectivity simple logs.
enum SessionCompletionService {
    struct SlotDraft {
        let position: Int
        let movementKey: String
        let movementName: String
        let pattern: String
        let loadText: String
        let notes: String
    }

    @MainActor
    @discardableResult
    static func complete(
        workout: Workout,
        score: Int,
        skipDetails: Bool,
        slotDrafts: [SlotDraft] = [],
        context: ModelContext
    ) -> SessionResult {
        workout.isCompleted = true
        workout.completedAt = .now

        let activeGymId = (try? GymFactory.activeGym(context: context))?.id
        let result = SessionResult(
            workoutId: workout.id,
            score: max(score, 0),
            gymId: activeGymId
        )

        if !skipDetails {
            for draft in slotDrafts {
                let slotResult = SlotResult(
                    position: draft.position,
                    movementKey: draft.movementKey,
                    movementName: draft.movementName,
                    pattern: draft.pattern,
                    loadText: draft.loadText.trimmingCharacters(in: .whitespacesAndNewlines),
                    notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
                )
                slotResult.sessionResult = result
                result.slotResults.append(slotResult)
                context.insert(slotResult)
            }
        }

        context.insert(result)
        try? context.save()

        syncToAppleHealthIfNeeded(workout: workout, result: result, context: context)
        return result
    }

    @MainActor
    private static func syncToAppleHealthIfNeeded(
        workout: Workout,
        result: SessionResult,
        context: ModelContext
    ) {
        let settings = (try? context.fetch(FetchDescriptor<UserSettings>()))?.first
        guard settings?.appleHealthSyncEnabled == true else { return }

        let title = workout.title
        let methodology = workout.methodology
        let minutes = workout.estimatedMinutes
        let completedAt = workout.completedAt ?? .now
        let resultId = result.id
        let existingUUID = result.healthKitWorkoutUUID

        Task { @MainActor in
            let uuid = await HealthKitService.shared.saveCompletedSession(
                workoutTitle: title,
                methodology: methodology,
                estimatedMinutes: minutes,
                completedAt: completedAt,
                sessionResultId: resultId,
                existingHealthKitUUID: existingUUID
            )
            guard let uuid else { return }

            var descriptor = FetchDescriptor<SessionResult>(
                predicate: #Predicate { $0.id == resultId }
            )
            descriptor.fetchLimit = 1
            if let stored = try? context.fetch(descriptor).first {
                stored.healthKitWorkoutUUID = uuid
                try? context.save()
            }
        }
    }
}
