import Foundation
import SwiftData

/// Applies a Today scaling preset on top of gym adaptation. Does not write workout slots.
enum ScalingPresetOverlay {
    /// Render today's slots for one preset, then the usual load scale.
    static func render(
        slots: [WorkoutSlot],
        profile: GymInventoryProfile,
        unavailable: [String],
        movements: [Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag>,
        preset: ScalingPreset,
        storedLoadBias: LoadBias
    ) -> [AdaptedSlot] {
        let constrained = preset.constrained(profile)
        let adapted = SessionOverlay.render(
            slots: slots,
            profile: constrained,
            unavailable: unavailable,
            movements: movements,
            substitutions: substitutions,
            limitations: limitations
        )
        let preferred = preferConstrainedMovements(
            adapted,
            slots: slots,
            profile: constrained.excluding(unavailable),
            movements: movements,
            limitations: limitations,
            preset: preset
        )
        let loadBias: LoadBias = preset == .scaled ? .lighter : storedLoadBias
        let scaled = WorkoutScaler.applyRenderScale(
            slots: preferred,
            loadBias: loadBias,
            profile: constrained.excluding(unavailable),
            movements: movements
        )
        guard preset == .scaled else { return scaled }
        return scaled.map { slot in
            var next = slot
            next.prescription = WorkoutScaler.applyFitness(slot.prescription, fitness: .starting)
            return next
        }
    }

    /// After gym adaptation, keep the preset's equipment rule when a same-pattern option exists.
    /// Limitation flags still win. Never drops a slot.
    static func preferConstrainedMovements(
        _ adapted: [AdaptedSlot],
        slots: [WorkoutSlot],
        profile: GymInventoryProfile,
        movements: [Movement],
        limitations: Set<LimitationFlag>,
        preset: ScalingPreset
    ) -> [AdaptedSlot] {
        guard preset == .dumbbellOnly || preset == .bodyweight else { return adapted }
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        let originals = Dictionary(uniqueKeysWithValues: slots.map { ($0.position, $0) })
        let inventory = profile.enabledKeys

        return adapted.map { slot in
            guard let rendered = byKey[slot.renderedMovementKey] else { return slot }
            if matchesPreset(rendered, preset: preset) { return slot }
            let pattern = rendered.movementPattern
            guard let replacement = firstMatchingMovement(
                pattern: pattern,
                inventory: inventory,
                movements: movements,
                limitations: limitations,
                preset: preset
            ) else {
                return slot
            }
            let original = originals[slot.position]
            var swapped = AdaptedSlot(
                position: slot.position,
                prescription: PrescriptionTuning.apply(
                    base: original?.prescription ?? slot.prescription,
                    movement: replacement,
                    profile: profile
                ),
                originalMovementKey: slot.originalMovementKey,
                originalMovementName: slot.originalMovementName,
                renderedMovementKey: replacement.key,
                renderedMovementName: replacement.name,
                pattern: replacement.pattern
            )
            swapped.takenEquipmentKeys = slot.takenEquipmentKeys
            swapped.limitationSwap = slot.limitationSwap
            return swapped
        }
    }

    static func usesDumbbells(_ movement: Movement) -> Bool {
        movement.requiredEquipmentKeys.contains("dumbbells")
    }

    static func isNoEquipment(_ movement: Movement) -> Bool {
        movement.requiredEquipmentKeys.allSatisfy { $0 == "floor_space" }
    }

    static func matchesPreset(_ movement: Movement, preset: ScalingPreset) -> Bool {
        switch preset {
        case .dumbbellOnly: return usesDumbbells(movement)
        case .bodyweight: return isNoEquipment(movement)
        case .rx, .scaled: return true
        }
    }

    private static func firstMatchingMovement(
        pattern: MovementPattern,
        inventory: Set<String>,
        movements: [Movement],
        limitations: Set<LimitationFlag>,
        preset: ScalingPreset
    ) -> Movement? {
        movements
            .filter {
                $0.movementPattern == pattern
                    && matchesPreset($0, preset: preset)
                    && $0.isEquipped(in: inventory)
                    && LimitationRules.isAllowed($0.key, flags: limitations)
            }
            .sorted { $0.sortOrder < $1.sortOrder }
            .first
    }
}

/// Reads and writes the last-used preset for each gym. The stored week is untouched.
enum ScalingPresetStore {
    static func preset(for gymId: String?, context: ModelContext) -> ScalingPreset {
        let settings = try? WorkoutPlanWriter.fetchSettings(context: context)
        return ScalingPresetMemory.preset(for: gymId, in: settings?.scalingPresetByGym ?? "")
    }

    static func remember(_ preset: ScalingPreset, gymId: String, context: ModelContext) throws {
        let settings = try WorkoutPlanWriter.fetchSettings(context: context)
        settings.scalingPresetByGym = ScalingPresetMemory.remembering(
            preset,
            gymId: gymId,
            in: settings.scalingPresetByGym
        )
        try context.save()
    }
}
