package com.sweatbuddy.app.domain

/**
 * Maps weekdays to methodology blueprint days when the user trains fewer days than the
 * built-in seven-day week. Shared rule: iPhone `TrainingDaySchedule` uses the same tables.
 */
object TrainingDaySchedule {
    val ALLOWED_DAYS = 2..6

    /** Weekday offsets (Mon = 0) that carry a session for each days-per-week choice. */
    fun trainingOffsets(daysPerWeek: Int): List<Int> = when (clamp(daysPerWeek)) {
        2 -> listOf(0, 3)
        3 -> listOf(0, 2, 4)
        4 -> listOf(0, 1, 3, 4)
        5 -> listOf(0, 1, 3, 4, 6)
        else -> listOf(0, 1, 2, 3, 4, 6)
    }

    /** Blueprint day indices, most important first. Index 5 is each blueprint's Rest day. */
    fun priority(methodology: TrainingMethodology): List<Int> = when (methodology) {
        TrainingMethodology.STRENGTH -> listOf(0, 1, 3, 4, 2, 6)
        TrainingMethodology.HYPERTROPHY -> listOf(0, 1, 4, 2, 3, 6)
        TrainingMethodology.POWER -> listOf(0, 1, 2, 3, 4, 6)
        TrainingMethodology.GENERAL_CONDITIONING -> listOf(0, 2, 3, 1, 4, 6)
        TrainingMethodology.ENDURANCE -> listOf(0, 1, 2, 3, 6, 4)
        TrainingMethodology.HIIT_FAT_LOSS -> listOf(0, 1, 2, 3, 4, 6)
    }

    /**
     * Blueprint index to run on [offset], or null for a Rest day.
     * `daysPerWeek == 0` keeps the built-in week, so the offset maps to itself.
     */
    fun blueprintIndex(offset: Int, daysPerWeek: Int, methodology: TrainingMethodology): Int? {
        if (daysPerWeek <= 0) return offset
        val offsets = trainingOffsets(daysPerWeek)
        val slot = offsets.indexOf(offset)
        if (slot < 0) return null
        return priority(methodology).take(offsets.size).sorted()[slot]
    }

    fun clamp(daysPerWeek: Int): Int = daysPerWeek.coerceIn(ALLOWED_DAYS.first, ALLOWED_DAYS.last)
}

/** Answers from the four first-run setup steps. */
data class OnboardingChoices(
    val methodology: TrainingMethodology = TrainingMethodology.DEFAULT,
    val fitnessLevel: FitnessLevel = FitnessLevel.DEFAULT,
    val gymName: String = "",
    val template: GymTemplateKey = GymTemplateKey.FULL_GARAGE_GYM,
    /** Enabled equipment for a new gym. Starts as the template's list; the optional equipment check edits it. */
    val equipmentKeys: Set<String> = GymTemplateKey.FULL_GARAGE_GYM.equipmentKeys.toSet(),
    /** Run setup again only: reuse this gym instead of creating one. */
    val existingGymId: String? = null,
    val trainingDaysPerWeek: Int = 3,
    val timeBias: TimeBias = TimeBias.PLANNED,
    val limitationFlags: Set<LimitationFlag> = emptySet(),
) {
    fun withTemplate(template: GymTemplateKey): OnboardingChoices =
        copy(template = template, equipmentKeys = template.equipmentKeys.toSet())

    fun toggleEquipment(key: String): OnboardingChoices =
        copy(equipmentKeys = if (key in equipmentKeys) equipmentKeys - key else equipmentKeys + key)

    val resolvedGymName: String get() = gymName.trim().ifEmpty { template.label }
}

/** One plain-language line for the setup Goal step. */
val TrainingMethodology.goalSummary: String
    get() = when (this) {
        TrainingMethodology.STRENGTH -> "Get stronger on the big lifts with heavier sets and longer rest."
        TrainingMethodology.HYPERTROPHY -> "Build muscle with moderate weights and more sets."
        TrainingMethodology.POWER -> "Move fast and explosive with jumps and quick, crisp lifts."
        TrainingMethodology.GENERAL_CONDITIONING -> "A balanced mix of strength and cardio across the week."
        TrainingMethodology.ENDURANCE -> "Build your engine with longer steady cardio and light strength."
        TrainingMethodology.HIIT_FAT_LOSS -> "Short, hard intervals that keep your heart rate up."
    }

val TimeBias.sessionLengthLabel: String
    get() = when (this) {
        TimeBias.SHORTER -> "Shorter sessions"
        TimeBias.PLANNED -> "As planned"
        TimeBias.LONGER -> "Longer sessions"
    }

val TimeBias.sessionLengthDetail: String
    get() = when (this) {
        TimeBias.SHORTER -> "About 20% less time than each day’s plan."
        TimeBias.PLANNED -> "Each day’s planned time, usually 30–55 minutes."
        TimeBias.LONGER -> "About 20% more time than each day’s plan."
    }

val GymTemplateKey.setupHint: String
    get() = when (this) {
        GymTemplateKey.FULL_GARAGE_GYM -> "barbell, rack, rower, bike"
        GymTemplateKey.COMMERCIAL_GYM -> "barbell, machines, cardio"
        GymTemplateKey.FUNCTIONAL_FITNESS_BOX -> "barbell, rings, rope, GHD"
        GymTemplateKey.HOTEL_GYM -> "dumbbells, cable, treadmill"
        GymTemplateKey.BODYWEIGHT_ONLY -> "floor space and a pull-up bar"
    }
