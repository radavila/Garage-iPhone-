package com.sweatbuddy.app.domain

data class SlotSpec(
    val movementKey: String,
    val prescription: String,
    val basePrescription: String = prescription,
)

data class SessionSpec(
    val title: String,
    val estimatedMinutes: Int,
    val slots: List<SlotSpec>,
)

data class DayPlan(
    val title: String,
    val estimatedMinutes: Int,
    val slots: List<SlotSpec>,
    val blueprintMinutes: Int = estimatedMinutes,
) {
    val isRest: Boolean get() = slots.isEmpty()
}

object TodaySessionSpecs {
    fun spec(methodology: TrainingMethodology): SessionSpec = when (methodology) {
        TrainingMethodology.POWER -> SessionSpec(
            "Lower Power",
            45,
            listOf(
                SlotSpec("back_squat", "5×3 @ RPE 8"),
                SlotSpec("romanian_deadlift", "3×8"),
                SlotSpec("strict_press", "4×6"),
                SlotSpec("row", "1000 m"),
            ),
        )
        TrainingMethodology.STRENGTH -> SessionSpec(
            "Lower Strength",
            55,
            listOf(
                SlotSpec("back_squat", "5×5 @ RPE 7"),
                SlotSpec("deadlift", "3×5"),
                SlotSpec("bench_press", "4×5"),
                SlotSpec("pull_up", "4×6"),
            ),
        )
        TrainingMethodology.HYPERTROPHY -> SessionSpec(
            "Volume Lower",
            50,
            listOf(
                SlotSpec("front_squat", "4×10"),
                SlotSpec("romanian_deadlift", "3×12"),
                SlotSpec("dumbbell_press", "3×12"),
                SlotSpec("dumbbell_row", "3×12"),
                SlotSpec("plank", "3×45 s"),
            ),
        )
        TrainingMethodology.GENERAL_CONDITIONING -> SessionSpec(
            "Full Body Mix",
            40,
            listOf(
                SlotSpec("goblet_squat", "4×8"),
                SlotSpec("kettlebell_swing", "4×12"),
                SlotSpec("push_up", "3×12"),
                SlotSpec("row", "500 m"),
                SlotSpec("v_up", "3×15"),
            ),
        )
        TrainingMethodology.ENDURANCE -> SessionSpec(
            "Aerobic Focus",
            50,
            listOf(
                SlotSpec("run", "20 min easy"),
                SlotSpec("row", "1500 m"),
                SlotSpec("bike", "10 min"),
                SlotSpec("plank", "3×40 s"),
            ),
        )
        TrainingMethodology.HIIT_FAT_LOSS -> SessionSpec(
            "Density Intervals",
            35,
            listOf(
                SlotSpec("burpee", "8×30 s on / 30 s off"),
                SlotSpec("kettlebell_swing", "8×20"),
                SlotSpec("box_jump", "6×8"),
                SlotSpec("jump_rope", "5×45 s"),
            ),
        )
    }
}

object WeekTemplate {
    val days: List<SessionSpec> = listOf(
        SessionSpec(
            "Lower Power",
            45,
            listOf(SlotSpec("back_squat", "5×3 @ RPE 8"), SlotSpec("romanian_deadlift", "3×8")),
        ),
        SessionSpec(
            "Upper Push",
            40,
            listOf(
                SlotSpec("strict_press", "5×5"),
                SlotSpec("push_up", "3×15"),
                SlotSpec("ring_dip", "3×8"),
            ),
        ),
        SessionSpec(
            "Engine",
            35,
            listOf(SlotSpec("row", "2000 m"), SlotSpec("bike", "10 min"), SlotSpec("run", "1 mile")),
        ),
        SessionSpec(
            "Full Body",
            45,
            listOf(
                SlotSpec("goblet_squat", "4×8"),
                SlotSpec("dumbbell_press", "4×8"),
                SlotSpec("pull_up", "4×6"),
            ),
        ),
        SessionSpec(
            "Pull Focus",
            40,
            listOf(
                SlotSpec("pull_up", "5×5"),
                SlotSpec("barbell_row", "4×8"),
                SlotSpec("romanian_deadlift", "3×8"),
            ),
        ),
        SessionSpec("Rest", 0, emptyList()),
        SessionSpec(
            "Easy Aerobic",
            40,
            listOf(SlotSpec("run", "30 min easy"), SlotSpec("row", "1000 m")),
        ),
    )
}

private data class SlotBlueprint(
    val preferredKeys: List<String>,
    val pattern: MovementPattern,
    val prescription: String,
)

private data class DayBlueprint(
    val title: String,
    val estimatedMinutes: Int,
    val slots: List<SlotBlueprint>,
)

object WeekPlanBlueprints {
    fun plans(
        methodology: TrainingMethodology,
        inventory: Set<String>,
        profile: GymInventoryProfile,
        recentKeys: Set<String>,
        movements: List<MovementRef>,
        fitness: FitnessLevel = FitnessLevel.TRAINING,
        timeBias: TimeBias = TimeBias.PLANNED,
        limitations: Set<LimitationFlag> = emptySet(),
    ): List<DayPlan> {
        val byKey = movements.associateBy { it.key }
        return blueprints(methodology).map { day ->
            dayPlan(day, methodology, inventory, profile, recentKeys, movements, byKey, fitness, timeBias, limitations)
        }
    }

    fun dayPlan(
        methodology: TrainingMethodology,
        offset: Int,
        inventory: Set<String>,
        profile: GymInventoryProfile,
        recentKeys: Set<String>,
        movements: List<MovementRef>,
        fitness: FitnessLevel,
        timeBias: TimeBias,
        trainingDaysPerWeek: Int = 0,
        limitations: Set<LimitationFlag> = emptySet(),
    ): DayPlan {
        val day = scheduledBlueprint(offset.coerceIn(0, 6), methodology, trainingDaysPerWeek)
        return dayPlan(day, methodology, inventory, profile, recentKeys, movements, movements.associateBy { it.key }, fitness, timeBias, limitations)
    }

    /** Pure week shape for tests and parity: titles per weekday after the days-per-week rule. */
    fun scheduledDayTitles(methodology: TrainingMethodology, trainingDaysPerWeek: Int): List<String> =
        (0 until 7).map { scheduledBlueprint(it, methodology, trainingDaysPerWeek).title }

    private val restDay = DayBlueprint("Rest", 0, emptyList())

    private fun scheduledBlueprint(offset: Int, methodology: TrainingMethodology, trainingDaysPerWeek: Int): DayBlueprint {
        val index = TrainingDaySchedule.blueprintIndex(offset, trainingDaysPerWeek, methodology) ?: return restDay
        return blueprints(methodology)[index]
    }

    private fun dayPlan(
        day: DayBlueprint,
        methodology: TrainingMethodology,
        inventory: Set<String>,
        profile: GymInventoryProfile,
        recentKeys: Set<String>,
        movements: List<MovementRef>,
        byKey: Map<String, MovementRef>,
        fitness: FitnessLevel,
        timeBias: TimeBias,
        limitations: Set<LimitationFlag> = emptySet(),
    ): DayPlan {
        if (day.slots.isEmpty()) return DayPlan(day.title, 0, emptyList())
        val used = mutableSetOf<String>()
        val slots = day.slots.mapNotNull { slot ->
            val key = pickMovement(
                preferredKeys = slot.preferredKeys,
                pattern = slot.pattern,
                inventory = inventory,
                profile = profile,
                recentKeys = recentKeys,
                usedThisDay = used,
                movements = movements,
            ) ?: return@mapNotNull null
            val constrained = LimitationRules.preferredWeekKey(key, slot.pattern, limitations, inventory, movements)
            used += constrained
            val fitnessText = WorkoutScaler.applyFitness(slot.prescription, fitness)
            val stamped = PrescriptionTuning.apply(
                base = fitnessText,
                requiredEquipmentKeys = byKey[constrained]?.requiredEquipmentKeys.orEmpty(),
                profile = profile,
                fitness = fitness,
            )
            SlotSpec(constrained, WorkoutScaler.applyTimeBias(stamped, timeBias), stamped)
        }
        val baseMinutes = WorkoutScaler.scaleMinutes(day.estimatedMinutes, fitness)
        return DayPlan(day.title, WorkoutScaler.applyTimeBias(baseMinutes, timeBias), slots, day.estimatedMinutes)
    }

    private fun pickMovement(
        preferredKeys: List<String>,
        pattern: MovementPattern,
        inventory: Set<String>,
        profile: GymInventoryProfile,
        recentKeys: Set<String>,
        usedThisDay: Set<String>,
        movements: List<MovementRef>,
    ): String? {
        val catalog = movements.filter { MovementPattern.from(it.pattern) == pattern }
        fun score(movement: MovementRef): Int {
            var value = 0
            if (preferredKeys.contains(movement.key)) value += 40
            val idx = preferredKeys.indexOf(movement.key)
            if (idx >= 0) value += maxOf(0, 12 - idx)
            if (movement.isEquipped(inventory)) value += 25
            if (movement.requiredEquipmentKeys.any { profile.hasDetailedAttributes(it) }) value += 8
            if (!recentKeys.contains(movement.key)) value += 15
            if (!usedThisDay.contains(movement.key)) value += 10
            value += maxOf(0, 6 - movement.requiredEquipmentKeys.size)
            return value
        }

        val ranked = catalog.filter { !usedThisDay.contains(it.key) }.sortedByDescending { score(it) }
        ranked.firstOrNull()?.let { return it.key }
        preferredKeys.firstOrNull { key -> catalog.any { it.key == key } }?.let { return it }
        return preferredKeys.firstOrNull() ?: catalog.firstOrNull()?.key
    }

    private fun blueprints(methodology: TrainingMethodology): List<DayBlueprint> = when (methodology) {
        TrainingMethodology.STRENGTH -> listOf(
            day("Lower Strength", 55, listOf(
                slot(listOf("back_squat", "front_squat", "box_squat", "goblet_squat"), MovementPattern.SQUAT, "5×5 @ RPE 7"),
                slot(listOf("deadlift", "romanian_deadlift", "good_morning"), MovementPattern.HINGE, "3×5"),
                slot(listOf("plank", "hollow_hold", "hanging_knee_raise"), MovementPattern.CORE, "3×45 s"),
            )),
            day("Upper Strength", 50, listOf(
                slot(listOf("bench_press", "strict_press", "dumbbell_press"), MovementPattern.PRESS, "5×5"),
                slot(listOf("pull_up", "barbell_row", "chin_up", "dumbbell_row"), MovementPattern.PULL, "4×6"),
                slot(listOf("band_pull_apart", "ring_row"), MovementPattern.PULL, "3×12"),
            )),
            day("Engine Support", 35, listOf(
                slot(listOf("row", "bike", "run", "ski"), MovementPattern.MONOSTRUCTURAL, "15 min easy"),
                slot(listOf("hip_hinge", "kettlebell_swing"), MovementPattern.HINGE, "3×10"),
            )),
            day("Lower Volume", 45, listOf(
                slot(listOf("front_squat", "goblet_squat", "lunges"), MovementPattern.SQUAT, "4×8"),
                slot(listOf("romanian_deadlift", "kettlebell_swing"), MovementPattern.HINGE, "3×8"),
                slot(listOf("v_up", "ab_mat_sit_up", "plank"), MovementPattern.CORE, "3×12"),
            )),
            day("Upper Volume", 45, listOf(
                slot(listOf("dumbbell_press", "push_press", "push_up"), MovementPattern.PRESS, "4×8"),
                slot(listOf("dumbbell_row", "ring_row", "pull_up"), MovementPattern.PULL, "4×8"),
                slot(listOf("plank", "hollow_hold"), MovementPattern.CORE, "3×40 s"),
            )),
            day("Rest", 0, emptyList()),
            day("Easy Aerobic", 40, listOf(
                slot(listOf("run", "row", "bike"), MovementPattern.MONOSTRUCTURAL, "30 min easy"),
                slot(listOf("band_pull_apart", "push_up"), MovementPattern.PULL, "2×15"),
            )),
        )
        TrainingMethodology.HYPERTROPHY -> listOf(
            day("Volume Lower", 50, listOf(
                slot(listOf("front_squat", "goblet_squat", "back_squat"), MovementPattern.SQUAT, "4×10"),
                slot(listOf("romanian_deadlift", "kettlebell_swing"), MovementPattern.HINGE, "3×12"),
                slot(listOf("lunges", "air_squat"), MovementPattern.SQUAT, "3×12"),
            )),
            day("Volume Upper", 50, listOf(
                slot(listOf("dumbbell_press", "bench_press", "strict_press"), MovementPattern.PRESS, "4×10"),
                slot(listOf("dumbbell_row", "barbell_row", "ring_row"), MovementPattern.PULL, "4×10"),
                slot(listOf("push_up", "ring_dip"), MovementPattern.PRESS, "3×12"),
            )),
            day("Pull Accessories", 40, listOf(
                slot(listOf("pull_up", "chin_up", "towel_pull_up"), MovementPattern.PULL, "4×8"),
                slot(listOf("band_pull_apart", "ring_row"), MovementPattern.PULL, "3×15"),
                slot(listOf("hanging_knee_raise", "v_up"), MovementPattern.CORE, "3×12"),
            )),
            day("Push Accessories", 40, listOf(
                slot(listOf("dumbbell_press", "push_press", "push_up"), MovementPattern.PRESS, "4×10"),
                slot(listOf("dumbbell_thruster", "goblet_squat"), MovementPattern.SQUAT, "3×12"),
                slot(listOf("plank", "hollow_hold"), MovementPattern.CORE, "3×45 s"),
            )),
            day("Full Body Volume", 45, listOf(
                slot(listOf("goblet_squat", "front_squat"), MovementPattern.SQUAT, "4×8"),
                slot(listOf("kettlebell_swing", "hip_hinge"), MovementPattern.HINGE, "4×12"),
                slot(listOf("dumbbell_row", "pull_up"), MovementPattern.PULL, "3×10"),
                slot(listOf("row", "bike", "run"), MovementPattern.MONOSTRUCTURAL, "8 min"),
            )),
            day("Rest", 0, emptyList()),
            day("Easy Engine", 35, listOf(
                slot(listOf("run", "row", "bike"), MovementPattern.MONOSTRUCTURAL, "25 min easy"),
                slot(listOf("v_up", "plank"), MovementPattern.CORE, "3×12"),
            )),
        )
        TrainingMethodology.POWER -> listOf(
            day("Lower Power", 45, listOf(
                slot(listOf("back_squat", "box_squat", "front_squat"), MovementPattern.SQUAT, "5×3 @ RPE 8"),
                slot(listOf("romanian_deadlift", "deadlift"), MovementPattern.HINGE, "3×5"),
                slot(listOf("box_jump", "burpee", "jump_rope"), MovementPattern.MONOSTRUCTURAL, "4×5"),
            )),
            day("Upper Power", 40, listOf(
                slot(listOf("push_press", "strict_press", "dumbbell_press"), MovementPattern.PRESS, "5×3"),
                slot(listOf("pull_up", "barbell_row"), MovementPattern.PULL, "4×5"),
                slot(listOf("plank", "hollow_hold"), MovementPattern.CORE, "3×40 s"),
            )),
            day("Explosive Mix", 40, listOf(
                slot(listOf("box_jump", "jump_rope", "burpee"), MovementPattern.MONOSTRUCTURAL, "6×4"),
                slot(listOf("kettlebell_swing", "hip_hinge"), MovementPattern.HINGE, "5×6"),
                slot(listOf("dumbbell_thruster", "goblet_squat"), MovementPattern.SQUAT, "4×6"),
            )),
            day("Quality Strength", 45, listOf(
                slot(listOf("front_squat", "back_squat"), MovementPattern.SQUAT, "4×4"),
                slot(listOf("strict_press", "bench_press"), MovementPattern.PRESS, "4×4"),
                slot(listOf("chin_up", "pull_up"), MovementPattern.PULL, "4×5"),
            )),
            day("Engine Light", 30, listOf(
                slot(listOf("row", "bike", "run"), MovementPattern.MONOSTRUCTURAL, "12 min easy"),
                slot(listOf("band_pull_apart", "push_up"), MovementPattern.PULL, "3×12"),
            )),
            day("Rest", 0, emptyList()),
            day("Easy Aerobic", 35, listOf(
                slot(listOf("run", "row"), MovementPattern.MONOSTRUCTURAL, "25 min easy"),
                slot(listOf("v_up", "plank"), MovementPattern.CORE, "3×10"),
            )),
        )
        TrainingMethodology.GENERAL_CONDITIONING -> listOf(
            day("Full Body Mix", 40, listOf(
                slot(listOf("goblet_squat", "front_squat", "air_squat"), MovementPattern.SQUAT, "4×8"),
                slot(listOf("kettlebell_swing", "romanian_deadlift"), MovementPattern.HINGE, "4×12"),
                slot(listOf("push_up", "dumbbell_press"), MovementPattern.PRESS, "3×12"),
                slot(listOf("row", "run", "bike"), MovementPattern.MONOSTRUCTURAL, "500 m / 4 min"),
            )),
            day("Upper Push", 40, listOf(
                slot(listOf("strict_press", "dumbbell_press", "push_up"), MovementPattern.PRESS, "5×5"),
                slot(listOf("ring_dip", "push_up"), MovementPattern.PRESS, "3×8"),
                slot(listOf("pull_up", "ring_row"), MovementPattern.PULL, "3×8"),
            )),
            day("Engine", 35, listOf(
                slot(listOf("row", "bike", "ski", "run"), MovementPattern.MONOSTRUCTURAL, "2000 m / 12 min"),
                slot(listOf("run", "burpee", "jump_rope"), MovementPattern.MONOSTRUCTURAL, "1 mile / 8 min"),
            )),
            day("Full Body", 45, listOf(
                slot(listOf("goblet_squat", "back_squat"), MovementPattern.SQUAT, "4×8"),
                slot(listOf("dumbbell_press", "strict_press"), MovementPattern.PRESS, "4×8"),
                slot(listOf("pull_up", "dumbbell_row"), MovementPattern.PULL, "4×6"),
            )),
            day("Pull Focus", 40, listOf(
                slot(listOf("pull_up", "chin_up", "towel_pull_up"), MovementPattern.PULL, "5×5"),
                slot(listOf("barbell_row", "dumbbell_row", "ring_row"), MovementPattern.PULL, "4×8"),
                slot(listOf("romanian_deadlift", "kettlebell_swing"), MovementPattern.HINGE, "3×8"),
            )),
            day("Rest", 0, emptyList()),
            day("Easy Aerobic", 40, listOf(
                slot(listOf("run", "row", "bike"), MovementPattern.MONOSTRUCTURAL, "30 min easy"),
                slot(listOf("plank", "v_up"), MovementPattern.CORE, "3×12"),
            )),
        )
        TrainingMethodology.ENDURANCE -> listOf(
            day("Long Aerobic", 55, listOf(
                slot(listOf("run", "row", "bike", "ski"), MovementPattern.MONOSTRUCTURAL, "35 min easy"),
                slot(listOf("plank", "hollow_hold"), MovementPattern.CORE, "3×40 s"),
            )),
            day("Strength Support", 40, listOf(
                slot(listOf("goblet_squat", "air_squat", "lunges"), MovementPattern.SQUAT, "3×10"),
                slot(listOf("dumbbell_press", "push_up"), MovementPattern.PRESS, "3×10"),
                slot(listOf("dumbbell_row", "ring_row", "band_pull_apart"), MovementPattern.PULL, "3×10"),
            )),
            day("Threshold Mix", 45, listOf(
                slot(listOf("row", "bike", "ski"), MovementPattern.MONOSTRUCTURAL, "5×4 min hard / 2 min easy"),
                slot(listOf("run", "burpee"), MovementPattern.MONOSTRUCTURAL, "10 min easy"),
            )),
            day("Aerobic + Core", 40, listOf(
                slot(listOf("bike", "row", "run"), MovementPattern.MONOSTRUCTURAL, "25 min"),
                slot(listOf("v_up", "hanging_knee_raise", "ab_mat_sit_up"), MovementPattern.CORE, "3×15"),
            )),
            day("Easy Engine", 35, listOf(
                slot(listOf("run", "row"), MovementPattern.MONOSTRUCTURAL, "30 min easy"),
            )),
            day("Rest", 0, emptyList()),
            day("Long Easy", 50, listOf(
                slot(listOf("run", "row", "bike"), MovementPattern.MONOSTRUCTURAL, "40 min easy"),
                slot(listOf("hip_hinge", "band_pull_apart"), MovementPattern.HINGE, "2×12"),
            )),
        )
        TrainingMethodology.HIIT_FAT_LOSS -> listOf(
            day("Density Intervals", 35, listOf(
                slot(listOf("burpee", "jump_rope", "box_jump"), MovementPattern.MONOSTRUCTURAL, "8×30 s on / 30 s off"),
                slot(listOf("kettlebell_swing", "hip_hinge"), MovementPattern.HINGE, "8×20"),
                slot(listOf("box_jump", "burpee"), MovementPattern.MONOSTRUCTURAL, "6×8"),
            )),
            day("Mixed Density", 35, listOf(
                slot(listOf("dumbbell_thruster", "goblet_squat"), MovementPattern.SQUAT, "6×8"),
                slot(listOf("push_up", "dumbbell_press"), MovementPattern.PRESS, "6×10"),
                slot(listOf("jump_rope", "row", "bike"), MovementPattern.MONOSTRUCTURAL, "5×45 s"),
            )),
            day("Engine Intervals", 30, listOf(
                slot(listOf("bike", "row", "ski", "run"), MovementPattern.MONOSTRUCTURAL, "10×1 min hard / 1 min easy"),
                slot(listOf("plank", "v_up"), MovementPattern.CORE, "3×30 s"),
            )),
            day("Simple Strength", 40, listOf(
                slot(listOf("goblet_squat", "air_squat"), MovementPattern.SQUAT, "4×8"),
                slot(listOf("dumbbell_row", "ring_row"), MovementPattern.PULL, "4×8"),
                slot(listOf("push_up", "dumbbell_press"), MovementPattern.PRESS, "3×10"),
            )),
            day("Density Finisher", 30, listOf(
                slot(listOf("burpee", "jump_rope"), MovementPattern.MONOSTRUCTURAL, "5 rounds for time"),
                slot(listOf("kettlebell_swing", "hip_hinge"), MovementPattern.HINGE, "5×15"),
                slot(listOf("v_up", "ab_mat_sit_up"), MovementPattern.CORE, "5×12"),
            )),
            day("Rest", 0, emptyList()),
            day("Easy Aerobic", 30, listOf(
                slot(listOf("run", "row", "bike"), MovementPattern.MONOSTRUCTURAL, "25 min easy"),
            )),
        )
    }

    private fun day(title: String, minutes: Int, slots: List<SlotBlueprint>) =
        DayBlueprint(title, minutes, slots)

    private fun slot(keys: List<String>, pattern: MovementPattern, prescription: String) =
        SlotBlueprint(keys, pattern, prescription)
}
