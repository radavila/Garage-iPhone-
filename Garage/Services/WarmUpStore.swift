import Foundation
import SwiftData

/// Builds, checks off, and skips today's warm-up. Skip never completes or misses the workout.
enum WarmUpStore {
    @MainActor
    static func input(
        workout: Workout,
        adapted: [AdaptedSlot],
        gym: Gym?,
        context: ModelContext
    ) -> WarmUpGenerator.Input {
        let patterns = (adapted.isEmpty ? workout.orderedSlots.map(\.pattern) : adapted.map(\.pattern))
        var equipment = gym?.enabledEquipmentKeys ?? []
        equipment.subtract(workout.unavailableEquipmentKeys)
        return WarmUpGenerator.Input(
            patterns: patterns,
            equipment: equipment,
            limitations: WorkoutAdaptation.appliedLimitations(context: context)
        )
    }

    @MainActor
    @discardableResult
    static func ensure(workout: Workout, adapted: [AdaptedSlot], gym: Gym?, context: ModelContext) -> WarmUpLog? {
        guard !workout.isRestDay else { return nil }
        let next = WarmUpGenerator.reconcile(
            saved: WarmUpLog.decode(workout.warmUpJSON),
            input: input(workout: workout, adapted: adapted, gym: gym, context: context)
        )
        if workout.warmUpJSON != next.encoded() {
            workout.warmUpJSON = next.encoded()
            try? context.save()
        }
        return next
    }

    @MainActor
    static func toggle(workout: Workout, itemId: String, context: ModelContext) {
        guard !workout.isCompleted, var log = WarmUpLog.decode(workout.warmUpJSON) else { return }
        log = WarmUpGenerator.toggling(log, itemId: itemId)
        workout.warmUpJSON = log.encoded()
        try? context.save()
        PhoneWatchBridge.shared.publishTodayIfPossible()
    }

    @MainActor
    static func skip(workout: Workout, context: ModelContext) {
        guard !workout.isCompleted else { return }
        let log = WarmUpLog.decode(workout.warmUpJSON) ?? WarmUpLog(status: .skipped, items: [], estimatedSeconds: 0, fingerprint: "")
        workout.warmUpJSON = WarmUpGenerator.skipping(log).encoded()
        try? context.save()
        PhoneWatchBridge.shared.publishTodayIfPossible()
    }

    /// Copies warm-up state onto the session result. Missing warm-up records as not started.
    @MainActor
    static func stamp(result: SessionResult, workout: Workout) {
        let log = WarmUpLog.decode(workout.warmUpJSON)
        result.warmUpJSON = workout.warmUpJSON
        result.warmUpStatus = (log?.status ?? .none).rawValue
    }
}
