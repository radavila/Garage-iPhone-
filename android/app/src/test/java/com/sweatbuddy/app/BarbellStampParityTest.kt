package com.sweatbuddy.app

import com.sweatbuddy.app.domain.AdaptationEngine
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.PrescriptionTuning
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import com.sweatbuddy.app.domain.WorkoutScaler
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same input table as iPhone `BarbellStampTests`. */
class BarbellStampParityTest {
    private val barbellKeys = listOf("barbell", "plates", "rack")

    private val homeGarage = GymInventoryProfile(
        enabledKeys = setOf("barbell", "plates", "rack", "dumbbells"),
        valuesByKey = mapOf(
            "plates" to listOf(2.5, 5.0, 10.0, 25.0, 35.0, 45.0),
            "dumbbells" to listOf(10.0, 15.0, 20.0, 25.0, 30.0, 35.0, 40.0, 45.0, 50.0),
        ),
        unitByKey = mapOf("plates" to EquipmentAttributeUnit.LB, "dumbbells" to EquipmentAttributeUnit.LB, "barbell" to EquipmentAttributeUnit.LB),
    )

    private val kgGym = GymInventoryProfile(
        enabledKeys = setOf("barbell", "plates", "rack"),
        valuesByKey = mapOf("plates" to listOf(1.25, 2.5, 5.0, 10.0, 15.0, 20.0, 25.0)),
        unitByKey = mapOf("plates" to EquipmentAttributeUnit.KG, "barbell" to EquipmentAttributeUnit.LB),
    )

    @Test
    fun barbellLiftsGetNoPlateSizeStamp() {
        val table = listOf(
            Triple("5×5 @ RPE 7", homeGarage, "5×5 @ RPE 7"),
            Triple("5×5 @ RPE 7 · 25 lb", homeGarage, "5×5 @ RPE 7"),
            Triple("3×5 · 35 lb", homeGarage, "3×5"),
            Triple("5×5 · 135 lb", homeGarage, "5×5 · 135 lb"),
            Triple("5×5 · 45 lb", homeGarage, "5×5 · 45 lb"),
            Triple("5×5 · 10 kg", kgGym, "5×5"),
            Triple("5×5 · 60 kg", kgGym, "5×5 · 60 kg"),
            Triple("5×5 · 25 lb", kgGym, "5×5"),
        )
        for ((base, profile, expected) in table) {
            assertEquals(base, expected, PrescriptionTuning.apply(base, barbellKeys, profile))
        }
    }

    @Test
    fun heavierBarsRaiseTheThreshold() {
        val gym = homeGarage.copy(valuesByKey = homeGarage.valuesByKey + ("barbell" to listOf(55.0)))
        assertEquals("5×5", PrescriptionTuning.apply("5×5 · 45 lb", barbellKeys, gym))
    }

    @Test
    fun freeWeightStampsAreUnchanged() {
        assertEquals("4×8 · 30 lb", PrescriptionTuning.apply("4×8", listOf("dumbbells"), homeGarage))
        assertFalse(PrescriptionTuning.canCarryStamp(barbellKeys))
        assertTrue(PrescriptionTuning.canCarryStamp(listOf("dumbbells")))
    }

    @Test
    fun loadBiasNeverStepsABarbellLoadIntoPlateSizes() {
        for (bias in listOf(LoadBias.LIGHTER, LoadBias.HEAVIER)) {
            assertEquals("5×5 · 135 lb", WorkoutScaler.applyLoadBias("5×5 · 135 lb", bias, homeGarage, barbellKeys))
        }
    }

    @Test
    fun renderDropsAnOldPlateStampFromTheStoredPlan() {
        val movements = SeedCatalog.movements.map { MovementRef(it.key, it.name, it.pattern.key, it.equipment) }
        val substitutions = SeedCatalog.substitutions.map { SubstitutionRef(it.from, it.to, it.priority) }
        val slots = listOf(
            SlotRef(1, "back_squat", "Back squat", "squat", "5×5 @ RPE 7 · 25 lb"),
            SlotRef(2, "goblet_squat", "Goblet squat", "squat", "4×8"),
        )
        val adapted = AdaptationEngine.render(slots, homeGarage, movements, substitutions)
        assertEquals(listOf("5×5 @ RPE 7", "4×8 · 30 lb"), adapted.map { it.prescription })
    }
}
