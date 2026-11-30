import Foundation

/// Render-time substitution that preserves stimulus. Never drops a slot.
enum AdaptationEngine {
    /// Last-resort same-pattern bodyweight / monostructural keys (ordered preference).
    /// Shown even when inventory is incomplete so the slot is never omitted.
    static let patternFallbacks: [MovementPattern: [String]] = [
        .squat: ["air_squat", "lunges", "goblet_squat"],
        .hinge: ["hip_hinge", "kettlebell_swing"],
        .press: ["push_up", "dumbbell_press"],
        .pull: ["towel_pull_up", "ring_row", "band_pull_apart"],
        .monostructural: ["run", "burpee", "jump_rope"],
        .core: ["v_up", "hollow_hold", "plank", "ab_mat_sit_up"],
    ]

    static func render(
        slots: [WorkoutSlot],
        gym: Gym,
        movements: [Movement],
        substitutions: [MovementSubstitution]
    ) -> [AdaptedSlot] {
        render(
            slots: slots,
            inventory: gym.enabledEquipmentKeys,
            movements: movements,
            substitutions: substitutions
        )
    }

    static func render(
        slots: [WorkoutSlot],
        inventory: Set<String>,
        movements: [Movement],
        substitutions: [MovementSubstitution]
    ) -> [AdaptedSlot] {
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        let orderedSubs = substitutions.sorted { $0.priority < $1.priority }

        return slots.sorted { $0.position < $1.position }.map { slot in
            adapt(
                slot: slot,
                inventory: inventory,
                movementsByKey: byKey,
                substitutions: orderedSubs
            )
        }
    }

    // MARK: - Private

    private static func adapt(
        slot: WorkoutSlot,
        inventory: Set<String>,
        movementsByKey: [String: Movement],
        substitutions: [MovementSubstitution]
    ) -> AdaptedSlot {
        let original = movementsByKey[slot.movementKey]
        let originalName = original?.name ?? slot.movementName
        let pattern = original?.movementPattern
            ?? MovementPattern(rawValue: slot.pattern)
            ?? .core

        // 1. Keep prescribed movement when fully equipped.
        if let original, original.isEquipped(in: inventory) {
            return makeSlot(
                slot: slot,
                originalKey: original.key,
                originalName: original.name,
                rendered: original
            )
        }

        // 2. Priority-ordered substitution table — first equipped candidate wins.
        let candidates = substitutions.filter { $0.fromMovementKey == slot.movementKey }
        for candidate in candidates {
            guard let toMovement = movementsByKey[candidate.toMovementKey] else { continue }
            if toMovement.isEquipped(in: inventory) {
                return makeSlot(
                    slot: slot,
                    originalKey: slot.movementKey,
                    originalName: originalName,
                    rendered: toMovement
                )
            }
        }

        // 3. Same-pattern fallbacks that the gym can support.
        if let equippedFallback = firstEquippedFallback(
            pattern: pattern,
            excluding: slot.movementKey,
            inventory: inventory,
            movementsByKey: movementsByKey
        ) {
            return makeSlot(
                slot: slot,
                originalKey: slot.movementKey,
                originalName: originalName,
                rendered: equippedFallback
            )
        }

        // 4. Absolute last resort — still show a same-pattern movement (never drop).
        if let lastResort = firstFallbackMovement(
            pattern: pattern,
            excluding: slot.movementKey,
            movementsByKey: movementsByKey
        ) {
            return makeSlot(
                slot: slot,
                originalKey: slot.movementKey,
                originalName: originalName,
                rendered: lastResort
            )
        }

        // 5. Catalog exhausted — keep original identity so UI still has a slot.
        return AdaptedSlot(
            position: slot.position,
            prescription: slot.prescription,
            originalMovementKey: slot.movementKey,
            originalMovementName: originalName,
            renderedMovementKey: slot.movementKey,
            renderedMovementName: originalName,
            pattern: pattern.rawValue
        )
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
        rendered: Movement
    ) -> AdaptedSlot {
        AdaptedSlot(
            position: slot.position,
            prescription: slot.prescription,
            originalMovementKey: originalKey,
            originalMovementName: originalName,
            renderedMovementKey: rendered.key,
            renderedMovementName: rendered.name,
            pattern: rendered.pattern
        )
    }
}
