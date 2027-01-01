import Foundation

/// Render-time substitution that preserves stimulus. Never drops a slot.
enum AdaptationEngine {
    /// Last-resort same-pattern bodyweight / monostructural keys (ordered preference).
    /// Shown even when inventory is incomplete so the slot is never omitted.
    static let patternFallbacks: [MovementPattern: [String]] = [
        .squat: ["air_squat", "lunges", "goblet_squat", "glute_bridge", "step_up"],
        .hinge: ["hip_hinge", "kettlebell_swing", "farmer_carry"],
        .press: ["push_up", "dumbbell_press", "floor_press", "landmine_press"],
        .pull: ["towel_pull_up", "ring_row", "band_pull_apart"],
        .monostructural: ["run", "burpee", "jump_rope"],
        .core: ["v_up", "hollow_hold", "plank", "ab_mat_sit_up"],
    ]

    static func render(
        slots: [WorkoutSlot],
        gym: Gym,
        movements: [Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag> = []
    ) -> [AdaptedSlot] {
        render(
            slots: slots,
            profile: gym.inventoryProfile,
            movements: movements,
            substitutions: substitutions,
            limitations: limitations
        )
    }

    static func render(
        slots: [WorkoutSlot],
        inventory: Set<String>,
        movements: [Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag> = []
    ) -> [AdaptedSlot] {
        render(
            slots: slots,
            profile: GymInventoryProfile(enabledKeys: inventory, valuesByKey: [:], unitByKey: [:]),
            movements: movements,
            substitutions: substitutions,
            limitations: limitations
        )
    }

    static func render(
        slots: [WorkoutSlot],
        profile: GymInventoryProfile,
        movements: [Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag> = []
    ) -> [AdaptedSlot] {
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        let orderedSubs = substitutions.sorted { $0.priority < $1.priority }

        return slots.sorted { $0.position < $1.position }.map { slot in
            adapt(
                slot: slot,
                profile: profile,
                movementsByKey: byKey,
                substitutions: orderedSubs,
                limitations: limitations
            )
        }
    }

    // MARK: - Private

    private static func adapt(
        slot: WorkoutSlot,
        profile: GymInventoryProfile,
        movementsByKey: [String: Movement],
        substitutions: [MovementSubstitution],
        limitations: Set<LimitationFlag>
    ) -> AdaptedSlot {
        let inventory = profile.enabledKeys
        let original = movementsByKey[slot.movementKey]
        let originalName = original?.name ?? slot.movementName
        let pattern = original?.movementPattern
            ?? MovementPattern(rawValue: slot.pattern)
            ?? .core

        let equipped: AdaptedSlot
        // 1. Keep prescribed movement when fully equipped.
        if let original, original.isEquipped(in: inventory) {
            equipped = makeSlot(
                slot: slot,
                originalKey: original.key,
                originalName: original.name,
                rendered: original,
                profile: profile
            )
        } else if let substituted = firstEquippedSubstitution(
            slot: slot,
            originalName: originalName,
            inventory: inventory,
            movementsByKey: movementsByKey,
            substitutions: substitutions,
            profile: profile
        ) {
            equipped = substituted
        } else if let equippedFallback = firstEquippedFallback(
            pattern: pattern,
            excluding: slot.movementKey,
            inventory: inventory,
            movementsByKey: movementsByKey
        ) {
            equipped = makeSlot(
                slot: slot,
                originalKey: slot.movementKey,
                originalName: originalName,
                rendered: equippedFallback,
                profile: profile
            )
        } else if let lastResort = firstFallbackMovement(
            pattern: pattern,
            excluding: slot.movementKey,
            movementsByKey: movementsByKey
        ) {
            equipped = makeSlot(
                slot: slot,
                originalKey: slot.movementKey,
                originalName: originalName,
                rendered: lastResort,
                profile: profile
            )
        } else {
            equipped = AdaptedSlot(
                position: slot.position,
                prescription: PrescriptionTuning.apply(
                    base: slot.prescription,
                    requiredEquipmentKeys: original?.requiredEquipmentKeys ?? [],
                    profile: profile
                ),
                originalMovementKey: slot.movementKey,
                originalMovementName: originalName,
                renderedMovementKey: slot.movementKey,
                renderedMovementName: originalName,
                pattern: pattern.rawValue
            )
        }

        return applyLimitations(
            equipped,
            slot: slot,
            originalName: originalName,
            pattern: pattern,
            profile: profile,
            movementsByKey: movementsByKey,
            limitations: limitations
        )
    }

    private static func firstEquippedSubstitution(
        slot: WorkoutSlot,
        originalName: String,
        inventory: Set<String>,
        movementsByKey: [String: Movement],
        substitutions: [MovementSubstitution],
        profile: GymInventoryProfile
    ) -> AdaptedSlot? {
        let candidates = substitutions.filter { $0.fromMovementKey == slot.movementKey }
        for candidate in candidates {
            guard let toMovement = movementsByKey[candidate.toMovementKey] else { continue }
            if toMovement.isEquipped(in: inventory) {
                return makeSlot(
                    slot: slot,
                    originalKey: slot.movementKey,
                    originalName: originalName,
                    rendered: toMovement,
                    profile: profile
                )
            }
        }
        return nil
    }

    /// After gym equipment adaptation, swap blocked movements. Never drops the slot.
    private static func applyLimitations(
        _ adapted: AdaptedSlot,
        slot: WorkoutSlot,
        originalName: String,
        pattern: MovementPattern,
        profile: GymInventoryProfile,
        movementsByKey: [String: Movement],
        limitations: Set<LimitationFlag>
    ) -> AdaptedSlot {
        guard !limitations.isEmpty else { return adapted }
        let nextKey = LimitationRules.replacement(
            currentKey: adapted.renderedMovementKey,
            pattern: pattern,
            flags: limitations,
            inventory: profile.enabledKeys,
            movementsByKey: movementsByKey
        )
        guard nextKey != adapted.renderedMovementKey, let rendered = movementsByKey[nextKey] else {
            return adapted
        }
        var swapped = makeSlot(
            slot: slot,
            originalKey: slot.movementKey,
            originalName: originalName,
            rendered: rendered,
            profile: profile
        )
        swapped.limitationSwap = true
        return swapped
    }

    private static func firstEquippedFallback(
        pattern: MovementPattern,
        excluding: String,
        inventory: Set<String>,
        movementsByKey: [String: Movement]
    ) -> Movement? {
        for key in patternFallbacks[pattern] ?? [] where key != excluding {
            guard let movement = movementsByKey[key] else { continue }
            if movement.isEquipped(in: inventory) { return movement }
        }
        return nil
    }

    private static func firstFallbackMovement(
        pattern: MovementPattern,
        excluding: String,
        movementsByKey: [String: Movement]
    ) -> Movement? {
        for key in patternFallbacks[pattern] ?? [] where key != excluding {
            if let movement = movementsByKey[key] { return movement }
        }
        return movementsByKey.values.first { $0.movementPattern == pattern && $0.key != excluding }
    }

    private static func makeSlot(
        slot: WorkoutSlot,
        originalKey: String,
        originalName: String,
        rendered: Movement,
        profile: GymInventoryProfile
    ) -> AdaptedSlot {
        AdaptedSlot(
            position: slot.position,
            prescription: PrescriptionTuning.apply(
                base: slot.prescription,
                movement: rendered,
                profile: profile
            ),
            originalMovementKey: originalKey,
            originalMovementName: originalName,
            renderedMovementKey: rendered.key,
            renderedMovementName: rendered.name,
            pattern: rendered.pattern
        )
    }
}
