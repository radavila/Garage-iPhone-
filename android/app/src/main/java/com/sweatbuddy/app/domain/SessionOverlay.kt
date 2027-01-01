package com.sweatbuddy.app.domain

/**
 * Session-only “Equipment taken” / “Busy gym” overlay. Re-runs [AdaptationEngine] with the gym's
 * inventory minus the taken keys. Never writes to the gym and never drops a slot.
 */
object SessionOverlay {
    /** Busy gym preset: keep only these (when the gym has them) and mark the rest of the gym taken. */
    val quietCornerKeeps: Set<String> = setOf("floor_space", "dumbbells", "kettlebells", "bands", "ab_mat")

    /** Busy gym preset: cardio machines taken. */
    val cardioKeys: Set<String> = setOf("rower", "bike", "ski_erg")

    /** Floor space is the last-resort surface for every pattern, so it is never offered as taken. */
    val neverTakenKeys: Set<String> = setOf("floor_space")

    enum class Preset(val label: String, val detail: String) {
        QUIET_CORNER("Quiet corner", "Keep only floor space, dumbbells, kettlebells, bands, and mats this gym has."),
        CARDIO_TAKEN("Cardio taken", "Rower, bike, and ski erg are taken."),
        RESET("Reset", "Everything in this gym is free again."),
    }

    /** Gym equipment that can be marked taken, sorted by key. */
    fun takeableKeys(gymKeys: Set<String>): List<String> = (gymKeys - neverTakenKeys).sorted()

    /** Taken keys for a preset, limited to what this gym stores. */
    fun keys(preset: Preset, gymKeys: Set<String>): List<String> = when (preset) {
        Preset.QUIET_CORNER -> normalized(gymKeys - quietCornerKeeps, gymKeys)
        Preset.CARDIO_TAKEN -> normalized(cardioKeys, gymKeys)
        Preset.RESET -> emptyList()
    }

    /** Unique, sorted keys that the gym stores and that may be taken. */
    fun normalized(keys: Iterable<String>, gymKeys: Set<String>): List<String> =
        (keys.toSet() intersect gymKeys).minus(neverTakenKeys).sorted()

    /** Adapts slots for the gym with the overlay applied, and marks slots the overlay swapped. */
    fun render(
        slots: List<SlotRef>,
        profile: GymInventoryProfile,
        unavailable: List<String>,
        movements: List<MovementRef>,
        substitutions: List<SubstitutionRef>,
        limitations: Set<LimitationFlag> = emptySet(),
    ): List<AdaptedSlot> {
        val byKey = movements.associateBy { it.key }
        val base = droppingPlannedGearStamps(AdaptationEngine.render(slots, profile, movements, substitutions, limitations), byKey)
        val taken = unavailable.toSet() intersect profile.enabledKeys
        if (taken.isEmpty()) return base

        val overlaid = droppingPlannedGearStamps(
            AdaptationEngine.render(slots, profile.excluding(taken), movements, substitutions, limitations),
            byKey,
        )
        val baseByPosition = base.groupBy { it.position }.mapValues { it.value.first() }

        return overlaid.map { slot ->
            val planned = baseByPosition[slot.position]
            if (planned == null || planned.renderedMovementKey == slot.renderedMovementKey) return@map slot
            val needed = byKey[planned.renderedMovementKey]?.requiredEquipmentKeys.orEmpty()
            val forced = needed.filter { it in taken }.ifEmpty { taken.sorted() }
            slot.copy(takenEquipmentKeys = forced)
        }
    }

    /**
     * A swapped-in movement without loadable gear (Air squat for Goblet squat) must not keep the planned
     * movement's ` · 30 lb` stamp: that load belongs to gear the slot no longer uses.
     */
    private fun droppingPlannedGearStamps(slots: List<AdaptedSlot>, movementsByKey: Map<String, MovementRef>): List<AdaptedSlot> =
        slots.map { slot ->
            val rendered = movementsByKey[slot.renderedMovementKey]
            if (!slot.wasAdapted || rendered == null || PrescriptionTuning.canCarryStamp(rendered.requiredEquipmentKeys)) {
                slot
            } else {
                slot.copy(prescription = PrescriptionTuning.removingStamp(slot.prescription))
            }
        }

    /**
     * Equipment the Equipment taken dialog lists for one slot: what the shown movement needs plus what
     * is already taken for it, limited to gym gear that can be taken.
     */
    fun slotEquipmentKeys(slot: AdaptedSlot, movements: List<MovementRef>, gymKeys: Set<String>): List<String> {
        val needed = movements.firstOrNull { it.key == slot.renderedMovementKey }?.requiredEquipmentKeys.orEmpty()
        return (slot.takenEquipmentKeys + needed)
            .distinct()
            .filter { it in gymKeys && it !in neverTakenKeys }
    }

    /** `bench`, `barbell and plates`, `barbell, plates and rack`. */
    fun takenPhrase(keys: List<String>): String {
        val names = keys.map(::shortName)
        return when (names.size) {
            0 -> "equipment"
            1 -> names[0]
            else -> names.dropLast(1).joinToString(", ") + " and " + names.last()
        }
    }

    /** Lowercase equipment name for swap labels. */
    fun shortName(key: String): String = shortNames[key] ?: key.replace('_', ' ')

    private val shortNames: Map<String, String> = mapOf(
        "bumper_plates" to "bumper plates",
        "rack" to "rack",
        "pull_up_bar" to "pull-up bar",
        "medicine_ball" to "medicine ball",
        "wall_ball" to "wall ball",
        "ski_erg" to "ski erg",
        "climbing_rope" to "rope",
        "ghd" to "GHD",
        "cable_machine" to "cable machine",
        "leg_press" to "leg press",
        "jump_rope" to "jump rope",
        "ab_mat" to "ab mat",
        "floor_space" to "floor space",
    )
}
