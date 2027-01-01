package com.sweatbuddy.app

import com.sweatbuddy.app.domain.AdaptationEngine
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.LimitationFlag
import com.sweatbuddy.app.domain.LimitationRules
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import com.sweatbuddy.app.domain.WeekPlanBlueprints
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.TimeBias
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same tables as iPhone `LimitationRulesTests`. */
class LimitationParityTest {
    private val movements = SeedCatalog.movements.map {
        MovementRef(it.key, it.name, it.pattern.key, it.equipment)
    }
    private val substitutions = SeedCatalog.substitutions.map {
        SubstitutionRef(it.from, it.to, it.priority)
    }
    private val home = GymInventoryProfile(
        enabledKeys = GymTemplateKey.FULL_GARAGE_GYM.equipmentKeys.toSet(),
        valuesByKey = emptyMap(),
        unitByKey = emptyMap(),
    )

    @Test
    fun chipToggleNoneIsExclusive() {
        var flags = emptySet<LimitationFlag>()
        assertTrue(LimitationFlag.isSelected(LimitationFlag.NONE, flags))
        flags = LimitationFlag.toggling(LimitationFlag.KNEES, flags)
        assertEquals(setOf(LimitationFlag.KNEES), flags)
        flags = LimitationFlag.toggling(LimitationFlag.SHOULDERS, flags)
        assertEquals(setOf(LimitationFlag.KNEES, LimitationFlag.SHOULDERS), flags)
        flags = LimitationFlag.toggling(LimitationFlag.NONE, flags)
        assertTrue(flags.isEmpty())
        assertEquals(setOf(LimitationFlag.KNEES, LimitationFlag.SHOULDERS), LimitationFlag.parse("knees,shoulders,none"))
        assertEquals("knees,shoulders", LimitationFlag.store(setOf(LimitationFlag.SHOULDERS, LimitationFlag.KNEES)))
    }

    @Test
    fun ruleTableCoversEveryBodyArea() {
        assertEquals(LimitationFlag.bodyAreas.toSet(), LimitationRules.table.map { it.flag }.toSet())
        LimitationRules.table.forEach { rule ->
            assertTrue(rule.flag.key, rule.blocked.isNotEmpty())
            assertTrue(rule.flag.key, rule.preferred.isNotEmpty())
        }
    }

    @Test
    fun kneesSwapBackSquatAndNeverDropSlots() {
        val slots = sampleSlots()
        val adapted = AdaptationEngine.render(slots, home, movements, substitutions, setOf(LimitationFlag.KNEES))
        assertEquals(slots.size, adapted.size)
        assertEquals("box_squat", adapted[0].renderedMovementKey)
        assertEquals("Adapted · was Back squat", adapted[0].adaptedLabel)
        assertTrue(adapted.none { it.renderedMovementName.isEmpty() })
    }

    @Test
    fun shouldersSwapStrictPress() {
        val slots = listOf(
            SlotRef(1, "strict_press", "Strict press", "press", "5×5"),
            SlotRef(2, "push_up", "Push-up", "press", "3×12"),
        )
        val adapted = AdaptationEngine.render(slots, home, movements, substitutions, setOf(LimitationFlag.SHOULDERS))
        assertEquals(2, adapted.size)
        assertEquals("landmine_press", adapted[0].renderedMovementKey)
        assertEquals("push_up", adapted[1].renderedMovementKey)
    }

    @Test
    fun lowerBackPrefersHingeCarryAndBridgeWithoutDropping() {
        val slots = listOf(
            SlotRef(1, "deadlift", "Deadlift", "hinge", "3×5"),
            SlotRef(2, "good_morning", "Good morning", "hinge", "3×8"),
            SlotRef(3, "v_up", "V-up", "core", "3×12"),
        )
        val adapted = AdaptationEngine.render(slots, home, movements, substitutions, setOf(LimitationFlag.LOWER_BACK))
        assertEquals(3, adapted.size)
        assertEquals("hip_hinge", adapted[0].renderedMovementKey)
        assertEquals("hip_hinge", adapted[1].renderedMovementKey)
        assertEquals("plank", adapted[2].renderedMovementKey)
    }

    @Test
    fun weekGenerationNeverDropsSlotsWhenKneesAreFlagged() {
        val blocked = LimitationRules.blockedKeys(setOf(LimitationFlag.KNEES))
        val plans = WeekPlanBlueprints.plans(
            methodology = TrainingMethodology.GENERAL_CONDITIONING,
            inventory = home.enabledKeys,
            profile = home,
            recentKeys = emptySet(),
            movements = movements,
            fitness = FitnessLevel.TRAINING,
            timeBias = TimeBias.PLANNED,
            limitations = setOf(LimitationFlag.KNEES),
        )
        val training = plans.filter { !it.isRest }
        assertTrue(training.isNotEmpty())
        training.forEach { day ->
            assertTrue(day.title, day.slots.isNotEmpty())
            assertFalse(day.title, day.slots.any { it.movementKey in blocked })
        }
    }

    private fun sampleSlots() = listOf(
        SlotRef(1, "back_squat", "Back squat", "squat", "5×5"),
        SlotRef(2, "deadlift", "Deadlift", "hinge", "3×5"),
        SlotRef(3, "bench_press", "Bench press", "press", "4×5"),
        SlotRef(4, "row", "Row", "monostructural", "500 m"),
    )
}
