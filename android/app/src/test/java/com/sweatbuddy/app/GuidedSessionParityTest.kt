package com.sweatbuddy.app

import com.sweatbuddy.app.data.GuidedEvent
import com.sweatbuddy.app.data.GuidedPhase
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.LogDraftBuilder
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.domain.EquipmentAttributeDefaults
import com.sweatbuddy.app.domain.EquipmentAttributeKind
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.PlateInventory
import com.sweatbuddy.app.domain.PlateLoad
import com.sweatbuddy.app.domain.PlateMath
import com.sweatbuddy.app.domain.PlateMathResult
import com.sweatbuddy.app.domain.PrescriptionParser
import com.sweatbuddy.app.domain.RestDefaults
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.WeightUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same input tables as iPhone `PlateMathTests`, `RestDefaultsTests`, and `GuidedSessionStateTests`. */
class GuidedSessionParityTest {
    private val defaultPlates = listOf(2.5, 5.0, 10.0, 25.0, 35.0, 45.0)
    private val kgPlates = listOf(1.25, 2.5, 5.0, 10.0, 15.0, 20.0, 25.0)

    private fun profile(
        bars: List<Double> = emptyList(),
        barUnit: EquipmentAttributeUnit = EquipmentAttributeUnit.LB,
        plates: List<Double>? = null,
        plateUnit: EquipmentAttributeUnit = EquipmentAttributeUnit.LB,
        bumpers: List<Double>? = null,
    ): GymInventoryProfile {
        val keys = mutableSetOf("barbell", "rack")
        val values = mutableMapOf<String, List<Double>>()
        val units = mutableMapOf("barbell" to barUnit)
        if (bars.isNotEmpty()) values["barbell"] = bars
        plates?.let {
            keys += "plates"
            values["plates"] = it
            units["plates"] = plateUnit
        }
        bumpers?.let {
            keys += "bumper_plates"
            values["bumper_plates"] = it
            units["bumper_plates"] = plateUnit
        }
        return GymInventoryProfile(keys, values, units)
    }

    private fun solve(target: Double, profile: GymInventoryProfile, unit: WeightUnit = WeightUnit.LB): PlateMathResult =
        PlateMath.solve(target, PlateInventory.from(profile, unit)!!)

    // Plate math

    @Test
    fun defaultPlatesOnA45PoundBar() {
        val gym = profile(plates = defaultPlates)
        val table = listOf(
            Triple(185.0, listOf(45.0, 25.0), "Per side: 45 + 25 · bar 45 lb"),
            Triple(225.0, listOf(45.0, 45.0), "Per side: 45 + 45 · bar 45 lb"),
            Triple(135.0, listOf(45.0), "Per side: 45 · bar 45 lb"),
            Triple(95.0, listOf(25.0), "Per side: 25 · bar 45 lb"),
            Triple(100.0, listOf(25.0, 2.5), "Per side: 25 + 2.5 · bar 45 lb"),
            Triple(45.0, emptyList(), "Just the bar · 45 lb"),
        )
        for ((target, perSide, hint) in table) {
            val result = solve(target, gym)
            assertEquals("$target", perSide, result.exact?.perSide)
            assertEquals("$target", 45.0, result.exact?.bar)
            assertEquals("$target", target, result.exact?.total)
            assertEquals("$target", hint, result.hint)
        }
    }

    @Test
    fun kilogramGymUsesTheDefault20KilogramBar() {
        val result = solve(100.0, profile(plates = kgPlates, plateUnit = EquipmentAttributeUnit.KG), WeightUnit.KG)
        assertEquals(20.0, result.exact?.bar)
        assertEquals(listOf(25.0, 15.0), result.exact?.perSide)
        assertEquals("Per side: 25 + 15 · bar 20 kg", result.hint)
    }

    @Test
    fun unreachableTargetSnapsToNearestTotals() {
        val result = solve(182.5, profile(plates = defaultPlates))
        assertNull(result.exact)
        assertEquals(180.0, result.below?.total)
        assertEquals(listOf(45.0, 10.0, 10.0, 2.5), result.below?.perSide)
        assertEquals(185.0, result.above?.total)
        assertEquals(180.0, result.closest?.total)
        assertEquals("Closest here: 180 lb or 185 lb", result.hint)
    }

    @Test
    fun limitedPlateSetsNeverUseUnlistedSizes() {
        val result = solve(160.0, profile(plates = listOf(45.0, 25.0)))
        assertNull(result.exact)
        assertEquals(145.0, result.below?.total)
        assertEquals(listOf(25.0, 25.0), result.below?.perSide)
        assertEquals(185.0, result.above?.total)
        assertEquals(listOf(45.0, 25.0), result.above?.perSide)

        assertEquals(listOf(35.0, 25.0), solve(165.0, profile(plates = listOf(25.0, 35.0, 45.0))).exact?.perSide)
    }

    @Test
    fun emptyBarWeightsReadAsTheDefaultBar() {
        assertEquals(listOf(45.0), PlateInventory.from(profile(plates = defaultPlates), WeightUnit.LB)?.bars)
        assertEquals(listOf(20.0), PlateInventory.from(profile(plates = kgPlates, plateUnit = EquipmentAttributeUnit.KG), WeightUnit.KG)?.bars)
        assertEquals(listOf(45.0), PlateInventory.from(profile(), WeightUnit.LB)?.bars)
    }

    @Test
    fun missingPlatesGiveBarOnlyLoads() {
        val gym = profile()
        assertEquals(emptyList<Double>(), PlateInventory.from(gym, WeightUnit.LB)?.plates)
        val heavy = solve(95.0, gym)
        assertNull(heavy.exact)
        assertEquals(PlateLoad(45.0, emptyList(), 45.0), heavy.below)
        assertNull(heavy.above)
        assertEquals("Closest here: 45 lb", heavy.hint)
        assertEquals("Just the bar · 45 lb", solve(45.0, gym).hint)
    }

    @Test
    fun noBarbellMeansNoPlateMath() {
        val noBar = GymInventoryProfile(setOf("plates", "dumbbells"), mapOf("plates" to defaultPlates), emptyMap())
        assertNull(PlateInventory.from(noBar, WeightUnit.LB))
        assertNull(PlateInventory.from(profile(plates = defaultPlates).excluding(listOf("barbell")), WeightUnit.LB))
    }

    @Test
    fun takenPlatesAreNotUsed() {
        val gym = profile(plates = defaultPlates).excluding(listOf("plates"))
        assertEquals(emptyList<Double>(), PlateInventory.from(gym, WeightUnit.LB)?.plates)
    }

    @Test
    fun bumperPlatesJoinThePlateSizes() {
        val gym = profile(plates = listOf(45.0, 25.0), bumpers = listOf(10.0, 45.0))
        assertEquals(listOf(45.0, 25.0, 10.0), PlateInventory.from(gym, WeightUnit.LB)?.plates)
        assertEquals(listOf(25.0, 10.0), solve(115.0, gym).exact?.perSide)
    }

    @Test
    fun severalBarsPreferTheHeaviestThatBuildsTheTarget() {
        val gym = profile(bars = listOf(35.0, 45.0), plates = defaultPlates)
        assertEquals(listOf(45.0, 35.0), PlateInventory.from(gym, WeightUnit.LB)?.bars)
        assertEquals(45.0, solve(135.0, gym).exact?.bar)
        assertEquals(PlateLoad(35.0, emptyList(), 35.0), solve(35.0, gym).exact)
    }

    @Test
    fun kilogramPlatesConvertForAPoundTarget() {
        val inventory = PlateInventory.from(
            profile(bars = listOf(20.0), barUnit = EquipmentAttributeUnit.KG, plates = listOf(20.0, 10.0), plateUnit = EquipmentAttributeUnit.KG),
            WeightUnit.LB,
        )
        assertEquals(listOf(44.09), inventory?.bars)
        assertEquals(listOf(44.09, 22.05), inventory?.plates)
    }

    @Test
    fun barWeightsAreAWeightSetThatStaysEmptyByDefault() {
        assertEquals(EquipmentAttributeKind.WEIGHT_SET, EquipmentAttributeDefaults.kind("barbell"))
        assertEquals("Bar weights", EquipmentAttributeDefaults.editorTitle("barbell"))
        assertEquals(EquipmentAttributeUnit.LB to listOf(45.0), EquipmentAttributeDefaults.suggestedValues("barbell", EquipmentAttributeUnit.LB))
        assertEquals(EquipmentAttributeUnit.KG to listOf(20.0), EquipmentAttributeDefaults.suggestedValues("barbell", EquipmentAttributeUnit.KG))
        val row = com.sweatbuddy.app.data.GymEquipmentEntity(id = "b", gymId = "g", equipmentKey = "barbell")
        assertEquals(row, row.withDefaultsIfNeeded())
    }

    @Test
    fun platesNotTheBarDecideTheLoadUnit() {
        val gym = profile(barUnit = EquipmentAttributeUnit.LB, plates = kgPlates, plateUnit = EquipmentAttributeUnit.KG)
        assertEquals(WeightUnit.KG, LogDraftBuilder.defaultUnit(listOf("barbell", "plates", "rack"), gym))
    }

    // Rest defaults

    @Test
    fun restPerMethodology() {
        val table = listOf(
            TrainingMethodology.STRENGTH to 180,
            TrainingMethodology.POWER to 180,
            TrainingMethodology.HYPERTROPHY to 90,
            TrainingMethodology.GENERAL_CONDITIONING to 60,
            TrainingMethodology.ENDURANCE to 45,
            TrainingMethodology.HIIT_FAT_LOSS to 30,
        )
        for ((methodology, seconds) in table) {
            assertEquals(methodology.key, seconds, RestDefaults.seconds(methodology))
            assertEquals(methodology.key, seconds, RestDefaults.seconds(methodology, "squat"))
        }
    }

    @Test
    fun conditioningSlotsUseTheConditioningValue() {
        assertEquals(60, RestDefaults.seconds(TrainingMethodology.STRENGTH, "monostructural"))
        assertEquals(60, RestDefaults.seconds(TrainingMethodology.HYPERTROPHY, "monostructural"))
        assertEquals(45, RestDefaults.seconds(TrainingMethodology.ENDURANCE, "monostructural"))
        assertEquals(30, RestDefaults.seconds(TrainingMethodology.HIIT_FAT_LOSS, "monostructural"))
    }

    @Test
    fun clampKeepsRestBetweenZeroAndTenMinutes() {
        assertEquals(0, RestDefaults.clamped(-15))
        assertEquals(600, RestDefaults.clamped(615))
        assertEquals(195, RestDefaults.clamped(195))
    }

    // Guided session state

    private val start = 1_800_000_000.0

    private fun slot(position: Int, key: String, pattern: String, prescription: String) = SlotLogDraft(
        id = "slot-$position",
        position = position,
        movementKey = key,
        movementName = key,
        pattern = pattern,
        plannedMovementKey = key,
        plannedPrescription = prescription,
        loadUnit = "lb",
        sets = PrescriptionParser.plannedSets(prescription),
    )

    private val strengthDraft
        get() = LogDraft(
            slots = listOf(
                slot(1, "back_squat", "squat", "2×5 @ 185 lb"),
                slot(2, "row", "monostructural", "2×45 s"),
                slot(3, "v_up", "core", "1×12"),
            ),
        )

    private fun at(seconds: Double) = start + seconds

    @Test
    fun startBeginsAtTheFirstOpenSlot() {
        val base = strengthDraft
        val draft = base.copy(slots = base.slots.mapIndexed { i, s -> if (i == 0) s.copy(sets = s.sets.map { it.copy(isCompleted = true) }) else s })
        val started = GuidedSessionState.start(draft)
        assertEquals(1, started.guided?.slotIndex)
        assertEquals(GuidedPhase.WORK, started.guided?.phase)
        assertEquals(started, GuidedSessionState.start(started))
    }

    @Test
    fun setDoneStartsMethodologyRest() {
        val draft = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), TrainingMethodology.STRENGTH, start)
        assertEquals(listOf(true, false), draft.slots[0].sets.map { it.isCompleted })
        assertEquals(GuidedPhase.REST, draft.guided?.phase)
        assertEquals(at(180.0), draft.guided?.restEndsAt)
        assertEquals(180, draft.guided?.restTotalSeconds)
        assertEquals(0, draft.guided?.slotIndex)
        assertEquals(1, GuidedSessionState.currentSetIndex(draft))
    }

    @Test
    fun lastSetOfASlotMovesToTheNextOpenSlot() {
        var draft = GuidedSessionState.start(strengthDraft)
        draft = GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, start)
        draft = GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, at(200.0))
        assertEquals(1, draft.guided?.slotIndex)
        assertEquals(GuidedPhase.REST, draft.guided?.phase)
        assertEquals(at(380.0), draft.guided?.restEndsAt)
    }

    @Test
    fun conditioningSlotInAStrengthDayRestsSixtySeconds() {
        var draft = GuidedSessionState.goTo(GuidedSessionState.start(strengthDraft), 1)
        draft = GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, start)
        assertEquals(60, draft.guided?.restTotalSeconds)
    }

    @Test
    fun finishingTheLastSetEndsTheSessionWithoutRest() {
        var draft = GuidedSessionState.start(strengthDraft)
        repeat(5) { step -> draft = GuidedSessionState.completeSet(draft, TrainingMethodology.HYPERTROPHY, at(step * 100.0)) }
        assertTrue(GuidedSessionState.isFinished(draft))
        assertEquals(GuidedPhase.FINISHED, draft.guided?.phase)
        assertNull(draft.guided?.restEndsAt)
    }

    @Test
    fun tickEndsRestOnlyWhenTimeIsUp() {
        val resting = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), TrainingMethodology.HYPERTROPHY, start)
        val (early, earlyEvent) = GuidedSessionState.tick(resting, TrainingMethodology.HYPERTROPHY, at(89.0))
        assertEquals(GuidedEvent.NONE, earlyEvent)
        assertEquals(resting, early)
        assertEquals(1, GuidedSessionState.remainingSeconds(resting.guided?.restEndsAt, at(89.5)))

        val (done, event) = GuidedSessionState.tick(resting, TrainingMethodology.HYPERTROPHY, at(90.0))
        assertEquals(GuidedEvent.REST_ENDED, event)
        assertEquals(GuidedPhase.WORK, done.guided?.phase)
        assertNull(done.guided?.restEndsAt)
    }

    @Test
    fun adjustRestMovesTheCountdownAndKeepsTheSlotValue() {
        val resting = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), TrainingMethodology.STRENGTH, start)
        val longer = GuidedSessionState.adjustRest(resting, 15, TrainingMethodology.STRENGTH, at(10.0))
        assertEquals(at(195.0), longer.guided?.restEndsAt)
        assertEquals(195, longer.guided?.restTotalSeconds)
        assertEquals(195, longer.guided?.restSecondsBySlot?.get("slot-1"))

        val next = GuidedSessionState.completeSet(GuidedSessionState.skipRest(longer), TrainingMethodology.STRENGTH, at(300.0))
        assertEquals("Slot 1 rest stays at the adjusted value", 195, next.guided?.restTotalSeconds)

        val ended = GuidedSessionState.adjustRest(resting, -15, TrainingMethodology.STRENGTH, at(170.0))
        assertEquals(GuidedPhase.WORK, ended.guided?.phase)
        assertNull(ended.guided?.restEndsAt)
    }

    @Test
    fun adjustRestWhileWorkingOnlyChangesTheSlotValue() {
        val draft = GuidedSessionState.adjustRest(GuidedSessionState.start(strengthDraft), -15, TrainingMethodology.HYPERTROPHY, start)
        assertEquals(GuidedPhase.WORK, draft.guided?.phase)
        assertEquals(75, draft.guided?.restSecondsBySlot?.get("slot-1"))
        assertEquals(75, GuidedSessionState.restSeconds(draft.slots[0], TrainingMethodology.HYPERTROPHY, draft.guided!!))
    }

    @Test
    fun timedSetRunsAWorkTimerThenRests() {
        var draft = GuidedSessionState.goTo(GuidedSessionState.start(strengthDraft), 1)
        draft = GuidedSessionState.startWork(draft, start)
        assertEquals(at(45.0), draft.guided?.workEndsAt)

        val (running, none) = GuidedSessionState.tick(draft, TrainingMethodology.GENERAL_CONDITIONING, at(44.0))
        assertEquals(GuidedEvent.NONE, none)
        assertEquals(draft, running)

        val (rested, event) = GuidedSessionState.tick(draft, TrainingMethodology.GENERAL_CONDITIONING, at(45.0))
        assertEquals(GuidedEvent.WORK_ENDED, event)
        assertEquals(listOf(true, false), rested.slots[1].sets.map { it.isCompleted })
        assertNull(rested.guided?.workEndsAt)
        assertEquals(GuidedPhase.REST, rested.guided?.phase)
        assertEquals(at(105.0), rested.guided?.restEndsAt)
    }

    @Test
    fun startWorkIgnoresRepSets() {
        assertNull(GuidedSessionState.startWork(GuidedSessionState.start(strengthDraft), start).guided?.workEndsAt)
    }

    @Test
    fun checklistToggleStartsRestOrReopensASet() {
        val draft = GuidedSessionState.start(strengthDraft)
        val setId = draft.slots[2].sets[0].id
        val toggled = GuidedSessionState.toggleSet(draft, "slot-3", setId, TrainingMethodology.STRENGTH, start)
        assertTrue(toggled.slots[2].sets[0].isCompleted)
        assertEquals("Slot 3 is done, so focus returns to the first open slot", 0, toggled.guided?.slotIndex)
        assertEquals(GuidedPhase.REST, toggled.guided?.phase)

        val reopened = GuidedSessionState.toggleSet(toggled, "slot-3", setId, TrainingMethodology.STRENGTH, at(5.0))
        assertFalse(reopened.slots[2].sets[0].isCompleted)
    }

    @Test
    fun goToClampsAndKeepsRestRunning() {
        val resting = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), TrainingMethodology.STRENGTH, start)
        val moved = GuidedSessionState.goTo(resting, 9)
        assertEquals(2, moved.guided?.slotIndex)
        assertEquals(resting.guided?.restEndsAt, moved.guided?.restEndsAt)
        assertEquals(0, GuidedSessionState.goTo(resting, -3).guided?.slotIndex)
    }

    @Test
    fun externalSetDoneAppliesOnceAndIgnoresARepeatedTap() {
        val draft = GuidedSessionState.start(
            LogDraft(slots = listOf(slot(1, "back_squat", "squat", "2×5 @ 185 lb"), slot(2, "row", "monostructural", "1×45 s"))),
        )
        val firstSet = draft.slots[0].sets[0].id
        val (once, applied) = GuidedSessionState.completeSetExternally(draft, firstSet, TrainingMethodology.STRENGTH, start)
        assertTrue(applied)
        assertEquals(listOf(true, false), once.slots[0].sets.map { it.isCompleted })
        assertEquals(GuidedPhase.REST, once.guided?.phase)

        val (twice, repeated) = GuidedSessionState.completeSetExternally(once, firstSet, TrainingMethodology.STRENGTH, start + 1)
        assertFalse(repeated)
        assertEquals(once, twice)
    }

    @Test
    fun externalSetDoneOnTheLastSetEndsRest() {
        var draft = GuidedSessionState.start(
            LogDraft(slots = listOf(slot(1, "back_squat", "squat", "2×5 @ 185 lb"), slot(2, "row", "monostructural", "1×45 s"))),
        )
        repeat(2) { draft = GuidedSessionState.completeSet(draft, TrainingMethodology.STRENGTH, start) }
        val lastSet = draft.slots[1].sets[0].id
        val (done, applied) = GuidedSessionState.completeSetExternally(draft, lastSet, TrainingMethodology.STRENGTH, start)
        assertTrue(applied)
        assertEquals(GuidedPhase.FINISHED, done.guided?.phase)
        assertNull(done.guided?.restEndsAt)
        assertFalse(GuidedSessionState.completeSetExternally(done, lastSet, TrainingMethodology.STRENGTH, start).second)
    }

    @Test
    fun draftRoundTripSurvivesRelaunch() {
        var draft = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), TrainingMethodology.STRENGTH, start)
        draft = GuidedSessionState.adjustRest(draft, 15, TrainingMethodology.STRENGTH, at(1.0))
        val decoded = LogDraft.decode(draft.encode())
        assertNotNull(decoded)
        assertEquals(draft, decoded)
        assertEquals(GuidedPhase.REST, decoded?.guided?.phase)
    }

    @Test
    fun olderDraftWithoutGuidedStillDecodes() {
        val decoded = LogDraft.decode("""{"version":1,"scoreText":"","slots":[]}""")
        assertNotNull(decoded)
        assertNull(decoded?.guided)
    }

    @Test
    fun reconcileKeepsGuidedProgress() {
        val saved = GuidedSessionState.completeSet(GuidedSessionState.start(strengthDraft), TrainingMethodology.STRENGTH, start)
        val fresh = strengthDraft.slots.toMutableList().also { it[1] = slot(2, "run", "monostructural", "400 m") }
        val reconciled = LogDraftBuilder.reconcile(saved, fresh)
        assertEquals(saved.guided, reconciled.guided)
        assertEquals(listOf(true, false), reconciled.slots[0].sets.map { it.isCompleted })
        assertEquals("run", reconciled.slots[1].movementKey)
    }
}
