package com.sweatbuddy.app

import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.LimitationFlag
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.ScalingPreset
import com.sweatbuddy.app.domain.ScalingPresetMemory
import com.sweatbuddy.app.domain.ScalingPresetOverlay
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same tables as iPhone `ScalingPresetTests`. */
class ScalingPresetParityTest {
    private val movements = SeedCatalog.movements.map {
        MovementRef(it.key, it.name, it.pattern.key, it.equipment)
    }
    private val substitutions = SeedCatalog.substitutions.map {
        SubstitutionRef(it.from, it.to, it.priority)
    }
    private val home = GymInventoryProfile(
        enabledKeys = GymTemplateKey.FULL_GARAGE_GYM.equipmentKeys.toSet(),
        valuesByKey = mapOf("dumbbells" to listOf(20.0, 25.0, 30.0, 35.0)),
        unitByKey = mapOf("dumbbells" to EquipmentAttributeUnit.LB),
    )
    private val strengthSlots = listOf(
        SlotRef(1, "back_squat", "Back squat", "squat", "5×5"),
        SlotRef(2, "deadlift", "Deadlift", "hinge", "5×3"),
        SlotRef(3, "bench_press", "Bench press", "press", "5×5"),
        SlotRef(4, "barbell_row", "Barbell row", "pull", "4×8"),
    )

    @Test
    fun rxKeepsGeneratedMovements() {
        val adapted = render(strengthSlots, ScalingPreset.RX)
        assertEquals(listOf("back_squat", "deadlift", "bench_press", "barbell_row"), adapted.map { it.renderedMovementKey })
        assertTrue(adapted.all { !it.wasAdapted })
        assertEquals(listOf("5×5", "5×3", "5×5", "4×8"), adapted.map { it.prescription })
    }

    @Test
    fun scaledUsesLighterLoadAndReducedVolume() {
        val slots = listOf(SlotRef(1, "goblet_squat", "Goblet squat", "squat", "4×8 · 30 lb"))
        val rx = render(slots, ScalingPreset.RX)
        val scaled = render(slots, ScalingPreset.SCALED)
        assertEquals("goblet_squat", rx[0].renderedMovementKey)
        assertEquals("4×8 · 30 lb", rx[0].prescription)
        assertEquals("goblet_squat", scaled[0].renderedMovementKey)
        assertEquals("3×8 · 25 lb", scaled[0].prescription)
    }

    @Test
    fun dumbbellOnlyAdaptsToDumbbellMovements() {
        val adapted = render(strengthSlots, ScalingPreset.DUMBBELL_ONLY)
        assertEquals(
            listOf("goblet_squat", "farmer_carry", "dumbbell_press", "dumbbell_row"),
            adapted.map { it.renderedMovementKey },
        )
        assertEquals(
            listOf(
                "Adapted · was Back squat",
                "Adapted · was Deadlift",
                "Adapted · was Bench press",
                "Adapted · was Barbell row",
            ),
            adapted.map { it.adaptedLabel },
        )
        assertEquals(strengthSlots.size, adapted.size)
    }

    @Test
    fun bodyweightUsesNoEquipmentConstraint() {
        val adapted = render(strengthSlots, ScalingPreset.BODYWEIGHT)
        val byKey = movements.associateBy { it.key }
        assertEquals(strengthSlots.size, adapted.size)
        assertEquals(listOf("air_squat", "hip_hinge", "push_up"), adapted.take(3).map { it.renderedMovementKey })
        adapted.take(3).forEach { slot ->
            assertTrue(slot.originalMovementKey, slot.wasAdapted)
            val required = byKey[slot.renderedMovementKey]?.requiredEquipmentKeys ?: listOf("missing")
            assertTrue("${slot.renderedMovementKey} still needs $required", required.all { it == "floor_space" })
            assertEquals("Adapted · was ${slot.originalMovementName}", slot.adaptedLabel)
        }
        assertTrue(adapted[3].wasAdapted)
        assertEquals("Adapted · was Barbell row", adapted[3].adaptedLabel)
    }

    @Test
    fun rxRestoresAfterAnotherPreset() {
        val scaled = render(strengthSlots, ScalingPreset.SCALED)
        val restored = render(strengthSlots, ScalingPreset.RX)
        assertNotEquals(scaled.map { it.prescription }, restored.map { it.prescription })
        assertEquals(strengthSlots.map { it.movementKey }, restored.map { it.renderedMovementKey })
    }

    @Test
    fun limitationFlagsStillApplyUnderDumbbellOnly() {
        val adapted = render(strengthSlots, ScalingPreset.DUMBBELL_ONLY, setOf(LimitationFlag.KNEES))
        assertNotEquals("goblet_squat", adapted[0].renderedMovementKey)
        assertNotEquals("dumbbell_thruster", adapted[0].renderedMovementKey)
        assertTrue(adapted[0].wasAdapted)
        assertEquals(strengthSlots.size, adapted.size)
    }

    @Test
    fun lastUsedPresetIsRememberedPerGym() {
        var stored = ""
        stored = ScalingPresetMemory.remembering(ScalingPreset.SCALED, "gym-a", stored)
        stored = ScalingPresetMemory.remembering(ScalingPreset.BODYWEIGHT, "gym-b", stored)
        assertEquals(ScalingPreset.SCALED, ScalingPresetMemory.preset("gym-a", stored))
        assertEquals(ScalingPreset.BODYWEIGHT, ScalingPresetMemory.preset("gym-b", stored))
        stored = ScalingPresetMemory.remembering(ScalingPreset.RX, "gym-a", stored)
        assertEquals(ScalingPreset.RX, ScalingPresetMemory.preset("gym-a", stored))
        assertEquals(ScalingPreset.BODYWEIGHT, ScalingPresetMemory.preset("gym-b", stored))
    }

    @Test
    fun labelsAvoidBrandedMethodologyNames() {
        ScalingPreset.entries.forEach { preset ->
            assertFalse(preset.label.contains("CrossFit", ignoreCase = true))
        }
    }

    private fun render(
        slots: List<SlotRef>,
        preset: ScalingPreset,
        limitations: Set<LimitationFlag> = emptySet(),
    ) = ScalingPresetOverlay.render(
        slots = slots,
        profile = home,
        unavailable = emptyList(),
        movements = movements,
        substitutions = substitutions,
        limitations = limitations,
        preset = preset,
        storedLoadBias = LoadBias.PRESCRIBED,
    )
}
