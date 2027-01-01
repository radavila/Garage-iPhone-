package com.sweatbuddy.app

import com.sweatbuddy.app.domain.MondayAdjustmentKind
import com.sweatbuddy.app.domain.MondayReviewService
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.ProgressPlannedDay
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.ProgressSession
import com.sweatbuddy.app.domain.ProgressSlot
import com.sweatbuddy.app.domain.ProgressWeekSummary
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.WarmUpStatus
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

/** Same tables as iPhone `MondayReviewTests`. */
class MondayReviewParityTest {
    private val zone: ZoneId = ZoneId.of("UTC")

    private fun millis(year: Int, month: Int, day: Int, hour: Int = 8): Long =
        ZonedDateTime.of(year, month, day, hour, 0, 0, 0, zone).toInstant().toEpochMilli()

    private val monday = millis(2026, 12, 28)

    private fun reps(count: Int, reps: Int, load: Double, rpe: Double? = null): List<SetEntry> =
        (0 until count).map { index ->
            SetEntry(kind = com.sweatbuddy.app.domain.SetKind.REPS, reps = reps, loadValue = load, rpe = if (index == count - 1) rpe else null, isCompleted = true)
        }

    private fun slot(id: String, key: String, name: String, pattern: MovementPattern, load: Double, rpe: Double? = 7.0) =
        ProgressSlot(id, 1, key, name, pattern.key, loadText = "3×5 @ ${load.toInt()} lb", sets = reps(3, 5, load, rpe))

    @Test
    fun reviewWeekIsLastMondayWeekAndReusesWeekSummary() {
        assertTrue(MondayReviewService.isMonday(monday, zone))
        assertEquals(LocalDate.of(2026, 12, 21), MondayReviewService.reviewWeekStart(monday, zone))
        val sessions = listOf(
            ProgressSession("s1", "w1", "Squat", millis(2026, 12, 21, 18), null, slots = listOf(slot("a", "back_squat", "Back squat", MovementPattern.SQUAT, 205.0))),
        )
        val planned = listOf(
            ProgressPlannedDay(millis(2026, 12, 21, 0), false, true),
            ProgressPlannedDay(millis(2026, 12, 23, 0), false, false),
            ProgressPlannedDay(millis(2026, 12, 28, 0), false, false),
        )
        val expected = ProgressService.weekSummary(sessions, planned, millis(2026, 12, 24, 12), zone)
        val review = MondayReviewService.build(sessions, planned, 4, monday, zone)
        assertEquals(expected, review.summary)
        assertEquals(1, review.summary.sessionsDone)
        assertEquals(2, review.summary.sessionsPlanned)
        assertEquals(3, review.patterns.first().sets)
    }

    @Test
    fun twoMissedSessionsProposeDroppingDays() {
        val summary = ProgressWeekSummary(3, 5, 12, 0)
        val adjustment = MondayReviewService.propose(summary, 5, 7.0, emptyList(), emptyList())
        assertEquals(MondayAdjustmentKind.DropDays(5, 3, 2), adjustment.kind)
        assertEquals("Two missed sessions — dropping to 3 days this week?", adjustment.title)
    }

    @Test
    fun completedEasyWeekProposesAddFivePoundsToSquat() {
        val sessions = listOf(
            ProgressSession("s1", "w1", "Squat", millis(2026, 12, 21, 18), null, slots = listOf(slot("a", "back_squat", "Back squat", MovementPattern.SQUAT, 205.0))),
        )
        val summary = ProgressWeekSummary(4, 4, 3, 0)
        val adjustment = MondayReviewService.propose(summary, 4, 7.0, emptyList(), sessions)
        assertEquals(MondayAdjustmentKind.AddLoad("back_squat", "Back squat", 5.0), adjustment.kind)
        assertEquals("Add 5 lb to back squat top set", adjustment.title)
    }

    @Test
    fun highEffortHoldsLoads() {
        val sessions = listOf(
            ProgressSession("s1", "w1", "Squat", millis(2026, 12, 21, 18), null, slots = listOf(slot("a", "back_squat", "Back squat", MovementPattern.SQUAT, 205.0, 9.0))),
        )
        val adjustment = MondayReviewService.propose(ProgressWeekSummary(4, 4, 8, 0), 4, 9.0, emptyList(), sessions)
        assertEquals(MondayAdjustmentKind.HoldLoad("Back squat"), adjustment.kind)
    }

    @Test
    fun warmUpAppearsOnlyWhenPresent() {
        val withWarmUp = listOf(
            ProgressSession(
                "s1", "w1", "Squat", millis(2026, 12, 21, 18), null,
                slots = listOf(slot("a", "back_squat", "Back squat", MovementPattern.SQUAT, 185.0)),
                warmUpStatus = WarmUpStatus.COMPLETED.key,
            ),
        )
        assertEquals(1, MondayReviewService.warmUpSummary(withWarmUp)?.completed)
        val without = listOf(ProgressSession("s2", "w2", "Squat", millis(2026, 12, 21, 18), null, slots = emptyList()))
        assertNull(MondayReviewService.warmUpSummary(without))
    }

    @Test
    fun notificationPermissionIsNeverAskedOnFirstLaunch() {
        assertFalse(MondayReviewService.shouldAskNotificationPermission(false, false))
        assertFalse(MondayReviewService.shouldAskNotificationPermission(true, false))
        assertFalse(MondayReviewService.shouldAskNotificationPermission(false, true))
        assertTrue(MondayReviewService.shouldAskNotificationPermission(true, true))
    }

    @Test
    fun bumpLoadWritesTheNewTopSet() {
        assertEquals("5×5 @ RPE 7 · 210 lb", MondayReviewService.bumpLoad("5×5 @ RPE 7", 210.0))
        assertEquals("5×5 · 210 lb", MondayReviewService.bumpLoad("5×5 · 205 lb", 210.0))
    }

    @Test
    fun newBestsCompareAgainstEarlierLogs() {
        val earlier = ProgressSession("old", "w0", "Squat", millis(2026, 12, 14, 18), null, slots = listOf(slot("o", "back_squat", "Back squat", MovementPattern.SQUAT, 195.0)))
        val week = ProgressSession("new", "w1", "Squat", millis(2026, 12, 21, 18), null, slots = listOf(slot("n", "back_squat", "Back squat", MovementPattern.SQUAT, 205.0)))
        val bests = MondayReviewService.newBests(listOf(week), listOf(earlier, week), millis(2026, 12, 21, 0))
        assertEquals(listOf("back_squat"), bests.map { it.movementKey })
        assertEquals("205 lb", bests.first().text)
    }
}
