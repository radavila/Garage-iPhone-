package com.sweatbuddy.app

import com.sweatbuddy.app.data.GuidedEvent
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.domain.ConditioningEvent
import com.sweatbuddy.app.domain.ConditioningMode
import com.sweatbuddy.app.domain.ConditioningPhase
import com.sweatbuddy.app.domain.ConditioningRun
import com.sweatbuddy.app.domain.ConditioningTimer
import com.sweatbuddy.app.domain.PrescriptionParser
import com.sweatbuddy.app.domain.TimerCueScheduler
import com.sweatbuddy.app.domain.TimerCueSettings
import com.sweatbuddy.app.domain.TimerTone
import com.sweatbuddy.app.domain.TrainingMethodology
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Same table as iPhone `TimerCueSchedulerTests`. */
class TimerCueParityTest {
    private val start = 1_800_000_000.0

    @Test
    fun defaultsMatchTheApprovedIssue() {
        val settings = TimerCueSettings.DEFAULT
        assertTrue(settings.countdownEnabled)
        assertEquals(10, settings.countdownSeconds)
        assertTrue(settings.beepsEnabled)
        assertTrue(settings.voiceEnabled)
        assertEquals(10, settings.resolvedCountdownSeconds)
        assertEquals(5, settings.copy(countdownSeconds = 5).resolvedCountdownSeconds)
        assertEquals(0, settings.copy(countdownEnabled = false).resolvedCountdownSeconds)
    }

    @Test
    fun intervalCountdownSchedulesThreeTwoOneAndGo() {
        val run = ConditioningRun(mode = ConditioningMode.INTERVALS, workSeconds = 40, restSeconds = 20, rounds = 2)
        val cues = TimerCueScheduler.conditioningSchedule(run, TimerCueSettings.DEFAULT, 10)
        assertEquals(listOf(7.0, 8.0, 9.0), cues.filter { it.tone == TimerTone.COUNTDOWN_BEEP }.map { it.offset })
        assertEquals(10.0, cues.first { it.tone == TimerTone.GO }.offset, 0.001)
        assertEquals("Go", cues.first { it.speech == "Go" }.speech)
        assertTrue(cues.any { it.speech == "Work" && it.offset == 10.0 })
        assertTrue(cues.any { it.tone == TimerTone.REST && it.offset == 50.0 })
        assertTrue(cues.any { it.speech == "Rest" && it.offset == 50.0 })
        assertTrue(cues.any { it.speech == "Last round" })
        assertEquals(TimerTone.BUZZER, cues.last().tone)
        assertEquals("Time", cues.last().speech)
    }

    @Test
    fun stationRotationSpeaksSessionMovementNames() {
        var run = ConditioningRun(mode = ConditioningMode.STATION_ROTATION, rounds = 2, stationNames = listOf("Wall ball", "Box jump"))
        run = ConditioningTimer.setup(run)
        val cues = TimerCueScheduler.conditioningSchedule(run, TimerCueSettings.DEFAULT, 10)
        assertTrue(cues.any { it.speech == "Wall ball" && it.offset == 10.0 })
        assertTrue(cues.any { it.speech == "10 seconds. Next: Box jump" && it.offset == 60.0 })
        assertTrue(cues.any { it.speech == "Box jump" && it.offset == 70.0 })
        assertTrue(cues.any { it.speech == "10 seconds. Next: Rest" && it.offset == 120.0 })
        assertTrue(cues.any { it.speech == "Rest" && it.offset == 130.0 })
        assertTrue(cues.any { it.speech == "Round 2" || it.speech == "Last round" })
        assertFalse(cues.any { it.speech.orEmpty().contains("Fight", ignoreCase = true) })
    }

    @Test
    fun injectedClockFiresOnlyDueCues() {
        var now = 100.0
        val clock = com.sweatbuddy.app.domain.TimerCueClock { now }
        val run = ConditioningRun(mode = ConditioningMode.INTERVALS, workSeconds = 20, restSeconds = 10, rounds = 1)
        val schedule = TimerCueScheduler.conditioningSchedule(run, TimerCueSettings.DEFAULT, 5)
        val fired = mutableSetOf<String>()
        now = 105.0
        val first = TimerCueScheduler.due(schedule, clock.monotonicNow() - 100.0, fired)
        assertTrue(first.any { it.tone == TimerTone.GO })
        first.forEach { fired += it.id }
        now = 122.0
        val later = TimerCueScheduler.due(schedule, clock.monotonicNow() - 100.0, fired)
        assertTrue(later.any { it.tone == TimerTone.WARNING })
        assertFalse(later.any { it.id in fired })
        now = 130.0
        assertTrue(TimerCueScheduler.playable(later, clock.monotonicNow() - 100.0).isEmpty())
    }

    @Test
    fun stoppingDuringForTimeCountdownDoesNotCountTheCountdown() {
        val run = ConditioningTimer.begin(ConditioningRun(mode = ConditioningMode.FOR_TIME), start, 10)
        val stopped = ConditioningTimer.stop(run, start + 4)
        assertEquals(ConditioningPhase.FINISHED, stopped.phase)
        assertEquals("0:00", stopped.scoreLine)
    }

    @Test
    fun stationCatchUpAdvancesPastSixtyFourSteps() {
        val run = ConditioningTimer.start(
            ConditioningRun(
                mode = ConditioningMode.STATION_ROTATION,
                rounds = 10,
                stationNames = (1..8).map { "Station $it" },
            ),
            start,
        )
        val tick = ConditioningTimer.tick(run, start + 10_000)
        assertEquals(ConditioningEvent.FINISHED, tick.event)
        assertEquals(ConditioningPhase.FINISHED, tick.run.phase)
        assertEquals(10, tick.run.completedRounds)
    }

    @Test
    fun beepsOffLeavesSpeechAndAnnouncements() {
        val settings = TimerCueSettings.DEFAULT.copy(beepsEnabled = false)
        val cues = TimerCueScheduler.conditioningSchedule(
            ConditioningRun(mode = ConditioningMode.INTERVALS, workSeconds = 20, restSeconds = 10, rounds = 1),
            settings,
            10,
        )
        assertTrue(cues.all { it.tone == null })
        assertTrue(cues.any { it.speech == "3" })
        assertTrue(cues.any { it.announce == "Go" })
    }

    @Test
    fun stationRotationAdvancesStationsThenRestsBetweenRounds() {
        var run = ConditioningTimer.start(
            ConditioningRun(mode = ConditioningMode.STATION_ROTATION, rounds = 2, stationNames = listOf("Wall ball", "Box jump")),
            start,
        )
        assertEquals(ConditioningPhase.WORK, run.phase)
        assertEquals("Wall ball", run.currentStationName)
        assertEquals(60, ConditioningTimer.displaySeconds(run, start))

        var tick = ConditioningTimer.tick(run, start + 60)
        assertEquals(ConditioningEvent.PHASE_CHANGED, tick.event)
        run = tick.run
        assertEquals("Box jump", run.currentStationName)

        tick = ConditioningTimer.tick(run, start + 120)
        run = tick.run
        assertEquals(ConditioningPhase.REST, run.phase)
        assertEquals(1, run.completedRounds)

        tick = ConditioningTimer.tick(run, start + 180)
        run = tick.run
        assertEquals(ConditioningPhase.WORK, run.phase)
        assertEquals(2, run.currentRound)
        assertEquals("Wall ball", run.currentStationName)

        tick = ConditioningTimer.tick(run, start + 300)
        assertEquals(ConditioningEvent.FINISHED, tick.event)
        assertEquals("2/2 rounds", tick.run.scoreLine)
        assertEquals("Station rotation · 2/2 rounds", tick.run.historyLine)
    }

    @Test
    fun beginCountdownThenSkipStartsWork() {
        var run = ConditioningTimer.begin(ConditioningRun(), start, 10)
        assertEquals(ConditioningPhase.COUNTDOWN, run.phase)
        assertEquals(10, ConditioningTimer.displaySeconds(run, start))
        val tick = ConditioningTimer.tick(run, start + 10)
        assertEquals(ConditioningEvent.PHASE_CHANGED, tick.event)
        assertEquals(ConditioningPhase.WORK, tick.run.phase)
        run = ConditioningTimer.skipCountdown(run, start + 2)
        assertEquals(ConditioningPhase.WORK, run.phase)
    }

    @Test
    fun timedSetCountdownHoldsWorkUntilItEnds() {
        val draft = GuidedSessionState.start(
            LogDraft(
                slots = listOf(
                    SlotLogDraft(
                        id = "slot-1",
                        position = 1,
                        movementKey = "plank",
                        movementName = "Plank",
                        pattern = "core",
                        plannedMovementKey = "plank",
                        plannedPrescription = "3×45 s",
                        loadUnit = "lb",
                        sets = PrescriptionParser.plannedSets("3×45 s"),
                    ),
                ),
            ),
        )
        val started = GuidedSessionState.startWork(draft, start, 10)
        assertEquals(start + 10, started.guided?.workCountdownEndsAt)
        assertNull(started.guided?.workEndsAt)
        val (ready, event) = GuidedSessionState.tick(started, TrainingMethodology.GENERAL_CONDITIONING, start + 10)
        assertEquals(GuidedEvent.COUNTDOWN_ENDED, event)
        assertEquals(start + 55, ready.guided?.workEndsAt)
    }

    @Test
    fun modeLabelsStayDescriptive() {
        assertEquals("Station rotation", ConditioningMode.STATION_ROTATION.label)
        ConditioningMode.entries.forEach { mode ->
            assertFalse(mode.label.contains("Fight", ignoreCase = true))
        }
    }
}
