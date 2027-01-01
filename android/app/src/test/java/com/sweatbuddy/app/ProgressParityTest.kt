package com.sweatbuddy.app

import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.OneRepMaxEstimator
import com.sweatbuddy.app.domain.ProgressFilter
import com.sweatbuddy.app.domain.ProgressGymFilter
import com.sweatbuddy.app.domain.ProgressMetric
import com.sweatbuddy.app.domain.ProgressPlannedDay
import com.sweatbuddy.app.domain.ProgressRange
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.ProgressSession
import com.sweatbuddy.app.domain.ProgressSlot
import com.sweatbuddy.app.domain.ProgressWeekSummary
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SetSummaryFormatter
import com.sweatbuddy.app.domain.WeightUnit
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZoneOffset

/** Same tables as the iPhone `OneRepMaxEstimatorTests` and `ProgressServiceTests`. */
class ProgressParityTest {
    private val zone: ZoneId = ZoneOffset.UTC

    private fun date(year: Int, month: Int, day: Int, hour: Int = 18): Long =
        LocalDate.of(year, month, day).atTime(hour, 0).toInstant(ZoneOffset.UTC).toEpochMilli()

    /** Saturday 26 Dec 2026; the current Monday week starts 21 Dec. */
    private val now = date(2026, 12, 26, hour = 12)

    private val gymNames = mapOf("home" to "Home Garage", "hotel" to "Hotel Downtown")
    private val barbellKeys = setOf("back_squat", "deadlift")

    // 1RM

    private data class OneRepMaxRow(
        val load: Double?,
        val reps: Int,
        val unit: String = "lb",
        val rpe: Double? = null,
        val done: Boolean = true,
        val barbell: Boolean = true,
        val expected: Double?,
    )

    private val oneRepMaxTable = listOf(
        OneRepMaxRow(185.0, 5, expected = 215.8333),
        OneRepMaxRow(185.0, 5, rpe = 8.0, expected = 228.1667),
        OneRepMaxRow(225.0, 1, expected = 225.0),
        OneRepMaxRow(225.0, 1, rpe = 9.0, expected = 240.0),
        OneRepMaxRow(135.0, 10, expected = 180.0),
        OneRepMaxRow(135.0, 12, expected = null),
        OneRepMaxRow(185.0, 0, expected = null),
        OneRepMaxRow(100.0, 3, unit = "kg", expected = 110.0),
        OneRepMaxRow(100.0, 5, rpe = 6.0, expected = 130.0),
        OneRepMaxRow(185.0, 5, done = false, expected = null),
        OneRepMaxRow(50.0, 10, barbell = false, expected = null),
        OneRepMaxRow(null, 5, expected = null),
    )

    @Test
    fun epleyTable() {
        oneRepMaxTable.forEach { row ->
            val set = SetEntry(kind = SetKind.REPS, reps = row.reps, loadValue = row.load, loadUnit = row.unit, rpe = row.rpe, isCompleted = row.done)
            val estimate = OneRepMaxEstimator.estimate(set, row.barbell)
            if (row.expected == null) {
                assertNull("$row", estimate)
            } else {
                assertEquals("$row", row.expected, estimate!!.value, 0.001)
                assertEquals(row.unit, estimate.unit.raw)
            }
        }
    }

    @Test
    fun repsInReserveIsCappedAtFour() {
        assertEquals(7.0, OneRepMaxEstimator.effectiveReps(5, 8.0), 0.0)
        assertEquals(9.0, OneRepMaxEstimator.effectiveReps(5, 5.0), 0.0)
        assertEquals(5.0, OneRepMaxEstimator.effectiveReps(5, null), 0.0)
    }

    @Test
    fun bestComparesInPoundsAndRoundsTheLabel() {
        val sets = listOf(
            SetEntry(reps = 5, loadValue = 185.0, isCompleted = true),
            SetEntry(reps = 3, loadValue = 205.0, isCompleted = true),
            SetEntry(reps = 2, loadValue = 100.0, loadUnit = "kg", isCompleted = true),
        )
        val best = OneRepMaxEstimator.best(sets, true)
        assertEquals(WeightUnit.KG, best?.unit)
        assertEquals("107 kg", best?.text)
        assertNull(OneRepMaxEstimator.best(sets, false))
    }

    // Progress fixtures

    private fun reps(count: Int, reps: Int, load: Double? = null, lastRpe: Double? = null): List<SetEntry> =
        (0 until count).map { index ->
            SetEntry(kind = SetKind.REPS, reps = reps, loadValue = load, rpe = if (index == count - 1) lastRpe else null, isCompleted = true)
        }

    private fun slot(
        id: String,
        key: String,
        name: String,
        pattern: MovementPattern,
        sets: List<SetEntry> = emptyList(),
        text: String = "",
        planned: String? = null,
    ) = ProgressSlot(
        id = id,
        position = 1,
        movementKey = key,
        movementName = name,
        pattern = pattern.key,
        plannedMovementKey = planned,
        loadText = text.ifEmpty { SetSummaryFormatter.summary(sets) },
        sets = sets,
    )

    private val sessions = listOf(
        ProgressSession("s1", "w1", "Squat + press", date(2026, 12, 21), "home", slots = listOf(
            slot("s1a", "back_squat", "Back squat", MovementPattern.SQUAT, reps(3, 5, 205.0, lastRpe = 8.0), planned = "back_squat"),
            slot("s1b", "row", "Row", MovementPattern.MONOSTRUCTURAL,
                listOf(SetEntry(kind = SetKind.DISTANCE, durationSeconds = 230, distanceMeters = 1000.0, isCompleted = true)), planned = "row"),
        )),
        ProgressSession("s2", "w2", "Hotel session", date(2026, 12, 14), "hotel", slots = listOf(
            slot("s2a", "goblet_squat", "Goblet squat", MovementPattern.SQUAT, reps(3, 10, 50.0), planned = "back_squat"),
            slot("s2b", "run", "Run", MovementPattern.MONOSTRUCTURAL,
                listOf(SetEntry(kind = SetKind.DISTANCE, durationSeconds = 540, distanceMeters = 1609.344, isCompleted = true)), planned = "row"),
        )),
        ProgressSession("s3", "w3", "Squat + pull", date(2026, 12, 7), "home", slots = listOf(
            slot("s3a", "back_squat", "Back squat", MovementPattern.SQUAT, reps(3, 5, 200.0), planned = "back_squat"),
            slot("s3b", "pull_up", "Pull-up", MovementPattern.PULL,
                listOf(8, 7, 6).map { SetEntry(kind = SetKind.REPS, reps = it, isCompleted = true) }, planned = "pull_up"),
        )),
        ProgressSession("s4", "w4", "Strength", date(2026, 11, 2), null, slots = listOf(
            slot("s4a", "back_squat", "Back squat", MovementPattern.SQUAT, text = "3×5 @ 185 lb"),
            slot("s4b", "row", "Row", MovementPattern.MONOSTRUCTURAL, text = "3:58"),
        )),
        ProgressSession("s5", "w5", "Hinge", date(2026, 10, 26), "gone", slots = listOf(
            slot("s5a", "deadlift", "Deadlift", MovementPattern.HINGE, reps(3, 5, 275.0), planned = "deadlift"),
        )),
        ProgressSession("s6", "w6", "Hinge", date(2026, 6, 1), "home", slots = listOf(
            slot("s6a", "deadlift", "Deadlift", MovementPattern.HINGE, reps(1, 5, 225.0), planned = "deadlift"),
        )),
    )

    private fun apply(filter: ProgressFilter, list: List<ProgressSession> = sessions) =
        ProgressService.apply(filter, list, gymNames.keys, now, zone)

    private fun ids(filter: ProgressFilter) = apply(filter).map { it.id }

    @Test
    fun gymFilterIncludesDeletedAndUnknownGyms() {
        assertEquals(listOf("s1", "s2", "s3", "s4", "s5", "s6"), ids(ProgressFilter(ProgressGymFilter.All, ProgressRange.ALL)))
        assertEquals(listOf("s1", "s3", "s6"), ids(ProgressFilter(ProgressGymFilter.Gym("home"), ProgressRange.ALL)))
        assertEquals(listOf("s2"), ids(ProgressFilter(ProgressGymFilter.Gym("hotel"), ProgressRange.ALL)))
        assertEquals(listOf("s5"), ids(ProgressFilter(ProgressGymFilter.Deleted, ProgressRange.ALL)))
        assertEquals(listOf("s4"), ids(ProgressFilter(ProgressGymFilter.Unknown, ProgressRange.ALL)))
    }

    @Test
    fun gymOptionsAddDeletedAndUnknownOnlyWhenNeeded() {
        assertEquals(
            listOf("All gyms", "Home Garage", "Hotel Downtown", "Deleted gym", "Unknown gym"),
            ProgressService.gymOptions(sessions, gymNames).map { it.label },
        )
        assertEquals(
            listOf("All gyms", "Home Garage", "Hotel Downtown"),
            ProgressService.gymOptions(sessions.take(3), gymNames).map { it.label },
        )
        assertEquals("Deleted gym", ProgressService.gymLabel("gone", gymNames))
        assertEquals("Unknown gym", ProgressService.gymLabel(null, gymNames))
    }

    @Test
    fun rangesStartOnMondayWeeksAndCalendarMonths() {
        assertEquals(listOf("s1", "s2", "s3", "s4"), ids(ProgressFilter(range = ProgressRange.EIGHT_WEEKS)))
        assertEquals(listOf("s1", "s2", "s3", "s4", "s5"), ids(ProgressFilter(range = ProgressRange.SIX_MONTHS)))
        assertEquals(date(2026, 11, 2, hour = 0), ProgressRange.EIGHT_WEEKS.start(now, zone))
    }

    @Test
    fun patternFilterKeepsOnlyMatchingSlots() {
        assertEquals(listOf("s5", "s6"), apply(ProgressFilter(range = ProgressRange.ALL, pattern = MovementPattern.HINGE)).map { it.id })
        val conditioning = apply(ProgressFilter(range = ProgressRange.ALL, pattern = MovementPattern.MONOSTRUCTURAL))
        assertEquals(listOf("s1", "s2", "s4"), conditioning.map { it.id })
        assertEquals(listOf(1, 1, 1), conditioning.map { it.slots.size })
    }

    @Test
    fun boardRecordsAndOrder() {
        val board = ProgressService.board(sessions, barbellKeys)
        assertEquals(listOf("back_squat", "row", "goblet_squat", "run", "pull_up", "deadlift"), board.map { it.movementKey })

        val squat = board[0]
        assertEquals("205 lb", squat.bestLoad?.text)
        assertEquals("253 lb", squat.bestOneRepMax?.text)
        assertEquals("5 × 205 lb", squat.mostReps?.text)
        assertEquals(3, squat.entryCount)
        assertEquals(false, squat.bestLoad?.isEstimated)

        val goblet = board.first { it.movementKey == "goblet_squat" }
        assertNull(goblet.bestOneRepMax)
        assertEquals("50 lb", goblet.bestLoad?.text)
        assertEquals("10 × 50 lb", goblet.mostReps?.text)

        val pullUp = board.first { it.movementKey == "pull_up" }
        assertNull(pullUp.bestLoad)
        assertEquals("8 reps", pullUp.mostReps?.text)

        assertEquals("3:50 · 1000 m", board.first { it.movementKey == "row" }.fastestTime?.text)
        assertEquals("9:00 · 1 mile", board.first { it.movementKey == "run" }.fastestTime?.text)
        assertEquals("321 lb", board.first { it.movementKey == "deadlift" }.bestOneRepMax?.text)
    }

    @Test
    fun legacyRowsAreMarkedEstimated() {
        val unknown = apply(ProgressFilter(ProgressGymFilter.Unknown, ProgressRange.ALL))
        val board = ProgressService.board(unknown, barbellKeys)
        val squat = board.first { it.movementKey == "back_squat" }
        assertEquals("185 lb", squat.bestLoad?.text)
        assertEquals(true, squat.bestLoad?.isEstimated)
        assertEquals(true, squat.bestOneRepMax?.isEstimated)
        assertEquals("3:58", board.first { it.movementKey == "row" }.fastestTime?.text)

        val lines = ProgressService.topLines(unknown[0])
        assertEquals(listOf("3×5 @ 185 lb", "3:58"), lines.map { it.summary })
        assertEquals(listOf(true, true), lines.map { it.isFromNotes })
    }

    @Test
    fun adaptedOnlyWhenThePlannedMovementDiffers() {
        assertTrue(sessions[1].slots[0].isAdapted)
        assertFalse(sessions[0].slots[0].isAdapted)
        assertFalse(sessions[3].slots[0].isAdapted)
    }

    @Test
    fun historyGroupsByMondayWeekNewestFirst() {
        val groups = ProgressService.history(sessions, zone)
        assertEquals(
            listOf(
                LocalDate.of(2026, 12, 21), LocalDate.of(2026, 12, 14), LocalDate.of(2026, 12, 7),
                LocalDate.of(2026, 11, 2), LocalDate.of(2026, 10, 26), LocalDate.of(2026, 6, 1),
            ),
            groups.map { it.weekStart },
        )
        assertEquals(listOf("s1"), groups.first().sessions.map { it.id })
    }

    @Test
    fun weeklyVolumeBucketsOnMondayWeeks() {
        val filtered = apply(ProgressFilter(range = ProgressRange.EIGHT_WEEKS))
        val weeks = ProgressService.weeklyVolume(filtered, ProgressRange.EIGHT_WEEKS.start(now, zone), now, zone)
        assertEquals(8, weeks.size)
        assertEquals(LocalDate.of(2026, 11, 2), weeks.first().weekStart)
        assertEquals(LocalDate.of(2026, 12, 21), weeks.last().weekStart)
        assertEquals(mapOf("squat" to 3, "monostructural" to 1), weeks[7].setsByPattern)
        assertEquals(mapOf("squat" to 3, "monostructural" to 1), weeks[6].setsByPattern)
        assertEquals(mapOf("squat" to 3, "pull" to 3), weeks[5].setsByPattern)
        assertEquals(mapOf("squat" to 3, "monostructural" to 1), weeks[0].setsByPattern)
        assertEquals(0, weeks[1].total)
    }

    @Test
    fun weeklyRPEAveragesLoggedEffortByMondayWeek() {
        val filtered = apply(ProgressFilter(range = ProgressRange.EIGHT_WEEKS))
        val weeks = ProgressService.weeklyRPE(filtered, ProgressRange.EIGHT_WEEKS.start(now, zone), now, zone)
        assertEquals(8, weeks.size)
        assertEquals(LocalDate.of(2026, 12, 21), weeks.last().weekStart)
        assertEquals(8.0, weeks.last().average!!, 0.001)
        assertEquals(1, weeks.last().setCount)
        assertNull(weeks[6].average)
        assertEquals(0, weeks[6].setCount)
    }

    @Test
    fun rpeByMovementIgnoresSetsWithoutEffort() {
        val rows = ProgressService.rpeByMovement(sessions)
        assertEquals(listOf("back_squat"), rows.map { it.movementKey })
        assertEquals(8.0, rows.first().average, 0.001)
        assertEquals(1, rows.first().setCount)
        assertTrue(ProgressService.rpeByMovement(emptyList()).isEmpty())
    }

    @Test
    fun weeklyVolumeIsCappedForAllTime() {
        val weeks = ProgressService.weeklyVolume(sessions, null, now, zone)
        assertEquals(ProgressService.MAX_VOLUME_WEEKS, weeks.size)
        assertEquals(LocalDate.of(2026, 12, 21), weeks.last().weekStart)
    }

    @Test
    fun weekSummaryUsesThisWeekAndMeasuredTimeOnly() {
        val planned = listOf(
            ProgressPlannedDay(date(2026, 12, 21, hour = 0), isRestDay = false, isCompleted = true),
            ProgressPlannedDay(date(2026, 12, 22, hour = 0), isRestDay = true, isCompleted = false),
            ProgressPlannedDay(date(2026, 12, 23, hour = 0), isRestDay = false, isCompleted = false),
            ProgressPlannedDay(date(2026, 12, 24, hour = 0), isRestDay = false, isCompleted = false),
            ProgressPlannedDay(date(2026, 12, 14, hour = 0), isRestDay = false, isCompleted = true),
        )
        assertEquals(
            ProgressWeekSummary(sessionsDone = 1, sessionsPlanned = 3, completedSets = 4, conditioningMinutes = 4),
            ProgressService.weekSummary(sessions, planned, now, zone),
        )
    }

    @Test
    fun movementDetailPicksAMetricPerMovement() {
        val squat = ProgressService.detail("back_squat", sessions, barbellKeys)!!
        assertEquals(ProgressMetric.ESTIMATED_ONE_REP_MAX, squat.metric)
        assertEquals(listOf("s4a", "s3a", "s1a"), squat.points.map { it.id })
        assertEquals(listOf(true, false, false), squat.points.map { it.isEstimated })
        assertEquals(252.8333, squat.points.last().value, 0.001)
        assertEquals(listOf("s1", "s3", "s4"), squat.recent.map { it.sessionId })
        assertEquals(WeightUnit.LB, squat.unit)

        assertEquals(ProgressMetric.TOP_SET_LOAD, ProgressService.detail("goblet_squat", sessions, barbellKeys)?.metric)
        val pullUp = ProgressService.detail("pull_up", sessions, barbellKeys)!!
        assertEquals(ProgressMetric.BEST_REPS, pullUp.metric)
        assertEquals(listOf(8.0), pullUp.points.map { it.value })
        val row = ProgressService.detail("row", sessions, barbellKeys)!!
        assertEquals(ProgressMetric.TIME, row.metric)
        assertEquals(listOf(238.0, 230.0), row.points.map { it.value })
        assertEquals("3:50", row.valueText(230.0))
        assertNull(ProgressService.detail("missing", sessions, barbellKeys))
    }

    @Test
    fun recentListIsLimitedToTen() {
        val many = (0 until 12).map { index ->
            ProgressSession(
                "m$index", "w", "Squat", date(2026, 12, 1 + index), "home",
                slots = listOf(slot("m${index}a", "back_squat", "Back squat", MovementPattern.SQUAT, reps(1, 5, 100.0 + index))),
            )
        }
        val detail = ProgressService.detail("back_squat", many, barbellKeys)!!
        assertEquals(10, detail.recent.size)
        assertEquals("m11", detail.recent.first().sessionId)
        assertEquals(12, detail.points.size)
    }
}
