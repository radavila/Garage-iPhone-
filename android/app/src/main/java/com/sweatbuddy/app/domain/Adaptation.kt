package com.sweatbuddy.app.domain

data class MovementRef(
    val key: String,
    val name: String,
    val pattern: String,
    val requiredEquipmentKeys: List<String>,
) {
    fun isEquipped(inventory: Set<String>): Boolean =
        requiredEquipmentKeys.all { inventory.contains(it) }
}

data class SlotRef(
    val position: Int,
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    val prescription: String,
)

data class SubstitutionRef(
    val fromMovementKey: String,
    val toMovementKey: String,
    val priority: Int,
)

data class GymInventoryProfile(
    val enabledKeys: Set<String>,
    val valuesByKey: Map<String, List<Double>>,
    val unitByKey: Map<String, EquipmentAttributeUnit>,
) {
    /** Same gym limited to these keys. Never adds gear the gym lacks. */
    fun keeping(keys: Set<String>): GymInventoryProfile = excluding(enabledKeys - keys)

    /** Same gym with some equipment unavailable. Only removes keys; never adds gear the gym lacks. */
    fun excluding(keys: Iterable<String>): GymInventoryProfile {
        val removed = keys.toSet()
        if (removed.isEmpty()) return this
        return GymInventoryProfile(
            enabledKeys = enabledKeys - removed,
            valuesByKey = valuesByKey.filterKeys { it !in removed },
            unitByKey = unitByKey.filterKeys { it !in removed },
        )
    }

    fun values(equipmentKey: String): List<Double> = valuesByKey[equipmentKey].orEmpty()

    fun unit(equipmentKey: String): EquipmentAttributeUnit =
        unitByKey[equipmentKey] ?: EquipmentAttributeDefaults.unit(equipmentKey)

    fun hasDetailedAttributes(equipmentKey: String): Boolean =
        values(equipmentKey).isNotEmpty()

    fun preferredValue(equipmentKey: String): Double? {
        val vals = values(equipmentKey)
        if (vals.isEmpty()) return null
        return vals[vals.size / 2]
    }

    companion object {
        val EMPTY = GymInventoryProfile(emptySet(), emptyMap(), emptyMap())
    }
}

/** Why a slot shows a different movement than planned. */
enum class AdaptationReason {
    /** The active gym does not store the planned movement's equipment. */
    GYM_LACKS_EQUIPMENT,

    /** The gym has it, but it is marked taken for this session only. */
    TAKEN_THIS_SESSION,

    /** A paid limitation flag swapped the movement. Slots are never dropped. */
    LIMITATION_FLAGS,
}

data class AdaptedSlot(
    val position: Int,
    val prescription: String,
    val originalMovementKey: String,
    val originalMovementName: String,
    val renderedMovementKey: String,
    val renderedMovementName: String,
    val pattern: String,
    /** Gym equipment marked taken this session that forced this slot's swap. Empty when not swapped by the overlay. */
    val takenEquipmentKeys: List<String> = emptyList(),
    val limitationSwap: Boolean = false,
) {
    val id: String get() = "$position-$originalMovementKey-$renderedMovementKey"
    val wasAdapted: Boolean get() = originalMovementKey != renderedMovementKey
    val reason: AdaptationReason?
        get() = when {
            takenEquipmentKeys.isNotEmpty() -> AdaptationReason.TAKEN_THIS_SESSION
            limitationSwap -> AdaptationReason.LIMITATION_FLAGS
            wasAdapted -> AdaptationReason.GYM_LACKS_EQUIPMENT
            else -> null
        }

    /** “Adapted · was Rope climb” (gym lacks it) or “Swapped · bench taken” (session overlay). */
    val adaptedLabel: String?
        get() = when (reason) {
            AdaptationReason.TAKEN_THIS_SESSION -> "Swapped · ${SessionOverlay.takenPhrase(takenEquipmentKeys)} taken"
            AdaptationReason.GYM_LACKS_EQUIPMENT, AdaptationReason.LIMITATION_FLAGS -> "Adapted · was $originalMovementName"
            null -> null
        }
}

object PrescriptionTuning {
    /**
     * Equipment keys we may stamp onto a prescription, in preference order. Plates are not here: a plate size is not a
     * barbell working load, and the gym stores no working loads to stamp instead.
     */
    val attributePreference = listOf(
        "dumbbells", "kettlebells", "medicine_ball", "wall_ball", "box",
    )

    fun apply(
        base: String,
        requiredEquipmentKeys: List<String>,
        profile: GymInventoryProfile,
        fitness: FitnessLevel = FitnessLevel.TRAINING,
    ): String {
        var trimmed = base.trim()
        if (trimmed.isEmpty()) return base

        if (EquipmentAttributeDefaults.BARBELL_KEY in requiredEquipmentKeys) {
            trimmed = removingPlateSizeStamp(trimmed, profile)
        }

        val key = attributePreference.firstOrNull {
            requiredEquipmentKeys.contains(it) && profile.hasDetailedAttributes(it)
        } ?: return trimmed

        val available = profile.values(key)
        val unit = profile.unit(key)
        val unitNeedle = " ${unit.shortLabel}"

        val parsed = parseTrailingMeasure(trimmed, unit.shortLabel)
        val nearest = parsed?.let { nearest(it, available) }
        if (parsed != null && nearest != null) {
            val stamp = "${EquipmentAttributeDefaults.formatValue(nearest)} ${unit.shortLabel}"
            if (kotlin.math.abs(nearest - parsed) < 0.01) return trimmed
            val formatted = "${EquipmentAttributeDefaults.formatValue(parsed)}$unitNeedle"
            val intForm = "${parsed.toInt()}$unitNeedle"
            val range = indexOfIgnoreCase(trimmed, formatted) ?: indexOfIgnoreCase(trimmed, intForm)
            if (range != null) {
                return trimmed.replaceRange(range, stamp)
            }
            return "$trimmed · $stamp"
        }

        val lower = trimmed.lowercase()
        if (lower.contains(" lb") || lower.contains(" kg") || lower.contains(" in") || lower.contains(" cm")) {
            return trimmed
        }

        val value = profile.preferredValue(key, fitness) ?: return trimmed
        val stamp = "${EquipmentAttributeDefaults.formatValue(value)} ${unit.shortLabel}"
        return "$trimmed · $stamp"
    }

    /** True when the movement uses gear whose weight or height can be stamped onto a prescription. */
    fun canCarryStamp(requiredEquipmentKeys: List<String>): Boolean =
        requiredEquipmentKeys.any { it in attributePreference }

    /**
     * Barbell plans written before plate stamps were dropped can end in a plate size (`5×5 @ RPE 7 · 25 lb`). A trailing
     * load lighter than the gym's lightest bar cannot be a barbell total, so it is removed. Coach loads at or above the bar
     * (`5×5 · 135 lb`) stay.
     */
    fun removingPlateSizeStamp(text: String, profile: GymInventoryProfile): String {
        val match = Regex("""\s·\s(\d+(?:\.\d+)?)\s(lb|kg)$""", RegexOption.IGNORE_CASE).find(text) ?: return text
        val value = match.groupValues[1].toDoubleOrNull() ?: return text
        val unit = WeightUnit.from(match.groupValues[2])
        val bars = PlateInventory.from(profile, unit)?.bars
            ?: listOf(EquipmentAttributeDefaults.defaultBarWeight(if (unit == WeightUnit.KG) EquipmentAttributeUnit.KG else EquipmentAttributeUnit.LB))
        val lightest = bars.minOrNull() ?: return text
        return if (value < lightest) removingStamp(text) else text
    }

    /** Drops a trailing ` · 30 lb` stamp, the form [apply] appends from gym gear. */
    fun removingStamp(text: String): String =
        text.replace(Regex("""\s·\s\d+(?:\.\d+)?\s(?:lb|kg|in|cm)$""", RegexOption.IGNORE_CASE), "")

    fun nearest(target: Double, values: List<Double>): Double? =
        values.minByOrNull { kotlin.math.abs(it - target) }

    private fun parseTrailingMeasure(text: String, unitLabel: String): Double? {
        val pattern = Regex(
            """(\d+(?:\.\d+)?)\s*${Regex.escape(unitLabel)}(?!\w)""",
            RegexOption.IGNORE_CASE,
        )
        val match = pattern.find(text) ?: return null
        return match.groupValues[1].toDoubleOrNull()
    }

    private fun indexOfIgnoreCase(text: String, needle: String): IntRange? {
        val idx = text.indexOf(needle, ignoreCase = true)
        if (idx < 0) return null
        return idx until (idx + needle.length)
    }
}

object AdaptationEngine {
    val patternFallbacks: Map<MovementPattern, List<String>> = mapOf(
        MovementPattern.SQUAT to listOf("air_squat", "lunges", "goblet_squat", "glute_bridge", "step_up"),
        MovementPattern.HINGE to listOf("hip_hinge", "kettlebell_swing", "farmer_carry"),
        MovementPattern.PRESS to listOf("push_up", "dumbbell_press", "floor_press", "landmine_press"),
        MovementPattern.PULL to listOf("towel_pull_up", "ring_row", "band_pull_apart"),
        MovementPattern.MONOSTRUCTURAL to listOf("run", "burpee", "jump_rope"),
        MovementPattern.CORE to listOf("v_up", "hollow_hold", "plank", "ab_mat_sit_up"),
    )

    fun render(
        slots: List<SlotRef>,
        profile: GymInventoryProfile,
        movements: List<MovementRef>,
        substitutions: List<SubstitutionRef>,
        limitations: Set<LimitationFlag> = emptySet(),
    ): List<AdaptedSlot> {
        val byKey = movements.associateBy { it.key }
        val orderedSubs = substitutions.sortedBy { it.priority }
        return slots.sortedBy { it.position }.map { slot ->
            adapt(slot, profile, byKey, orderedSubs, limitations)
        }
    }

    private fun adapt(
        slot: SlotRef,
        profile: GymInventoryProfile,
        movementsByKey: Map<String, MovementRef>,
        substitutions: List<SubstitutionRef>,
        limitations: Set<LimitationFlag>,
    ): AdaptedSlot {
        val inventory = profile.enabledKeys
        val original = movementsByKey[slot.movementKey]
        val originalName = original?.name ?: slot.movementName
        val pattern = original?.let { MovementPattern.from(it.pattern) }
            ?: MovementPattern.from(slot.pattern)

        val equipped = when {
            original != null && original.isEquipped(inventory) ->
                makeSlot(slot, original.key, original.name, original, profile)
            else -> {
                val substituted = substitutions
                    .filter { it.fromMovementKey == slot.movementKey }
                    .firstNotNullOfOrNull { candidate ->
                        val toMovement = movementsByKey[candidate.toMovementKey] ?: return@firstNotNullOfOrNull null
                        if (toMovement.isEquipped(inventory)) {
                            makeSlot(slot, slot.movementKey, originalName, toMovement, profile)
                        } else {
                            null
                        }
                    }
                substituted
                    ?: firstEquippedFallback(pattern, slot.movementKey, inventory, movementsByKey)?.let { fallback ->
                        makeSlot(slot, slot.movementKey, originalName, fallback, profile)
                    }
                    ?: firstFallbackMovement(pattern, slot.movementKey, movementsByKey)?.let { lastResort ->
                        makeSlot(slot, slot.movementKey, originalName, lastResort, profile)
                    }
                    ?: AdaptedSlot(
                        position = slot.position,
                        prescription = PrescriptionTuning.apply(
                            base = slot.prescription,
                            requiredEquipmentKeys = original?.requiredEquipmentKeys.orEmpty(),
                            profile = profile,
                        ),
                        originalMovementKey = slot.movementKey,
                        originalMovementName = originalName,
                        renderedMovementKey = slot.movementKey,
                        renderedMovementName = originalName,
                        pattern = pattern.key,
                    )
            }
        }
        return applyLimitations(equipped, slot, originalName, pattern, profile, movementsByKey, limitations)
    }

    private fun applyLimitations(
        adapted: AdaptedSlot,
        slot: SlotRef,
        originalName: String,
        pattern: MovementPattern,
        profile: GymInventoryProfile,
        movementsByKey: Map<String, MovementRef>,
        limitations: Set<LimitationFlag>,
    ): AdaptedSlot {
        if (limitations.isEmpty()) return adapted
        val nextKey = LimitationRules.replacement(
            currentKey = adapted.renderedMovementKey,
            pattern = pattern,
            flags = limitations,
            inventory = profile.enabledKeys,
            movementsByKey = movementsByKey,
        )
        if (nextKey == adapted.renderedMovementKey) return adapted
        val rendered = movementsByKey[nextKey] ?: return adapted
        return makeSlot(slot, slot.movementKey, originalName, rendered, profile).copy(limitationSwap = true)
    }

    private fun firstEquippedFallback(
        pattern: MovementPattern,
        excluding: String,
        inventory: Set<String>,
        movementsByKey: Map<String, MovementRef>,
    ): MovementRef? {
        for (key in patternFallbacks[pattern].orEmpty()) {
            if (key == excluding) continue
            val movement = movementsByKey[key] ?: continue
            if (movement.isEquipped(inventory)) return movement
        }
        return null
    }

    private fun firstFallbackMovement(
        pattern: MovementPattern,
        excluding: String,
        movementsByKey: Map<String, MovementRef>,
    ): MovementRef? {
        for (key in patternFallbacks[pattern].orEmpty()) {
            if (key == excluding) continue
            movementsByKey[key]?.let { return it }
        }
        return movementsByKey.values.firstOrNull {
            MovementPattern.from(it.pattern) == pattern && it.key != excluding
        }
    }

    private fun makeSlot(
        slot: SlotRef,
        originalKey: String,
        originalName: String,
        rendered: MovementRef,
        profile: GymInventoryProfile,
    ): AdaptedSlot = AdaptedSlot(
        position = slot.position,
        prescription = PrescriptionTuning.apply(
            base = slot.prescription,
            requiredEquipmentKeys = rendered.requiredEquipmentKeys,
            profile = profile,
        ),
        originalMovementKey = originalKey,
        originalMovementName = originalName,
        renderedMovementKey = rendered.key,
        renderedMovementName = rendered.name,
        pattern = rendered.pattern,
    )
}
