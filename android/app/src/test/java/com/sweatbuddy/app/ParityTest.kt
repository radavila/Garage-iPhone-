package com.sweatbuddy.app

import com.sweatbuddy.app.domain.AdaptationEngine
import com.sweatbuddy.app.domain.CoachImportParser
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TimeFit
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.WorkoutScaler
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ParityTest {
    private val movements = SeedCatalog.movements.map {
        MovementRef(it.key, it.name, it.pattern.key, it.equipment)
    }
    private val substitutions = SeedCatalog.substitutions.map {
        SubstitutionRef(it.from, it.to, it.priority)
    }

    @Test
    fun methodologyLabelsAreTheSixDescriptiveNames() {
        assertEquals(
            listOf("Strength", "Hypertrophy", "Power", "General conditioning", "Endurance", "HIIT · fat loss"),
            TrainingMethodology.entries.map { it.label },
        )
        assertEquals(TrainingMethodology.GENERAL_CONDITIONING, TrainingMethodology.DEFAULT)
    }

    @Test
    fun catalogMatchesIphoneSeedCounts() {
        assertEquals(24, SeedCatalog.equipment.size)
        assertEquals(41, SeedCatalog.movements.size)
        assertEquals(40, SeedCatalog.substitutions.size)
        assertEquals(6, MovementPattern.entries.size)
    }

    @Test
    fun hotelGymAdaptsRowAndNeverDropsSlots() {
        val hotel = GymTemplateKey.HOTEL_GYM.equipmentKeys.toSet()
        val slots = listOf(
            SlotRef(1, "goblet_squat", "Goblet squat", "squat", "4×8"),
            SlotRef(2, "kettlebell_swing", "Kettlebell swing", "hinge", "4×12"),
            SlotRef(3, "push_up", "Push-up", "press", "3×12"),
            SlotRef(4, "row", "Row", "monostructural", "500 m"),
            SlotRef(5, "v_up", "V-up", "core", "3×15"),
        )
        val adapted = AdaptationEngine.render(
            slots = slots,
            profile = GymInventoryProfile(hotel, emptyMap(), emptyMap()),
            movements = movements,
            substitutions = substitutions,
        )
        assertEquals(5, adapted.size)
        val row = adapted.first { it.originalMovementKey == "row" }
        assertTrue(row.wasAdapted)
        assertEquals("run", row.renderedMovementKey)
        assertEquals("Adapted · was Row", row.adaptedLabel)
        assertFalse(adapted.any { it.renderedMovementName.isBlank() })
    }

    @Test
    fun homeGarageKeepsEquippedMovements() {
        val home = GymTemplateKey.FULL_GARAGE_GYM.equipmentKeys.toSet()
        val slots = listOf(
            SlotRef(1, "row", "Row", "monostructural", "500 m"),
            SlotRef(2, "goblet_squat", "Goblet squat", "squat", "4×8"),
        )
        val adapted = AdaptationEngine.render(
            slots,
            GymInventoryProfile(home, emptyMap(), emptyMap()),
            movements,
            substitutions,
        )
        assertEquals(listOf("row", "goblet_squat"), adapted.map { it.renderedMovementKey })
        assertTrue(adapted.none { it.wasAdapted })
    }

    @Test
    fun coachImportSampleParses() {
        val json = javaClass.classLoader!!
            .getResourceAsStream("coach-import-sample.json")
            ?.bufferedReader()
            ?.readText()
            ?: error("sample missing")
        val document = CoachImportParser.parse(json)
        assertEquals("garage.coach.import", document.format)
        assertEquals(1, document.version)
        assertEquals(2, document.workouts.size)
        assertEquals(2, document.gyms.size)
    }

    @Test
    fun fitnessLevelsAreTheFourApprovedLabels() {
        assertEquals(
            listOf("Starting", "Building", "Training", "Advanced"),
            FitnessLevel.entries.map { it.label },
        )
        assertEquals(FitnessLevel.TRAINING, FitnessLevel.DEFAULT)
    }

    @Test
    fun trainingKeepsBlueprintMinutesAndStartingShortensThem() {
        assertEquals(40, WorkoutScaler.scaleMinutes(40, FitnessLevel.TRAINING))
        assertEquals(32, WorkoutScaler.scaleMinutes(40, FitnessLevel.STARTING))
        assertEquals("4×5", WorkoutScaler.applyFitness("5×5 @ RPE 7", FitnessLevel.STARTING).substringBefore(" @"))
        assertTrue(WorkoutScaler.applyFitness("5×5 @ RPE 7", FitnessLevel.STARTING).contains("RPE 6"))
    }

    @Test
    fun timeBiasIsOneBoundedStepAndSeparateFromLoggedDomain() {
        assertEquals(32, WorkoutScaler.applyTimeBias(40, TimeBias.SHORTER))
        assertEquals(48, WorkoutScaler.applyTimeBias(40, TimeBias.LONGER))
        assertEquals("12 min easy", WorkoutScaler.applyTimeBias("15 min easy", TimeBias.SHORTER))
        assertEquals(TimeFit.MATCHED, WorkoutScaler.timeFit(40, 40 * 60))
        assertEquals(TimeFit.UNKNOWN, WorkoutScaler.timeFit(40, null))
    }

    @Test
    fun heavierLoadSnapsToStoredGymValueAndDoesNotInventGear() {
        val profile = GymInventoryProfile(
            enabledKeys = setOf("dumbbells"),
            valuesByKey = mapOf("dumbbells" to listOf(10.0, 15.0, 20.0, 25.0)),
            unitByKey = mapOf("dumbbells" to com.sweatbuddy.app.domain.EquipmentAttributeUnit.LB),
        )
        val heavier = WorkoutScaler.applyLoadBias("4×8 · 20 lb", LoadBias.HEAVIER, profile, listOf("dumbbells"))
        assertEquals("4×8 · 25 lb", heavier)
        val noGear = WorkoutScaler.applyLoadBias("4×8", LoadBias.HEAVIER, GymInventoryProfile.EMPTY, listOf("dumbbells"))
        assertEquals("4×8", noGear)
        assertFalse(noGear.contains("lb"))
    }
}
