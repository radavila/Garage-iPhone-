package com.sweatbuddy.app

import com.sweatbuddy.app.domain.AdaptationExplanation
import com.sweatbuddy.app.domain.AdaptationReason
import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.SessionOverlay
import com.sweatbuddy.app.domain.SessionOverlay.Preset
import com.sweatbuddy.app.domain.SlotRef
import com.sweatbuddy.app.domain.SubstitutionRef
import com.sweatbuddy.app.domain.WorkoutScaler
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same input table as iPhone `SessionOverlayTests`. */
class BusyGymParityTest {
    private val movements = SeedCatalog.movements.map { MovementRef(it.key, it.name, it.pattern.key, it.equipment) }
    private val substitutions = SeedCatalog.substitutions.map { SubstitutionRef(it.from, it.to, it.priority) }
    private val homeGarage = GymInventoryProfile(GymTemplateKey.FULL_GARAGE_GYM.equipmentKeys.toSet(), emptyMap(), emptyMap())

    private val strengthDay = listOf(
        SlotRef(1, "back_squat", "Back squat", "squat", "5×5"),
        SlotRef(2, "deadlift", "Deadlift", "hinge", "5×3"),
        SlotRef(3, "bench_press", "Bench press", "press", "5×5"),
        SlotRef(4, "pull_up", "Pull-up", "pull", "4×6"),
        SlotRef(5, "row", "Row", "monostructural", "500 m"),
        SlotRef(6, "ghd_sit_up", "GHD sit-up", "core", "3×15"),
    )

    @Test
    fun benchTakenSwapsBenchPressWithinThePressPattern() {
        val adapted = render(strengthDay, listOf("bench"))

        assertEquals(6, adapted.size)
        val press = adapted[2]
        assertEquals("dumbbell_press", press.renderedMovementKey)
        assertEquals("press", press.pattern)
        assertEquals(AdaptationReason.TAKEN_THIS_SESSION, press.reason)
        assertEquals(listOf("bench"), press.takenEquipmentKeys)
        assertEquals("Swapped · bench taken", press.adaptedLabel)
        assertEquals(
            listOf("back_squat", "deadlift", "dumbbell_press", "pull_up", "row", "v_up"),
            adapted.map { it.renderedMovementKey },
        )
    }

    @Test
    fun quietCornerNeverDropsASlotAndUsesOnlyFreeGear() {
        val taken = SessionOverlay.keys(Preset.QUIET_CORNER, homeGarage.enabledKeys)
        assertEquals(
            listOf("barbell", "bench", "bike", "box", "bumper_plates", "jump_rope", "plates", "pull_up_bar", "rack", "rings", "rower"),
            taken,
        )

        val adapted = render(strengthDay, taken)
        val free = homeGarage.enabledKeys - taken.toSet()
        val byKey = movements.associateBy { it.key }

        assertEquals(listOf(1, 2, 3, 4, 5, 6), adapted.map { it.position })
        assertEquals(
            listOf("goblet_squat", "kettlebell_swing", "dumbbell_press", "band_pull_apart", "run", "v_up"),
            adapted.map { it.renderedMovementKey },
        )
        strengthDay.zip(adapted).forEach { (planned, slot) ->
            assertEquals(planned.pattern, slot.pattern)
            assertTrue(slot.renderedMovementKey, byKey.getValue(slot.renderedMovementKey).isEquipped(free))
        }
        assertEquals(
            listOf(
                "Swapped · barbell, plates and rack taken",
                "Swapped · barbell and plates taken",
                "Swapped · barbell, plates and bench taken",
                "Swapped · pull-up bar taken",
                "Swapped · rower taken",
                "Adapted · was GHD sit-up",
            ),
            adapted.map { it.adaptedLabel },
        )
    }

    @Test
    fun cardioTakenSwapsRowerAndBikeToRun() {
        val taken = SessionOverlay.keys(Preset.CARDIO_TAKEN, homeGarage.enabledKeys)
        assertEquals(listOf("bike", "rower"), taken)

        val slots = listOf(
            SlotRef(1, "row", "Row", "monostructural", "500 m"),
            SlotRef(2, "bike", "Bike", "monostructural", "12 min easy"),
            SlotRef(3, "goblet_squat", "Goblet squat", "squat", "4×8"),
        )
        val adapted = render(slots, taken)

        assertEquals(listOf("run", "run", "goblet_squat"), adapted.map { it.renderedMovementKey })
        assertEquals(listOf("Swapped · rower taken", "Swapped · bike taken", null), adapted.map { it.adaptedLabel })
    }

    @Test
    fun swappedBodyweightMovementDropsThePlannedLoad() {
        val slots = listOf(
            SlotRef(1, "goblet_squat", "Goblet squat", "squat", "4×8 · 30 lb"),
            SlotRef(2, "kettlebell_swing", "Kettlebell swing", "hinge", "4×12 · 35 lb"),
        )
        val taken = render(slots, listOf("dumbbells"))
        assertEquals(listOf("air_squat", "kettlebell_swing"), taken.map { it.renderedMovementKey })
        assertEquals(listOf("4×8", "4×12 · 35 lb"), taken.map { it.prescription })

        val bodyweightGym = SessionOverlay.render(
            slots,
            GymInventoryProfile(GymTemplateKey.BODYWEIGHT_ONLY.equipmentKeys.toSet(), emptyMap(), emptyMap()),
            emptyList(),
            movements,
            substitutions,
        )
        assertEquals(listOf("air_squat", "hip_hinge"), bodyweightGym.map { it.renderedMovementKey })
        assertEquals(listOf("4×8", "4×12"), bodyweightGym.map { it.prescription })
    }

    @Test
    fun resetRestoresTheOriginalRender() {
        val original = render(strengthDay, emptyList())
        val swapped = render(strengthDay, listOf("bench", "rower"))
        assertNotEquals(original, swapped)

        val reset = render(strengthDay, SessionOverlay.keys(Preset.RESET, homeGarage.enabledKeys))
        assertEquals(original, reset)
        assertTrue(reset.none { it.reason == AdaptationReason.TAKEN_THIS_SESSION })
    }

    @Test
    fun reasonSeparatesGymLacksFromTakenThisSession() {
        val adapted = render(strengthDay, listOf("rower"))

        assertNull(adapted[0].reason)
        assertNull(adapted[0].adaptedLabel)
        assertEquals(AdaptationReason.TAKEN_THIS_SESSION, adapted[4].reason)
        assertEquals(AdaptationReason.GYM_LACKS_EQUIPMENT, adapted[5].reason)
        assertEquals("Adapted · was GHD sit-up", adapted[5].adaptedLabel)
    }

    @Test
    fun takingGearTheGymLacksChangesNothing() {
        val original = render(strengthDay, emptyList())
        assertEquals(original, render(strengthDay, listOf("ghd", "ski_erg")))
        assertEquals(listOf("bench"), SessionOverlay.normalized(listOf("ghd", "floor_space", "bench", "bench"), homeGarage.enabledKeys))
    }

    @Test
    fun presetsOnlyUseThisGymsEquipment() {
        val hotel = GymTemplateKey.HOTEL_GYM.equipmentKeys.toSet()
        assertEquals(
            listOf("bike", "cable_machine", "medicine_ball", "pull_up_bar", "treadmill"),
            SessionOverlay.keys(Preset.QUIET_CORNER, hotel),
        )
        assertEquals(listOf("bike"), SessionOverlay.keys(Preset.CARDIO_TAKEN, hotel))
        assertFalse(SessionOverlay.takeableKeys(hotel).contains("floor_space"))
    }

    @Test
    fun excludingOnlyRemovesGearAndItsValues() {
        val profile = GymInventoryProfile(
            enabledKeys = setOf("dumbbells", "kettlebells", "floor_space"),
            valuesByKey = mapOf("dumbbells" to listOf(15.0, 25.0, 35.0), "kettlebells" to listOf(35.0, 53.0)),
            unitByKey = mapOf("dumbbells" to EquipmentAttributeUnit.LB, "kettlebells" to EquipmentAttributeUnit.LB),
        )
        val overlaid = profile.excluding(listOf("dumbbells", "rower"))

        assertEquals(setOf("kettlebells", "floor_space"), overlaid.enabledKeys)
        assertEquals(emptyList<Double>(), overlaid.values("dumbbells"))
        assertEquals(listOf(35.0, 53.0), overlaid.values("kettlebells"))
        assertEquals(setOf("dumbbells", "kettlebells", "floor_space"), profile.enabledKeys)
    }

    @Test
    fun loadScaleKeepsTheSwapMark() {
        val scaled = WorkoutScaler.applyRenderScale(
            render(strengthDay, listOf("bench")),
            LoadBias.HEAVIER,
            homeGarage.excluding(listOf("bench")),
            movements,
        )
        assertEquals("Swapped · bench taken", scaled[2].adaptedLabel)
    }

    @Test
    fun slotDialogListsShownAndTakenGear() {
        val swapped = render(strengthDay, listOf("bench"))[2]
        assertEquals(listOf("bench", "dumbbells"), SessionOverlay.slotEquipmentKeys(swapped, movements, homeGarage.enabledKeys))
        val bodyweight = render(listOf(SlotRef(1, "push_up", "Push-up", "press", "3×12")), emptyList())[0]
        assertEquals(emptyList<String>(), SessionOverlay.slotEquipmentKeys(bodyweight, movements, homeGarage.enabledKeys))
    }

    @Test
    fun explanationSaysTakenThisSessionNotGymLacks() {
        val adapted = render(strengthDay, listOf("bench"))
        val byKey = movements.associateBy { it.key }
        assertEquals(
            "Dumbbell press keeps the press pattern. Taken this session: bench.",
            AdaptationExplanation.note(adapted[2], byKey, homeGarage.enabledKeys),
        )
        assertEquals(
            "V-up keeps the core pattern. This gym has no GHD.",
            AdaptationExplanation.note(adapted[5], byKey, homeGarage.enabledKeys),
        )
    }

    @Test
    fun takenPhrase() {
        assertEquals("bench", SessionOverlay.takenPhrase(listOf("bench")))
        assertEquals("barbell and plates", SessionOverlay.takenPhrase(listOf("barbell", "plates")))
        assertEquals("barbell, plates and rack", SessionOverlay.takenPhrase(listOf("barbell", "plates", "rack")))
        assertEquals("ski erg and rope", SessionOverlay.takenPhrase(listOf("ski_erg", "climbing_rope")))
    }

    private fun render(slots: List<SlotRef>, unavailable: List<String>): List<AdaptedSlot> =
        SessionOverlay.render(slots, homeGarage, unavailable, movements, substitutions)
}
