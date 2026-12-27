import Foundation
import SwiftData

/// Writes the session-only taken-equipment overlay onto a workout. The gym is never changed.
enum BusyGymService {
    static func canEdit(_ workout: Workout) -> Bool {
        !workout.isCompleted && !workout.isRestDay
    }

    @MainActor
    static func setUnavailable(
        _ keys: some Sequence<String>,
        on workout: Workout,
        gym: Gym,
        context: ModelContext
    ) throws {
        guard canEdit(workout) else { return }
        let normalized = SessionOverlay.normalized(keys, gymKeys: gym.enabledEquipmentKeys)
        guard normalized != workout.unavailableEquipmentKeys else { return }
        workout.unavailableEquipmentKeys = normalized
        try context.save()
        LogDraftBuilder.reconcileSavedDraft(workout: workout, context: context)
    }

    /// Marks or frees only the listed keys and keeps the rest of the overlay as it is.
    @MainActor
    static func update(
        keys: [String],
        taken: Set<String>,
        on workout: Workout,
        gym: Gym,
        context: ModelContext
    ) throws {
        var next = Set(workout.unavailableEquipmentKeys)
        for key in keys {
            if taken.contains(key) {
                next.insert(key)
            } else {
                next.remove(key)
            }
        }
        try setUnavailable(next, on: workout, gym: gym, context: context)
    }
}
