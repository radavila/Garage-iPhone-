package com.sweatbuddy.app

import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.domain.ConditioningEvent
import com.sweatbuddy.app.domain.ConditioningMode
import com.sweatbuddy.app.domain.ConditioningPhase
import com.sweatbuddy.app.domain.ConditioningRun
import com.sweatbuddy.app.domain.ConditioningTimer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same table as iPhone `ConditioningTimerTests`. */
class ConditioningTimerParityTest {
    private val start = 1_800_000_000.0

    private fun at(seconds: Double) = start + seconds

    @Test
    fun modeLabelsStayDescriptive() {
        assertEquals("Intervals", ConditioningMode.INTERVALS.label)
        assertEquals("As many rounds as possible", ConditioningMode.AS_MANY_ROUNDS.label)
        assertEquals("For time", ConditioningMode.FOR_TIME.label)
        ConditioningMode.entries.forEach { mode ->
            assertFalse(mode.label.contains("AMRAP", ignoreCase = true))
            assertFalse(mode.label.contains("CrossFit", ignoreCase = true))
        }
    }

    @Test
    fun intervalsAdvanceWorkThenRestThenFinish() {
        var run = ConditioningTimer.start(ConditioningRun(workSeconds = 40, restSeconds = 20, rounds = 2), start)
        assertEquals(ConditioningPhase.WORK, run.phase)
        assertEquals(40, ConditioningTimer.displaySeconds(run, start))

        var tick = ConditioningTimer.tick(run, at(37.0))
        assertEquals(ConditioningEvent.CUE, tick.event)
        assertEquals(3, tick.cueSecond)
        tick = ConditioningTimer.tick(tick.run, at(40.0))
        assertEquals(ConditioningEvent.PHASE_CHANGED, tick.event)
        assertEquals(ConditioningPhase.REST, tick.run.phase)
        assertEquals(1, tick.run.completedRounds)

        tick = ConditioningTimer.tick(tick.run, at(60.0))
        assertEquals(ConditioningPhase.WORK, tick.run.phase)
        assertEquals(2, tick.run.currentRound)

        tick = ConditioningTimer.tick(tick.run, at(100.0))
        assertEquals(ConditioningEvent.FINISHED, tick.event)
        assertEquals("2/2 rounds", tick.run.scoreLine)
        assertEquals("Intervals · 2/2 rounds", tick.run.historyLine)
        run = tick.run
        assertEquals(ConditioningPhase.FINISHED, run.phase)
    }

    @Test
    fun asManyRoundsCountsAndSavesPartialReps() {
        var run = ConditioningTimer.start(ConditioningRun(mode = ConditioningMode.AS_MANY_ROUNDS, capSeconds = 60), start)
        var (next, applied) = ConditioningTimer.roundDone(run, expectedRound = 0)
        assertTrue(applied)
        run = next
        val stale = ConditioningTimer.roundDone(run, expectedRound = 0)
        assertFalse(stale.second)
        next = ConditioningTimer.roundDone(run, expectedRound = 1).first
        run = next
        assertEquals(2, run.completedRounds)

        val tick = ConditioningTimer.tick(run, at(60.0))
        assertEquals(ConditioningEvent.SCORING, tick.event)
        run = ConditioningTimer.savePartialReps(tick.run, 7, at(62.0))
        assertEquals("2 + 7", run.scoreLine)
        assertEquals("As many rounds as possible · 2 + 7", run.historyLine)
    }

    @Test
    fun forTimeCountsUpAndFinishCapturesTheClock() {
        var run = ConditioningTimer.start(ConditioningRun(mode = ConditioningMode.FOR_TIME), start)
        assertEquals(75, ConditioningTimer.displaySeconds(run, at(75.0)))
        run = ConditioningTimer.roundDone(run, 0).first
        run = ConditioningTimer.roundDone(run, 1).first
        run = ConditioningTimer.finishForTime(run, at(125.0))
        assertEquals("2:05 · 2 rounds", run.scoreLine)
    }

    @Test
    fun draftKeepsTheTimerAndOlderDraftsDecode() {
        val draft = LogDraft(conditioning = ConditioningTimer.start(ConditioningRun(), start))
        val decoded = LogDraft.decode(draft.encode())
        assertEquals(ConditioningPhase.WORK, decoded?.conditioning?.phase)
        assertNull(LogDraft.decode("""{"version":1,"scoreText":"","slots":[]}""")?.conditioning)
    }
}
