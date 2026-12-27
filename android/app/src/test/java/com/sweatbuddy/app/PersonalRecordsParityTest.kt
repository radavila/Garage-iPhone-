package com.sweatbuddy.app

import com.sweatbuddy.app.domain.EffectiveSets
import com.sweatbuddy.app.domain.PersonalRecord
import com.sweatbuddy.app.domain.PersonalRecords
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SlotRecordRules
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same cases as the iPhone `PersonalRecordServiceTests`, for the Kotlin port in `PersonalRecords.kt`. */
class PersonalRecordsParityTest {
    private fun sets(vararg pairs: Pair<Int?, Double?>, unit: String = "lb", done: Boolean = true): List<SetEntry> =
        pairs.map { (reps, load) -> SetEntry(kind = SetKind.REPS, reps = reps, loadValue = load, loadUnit = unit, isCompleted = done) }

    private fun records(
        current: List<SetEntry> = emptyList(),
        currentText: String = "",
        prior: List<Pair<List<SetEntry>, String>>,
    ): List<PersonalRecord> = SlotRecordRules.records(
        current = EffectiveSets.resolve(current, currentText),
        prior = prior.map { (sets, text) -> EffectiveSets.resolve(sets, text) },
        slotId = "slot",
        movementName = "Back squat",
    )

    @Test
    fun firstLogIsABaseline() {
        assertTrue(records(sets(5 to 185.0), prior = emptyList()).isEmpty())
    }

    @Test
    fun setsBeatTextOnTheSameSlot() {
        val found = records(sets(5 to 195.0), "185 lb", listOf(sets(5 to 190.0) to ""))
        assertEquals(listOf(PersonalRecord.Kind.LOAD), found.map { it.kind })
        assertEquals("195 lb", found.first().newValue)
        assertEquals("190 lb", found.first().previousBest)
    }

    @Test
    fun legacyTextIsTheFallbackForOlderLogs() {
        val found = records(sets(5 to 195.0), prior = listOf(emptyList<SetEntry>() to "3×5 @ 185 lb"))
        assertEquals("185 lb", found.first { it.kind == PersonalRecord.Kind.LOAD }.previousBest)
    }

    @Test
    fun repsRecordCountsOnlyAtOrAboveThePreviousBestLoad() {
        val more = records(sets(6 to 185.0), prior = listOf(sets(5 to 185.0) to ""))
        assertEquals(listOf(PersonalRecord.Kind.REPS), more.map { it.kind })
        assertEquals("6 × 185 lb", more.first().newValue)
        assertEquals("5 × 185 lb", more.first().previousBest)

        assertTrue(records(sets(8 to 175.0), prior = listOf(sets(5 to 185.0) to "")).isEmpty())
    }

    @Test
    fun unloadedRepsCompareMostReps() {
        val found = records(sets(15 to null, 12 to null), prior = listOf(emptyList<SetEntry>() to "3×12"))
        assertEquals(listOf(PersonalRecord.Kind.REPS), found.map { it.kind })
        assertEquals("15", found.first().newValue)
        assertEquals("12", found.first().previousBest)
    }

    @Test
    fun kilogramsCompareInPounds() {
        val found = records(sets(3 to 100.0, unit = "kg"), prior = listOf(sets(3 to 215.0) to ""))
        assertEquals("100 kg", found.first().newValue)
        assertEquals("215 lb", found.first().previousBest)
    }

    @Test
    fun fastestTimeOverTheSameDistance() {
        fun row(seconds: Int, meters: Double) =
            listOf(SetEntry(kind = SetKind.DISTANCE, durationSeconds = seconds, distanceMeters = meters, isCompleted = true))
        val faster = records(row(222, 1000.0), prior = listOf(row(230, 1000.0) to ""))
        assertEquals(listOf(PersonalRecord.Kind.TIME), faster.map { it.kind })
        assertEquals("3:42", faster.first().newValue)
        assertEquals("3:50", faster.first().previousBest)

        assertTrue(records(row(222, 1000.0), prior = listOf(row(110, 500.0) to "")).isEmpty())

        val legacy = records(row(222, 1000.0), prior = listOf(emptyList<SetEntry>() to "3:50"))
        assertEquals("3:50", legacy.first().previousBest)
    }

    @Test
    fun setsNotMarkedDoneDoNotCount() {
        assertTrue(records(sets(5 to 225.0, done = false), prior = listOf(sets(5 to 185.0) to "")).isEmpty())
    }

    @Test
    fun unscoredSessionsNeverSetAScoreRecord() {
        assertNull(PersonalRecords.scoreRecord("r", 0, listOf(70)))
        assertNull(PersonalRecords.scoreRecord("r", 80, emptyList()))
        assertNull(PersonalRecords.scoreRecord("r", 70, listOf(0, 70)))
        assertEquals("70", PersonalRecords.scoreRecord("r", 80, listOf(0, 70))?.previousBest)
    }
}
