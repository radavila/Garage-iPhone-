import Foundation
import SwiftData

/// Adapts a workout for the active (or given) gym, with the session's taken-equipment overlay and scale.
enum WorkoutAdaptation {
    static func render(
        workout: Workout,
        gym: Gym,
        movements: [Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag> = []
    ) -> [AdaptedSlot] {
        let profile = gym.inventoryProfile
        let adapted = SessionOverlay.render(
            slots: workout.orderedSlots,
            profile: profile,
            unavailable: workout.unavailableEquipmentKeys,
            movements: movements,
            substitutions: substitutions,
            limitations: limitations
        )
        return WorkoutScaler.applyRenderScale(
            slots: adapted,
            workout: workout,
            profile: profile.excluding(workout.unavailableEquipmentKeys),
            movements: movements
        )
    }

    static func render(
        workout: Workout,
        gym: Gym,
        context: ModelContext
    ) throws -> [AdaptedSlot] {
        let movements = try context.fetch(FetchDescriptor<Movement>())
        let substitutions = try context.fetch(FetchDescriptor<MovementSubstitution>())
        return render(
            workout: workout,
            gym: gym,
            movements: movements,
            substitutions: substitutions,
            limitations: appliedLimitations(context: context)
        )
    }

    /// Paid limitation flags from settings. Free installs keep an empty set so the rest of the app is unchanged.
    static func appliedLimitations(context: ModelContext) -> Set<LimitationFlag> {
        guard LimitationAccess.isEnabled else { return [] }
        let settings = try? WorkoutPlanWriter.fetchSettings(context: context)
        return settings?.limitationFlags ?? []
    }

    static func renderForActiveGym(
        workout: Workout,
        context: ModelContext
    ) throws -> [AdaptedSlot] {
        guard let gym = try GymFactory.activeGym(context: context) else {
            // No gym yet — pass through prescribed movements unadapted.
            return workout.orderedSlots.map(passthrough)
        }
        return try render(workout: workout, gym: gym, context: context)
    }

    static func passthrough(_ slot: WorkoutSlot) -> AdaptedSlot {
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
