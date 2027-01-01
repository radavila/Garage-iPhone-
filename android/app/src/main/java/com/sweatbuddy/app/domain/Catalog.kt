package com.sweatbuddy.app.domain

enum class MovementPattern(val key: String) {
    SQUAT("squat"),
    HINGE("hinge"),
    PRESS("press"),
    PULL("pull"),
    MONOSTRUCTURAL("monostructural"),
    CORE("core");

    val label: String get() = key

    companion object {
        fun from(raw: String?): MovementPattern =
            entries.firstOrNull { it.key == raw } ?: CORE
    }
}

enum class TrainingMethodology(val key: String, val label: String, val designIntent: String) {
    STRENGTH(
        "strength",
        "Strength",
        "Heavy compound emphasis, lower reps, longer rest; squat/hinge/press/pull priority.",
    ),
    HYPERTROPHY(
        "hypertrophy",
        "Hypertrophy",
        "Moderate loads, higher volume, controlled tempo; accessory density.",
    ),
    POWER(
        "power",
        "Power",
        "Explosive intent, olympic-style lift patterns and jumps where equipment allows; quality over fatigue.",
    ),
    GENERAL_CONDITIONING(
        "general_conditioning",
        "General conditioning",
        "Balanced strength + monostructural + mixed sessions across the week.",
    ),
    ENDURANCE(
        "endurance",
        "Endurance",
        "Monostructural-forward (run/row/bike/swim-equivalent), aerobic sessions, lighter strength support.",
    ),
    HIIT_FAT_LOSS(
        "hiit_fat_loss",
        "HIIT · fat loss",
        "Short intervals, higher density, calorie-biased conditioning; strength kept simple and sustainable.",
    );

    companion object {
        val DEFAULT = GENERAL_CONDITIONING

        fun from(raw: String?): TrainingMethodology =
            entries.firstOrNull { it.key == raw } ?: DEFAULT
    }
}

enum class GymTemplateKey(val key: String, val label: String, val equipmentKeys: List<String>) {
    FULL_GARAGE_GYM(
        "full_garage_gym",
        "Full garage gym",
        listOf(
            "barbell", "plates", "bumper_plates", "rack", "pull_up_bar",
            "dumbbells", "kettlebells", "rower", "bike", "box", "rings",
            "bands", "jump_rope", "ab_mat", "floor_space", "bench",
        ),
    ),
    COMMERCIAL_GYM(
        "commercial_gym",
        "Commercial gym",
        listOf(
            "barbell", "plates", "rack", "pull_up_bar", "dumbbells",
            "kettlebells", "bench", "cable_machine", "leg_press",
            "treadmill", "bike", "rower", "bands", "box", "floor_space",
            "medicine_ball", "ab_mat",
        ),
    ),
    FUNCTIONAL_FITNESS_BOX(
        "functional_fitness_box",
        "Functional fitness box",
        listOf(
            "barbell", "bumper_plates", "plates", "rack", "pull_up_bar",
            "rower", "bike", "box", "wall_ball", "climbing_rope", "rings",
            "kettlebells", "dumbbells", "jump_rope", "ghd", "ab_mat",
            "floor_space", "bands",
        ),
    ),
    HOTEL_GYM(
        "hotel_gym",
        "Hotel gym",
        listOf(
            "dumbbells", "cable_machine", "treadmill", "bike",
            "pull_up_bar", "bands", "floor_space", "medicine_ball",
        ),
    ),
    BODYWEIGHT_ONLY(
        "bodyweight_only",
        "Bodyweight only",
        listOf("floor_space", "pull_up_bar"),
    );

    companion object {
        fun from(raw: String?): GymTemplateKey? = entries.firstOrNull { it.key == raw }
    }
}

enum class EquipmentAttributeKind {
    NONE,
    WEIGHT_SET,
    HEIGHT_SET;

    val editorTitle: String
        get() = when (this) {
            NONE -> "Details"
            WEIGHT_SET -> "Weights"
            HEIGHT_SET -> "Heights"
        }

    val emptyHint: String
        get() = when (this) {
            NONE -> ""
            WEIGHT_SET -> "Add the dumbbell / kettlebell / ball weights this gym has."
            HEIGHT_SET -> "Add the plyo box heights available here."
        }
}

enum class EquipmentAttributeUnit(val raw: String, val shortLabel: String) {
    LB("lb", "lb"),
    KG("kg", "kg"),
    INCH("inch", "in"),
    CM("cm", "cm");

    companion object {
        fun from(raw: String?): EquipmentAttributeUnit? = entries.firstOrNull { it.raw == raw }

        fun units(kind: EquipmentAttributeKind): List<EquipmentAttributeUnit> = when (kind) {
            EquipmentAttributeKind.NONE -> emptyList()
            EquipmentAttributeKind.WEIGHT_SET -> listOf(LB, KG)
            EquipmentAttributeKind.HEIGHT_SET -> listOf(INCH, CM)
        }
    }
}

object EquipmentAttributeDefaults {
    const val BARBELL_KEY = "barbell"

    fun kind(equipmentKey: String): EquipmentAttributeKind = when (equipmentKey) {
        "barbell", "dumbbells", "kettlebells", "medicine_ball", "wall_ball", "plates", "bumper_plates" ->
            EquipmentAttributeKind.WEIGHT_SET
        "box" -> EquipmentAttributeKind.HEIGHT_SET
        else -> EquipmentAttributeKind.NONE
    }

    fun unit(equipmentKey: String): EquipmentAttributeUnit = when (kind(equipmentKey)) {
        EquipmentAttributeKind.HEIGHT_SET -> EquipmentAttributeUnit.INCH
        EquipmentAttributeKind.WEIGHT_SET, EquipmentAttributeKind.NONE -> EquipmentAttributeUnit.LB
    }

    /** The bar plate math assumes when a gym's Bar weights list is empty. */
    fun defaultBarWeight(unit: EquipmentAttributeUnit): Double = if (unit == EquipmentAttributeUnit.KG) 20.0 else 45.0

    /** Fill typical set: one 45 lb bar, or one 20 kg bar when the gym's plates are in kg. */
    fun suggestedValues(equipmentKey: String, plateUnit: EquipmentAttributeUnit): Pair<EquipmentAttributeUnit, List<Double>> {
        if (equipmentKey != BARBELL_KEY || plateUnit != EquipmentAttributeUnit.KG) {
            return unit(equipmentKey) to suggestedValues(equipmentKey)
        }
        return EquipmentAttributeUnit.KG to listOf(defaultBarWeight(EquipmentAttributeUnit.KG))
    }

    fun editorTitle(equipmentKey: String): String =
        if (equipmentKey == BARBELL_KEY) "Bar weights" else kind(equipmentKey).editorTitle

    fun emptyHint(equipmentKey: String): String =
        if (equipmentKey == BARBELL_KEY) {
            "List the bars this gym has. Plate math uses them. Empty means one 45 lb bar (20 kg when the plates are in kg)."
        } else {
            kind(equipmentKey).emptyHint
        }

    fun suggestedValues(equipmentKey: String): List<Double> = when (equipmentKey) {
        "barbell" -> listOf(defaultBarWeight(EquipmentAttributeUnit.LB))
        "dumbbells" -> listOf(10.0, 15.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0, 50.0)
        "kettlebells" -> listOf(18.0, 26.0, 35.0, 44.0, 53.0)
        "medicine_ball", "wall_ball" -> listOf(10.0, 14.0, 20.0)
        "plates", "bumper_plates" -> listOf(2.5, 5.0, 10.0, 25.0, 35.0, 45.0)
        "box" -> listOf(20.0, 24.0, 30.0)
        else -> emptyList()
    }

    fun formatValue(value: Double): String =
        if (value % 1.0 == 0.0) value.toInt().toString() else value.toString().trimEnd('0').trimEnd('.')

    fun formatSummary(values: List<Double>, unit: EquipmentAttributeUnit): String? {
        val sorted = values.sorted()
        if (sorted.isEmpty()) return null
        if (sorted.size == 1) return "${formatValue(sorted[0])} ${unit.shortLabel}"
        if (impliesRange(sorted)) {
            return "${formatValue(sorted.first())}–${formatValue(sorted.last())} ${unit.shortLabel}"
        }
        val joined = sorted.take(6).joinToString(" / ") { formatValue(it) }
        val suffix = if (sorted.size > 6) "…" else ""
        return "$joined$suffix ${unit.shortLabel}"
    }

    private fun impliesRange(sorted: List<Double>): Boolean {
        if (sorted.size < 4) return false
        val steps = sorted.zipWithNext { a, b -> b - a }
        val first = steps.firstOrNull() ?: return false
        return steps.all { kotlin.math.abs(it - first) < 0.01 }
    }
}

data class EquipmentSeed(val key: String, val name: String, val category: String)

data class MovementSeed(
    val key: String,
    val name: String,
    val pattern: MovementPattern,
    val equipment: List<String>,
)

data class SubstitutionSeed(
    val from: String,
    val to: String,
    val priority: Int,
    val notes: String,
)

object SeedCatalog {
    val equipment: List<EquipmentSeed> = listOf(
        EquipmentSeed("barbell", "Barbell", "barbell"),
        EquipmentSeed("plates", "Plates", "barbell"),
        EquipmentSeed("bumper_plates", "Bumper plates", "barbell"),
        EquipmentSeed("rack", "Squat / power rack", "barbell"),
        EquipmentSeed("pull_up_bar", "Pull-up bar", "bodyweight"),
        EquipmentSeed("rings", "Gymnastic rings", "bodyweight"),
        EquipmentSeed("dumbbells", "Dumbbells", "free_weights"),
        EquipmentSeed("kettlebells", "Kettlebells", "free_weights"),
        EquipmentSeed("medicine_ball", "Medicine ball", "free_weights"),
        EquipmentSeed("wall_ball", "Wall ball", "free_weights"),
        EquipmentSeed("rower", "Rower", "cardio"),
        EquipmentSeed("bike", "Assault / air bike", "cardio"),
        EquipmentSeed("ski_erg", "Ski erg", "cardio"),
        EquipmentSeed("treadmill", "Treadmill", "cardio"),
        EquipmentSeed("box", "Plyo box", "accessories"),
        EquipmentSeed("bands", "Resistance bands", "accessories"),
        EquipmentSeed("climbing_rope", "Climbing rope", "accessories"),
        EquipmentSeed("ghd", "GHD", "accessories"),
        EquipmentSeed("bench", "Bench", "machines"),
        EquipmentSeed("cable_machine", "Cable machine", "machines"),
        EquipmentSeed("leg_press", "Leg press", "machines"),
        EquipmentSeed("jump_rope", "Jump rope", "accessories"),
        EquipmentSeed("ab_mat", "Ab mat", "accessories"),
        EquipmentSeed("floor_space", "Floor space", "bodyweight"),
    )

    fun equipmentName(key: String): String = equipment.firstOrNull { it.key == key }?.name ?: key

    val movements: List<MovementSeed> = listOf(
        MovementSeed("back_squat", "Back squat", MovementPattern.SQUAT, listOf("barbell", "plates", "rack")),
        MovementSeed("front_squat", "Front squat", MovementPattern.SQUAT, listOf("barbell", "plates", "rack")),
        MovementSeed("goblet_squat", "Goblet squat", MovementPattern.SQUAT, listOf("dumbbells")),
        MovementSeed("air_squat", "Air squat", MovementPattern.SQUAT, listOf("floor_space")),
        MovementSeed("box_squat", "Box squat", MovementPattern.SQUAT, listOf("barbell", "plates", "rack", "box")),
        MovementSeed("lunges", "Walking lunges", MovementPattern.SQUAT, listOf("floor_space")),
        MovementSeed("dumbbell_thruster", "Dumbbell thruster", MovementPattern.SQUAT, listOf("dumbbells")),
        MovementSeed("glute_bridge", "Glute bridge", MovementPattern.SQUAT, listOf("floor_space")),
        MovementSeed("step_up", "Step-up", MovementPattern.SQUAT, listOf("box", "floor_space")),
        MovementSeed("deadlift", "Deadlift", MovementPattern.HINGE, listOf("barbell", "plates")),
        MovementSeed("romanian_deadlift", "Romanian deadlift", MovementPattern.HINGE, listOf("barbell", "plates")),
        MovementSeed("kettlebell_swing", "Kettlebell swing", MovementPattern.HINGE, listOf("kettlebells")),
        MovementSeed("good_morning", "Good morning", MovementPattern.HINGE, listOf("barbell", "plates")),
        MovementSeed("hip_hinge", "Bodyweight hip hinge", MovementPattern.HINGE, listOf("floor_space")),
        MovementSeed("farmer_carry", "Farmer carry", MovementPattern.HINGE, listOf("dumbbells", "floor_space")),
        MovementSeed("strict_press", "Strict press", MovementPattern.PRESS, listOf("barbell", "plates")),
        MovementSeed("push_press", "Push press", MovementPattern.PRESS, listOf("barbell", "plates")),
        MovementSeed("bench_press", "Bench press", MovementPattern.PRESS, listOf("barbell", "plates", "bench")),
        MovementSeed("dumbbell_press", "Dumbbell press", MovementPattern.PRESS, listOf("dumbbells")),
        MovementSeed("push_up", "Push-up", MovementPattern.PRESS, listOf("floor_space")),
        MovementSeed("landmine_press", "Landmine press", MovementPattern.PRESS, listOf("barbell", "plates", "floor_space")),
        MovementSeed("floor_press", "Floor press", MovementPattern.PRESS, listOf("dumbbells", "floor_space")),
        MovementSeed("handstand_push_up", "Handstand push-up", MovementPattern.PRESS, listOf("floor_space")),
        MovementSeed("ring_dip", "Ring dip", MovementPattern.PRESS, listOf("rings")),
        MovementSeed("pull_up", "Pull-up", MovementPattern.PULL, listOf("pull_up_bar")),
        MovementSeed("chin_up", "Chin-up", MovementPattern.PULL, listOf("pull_up_bar")),
        MovementSeed("barbell_row", "Barbell row", MovementPattern.PULL, listOf("barbell", "plates")),
        MovementSeed("dumbbell_row", "Dumbbell row", MovementPattern.PULL, listOf("dumbbells")),
        MovementSeed("ring_row", "Ring row", MovementPattern.PULL, listOf("rings")),
        MovementSeed("rope_climb", "Rope climb", MovementPattern.PULL, listOf("climbing_rope")),
        MovementSeed("towel_pull_up", "Towel pull-up", MovementPattern.PULL, listOf("pull_up_bar")),
        MovementSeed("band_pull_apart", "Band pull-apart", MovementPattern.PULL, listOf("bands")),
        MovementSeed("row", "Row", MovementPattern.MONOSTRUCTURAL, listOf("rower")),
        MovementSeed("run", "Run", MovementPattern.MONOSTRUCTURAL, listOf("floor_space")),
        MovementSeed("bike", "Bike", MovementPattern.MONOSTRUCTURAL, listOf("bike")),
        MovementSeed("ski", "Ski erg", MovementPattern.MONOSTRUCTURAL, listOf("ski_erg")),
        MovementSeed("jump_rope", "Jump rope", MovementPattern.MONOSTRUCTURAL, listOf("jump_rope")),
        MovementSeed("burpee", "Burpee", MovementPattern.MONOSTRUCTURAL, listOf("floor_space")),
        MovementSeed("box_jump", "Box jump", MovementPattern.MONOSTRUCTURAL, listOf("box")),
        MovementSeed("wall_ball", "Wall ball", MovementPattern.MONOSTRUCTURAL, listOf("wall_ball")),
        MovementSeed("ghd_sit_up", "GHD sit-up", MovementPattern.CORE, listOf("ghd")),
        MovementSeed("v_up", "V-up", MovementPattern.CORE, listOf("floor_space")),
        MovementSeed("plank", "Plank", MovementPattern.CORE, listOf("floor_space")),
        MovementSeed("hanging_knee_raise", "Hanging knee raise", MovementPattern.CORE, listOf("pull_up_bar")),
        MovementSeed("ab_mat_sit_up", "Ab-mat sit-up", MovementPattern.CORE, listOf("ab_mat")),
        MovementSeed("hollow_hold", "Hollow hold", MovementPattern.CORE, listOf("floor_space")),
    )

    val substitutions: List<SubstitutionSeed> = listOf(
        SubstitutionSeed("row", "run", 10, "No rower → run"),
        SubstitutionSeed("rope_climb", "towel_pull_up", 10, "No rope → towel pull-up"),
        SubstitutionSeed("ghd_sit_up", "v_up", 10, "No GHD → V-up"),
        SubstitutionSeed("wall_ball", "dumbbell_thruster", 10, "No wall ball → dumbbell thruster"),
        SubstitutionSeed("row", "bike", 20, "No rower → bike"),
        SubstitutionSeed("row", "burpee", 30, "Cardio fallback"),
        SubstitutionSeed("ski", "run", 10, "No ski erg → run"),
        SubstitutionSeed("bike", "run", 10, "No bike → run"),
        SubstitutionSeed("rope_climb", "pull_up", 20, "No rope → pull-up"),
        SubstitutionSeed("rope_climb", "ring_row", 30, "Pull fallback"),
        SubstitutionSeed("ghd_sit_up", "hollow_hold", 20, "Core fallback"),
        SubstitutionSeed("ghd_sit_up", "plank", 30, "Core fallback"),
        SubstitutionSeed("wall_ball", "goblet_squat", 20, "Squat stimulus without wall ball"),
        SubstitutionSeed("wall_ball", "air_squat", 30, "Bodyweight squat fallback"),
        SubstitutionSeed("back_squat", "goblet_squat", 10, "No barbell/rack → goblet"),
        SubstitutionSeed("back_squat", "air_squat", 20, "Bodyweight squat"),
        SubstitutionSeed("front_squat", "goblet_squat", 10, "No barbell → goblet"),
        SubstitutionSeed("front_squat", "air_squat", 20, "Bodyweight squat"),
        SubstitutionSeed("deadlift", "kettlebell_swing", 10, "Hinge without barbell"),
        SubstitutionSeed("deadlift", "hip_hinge", 20, "Bodyweight hinge"),
        SubstitutionSeed("romanian_deadlift", "kettlebell_swing", 10, "Hinge without barbell"),
        SubstitutionSeed("romanian_deadlift", "hip_hinge", 20, "Bodyweight hinge"),
        SubstitutionSeed("strict_press", "dumbbell_press", 10, "No barbell → DB press"),
        SubstitutionSeed("strict_press", "push_up", 20, "Bodyweight press"),
        SubstitutionSeed("push_press", "dumbbell_press", 10, "No barbell → DB press"),
        SubstitutionSeed("push_press", "push_up", 20, "Bodyweight press"),
        SubstitutionSeed("bench_press", "dumbbell_press", 10, "No bench/barbell → DB press"),
        SubstitutionSeed("bench_press", "push_up", 20, "Bodyweight press"),
        SubstitutionSeed("pull_up", "towel_pull_up", 10, "Pull-up variation"),
        SubstitutionSeed("pull_up", "ring_row", 20, "Horizontal pull"),
        SubstitutionSeed("pull_up", "band_pull_apart", 30, "Band pull"),
        SubstitutionSeed("barbell_row", "dumbbell_row", 10, "No barbell → DB row"),
        SubstitutionSeed("barbell_row", "ring_row", 20, "Horizontal pull"),
        SubstitutionSeed("box_jump", "burpee", 10, "No box → burpee"),
        SubstitutionSeed("ring_dip", "push_up", 10, "No rings → push-up"),
        SubstitutionSeed("handstand_push_up", "push_up", 10, "Press fallback"),
        SubstitutionSeed("hanging_knee_raise", "v_up", 10, "No bar → V-up"),
        SubstitutionSeed("jump_rope", "burpee", 10, "No rope → burpee"),
        SubstitutionSeed("dumbbell_thruster", "air_squat", 20, "No DBs → air squat"),
        SubstitutionSeed("kettlebell_swing", "hip_hinge", 10, "No KB → hip hinge"),
        SubstitutionSeed("step_up", "glute_bridge", 10, "No box → glute bridge"),
        SubstitutionSeed("landmine_press", "floor_press", 10, "No barbell → floor press"),
        SubstitutionSeed("landmine_press", "push_up", 20, "Press fallback"),
        SubstitutionSeed("floor_press", "push_up", 10, "No dumbbells → push-up"),
        SubstitutionSeed("farmer_carry", "hip_hinge", 10, "No dumbbells → hip hinge"),
    )
}
