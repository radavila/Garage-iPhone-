import Foundation
import SwiftData

/// Convenience API for Phase 4b UI — adapt a workout for the active (or given) gym.
enum WorkoutAdaptation {
    static func render(
        workout: Workout,
        gym: Gym,
        context: ModelContext
    ) throws -> [AdaptedSlot] {
        let movements = try context.fetch(FetchDescriptor<Movement>())
        let substitutions = try context.fetch(FetchDescriptor<MovementSubstitution>())
        let adapted = AdaptationEngine.render(
            slots: workout.orderedSlots,
            gym: gym,
            movements: movements,
            substitutions: substitutions
        )
        return WorkoutScaler.applyRenderScale(
            slots: adapted,
            workout: workout,
            profile: gym.inventoryProfile,
            movements: movements
        )
    }

    static func renderForActiveGym(
        workout: Workout,
        context: ModelContext
    ) throws -> [AdaptedSlot] {
        guard let gym = try GymFactory.activeGym(context: context) else {
            // No gym yet — pass through prescribed movements unadapted.
            return workout.orderedSlots.map { slot in
                AdaptedSlot(
                    position: slot.position,
                    prescription: slot.prescription,
                    originalMovementKey: slot.movementKey,
                    originalMovementName: slot.movementName,
                    renderedMovementKey: slot.movementKey,
                    renderedMovementName: slot.movementName,
                    pattern: slot.pattern
                )
            }
        }
        return try render(workout: workout, gym: gym, context: context)
    }
}
