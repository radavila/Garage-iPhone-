package com.sweatbuddy.app.domain

/** One-tap Today scaling. Render-time only — never rewrites the stored week. */
enum class ScalingPreset(val key: String, val label: String) {
    RX("rx", "Rx"),
    SCALED("scaled", "Scaled"),
    DUMBBELL_ONLY("dumbbell_only", "DB-only"),
    BODYWEIGHT("bodyweight", "Bodyweight");

    fun constrained(profile: GymInventoryProfile): GymInventoryProfile = when (this) {
        RX, SCALED -> profile
        DUMBBELL_ONLY -> profile.keeping(dumbbellOnlyKeys)
        BODYWEIGHT -> profile.keeping(bodyweightKeys)
    }

    companion object {
        val dumbbellOnlyKeys: Set<String> = setOf("dumbbells", "floor_space")
        val bodyweightKeys: Set<String> = setOf("floor_space")

        fun from(raw: String?): ScalingPreset =
            entries.firstOrNull { it.key == raw } ?: RX
    }
}

/** Last-used preset per gym. Stored as `gymId=preset` pairs. */
object ScalingPresetMemory {
    fun parse(stored: String): Map<String, ScalingPreset> {
        val result = linkedMapOf<String, ScalingPreset>()
        stored.split(",").forEach { pair ->
            val parts = pair.split("=", limit = 2).map { it.trim() }
            if (parts.size == 2 && parts[0].isNotEmpty()) {
                val preset = ScalingPreset.entries.firstOrNull { it.key == parts[1] } ?: return@forEach
                result[parts[0]] = preset
            }
        }
        return result
    }

    fun store(map: Map<String, ScalingPreset>): String =
        map.keys.sorted().mapNotNull { key ->
            map[key]?.let { "$key=${it.key}" }
        }.joinToString(",")

    fun preset(gymId: String?, stored: String): ScalingPreset {
        if (gymId.isNullOrEmpty()) return ScalingPreset.RX
        return parse(stored)[gymId] ?: ScalingPreset.RX
    }

    fun remembering(preset: ScalingPreset, gymId: String, stored: String): String {
        val map = parse(stored).toMutableMap()
        if (preset == ScalingPreset.RX) map.remove(gymId) else map[gymId] = preset
        return store(map)
    }
}

/** Applies a Today scaling preset on top of gym adaptation. Does not write workout slots. */
object ScalingPresetOverlay {
    fun render(
        slots: List<SlotRef>,
        profile: GymInventoryProfile,
        unavailable: List<String>,
        movements: List<MovementRef>,
        substitutions: List<SubstitutionRef>,
        limitations: Set<LimitationFlag>,
        preset: ScalingPreset,
        storedLoadBias: LoadBias,
    ): List<AdaptedSlot> {
        val constrained = preset.constrained(profile)
        val adapted = SessionOverlay.render(
            slots = slots,
            profile = constrained,
            unavailable = unavailable,
            movements = movements,
            substitutions = substitutions,
            limitations = limitations,
        )
        val preferred = preferConstrainedMovements(
            adapted = adapted,
            slots = slots,
            profile = constrained.excluding(unavailable),
            movements = movements,
            limitations = limitations,
            preset = preset,
        )
        val loadBias = if (preset == ScalingPreset.SCALED) LoadBias.LIGHTER else storedLoadBias
        val scaled = WorkoutScaler.applyRenderScale(
            slots = preferred,
            loadBias = loadBias,
            profile = constrained.excluding(unavailable),
            movements = movements,
        )
        if (preset != ScalingPreset.SCALED) return scaled
        return scaled.map { slot ->
            slot.copy(prescription = WorkoutScaler.applyFitness(slot.prescription, FitnessLevel.STARTING))
        }
    }

    fun preferConstrainedMovements(
        adapted: List<AdaptedSlot>,
        slots: List<SlotRef>,
        profile: GymInventoryProfile,
        movements: List<MovementRef>,
        limitations: Set<LimitationFlag>,
        preset: ScalingPreset,
    ): List<AdaptedSlot> {
        if (preset != ScalingPreset.DUMBBELL_ONLY && preset != ScalingPreset.BODYWEIGHT) return adapted
        val byKey = movements.associateBy { it.key }
        val originals = slots.associateBy { it.position }
        val inventory = profile.enabledKeys
        return adapted.map { slot ->
            val rendered = byKey[slot.renderedMovementKey] ?: return@map slot
            if (matchesPreset(rendered, preset)) return@map slot
            val pattern = MovementPattern.from(rendered.pattern)
            val replacement = firstMatchingMovement(pattern, inventory, movements, limitations, preset) ?: return@map slot
            val original = originals[slot.position]
            slot.copy(
                prescription = PrescriptionTuning.apply(
                    base = original?.prescription ?: slot.prescription,
                    requiredEquipmentKeys = replacement.requiredEquipmentKeys,
                    profile = profile,
                ),
                renderedMovementKey = replacement.key,
                renderedMovementName = replacement.name,
                pattern = replacement.pattern,
            )
        }
    }

    fun usesDumbbells(movement: MovementRef): Boolean =
        movement.requiredEquipmentKeys.contains("dumbbells")

    fun isNoEquipment(movement: MovementRef): Boolean =
        movement.requiredEquipmentKeys.all { it == "floor_space" }

    fun matchesPreset(movement: MovementRef, preset: ScalingPreset): Boolean = when (preset) {
        ScalingPreset.DUMBBELL_ONLY -> usesDumbbells(movement)
        ScalingPreset.BODYWEIGHT -> isNoEquipment(movement)
        ScalingPreset.RX, ScalingPreset.SCALED -> true
    }

    private fun firstMatchingMovement(
        pattern: MovementPattern,
        inventory: Set<String>,
        movements: List<MovementRef>,
        limitations: Set<LimitationFlag>,
        preset: ScalingPreset,
    ): MovementRef? =
        movements
            .filter {
                MovementPattern.from(it.pattern) == pattern &&
                    matchesPreset(it, preset) &&
                    it.isEquipped(inventory) &&
                    LimitationRules.isAllowed(it.key, limitations)
            }
            .minByOrNull { movements.indexOf(it) }
}
