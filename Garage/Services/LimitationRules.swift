import Foundation

/// Full limitation rule table. A movement is blocked when any active flag blocks it.
/// Adaptation and week generation never drop a slot: if every option is blocked, the
/// current movement stays.
enum LimitationRules {
    struct Rule: Equatable {
        var flag: LimitationFlag
        /// Movements this flag trains around.
        var blocked: Set<String>
        /// Preferred replacements, tried in order, same pattern first when possible.
        var preferred: [String]
        /// Per-movement swap order. Missing keys fall through to `preferred`.
        var swaps: [String: [String]]
    }

    /// Issue examples plus the rest of the catalog. Keys match `SeedData.movements`.
    static let table: [Rule] = [
        Rule(
            flag: .knees,
            blocked: [
                "back_squat", "front_squat", "goblet_squat", "air_squat", "lunges",
                "dumbbell_thruster", "wall_ball", "box_jump",
            ],
            preferred: ["box_squat", "step_up", "glute_bridge"],
            swaps: [
                "back_squat": ["box_squat", "step_up", "glute_bridge"],
                "front_squat": ["box_squat", "step_up", "glute_bridge"],
                "goblet_squat": ["box_squat", "glute_bridge", "step_up"],
                "air_squat": ["box_squat", "glute_bridge", "step_up"],
                "lunges": ["step_up", "glute_bridge", "box_squat"],
                "dumbbell_thruster": ["glute_bridge", "box_squat", "step_up"],
                "wall_ball": ["box_squat", "glute_bridge", "step_up"],
                "box_jump": ["step_up", "glute_bridge", "box_squat"],
            ]
        ),
        Rule(
            flag: .shoulders,
            blocked: [
                "strict_press", "push_press", "dumbbell_press", "handstand_push_up",
                "dumbbell_thruster", "wall_ball", "ski",
            ],
            preferred: ["landmine_press", "floor_press", "bench_press", "push_up"],
            swaps: [
                "strict_press": ["landmine_press", "floor_press", "bench_press"],
                "push_press": ["landmine_press", "floor_press", "bench_press"],
                "dumbbell_press": ["floor_press", "landmine_press", "bench_press"],
                "handstand_push_up": ["floor_press", "push_up", "landmine_press"],
                "dumbbell_thruster": ["floor_press", "glute_bridge"],
                "wall_ball": ["floor_press", "landmine_press"],
                "ski": ["row", "bike", "run"],
            ]
        ),
        Rule(
            flag: .lowerBack,
            blocked: [
                "good_morning", "ghd_sit_up", "v_up", "ab_mat_sit_up",
                "deadlift", "romanian_deadlift", "kettlebell_swing",
            ],
            preferred: ["hip_hinge", "farmer_carry", "glute_bridge", "plank", "hollow_hold"],
            swaps: [
                "good_morning": ["hip_hinge", "glute_bridge", "farmer_carry"],
                "deadlift": ["hip_hinge", "farmer_carry", "glute_bridge"],
                "romanian_deadlift": ["hip_hinge", "farmer_carry", "glute_bridge"],
                "kettlebell_swing": ["hip_hinge", "farmer_carry", "glute_bridge"],
                "ghd_sit_up": ["plank", "hollow_hold", "glute_bridge"],
                "v_up": ["plank", "hollow_hold"],
                "ab_mat_sit_up": ["plank", "hollow_hold"],
            ]
        ),
        Rule(
            flag: .hips,
            blocked: ["lunges", "box_jump", "air_squat", "kettlebell_swing", "wall_ball"],
            preferred: ["glute_bridge", "hip_hinge", "box_squat", "step_up"],
            swaps: [
                "lunges": ["step_up", "glute_bridge", "box_squat"],
                "box_jump": ["step_up", "glute_bridge"],
                "air_squat": ["box_squat", "glute_bridge", "step_up"],
                "kettlebell_swing": ["hip_hinge", "glute_bridge", "farmer_carry"],
                "wall_ball": ["box_squat", "glute_bridge"],
            ]
        ),
        Rule(
            flag: .wristsElbows,
            blocked: [
                "push_up", "handstand_push_up", "front_squat", "ring_dip",
                "pull_up", "chin_up", "towel_pull_up", "rope_climb", "plank",
            ],
            preferred: ["floor_press", "bench_press", "landmine_press", "dumbbell_row", "band_pull_apart", "hollow_hold"],
            swaps: [
                "push_up": ["floor_press", "bench_press", "landmine_press"],
                "handstand_push_up": ["floor_press", "landmine_press", "bench_press"],
                "front_squat": ["goblet_squat", "box_squat", "back_squat"],
                "ring_dip": ["floor_press", "bench_press"],
                "pull_up": ["dumbbell_row", "band_pull_apart", "ring_row"],
                "chin_up": ["dumbbell_row", "band_pull_apart", "ring_row"],
                "towel_pull_up": ["dumbbell_row", "band_pull_apart"],
                "rope_climb": ["dumbbell_row", "band_pull_apart", "ring_row"],
                "plank": ["hollow_hold", "glute_bridge"],
            ]
        ),
        Rule(
            flag: .ankles,
            blocked: ["run", "jump_rope", "lunges", "air_squat", "box_jump", "burpee", "wall_ball"],
            preferred: ["bike", "row", "box_squat", "glute_bridge", "step_up"],
            swaps: [
                "run": ["bike", "row"],
                "jump_rope": ["bike", "row"],
                "lunges": ["step_up", "box_squat", "glute_bridge"],
                "air_squat": ["box_squat", "glute_bridge", "step_up"],
                "box_jump": ["step_up", "box_squat"],
                "burpee": ["bike", "row", "glute_bridge"],
                "wall_ball": ["box_squat", "glute_bridge"],
            ]
        ),
        Rule(
            flag: .neck,
            blocked: ["back_squat", "good_morning", "handstand_push_up", "ghd_sit_up"],
            preferred: ["goblet_squat", "box_squat", "hip_hinge", "floor_press", "plank"],
            swaps: [
                "back_squat": ["goblet_squat", "box_squat", "front_squat"],
                "good_morning": ["hip_hinge", "farmer_carry"],
                "handstand_push_up": ["floor_press", "landmine_press", "push_up"],
                "ghd_sit_up": ["plank", "hollow_hold"],
            ]
        ),
    ]

    static func rule(for flag: LimitationFlag) -> Rule? {
        table.first { $0.flag == flag }
    }

    static func blockedKeys(_ flags: Set<LimitationFlag>) -> Set<String> {
        flags.reduce(into: Set<String>()) { result, flag in
            if let rule = rule(for: flag) {
                result.formUnion(rule.blocked)
            }
        }
    }

    static func isAllowed(_ movementKey: String, flags: Set<LimitationFlag>) -> Bool {
        flags.isEmpty || !blockedKeys(flags).contains(movementKey)
    }

    /// Ordered swap candidates for a blocked movement.
    static func swapCandidates(for movementKey: String, flags: Set<LimitationFlag>) -> [String] {
        var seen = Set<String>()
        var ordered: [String] = []
        for flag in LimitationFlag.bodyAreas where flags.contains(flag) {
            guard let rule = rule(for: flag) else { continue }
            let list = rule.swaps[movementKey] ?? rule.preferred
            for key in list where !seen.contains(key) {
                seen.insert(key)
                ordered.append(key)
            }
        }
        for flag in LimitationFlag.bodyAreas where flags.contains(flag) {
            guard let rule = rule(for: flag) else { continue }
            for key in rule.preferred where !seen.contains(key) {
                seen.insert(key)
                ordered.append(key)
            }
        }
        return ordered
    }

    /// Pick a replacement that stays in the catalog. Never returns a dropped slot:
    /// if nothing allowed is found, returns `currentKey`.
    static func replacement(
        currentKey: String,
        pattern: MovementPattern,
        flags: Set<LimitationFlag>,
        inventory: Set<String>,
        movementsByKey: [String: Movement]
    ) -> String {
        guard !flags.isEmpty, !isAllowed(currentKey, flags: flags) else { return currentKey }

        let candidates = swapCandidates(for: currentKey, flags: flags)
        if let equipped = firstAllowed(candidates, flags: flags, inventory: inventory, movementsByKey: movementsByKey, requireEquipped: true) {
            return equipped
        }
        if let any = firstAllowed(candidates, flags: flags, inventory: inventory, movementsByKey: movementsByKey, requireEquipped: false) {
            return any
        }

        let samePattern = movementsByKey.values
            .filter { $0.movementPattern == pattern && $0.key != currentKey }
            .sorted { $0.sortOrder < $1.sortOrder }
            .map(\.key)
        if let equipped = firstAllowed(samePattern, flags: flags, inventory: inventory, movementsByKey: movementsByKey, requireEquipped: true) {
            return equipped
        }
        if let any = firstAllowed(samePattern, flags: flags, inventory: inventory, movementsByKey: movementsByKey, requireEquipped: false) {
            return any
        }
        return currentKey
    }

    /// Week generation: prefer allowed movements. If every catalog option is blocked, keep the original pick.
    static func preferredWeekKey(
        picked: String,
        pattern: MovementPattern,
        flags: Set<LimitationFlag>,
        inventory: Set<String>,
        movements: [Movement]
    ) -> String {
        let byKey = Dictionary(uniqueKeysWithValues: movements.map { ($0.key, $0) })
        return replacement(
            currentKey: picked,
            pattern: pattern,
            flags: flags,
            inventory: inventory,
            movementsByKey: byKey
        )
    }

    private static func firstAllowed(
        _ keys: [String],
        flags: Set<LimitationFlag>,
        inventory: Set<String>,
        movementsByKey: [String: Movement],
        requireEquipped: Bool
    ) -> String? {
        for key in keys {
            guard isAllowed(key, flags: flags), let movement = movementsByKey[key] else { continue }
            if requireEquipped, !movement.isEquipped(in: inventory) { continue }
            return key
        }
        return nil
    }
}
