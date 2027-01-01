package com.sweatbuddy.app.domain

/** Body areas the user asks Sweat Buddy to train around. Non-medical: no diagnosis. */
enum class LimitationFlag(val key: String, val label: String) {
    KNEES("knees", "Knees"),
    SHOULDERS("shoulders", "Shoulders"),
    LOWER_BACK("lower_back", "Lower back"),
    HIPS("hips", "Hips"),
    WRISTS_ELBOWS("wrists_elbows", "Wrists/elbows"),
    ANKLES("ankles", "Ankles"),
    NECK("neck", "Neck"),
    NONE("none", "None");

    companion object {
        const val PROMPT = "Anything we should train around?"
        const val PROMPT_DETAIL =
            "Pick any that apply. This is your choice, not a diagnosis. Sweat Buddy only swaps movements and never drops a slot."

        val bodyAreas: List<LimitationFlag> = entries.filter { it != NONE }

        fun from(key: String): LimitationFlag? = entries.firstOrNull { it.key == key }

        fun parse(stored: String): Set<LimitationFlag> {
            val flags = stored.split(',')
                .map { it.trim() }
                .filter { it.isNotEmpty() }
                .mapNotNull(::from)
                .toMutableSet()
            flags.remove(NONE)
            return flags
        }

        fun store(flags: Set<LimitationFlag>): String =
            bodyAreas.filter { it in flags }.joinToString(",") { it.key }

        fun toggling(flag: LimitationFlag, current: Set<LimitationFlag>): Set<LimitationFlag> {
            if (flag == NONE) return emptySet()
            val next = current.toMutableSet()
            next.remove(NONE)
            if (!next.add(flag)) next.remove(flag)
            return next
        }

        fun isSelected(flag: LimitationFlag, current: Set<LimitationFlag>): Boolean =
            if (flag == NONE) current.isEmpty() else flag in current
    }
}

/** Same rule table as iPhone `LimitationRules`. Slots are never dropped. */
object LimitationRules {
    data class Rule(
        val flag: LimitationFlag,
        val blocked: Set<String>,
        val preferred: List<String>,
        val swaps: Map<String, List<String>>,
    )

    val table: List<Rule> = listOf(
        Rule(
            LimitationFlag.KNEES,
            setOf(
                "back_squat", "front_squat", "goblet_squat", "air_squat", "lunges",
                "dumbbell_thruster", "wall_ball", "box_jump",
            ),
            listOf("box_squat", "step_up", "glute_bridge"),
            mapOf(
                "back_squat" to listOf("box_squat", "step_up", "glute_bridge"),
                "front_squat" to listOf("box_squat", "step_up", "glute_bridge"),
                "goblet_squat" to listOf("box_squat", "glute_bridge", "step_up"),
                "air_squat" to listOf("box_squat", "glute_bridge", "step_up"),
                "lunges" to listOf("step_up", "glute_bridge", "box_squat"),
                "dumbbell_thruster" to listOf("glute_bridge", "box_squat", "step_up"),
                "wall_ball" to listOf("box_squat", "glute_bridge", "step_up"),
                "box_jump" to listOf("step_up", "glute_bridge", "box_squat"),
            ),
        ),
        Rule(
            LimitationFlag.SHOULDERS,
            setOf(
                "strict_press", "push_press", "dumbbell_press", "handstand_push_up",
                "dumbbell_thruster", "wall_ball", "ski",
            ),
            listOf("landmine_press", "floor_press", "bench_press", "push_up"),
            mapOf(
                "strict_press" to listOf("landmine_press", "floor_press", "bench_press"),
                "push_press" to listOf("landmine_press", "floor_press", "bench_press"),
                "dumbbell_press" to listOf("floor_press", "landmine_press", "bench_press"),
                "handstand_push_up" to listOf("floor_press", "push_up", "landmine_press"),
                "dumbbell_thruster" to listOf("floor_press", "glute_bridge"),
                "wall_ball" to listOf("floor_press", "landmine_press"),
                "ski" to listOf("row", "bike", "run"),
            ),
        ),
        Rule(
            LimitationFlag.LOWER_BACK,
            setOf(
                "good_morning", "ghd_sit_up", "v_up", "ab_mat_sit_up",
                "deadlift", "romanian_deadlift", "kettlebell_swing",
            ),
            listOf("hip_hinge", "farmer_carry", "glute_bridge", "plank", "hollow_hold"),
            mapOf(
                "good_morning" to listOf("hip_hinge", "glute_bridge", "farmer_carry"),
                "deadlift" to listOf("hip_hinge", "farmer_carry", "glute_bridge"),
                "romanian_deadlift" to listOf("hip_hinge", "farmer_carry", "glute_bridge"),
                "kettlebell_swing" to listOf("hip_hinge", "farmer_carry", "glute_bridge"),
                "ghd_sit_up" to listOf("plank", "hollow_hold", "glute_bridge"),
                "v_up" to listOf("plank", "hollow_hold"),
                "ab_mat_sit_up" to listOf("plank", "hollow_hold"),
            ),
        ),
        Rule(
            LimitationFlag.HIPS,
            setOf("lunges", "box_jump", "air_squat", "kettlebell_swing", "wall_ball"),
            listOf("glute_bridge", "hip_hinge", "box_squat", "step_up"),
            mapOf(
                "lunges" to listOf("step_up", "glute_bridge", "box_squat"),
                "box_jump" to listOf("step_up", "glute_bridge"),
                "air_squat" to listOf("box_squat", "glute_bridge", "step_up"),
                "kettlebell_swing" to listOf("hip_hinge", "glute_bridge", "farmer_carry"),
                "wall_ball" to listOf("box_squat", "glute_bridge"),
            ),
        ),
        Rule(
            LimitationFlag.WRISTS_ELBOWS,
            setOf(
                "push_up", "handstand_push_up", "front_squat", "ring_dip",
                "pull_up", "chin_up", "towel_pull_up", "rope_climb", "plank",
            ),
            listOf("floor_press", "bench_press", "landmine_press", "dumbbell_row", "band_pull_apart", "hollow_hold"),
            mapOf(
                "push_up" to listOf("floor_press", "bench_press", "landmine_press"),
                "handstand_push_up" to listOf("floor_press", "landmine_press", "bench_press"),
                "front_squat" to listOf("goblet_squat", "box_squat", "back_squat"),
                "ring_dip" to listOf("floor_press", "bench_press"),
                "pull_up" to listOf("dumbbell_row", "band_pull_apart", "ring_row"),
                "chin_up" to listOf("dumbbell_row", "band_pull_apart", "ring_row"),
                "towel_pull_up" to listOf("dumbbell_row", "band_pull_apart"),
                "rope_climb" to listOf("dumbbell_row", "band_pull_apart", "ring_row"),
                "plank" to listOf("hollow_hold", "glute_bridge"),
            ),
        ),
        Rule(
            LimitationFlag.ANKLES,
            setOf("run", "jump_rope", "lunges", "air_squat", "box_jump", "burpee", "wall_ball"),
            listOf("bike", "row", "box_squat", "glute_bridge", "step_up"),
            mapOf(
                "run" to listOf("bike", "row"),
                "jump_rope" to listOf("bike", "row"),
                "lunges" to listOf("step_up", "box_squat", "glute_bridge"),
                "air_squat" to listOf("box_squat", "glute_bridge", "step_up"),
                "box_jump" to listOf("step_up", "box_squat"),
                "burpee" to listOf("bike", "row", "glute_bridge"),
                "wall_ball" to listOf("box_squat", "glute_bridge"),
            ),
        ),
        Rule(
            LimitationFlag.NECK,
            setOf("back_squat", "good_morning", "handstand_push_up", "ghd_sit_up"),
            listOf("goblet_squat", "box_squat", "hip_hinge", "floor_press", "plank"),
            mapOf(
                "back_squat" to listOf("goblet_squat", "box_squat", "front_squat"),
                "good_morning" to listOf("hip_hinge", "farmer_carry"),
                "handstand_push_up" to listOf("floor_press", "landmine_press", "push_up"),
                "ghd_sit_up" to listOf("plank", "hollow_hold"),
            ),
        ),
    )

    fun rule(flag: LimitationFlag): Rule? = table.firstOrNull { it.flag == flag }

    fun blockedKeys(flags: Set<LimitationFlag>): Set<String> =
        flags.fold(emptySet()) { acc, flag -> acc + (rule(flag)?.blocked ?: emptySet()) }

    fun isAllowed(movementKey: String, flags: Set<LimitationFlag>): Boolean =
        flags.isEmpty() || movementKey !in blockedKeys(flags)

    fun swapCandidates(movementKey: String, flags: Set<LimitationFlag>): List<String> {
        val ordered = mutableListOf<String>()
        val seen = mutableSetOf<String>()
        LimitationFlag.bodyAreas.filter { it in flags }.forEach { flag ->
            val rule = rule(flag) ?: return@forEach
            val list = rule.swaps[movementKey] ?: rule.preferred
            list.forEach { key -> if (seen.add(key)) ordered += key }
        }
        LimitationFlag.bodyAreas.filter { it in flags }.forEach { flag ->
            val rule = rule(flag) ?: return@forEach
            rule.preferred.forEach { key -> if (seen.add(key)) ordered += key }
        }
        return ordered
    }

    fun replacement(
        currentKey: String,
        pattern: MovementPattern,
        flags: Set<LimitationFlag>,
        inventory: Set<String>,
        movementsByKey: Map<String, MovementRef>,
    ): String {
        if (flags.isEmpty() || isAllowed(currentKey, flags)) return currentKey
        val candidates = swapCandidates(currentKey, flags)
        firstAllowed(candidates, flags, inventory, movementsByKey, requireEquipped = true)?.let { return it }
        firstAllowed(candidates, flags, inventory, movementsByKey, requireEquipped = false)?.let { return it }
        val samePattern = movementsByKey.values
            .filter { MovementPattern.from(it.pattern) == pattern && it.key != currentKey }
            .map { it.key }
        firstAllowed(samePattern, flags, inventory, movementsByKey, requireEquipped = true)?.let { return it }
        firstAllowed(samePattern, flags, inventory, movementsByKey, requireEquipped = false)?.let { return it }
        return currentKey
    }

    fun preferredWeekKey(
        picked: String,
        pattern: MovementPattern,
        flags: Set<LimitationFlag>,
        inventory: Set<String>,
        movements: List<MovementRef>,
    ): String = replacement(picked, pattern, flags, inventory, movements.associateBy { it.key })

    private fun firstAllowed(
        keys: List<String>,
        flags: Set<LimitationFlag>,
        inventory: Set<String>,
        movementsByKey: Map<String, MovementRef>,
        requireEquipped: Boolean,
    ): String? {
        for (key in keys) {
            if (!isAllowed(key, flags)) continue
            val movement = movementsByKey[key] ?: continue
            if (requireEquipped && !movement.isEquipped(inventory)) continue
            return key
        }
        return null
    }
}
