package com.sweatbuddy.app.domain

enum class FitnessLevel(val key: String, val label: String, val detail: String) {
    STARTING("starting", "Starting", "Lower volume and effort, shorter planned time, and lighter gym loads."),
    BUILDING("building", "Building", "A modest step up from Starting."),
    TRAINING("training", "Training", "Current planned volume, minutes, and effort."),
    ADVANCED("advanced", "Advanced", "Higher volume or effort, and heavier loads this gym actually has.");

    companion object {
        val DEFAULT = TRAINING
        fun from(raw: String?): FitnessLevel = entries.firstOrNull { it.key == raw } ?: DEFAULT
    }
}

enum class MethodologySource(val key: String) {
    SETTINGS("settings"),
    OVERRIDE("override");

    companion object {
        fun from(raw: String?): MethodologySource = entries.firstOrNull { it.key == raw } ?: SETTINGS
    }
}

enum class TimeBias(val key: String, val label: String) {
    SHORTER("shorter", "Shorter"),
    PLANNED("planned", "Planned"),
    LONGER("longer", "Longer");

    companion object {
        fun from(raw: String?): TimeBias = entries.firstOrNull { it.key == raw } ?: PLANNED
    }
}

enum class LoadBias(val key: String, val label: String) {
    LIGHTER("lighter", "Lighter"),
    PRESCRIBED("prescribed", "As prescribed"),
    HEAVIER("heavier", "Heavier");

    companion object {
        fun from(raw: String?): LoadBias = entries.firstOrNull { it.key == raw } ?: PRESCRIBED
    }
}

enum class TimeFit(val key: String, val label: String) {
    SHORTER("shorter", "Shorter than planned"),
    MATCHED("matched", "Matched planned time"),
    LONGER("longer", "Longer than planned"),
    UNKNOWN("unknown", "Not enough time data");

    companion object {
        fun from(raw: String?): TimeFit = entries.firstOrNull { it.key == raw } ?: UNKNOWN
    }
}

enum class LoadFit(val key: String, val label: String) {
    LIGHTER("lighter", "Lighter than scaled plan"),
    MATCHED("matched", "Matched scaled loads"),
    HEAVIER("heavier", "Heavier than scaled plan"),
    UNKNOWN("unknown", "Not enough load data");

    companion object {
        fun from(raw: String?): LoadFit = entries.firstOrNull { it.key == raw } ?: UNKNOWN
    }
}

object WorkoutScaler {
    fun scaleMinutes(minutes: Int, fitness: FitnessLevel): Int {
        if (minutes <= 0) return 0
        return when (fitness) {
            FitnessLevel.STARTING -> maxOf(15, kotlin.math.round(minutes * 0.8).toInt())
            FitnessLevel.BUILDING -> maxOf(20, kotlin.math.round(minutes * 0.9).toInt())
            FitnessLevel.TRAINING -> minutes
            FitnessLevel.ADVANCED -> kotlin.math.round(minutes * 1.1).toInt()
        }
    }

    fun applyTimeBias(minutes: Int, bias: TimeBias): Int {
        if (minutes <= 0) return 0
        return when (bias) {
            TimeBias.SHORTER -> maxOf(12, kotlin.math.round(minutes * 0.8).toInt())
            TimeBias.PLANNED -> minutes
            TimeBias.LONGER -> kotlin.math.round(minutes * 1.2).toInt()
        }
    }

    fun applyFitness(prescription: String, fitness: FitnessLevel): String {
        var text = scaleSets(prescription, fitness)
        text = scaleRPE(text, fitnessRPEDelta(fitness))
        text = scaleTimedWork(text, fitnessTimeFactor(fitness))
        return text
    }

    fun applyTimeBias(prescription: String, bias: TimeBias): String = when (bias) {
        TimeBias.PLANNED -> prescription
        TimeBias.SHORTER -> scaleTimedWork(prescription, 0.8)
        TimeBias.LONGER -> scaleTimedWork(prescription, 1.2)
    }

    fun applyLoadBias(
        prescription: String,
        bias: LoadBias,
        profile: GymInventoryProfile,
        requiredEquipmentKeys: List<String>,
    ): String {
        if (bias == LoadBias.PRESCRIBED) return prescription
        val delta = if (bias == LoadBias.LIGHTER) -1 else 1
        var text = scaleRPE(prescription, delta)
        text = stepInventoryLoad(text, delta, profile, requiredEquipmentKeys)
        return text
    }

    fun applyRenderScale(
        slots: List<AdaptedSlot>,
        loadBias: LoadBias,
        profile: GymInventoryProfile,
        movements: List<MovementRef>,
    ): List<AdaptedSlot> {
        if (loadBias == LoadBias.PRESCRIBED) return slots
        val byKey = movements.associateBy { it.key }
        return slots.map { slot ->
            slot.copy(
                prescription = applyLoadBias(
                    slot.prescription,
                    loadBias,
                    profile,
                    byKey[slot.renderedMovementKey]?.requiredEquipmentKeys.orEmpty(),
                ),
            )
        }
    }

    fun timeFit(plannedMinutes: Int, durationSeconds: Int?): TimeFit {
        if (durationSeconds == null || plannedMinutes <= 0) return TimeFit.UNKNOWN
        val plannedSeconds = plannedMinutes * 60.0
        val delta = kotlin.math.abs(durationSeconds - plannedSeconds) / plannedSeconds
        if (delta <= 0.20) return TimeFit.MATCHED
        return if (durationSeconds < plannedSeconds) TimeFit.SHORTER else TimeFit.LONGER
    }

    fun loadFit(ratios: List<Double>): LoadFit {
        if (ratios.isEmpty()) return LoadFit.UNKNOWN
        val average = ratios.average()
        return when {
            average < 0.95 -> LoadFit.LIGHTER
            average > 1.05 -> LoadFit.HEAVIER
            else -> LoadFit.MATCHED
        }
    }

    private fun fitnessRPEDelta(fitness: FitnessLevel) = when (fitness) {
        FitnessLevel.STARTING -> -1
        FitnessLevel.BUILDING, FitnessLevel.TRAINING -> 0
        FitnessLevel.ADVANCED -> 1
    }

    private fun fitnessTimeFactor(fitness: FitnessLevel) = when (fitness) {
        FitnessLevel.STARTING -> 0.8
        FitnessLevel.BUILDING -> 0.9
        FitnessLevel.TRAINING -> 1.0
        FitnessLevel.ADVANCED -> 1.1
    }

    private fun scaleSets(text: String, fitness: FitnessLevel): String {
        val match = Regex("""^(\d+)\s*[x×]\s*(\d+)""").find(text) ?: return text
        var sets = match.groupValues[1].toInt()
        val reps = match.groupValues[2].toInt()
        when (fitness) {
            FitnessLevel.STARTING -> if (sets >= 3) sets -= 1
            FitnessLevel.BUILDING -> if (sets >= 5) sets -= 1
            FitnessLevel.TRAINING -> Unit
            FitnessLevel.ADVANCED -> sets = minOf(sets + 1, 10)
        }
        return "${sets}×${reps}${text.substring(match.range.last + 1)}"
    }

    private fun scaleRPE(text: String, delta: Int): String {
        if (delta == 0) return text
        val match = Regex("""RPE\s*(\d+)""", RegexOption.IGNORE_CASE).find(text) ?: return text
        val value = match.groupValues[1].toInt()
        val next = (value + delta).coerceIn(5, 9)
        return text.replaceRange(match.range, "RPE $next")
    }

    private fun scaleTimedWork(text: String, factor: Double): String {
        if (kotlin.math.abs(factor - 1) < 0.001) return text
        var result = replaceTimed(text, Regex("""(\d+(?:\.\d+)?)\s*min\b""", RegexOption.IGNORE_CASE)) { value ->
            "${maxOf(1, kotlin.math.round(value * factor).toInt())} min"
        }
        result = replaceTimed(result, Regex("""(\d+(?:\.\d+)?)\s*s\b""", RegexOption.IGNORE_CASE)) { value ->
            "${maxOf(5, kotlin.math.round(value * factor).toInt())} s"
        }
        return result
    }

    private fun replaceTimed(text: String, regex: Regex, transform: (Double) -> String): String {
        val matches = regex.findAll(text).toList().reversed()
        var result = text
        for (match in matches) {
            val value = match.groupValues[1].toDouble()
            result = result.replaceRange(match.range, transform(value))
        }
        return result
    }

    private fun stepInventoryLoad(
        text: String,
        direction: Int,
        profile: GymInventoryProfile,
        requiredEquipmentKeys: List<String>,
    ): String {
        val preference = listOf("dumbbells", "kettlebells", "medicine_ball", "wall_ball", "box", "plates", "bumper_plates")
        val key = preference.firstOrNull { requiredEquipmentKeys.contains(it) && profile.hasDetailedAttributes(it) }
            ?: return text
        val available = profile.values(key)
        val unit = profile.unit(key)
        val parsed = parseMeasure(text, unit.shortLabel) ?: return text
        val current = PrescriptionTuning.nearest(parsed, available) ?: return text
        val index = available.indexOf(current)
        if (index < 0) return text
        val next = available[(index + direction).coerceIn(0, available.lastIndex)]
        if (kotlin.math.abs(next - current) < 0.01) return text
        val stamp = "${EquipmentAttributeDefaults.formatValue(next)} ${unit.shortLabel}"
        val unitNeedle = " ${unit.shortLabel}"
        val formatted = "${EquipmentAttributeDefaults.formatValue(parsed)}$unitNeedle"
        val intForm = "${parsed.toInt()}$unitNeedle"
        val range = indexOfIgnoreCase(text, formatted) ?: indexOfIgnoreCase(text, intForm)
        return if (range != null) text.replaceRange(range, stamp) else text
    }

    private fun parseMeasure(text: String, unitLabel: String): Double? {
        val pattern = Regex("""(\d+(?:\.\d+)?)\s*${Regex.escape(unitLabel)}(?!\w)""", RegexOption.IGNORE_CASE)
        return pattern.find(text)?.groupValues?.get(1)?.toDoubleOrNull()
    }

    private fun indexOfIgnoreCase(text: String, needle: String): IntRange? {
        val idx = text.indexOf(needle, ignoreCase = true)
        if (idx < 0) return null
        return idx until (idx + needle.length)
    }
}

fun GymInventoryProfile.preferredValue(equipmentKey: String, fitness: FitnessLevel): Double? {
    val vals = values(equipmentKey)
    if (vals.isEmpty()) return null
    return when (fitness) {
        FitnessLevel.STARTING -> vals[maxOf(0, vals.size / 4)]
        FitnessLevel.BUILDING -> vals[maxOf(0, vals.size / 3)]
        FitnessLevel.TRAINING -> vals[vals.size / 2]
        FitnessLevel.ADVANCED -> vals[minOf(vals.size - 1, (vals.size * 3) / 4)]
    }
}
