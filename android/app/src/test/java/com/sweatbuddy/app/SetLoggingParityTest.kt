package com.sweatbuddy.app

import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.LogDraftBuilder
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.domain.EffectiveSets
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.LastTimeService
import com.sweatbuddy.app.domain.LegacyLoadInterpreter
import com.sweatbuddy.app.domain.LoggedSlotSnapshot
import com.sweatbuddy.app.domain.PrescriptionParser
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SetSummaryFormatter
import com.sweatbuddy.app.domain.WeightUnit
import com.sweatbuddy.app.ui.log.parseDuration
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.time.ZoneId
import java.time.ZoneOffset
import java.util.Locale

/** Same input tables as the iPhone `PrescriptionParserTests`, `SetSummaryFormatterTests`, `LegacyLoadInterpreterTests`, and `LastTimeServiceTests`. */
class SetLoggingParityTest {
    private data class Row(
        val input: String,
        val count: Int,
        val kind: SetKind? = null,
        val reps: Int? = null,
        val load: Double? = null,
        val unit: String = "lb",
        val seconds: Int? = null,
        val meters: Double? = null,
        val rpe: Double? = null,
    )

    private val plannedSetsTable = listOf(
        Row("5×5 @ RPE 7", 5, SetKind.REPS, reps = 5, rpe = 7.0),
        Row("5×3 @ RPE 8", 5, SetKind.REPS, reps = 3, rpe = 8.0),
        Row("4×8 · 35 lb", 4, SetKind.REPS, reps = 8, load = 35.0),
        Row("3×10 @ 20 kg", 3, SetKind.REPS, reps = 10, load = 20.0, unit = "kg"),
        Row("3×12 · 20 in", 3, SetKind.REPS, reps = 12),
        Row("4x6", 4, SetKind.REPS, reps = 6),
        Row("3×45 s", 3, SetKind.TIME, seconds = 45),
        Row("8×30 s on / 30 s off", 8, SetKind.TIME, seconds = 30),
        Row("5×4 min hard / 2 min easy", 5, SetKind.TIME, seconds = 240),
        Row("15 min easy", 1, SetKind.TIME, seconds = 900),
        Row("10 min", 1, SetKind.TIME, seconds = 600),
        Row("1000 m", 1, SetKind.DISTANCE, meters = 1000.0),
        Row("500 m / 4 min", 1, SetKind.DISTANCE, meters = 500.0),
        Row("1 mile", 1, SetKind.DISTANCE, meters = 1609.344),
        Row("Partner choice", 1, SetKind.REPS),
        Row("30×5", 1, SetKind.REPS),
    )

    private val legacyTable = listOf(
        Row("3×5 @ 185 lb", 3, SetKind.REPS, reps = 5, load = 185.0),
        Row("185 lb × 5", 1, SetKind.REPS, reps = 5, load = 185.0),
        Row("225 lb", 1, SetKind.REPS, load = 225.0),
        Row("30 kg", 1, SetKind.REPS, load = 30.0, unit = "kg"),
        Row("3:42", 1, SetKind.TIME, seconds = 222),
        Row("3×12", 3, SetKind.REPS, reps = 12),
        Row("3×45 s", 3, SetKind.TIME, seconds = 45),
        Row("5×5 @ RPE 7", 5, SetKind.REPS, reps = 5, rpe = 7.0),
        Row("4×8 · 35 lb", 4, SetKind.REPS, reps = 8, load = 35.0),
        Row("15 min easy", 1, SetKind.TIME, seconds = 900),
        Row("1000 m in 3:45", 1, SetKind.DISTANCE, seconds = 225, meters = 1000.0),
        Row("12", 1, SetKind.REPS, reps = 12),
        Row("strong pace", 0),
        Row("", 0),
        Row("185x5", 0),
    )

    @Test
    fun plannedSetsTable() {
        plannedSetsTable.forEach { row ->
            val sets = PrescriptionParser.plannedSets(row.input)
            assertEquals(row.input, row.count, sets.size)
            sets.forEach { set ->
                assertRow(row, set)
                assertFalse("Planned rows start not done: ${row.input}", set.isCompleted)
            }
        }
    }

    @Test
    fun defaultUnitFollowsTheGymWhenTextHasNoLoad() {
        assertEquals(listOf("kg", "kg", "kg"), PrescriptionParser.plannedSets("3×12", WeightUnit.KG).map { it.loadUnit })
        assertEquals("lb", PrescriptionParser.plannedSets("4×8 · 35 lb", WeightUnit.KG).first().loadUnit)
        assertEquals(5, PrescriptionParser.plannedSets("5×5").map { it.id }.toSet().size)
    }

    @Test
    fun legacyTable() {
        legacyTable.forEach { row ->
            val sets = LegacyLoadInterpreter.interpret(row.input)
            assertEquals(row.input, row.count, sets.size)
            sets.forEach { set ->
                assertRow(row, set)
                assertTrue(row.input, set.isCompleted)
            }
        }
        val slashed = LegacyLoadInterpreter.interpret("185/195/205 lb × 5")
        assertEquals(listOf(185.0, 195.0, 205.0), slashed.map { it.loadValue })
        assertEquals(listOf(5, 5, 5), slashed.map { it.reps })
    }

    @Test
    fun effectiveSetsPreferCompletedRowsOverText() {
        val fromRows = EffectiveSets.resolve(listOf(SetEntry(reps = 5, loadValue = 195.0, isCompleted = true)), "185 lb")
        assertFalse(fromRows.isEstimated)
        assertEquals(195.0, fromRows.sets.first().loadValue)

        val fromText = EffectiveSets.resolve(listOf(SetEntry(reps = 5, loadValue = 195.0, isCompleted = false)), "185 lb")
        assertTrue(fromText.isEstimated)
        assertEquals(185.0, fromText.sets.first().loadValue)
    }

    private fun reps(reps: Int?, load: Double? = null, unit: String = "lb", done: Boolean = true) =
        SetEntry(kind = SetKind.REPS, reps = reps, loadValue = load, loadUnit = unit, isCompleted = done)

    private fun time(seconds: Int) = SetEntry(kind = SetKind.TIME, durationSeconds = seconds, isCompleted = true)

    private fun distance(meters: Double, seconds: Int? = null) =
        SetEntry(kind = SetKind.DISTANCE, durationSeconds = seconds, distanceMeters = meters, isCompleted = true)

    @Test
    fun summaryTable() {
        val table = listOf(
            Triple("same load and reps", listOf(reps(5, 185.0), reps(5, 185.0), reps(5, 185.0)), "3×5 @ 185 lb"),
            Triple("rising load", listOf(reps(5, 185.0), reps(5, 195.0), reps(5, 205.0)), "185/195/205 lb × 5"),
            Triple("falling reps", listOf(reps(5, 185.0), reps(5, 185.0), reps(4, 185.0)), "185 lb × 5/5/4"),
            Triple("bodyweight", listOf(reps(12), reps(12), reps(12)), "3×12"),
            Triple("bodyweight drop", listOf(reps(12), reps(10), reps(8)), "12/10/8"),
            Triple("kilograms", listOf(reps(5, 102.5, "kg"), reps(5, 102.5, "kg")), "2×5 @ 102.5 kg"),
            Triple("mixed units", listOf(reps(5, 100.0, "kg"), reps(5, 225.0)), "100 kg × 5, 225 lb × 5"),
            Triple("load and reps both change", listOf(reps(5, 185.0), reps(3, 195.0)), "185 lb × 5, 195 lb × 3"),
            Triple("load only", listOf(reps(null, 225.0)), "225 lb"),
            Triple("timed sets", listOf(time(45), time(45), time(45)), "3×45 s"),
            Triple("timed minutes", listOf(time(240), time(240)), "2×4 min"),
            Triple("duration block", listOf(time(900)), "15:00"),
            Triple("distance with time", listOf(distance(1000.0, 222)), "1000 m in 3:42"),
            Triple("distance repeats", listOf(distance(400.0), distance(400.0), distance(400.0)), "3×400 m"),
            Triple("mile", listOf(distance(1609.344, 480)), "1 mile in 8:00"),
            Triple("only done sets count", listOf(reps(5, 185.0), reps(5, 195.0, done = false)), "1×5 @ 185 lb"),
            Triple("nothing done", listOf(reps(5, 185.0, done = false)), ""),
        )
        table.forEach { (name, sets, expected) ->
            assertEquals(name, expected, SetSummaryFormatter.summary(sets))
        }
    }

    private val utc: ZoneId = ZoneOffset.UTC

    private fun day(day: Int): Long = LocalDateTime.of(2026, 12, day, 12, 0).atZone(utc).toInstant().toEpochMilli()

    private fun snapshot(
        movementKey: String,
        day: Int,
        gym: String? = "home",
        workout: String = "w-$day-$movementKey",
        sets: List<SetEntry> = emptyList(),
        text: String = "",
    ) = LoggedSlotSnapshot("r-$day", workout, movementKey, day(day), gym, sets, text)

    private fun squat(load: Double, done: Boolean = true) = List(3) { reps(5, load, done = done) }

    private val names = mapOf("home" to "Home Garage", "hotel" to "Hotel Downtown")

    @Test
    fun lastTimeIsTheMostRecentSameMovementAtAnyGym() {
        val history = listOf(
            snapshot("back_squat", 12, sets = squat(175.0)),
            snapshot("back_squat", 19, gym = "hotel", sets = squat(185.0)),
            snapshot("goblet_squat", 22, sets = squat(50.0)),
        )
        val hint = LastTimeService.hint("back_squat", history, "home", names)!!
        assertEquals("3×5 @ 185 lb", hint.summary)
        assertEquals("Hotel Downtown", hint.gymName)
        assertEquals("Last time: 3×5 @ 185 lb · Hotel Downtown · Dec 19", hint.line(Locale.US, utc))

        val sameGym = LastTimeService.hint("back_squat", listOf(snapshot("back_squat", 19, sets = squat(185.0))), "home", names)!!
        assertNull(sameGym.gymName)
        assertEquals("Last time: 3×5 @ 185 lb · Dec 19", sameGym.line(Locale.US, utc))
    }

    @Test
    fun lastTimeSkipsTheCurrentWorkoutAndEmptyLogs() {
        val history = listOf(
            snapshot("back_squat", 10, sets = squat(165.0)),
            snapshot("back_squat", 18, sets = squat(185.0, done = false)),
            snapshot("back_squat", 20, workout = "today", sets = squat(195.0)),
        )
        assertEquals("3×5 @ 165 lb", LastTimeService.hint("back_squat", history, "home", names, "today")?.summary)
    }

    @Test
    fun lastTimeShowsOldTextAsWrittenAndMarksItEstimated() {
        val hint = LastTimeService.hint("row", listOf(snapshot("row", 19, text = "3:42")), "home", names)!!
        assertEquals("3:42", hint.summary)
        assertTrue(hint.isEstimated)
        assertEquals(222, hint.sets.first().durationSeconds)
        assertNull(LastTimeService.hint("rope_climb", emptyList(), null, emptyMap()))
    }

    @Test
    fun effortScaleStoresRpe() {
        assertEquals(EffortScale.RIR, EffortScale.DEFAULT)
        assertEquals(listOf(10.0, 9.0, 8.0, 7.0, 6.0), EffortScale.RIR.options.map { it.rpe })
        assertEquals("RIR 2", EffortScale.RIR.labelForRpe(8.0))
        assertEquals("RIR 4+", EffortScale.RIR.labelForRpe(6.0))
        assertEquals("RPE 8.5", EffortScale.RPE.labelForRpe(8.5))
        assertEquals(9, EffortScale.RPE.options.size)
        assertTrue(EffortScale.OFF.options.isEmpty())
    }

    @Test
    fun reconcileKeepsMatchingCardsAndResetsChangedOnes() {
        val kept = SlotLogDraft(
            id = "a", position = 1, movementKey = "back_squat", movementName = "Back squat", pattern = "squat",
            plannedMovementKey = "back_squat", plannedPrescription = "5×5", notes = "x",
            sets = listOf(SetEntry(reps = 5, loadValue = 185.0, isCompleted = true)),
        )
        val swapped = kept.copy(id = "b", position = 2)
        val freshA = kept.copy(notes = "", sets = PrescriptionParser.plannedSets("5×5"))
        val freshB = freshA.copy(id = "b", position = 2, movementKey = "goblet_squat")

        val result = LogDraftBuilder.reconcile(LogDraft(scoreText = "60", slots = listOf(kept, swapped)), listOf(freshA, freshB))
        assertEquals(listOf(kept, freshB), result.slots)
        assertEquals("60", result.scoreText)
        assertEquals(listOf(freshA), LogDraftBuilder.reconcile(null, listOf(freshA)).slots)
    }

    @Test
    fun durationInputAcceptsClockOrSeconds() {
        assertEquals(222, parseDuration("3:42"))
        assertEquals(3723, parseDuration("1:02:03"))
        assertEquals(45, parseDuration("45"))
        assertNull(parseDuration(""))
        assertNull(parseDuration("abc"))
    }

    private fun assertRow(row: Row, set: SetEntry) {
        assertEquals(row.input, row.kind, set.kind)
        assertEquals(row.input, row.reps, set.reps)
        assertEquals(row.input, row.load, set.loadValue)
        assertEquals(row.input, row.unit, set.loadUnit)
        assertEquals(row.input, row.seconds, set.durationSeconds)
        assertEquals(row.input, row.meters ?: -1.0, set.distanceMeters ?: -1.0, 0.001)
        assertEquals(row.input, row.rpe, set.rpe)
    }
}
