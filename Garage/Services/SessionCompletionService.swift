import Foundation
import SwiftData

/// Shared completion path for phone Log UI and WatchConnectivity simple logs.
enum SessionCompletionService {
    struct SlotDraft {
        let position: Int
        /// Performed (rendered) movement.
        let movementKey: String
        let movementName: String
        let pattern: String
        let loadText: String
        let notes: String
        var plannedMovementKey: String? = nil
        var plannedPrescription: String? = nil
        var sets: [SetEntry] = []
    }

    /// Persist session start once. Phone Complete and Watch Start both call this.
    @MainActor
    static func markStarted(workout: Workout, context: ModelContext) {
        guard !workout.isCompleted, !workout.isRestDay else { return }
        guard workout.startedAt == nil else { return }
        workout.startedAt = .now
        try? context.save()
    }

    /// Writes duration fields onto the saved result. First successful write wins.
    /// Does not use `estimatedMinutes`. Leaves duration empty when start is missing.
    @MainActor
    @discardableResult
    static func recordCompletedTimeDomains(workoutId: String, context: ModelContext) -> SessionResult? {
        var workoutDescriptor = FetchDescriptor<Workout>(
            predicate: #Predicate { $0.id == workoutId }
        )
        workoutDescriptor.fetchLimit = 1
        guard let workout = try? context.fetch(workoutDescriptor).first else { return nil }

        let resultDescriptor = FetchDescriptor<SessionResult>(
            predicate: #Predicate { $0.workoutId == workoutId }
        )
        let matches = (try? context.fetch(resultDescriptor)) ?? []
        guard let result = matches.max(by: { $0.loggedAt < $1.loggedAt }) else { return nil }

        if result.endedAt != nil {
            if result.timeFit == nil {
                ScalingEvaluator.evaluate(workoutId: workoutId, context: context)
            }
            return result
        }

        let endedAt = workout.completedAt ?? result.loggedAt
        result.endedAt = endedAt
        result.startedAt = workout.startedAt
        if let startedAt = workout.startedAt {
            let seconds = max(0, Int(endedAt.timeIntervalSince(startedAt)))
            result.durationSeconds = seconds
            result.timeDomain = SessionTimeDomain.label(forDurationSeconds: seconds)
        }
        try? context.save()
        return ScalingEvaluator.evaluate(workoutId: workoutId, context: context) ?? result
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
        let savedDraft = LogDraft.decode(workout.logDraftJSON)
        workout.isCompleted = true
        workout.completedAt = .now
        workout.logDraftJSON = nil
        GuidedSessionCenter.shared.end(workoutId: workout.id)

        let activeGymId = (try? GymFactory.activeGym(context: context))?.id
        let result = SessionResult(
            workoutId: workout.id,
            score: max(score, 0),
            gymId: activeGymId
        )

        if !skipDetails {
            for draft in slotDrafts {
                let summary = SetSummaryFormatter.summary(draft.sets)
                let loadText = summary.isEmpty ? draft.loadText : summary
                let slotResult = SlotResult(
                    position: draft.position,
                    movementKey: draft.movementKey,
                    movementName: draft.movementName,
                    pattern: draft.pattern,
                    loadText: loadText.trimmingCharacters(in: .whitespacesAndNewlines),
                    notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
                    plannedMovementKey: draft.plannedMovementKey,
                    plannedPrescription: draft.plannedPrescription
                )
                slotResult.sessionResult = result
                result.slotResults.append(slotResult)
                context.insert(slotResult)

                for (index, entry) in draft.sets.filter(\.hasValue).enumerated() {
                    let set = SetResult(entry: entry, index: index)
                    context.insert(set)
                    set.slotResult = slotResult
                }
            }
        }

        WarmUpStore.stamp(result: result, workout: workout)
        ConditioningTimer.stamp(result: result, draft: savedDraft)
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
