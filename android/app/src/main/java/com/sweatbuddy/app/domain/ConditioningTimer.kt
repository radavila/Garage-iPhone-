package com.sweatbuddy.app.domain

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlin.math.max
import kotlin.math.min

/** Conditioning timer modes. User-facing labels stay descriptive. */
@Serializable
enum class ConditioningMode(val label: String) {
    @SerialName("intervals") INTERVALS("Intervals"),
    @SerialName("asManyRounds") AS_MANY_ROUNDS("As many rounds as possible"),
    @SerialName("forTime") FOR_TIME("For time"),
}

@Serializable
enum class ConditioningPhase {
    @SerialName("idle") IDLE,
    @SerialName("work") WORK,
    @SerialName("rest") REST,
    @SerialName("running") RUNNING,
    @SerialName("scoring") SCORING,
    @SerialName("finished") FINISHED,
}

/** One conditioning clock, saved on the Log draft. Times are epoch seconds. */
@Serializable
data class ConditioningRun(
    val mode: ConditioningMode = ConditioningMode.INTERVALS,
    val workSeconds: Int = 40,
    val restSeconds: Int = 20,
    val rounds: Int = 8,
    val capSeconds: Int = 12 * 60,
    val phase: ConditioningPhase = ConditioningPhase.IDLE,
    val currentRound: Int = 1,
    val completedRounds: Int = 0,
    val partialReps: Int = 0,
    val startedAt: Double? = null,
    val phaseStartedAt: Double? = null,
    val phaseEndsAt: Double? = null,
    val finishedAt: Double? = null,
    val lastCueRemaining: Int = -1,
) {
    val isActive: Boolean get() = phase != ConditioningPhase.IDLE && phase != ConditioningPhase.FINISHED
    val showsRoundDone: Boolean
        get() = phase == ConditioningPhase.RUNNING &&
            (mode == ConditioningMode.AS_MANY_ROUNDS || mode == ConditioningMode.FOR_TIME)

    val scoreLine: String? get() = ConditioningTimer.scoreLine(this)

    val historyLine: String?
        get() = scoreLine?.let { "${mode.label} · $it" }
}

enum class ConditioningEvent { NONE, PHASE_CHANGED, CUE, SCORING, FINISHED }

data class ConditioningTick(val run: ConditioningRun, val event: ConditioningEvent, val cueSecond: Int? = null)

/** Pure conditioning timer. iPhone mirrors these rules in `ConditioningTimer.swift`. */
object ConditioningTimer {
    const val MIN_SECONDS = 1
    const val MAX_SECONDS = 60 * 60
    const val MIN_ROUNDS = 1
    const val MAX_ROUNDS = 30

    fun clampedSeconds(value: Int): Int = min(max(value, MIN_SECONDS), MAX_SECONDS)

    fun clampedRounds(value: Int): Int = min(max(value, MIN_ROUNDS), MAX_ROUNDS)

    fun setup(run: ConditioningRun): ConditioningRun = run.copy(
        workSeconds = clampedSeconds(run.workSeconds),
        restSeconds = clampedSeconds(run.restSeconds),
        rounds = clampedRounds(run.rounds),
        capSeconds = clampedSeconds(run.capSeconds),
    )

    fun start(run: ConditioningRun, now: Double): ConditioningRun {
        val next = setup(run).copy(
            startedAt = now,
            phaseStartedAt = now,
            finishedAt = null,
            completedRounds = 0,
            partialReps = 0,
            currentRound = 1,
            lastCueRemaining = -1,
        )
        return when (next.mode) {
            ConditioningMode.INTERVALS -> next.copy(phase = ConditioningPhase.WORK, phaseEndsAt = now + next.workSeconds)
            ConditioningMode.AS_MANY_ROUNDS -> next.copy(phase = ConditioningPhase.RUNNING, phaseEndsAt = now + next.capSeconds)
            ConditioningMode.FOR_TIME -> next.copy(phase = ConditioningPhase.RUNNING, phaseEndsAt = null)
        }
    }

    fun tick(run: ConditioningRun, now: Double): ConditioningTick {
        if (run.phase == ConditioningPhase.IDLE || run.phase == ConditioningPhase.FINISHED || run.phase == ConditioningPhase.SCORING) {
            return ConditioningTick(run, ConditioningEvent.NONE)
        }
        var next = run
        var event = ConditioningEvent.NONE
        var steps = 0
        while (steps < 64) {
            val endsAt = next.phaseEndsAt ?: break
            if (endsAt > now || next.phase == ConditioningPhase.FINISHED || next.phase == ConditioningPhase.SCORING) break
            next = advancePhase(next, endsAt)
            if (next.phase == ConditioningPhase.FINISHED) return ConditioningTick(next, ConditioningEvent.FINISHED)
            if (next.phase == ConditioningPhase.SCORING) return ConditioningTick(next, ConditioningEvent.SCORING)
            event = ConditioningEvent.PHASE_CHANGED
            steps += 1
        }
        val remaining = displaySeconds(next, now)
        if (next.mode != ConditioningMode.FOR_TIME && remaining in 1..3 && remaining != next.lastCueRemaining) {
            return ConditioningTick(next.copy(lastCueRemaining = remaining), ConditioningEvent.CUE, remaining)
        }
        return ConditioningTick(next, event)
    }

    fun roundDone(run: ConditioningRun, expectedRound: Int? = null): Pair<ConditioningRun, Boolean> {
        if (!run.showsRoundDone) return run to false
        if (expectedRound != null && expectedRound != run.completedRounds) return run to false
        return run.copy(
            completedRounds = run.completedRounds + 1,
            currentRound = run.completedRounds + 2,
            lastCueRemaining = -1,
        ) to true
    }

    fun finishForTime(run: ConditioningRun, now: Double): ConditioningRun {
        if (run.mode != ConditioningMode.FOR_TIME || run.phase != ConditioningPhase.RUNNING) return run
        return run.copy(phase = ConditioningPhase.FINISHED, finishedAt = now, phaseEndsAt = null)
    }

    fun savePartialReps(run: ConditioningRun, reps: Int, now: Double): ConditioningRun {
        if (run.mode != ConditioningMode.AS_MANY_ROUNDS || run.phase != ConditioningPhase.SCORING) return run
        return run.copy(
            partialReps = max(0, reps),
            phase = ConditioningPhase.FINISHED,
            finishedAt = now,
            phaseEndsAt = null,
        )
    }

    fun stop(run: ConditioningRun, now: Double): ConditioningRun {
        if (!run.isActive && run.phase != ConditioningPhase.SCORING) return run
        var completed = run.completedRounds
        if (run.mode == ConditioningMode.INTERVALS && (run.phase == ConditioningPhase.WORK || run.phase == ConditioningPhase.REST)) {
            completed = max(completed, run.currentRound - if (run.phase == ConditioningPhase.WORK) 1 else 0)
        }
        return run.copy(completedRounds = completed, phase = ConditioningPhase.FINISHED, finishedAt = now, phaseEndsAt = null)
    }

    fun displaySeconds(run: ConditioningRun, now: Double): Int {
        return when (run.mode) {
            ConditioningMode.FOR_TIME -> {
                val start = run.startedAt ?: now
                val end = run.finishedAt ?: now
                max(0, (end - start).toInt())
            }
            ConditioningMode.INTERVALS, ConditioningMode.AS_MANY_ROUNDS -> {
                if (run.phase == ConditioningPhase.FINISHED || run.phase == ConditioningPhase.SCORING) return 0
                val endsAt = run.phaseEndsAt ?: return 0
                max(0, kotlin.math.ceil(endsAt - now).toInt())
            }
        }
    }

    fun scoreLine(run: ConditioningRun): String? {
        if (run.phase != ConditioningPhase.FINISHED && run.phase != ConditioningPhase.SCORING) return null
        return when (run.mode) {
            ConditioningMode.INTERVALS -> "${run.completedRounds}/${run.rounds} rounds"
            ConditioningMode.AS_MANY_ROUNDS ->
                if (run.partialReps > 0) "${run.completedRounds} + ${run.partialReps}" else "${run.completedRounds} rounds"
            ConditioningMode.FOR_TIME -> {
                val elapsed = displaySeconds(run, run.finishedAt ?: run.startedAt ?: 0.0)
                val clock = SetNumberFormat.clock(elapsed)
                if (run.completedRounds > 0) "$clock · ${run.completedRounds} rounds" else clock
            }
        }
    }

    fun dotCount(run: ConditioningRun): Int = when (run.mode) {
        ConditioningMode.INTERVALS -> run.rounds
        ConditioningMode.AS_MANY_ROUNDS, ConditioningMode.FOR_TIME -> min(max(run.completedRounds + 1, 1), MAX_ROUNDS)
    }

    private fun advancePhase(run: ConditioningRun, endedAt: Double): ConditioningRun {
        val cleared = run.copy(lastCueRemaining = -1)
        return when (cleared.mode) {
            ConditioningMode.INTERVALS -> when (cleared.phase) {
                ConditioningPhase.WORK -> {
                    val completed = cleared.currentRound
                    if (cleared.currentRound >= cleared.rounds) {
                        cleared.copy(
                            completedRounds = completed,
                            phase = ConditioningPhase.FINISHED,
                            finishedAt = endedAt,
                            phaseEndsAt = null,
                        )
                    } else {
                        cleared.copy(
                            completedRounds = completed,
                            phase = ConditioningPhase.REST,
                            phaseStartedAt = endedAt,
                            phaseEndsAt = endedAt + cleared.restSeconds,
                        )
                    }
                }
                ConditioningPhase.REST -> cleared.copy(
                    currentRound = cleared.currentRound + 1,
                    phase = ConditioningPhase.WORK,
                    phaseStartedAt = endedAt,
                    phaseEndsAt = endedAt + cleared.workSeconds,
                )
                else -> cleared
            }
            ConditioningMode.AS_MANY_ROUNDS -> cleared.copy(
                phase = ConditioningPhase.SCORING,
                phaseEndsAt = null,
                finishedAt = endedAt,
            )
            ConditioningMode.FOR_TIME -> cleared
        }
    }
}
