package com.sweatbuddy.app.domain

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable
import kotlin.math.ceil
import kotlin.math.max
import kotlin.math.min

/** Conditioning timer modes. User-facing labels stay descriptive. */
@Serializable
enum class ConditioningMode(val label: String) {
    @SerialName("intervals") INTERVALS("Intervals"),
    @SerialName("asManyRounds") AS_MANY_ROUNDS("As many rounds as possible"),
    @SerialName("forTime") FOR_TIME("For time"),
    @SerialName("stationRotation") STATION_ROTATION("Station rotation"),
}

@Serializable
enum class ConditioningPhase {
    @SerialName("idle") IDLE,
    @SerialName("countdown") COUNTDOWN,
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
    val stationNames: List<String> = emptyList(),
    val stationIndex: Int = 0,
) {
    val isActive: Boolean get() = phase != ConditioningPhase.IDLE && phase != ConditioningPhase.FINISHED
    val showsRoundDone: Boolean
        get() = phase == ConditioningPhase.RUNNING &&
            (mode == ConditioningMode.AS_MANY_ROUNDS || mode == ConditioningMode.FOR_TIME)

    val scoreLine: String? get() = ConditioningTimer.scoreLine(this)

    val historyLine: String?
        get() = scoreLine?.let { "${mode.label} · $it" }

    val currentStationName: String get() = ConditioningTimer.stationName(this, stationIndex)
}

enum class ConditioningEvent { NONE, PHASE_CHANGED, CUE, SCORING, FINISHED }

data class ConditioningTick(val run: ConditioningRun, val event: ConditioningEvent, val cueSecond: Int? = null)

/** Pure conditioning timer. iPhone mirrors these rules in `ConditioningTimer.swift`. */
object ConditioningTimer {
    const val MIN_SECONDS = 1
    const val MAX_SECONDS = 60 * 60
    const val MIN_ROUNDS = 1
    const val MAX_ROUNDS = 30
    const val STATION_WORK_SECONDS = 60
    const val STATION_REST_SECONDS = 60
    const val STATION_DEFAULT_ROUNDS = 3

    fun clampedSeconds(value: Int): Int = min(max(value, MIN_SECONDS), MAX_SECONDS)

    fun clampedRounds(value: Int): Int = min(max(value, MIN_ROUNDS), MAX_ROUNDS)

    fun sanitizedStations(names: List<String>): List<String> {
        val cleaned = names.map { it.trim() }.filter { it.isNotEmpty() }
        return cleaned.ifEmpty { listOf("Station") }
    }

    fun stationName(run: ConditioningRun, index: Int): String {
        val names = sanitizedStations(run.stationNames)
        return names.getOrElse(index) { names[0] }
    }

    fun stationCount(run: ConditioningRun): Int = sanitizedStations(run.stationNames).size

    fun setup(run: ConditioningRun): ConditioningRun {
        val stations = sanitizedStations(run.stationNames)
        val base = run.copy(
            workSeconds = clampedSeconds(run.workSeconds),
            restSeconds = clampedSeconds(run.restSeconds),
            rounds = clampedRounds(run.rounds),
            capSeconds = clampedSeconds(run.capSeconds),
            stationNames = stations,
            stationIndex = run.stationIndex.coerceIn(0, max(stations.size - 1, 0)),
        )
        return if (base.mode == ConditioningMode.STATION_ROTATION) {
            base.copy(workSeconds = STATION_WORK_SECONDS, restSeconds = STATION_REST_SECONDS)
        } else {
            base
        }
    }

    fun start(run: ConditioningRun, now: Double): ConditioningRun {
        val next = setup(run).copy(
            startedAt = now,
            phaseStartedAt = now,
            finishedAt = null,
            completedRounds = 0,
            partialReps = 0,
            currentRound = 1,
            lastCueRemaining = -1,
            stationIndex = 0,
        )
        return when (next.mode) {
            ConditioningMode.INTERVALS, ConditioningMode.STATION_ROTATION ->
                next.copy(phase = ConditioningPhase.WORK, phaseEndsAt = now + next.workSeconds)
            ConditioningMode.AS_MANY_ROUNDS -> next.copy(phase = ConditioningPhase.RUNNING, phaseEndsAt = now + next.capSeconds)
            ConditioningMode.FOR_TIME -> next.copy(phase = ConditioningPhase.RUNNING, phaseEndsAt = null)
        }
    }

    fun begin(run: ConditioningRun, now: Double, countdownSeconds: Int): ConditioningRun {
        val length = if (countdownSeconds == 5 || countdownSeconds == 10) countdownSeconds else 0
        if (length <= 0) return start(run, now)
        return setup(run).copy(
            startedAt = now,
            phaseStartedAt = now,
            finishedAt = null,
            completedRounds = 0,
            partialReps = 0,
            currentRound = 1,
            lastCueRemaining = -1,
            stationIndex = 0,
            phase = ConditioningPhase.COUNTDOWN,
            phaseEndsAt = now + length,
        )
    }

    fun skipCountdown(run: ConditioningRun, now: Double): ConditioningRun {
        if (run.phase != ConditioningPhase.COUNTDOWN) return run
        return start(run, now).copy(stationNames = run.stationNames)
    }

    fun tick(run: ConditioningRun, now: Double): ConditioningTick {
        if (run.phase == ConditioningPhase.IDLE || run.phase == ConditioningPhase.FINISHED || run.phase == ConditioningPhase.SCORING) {
            return ConditioningTick(run, ConditioningEvent.NONE)
        }
        var next = run
        var event = ConditioningEvent.NONE
        var steps = 0
        while (steps < 4096) {
            val endsAt = next.phaseEndsAt ?: break
            if (endsAt > now || next.phase == ConditioningPhase.FINISHED || next.phase == ConditioningPhase.SCORING) break
            if (next.phase == ConditioningPhase.COUNTDOWN) {
                next = start(next, endsAt)
                event = ConditioningEvent.PHASE_CHANGED
                steps += 1
                continue
            }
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
        val started = if (run.phase == ConditioningPhase.COUNTDOWN) now else run.startedAt
        var completed = run.completedRounds
        if ((run.mode == ConditioningMode.INTERVALS || run.mode == ConditioningMode.STATION_ROTATION) &&
            (run.phase == ConditioningPhase.WORK || run.phase == ConditioningPhase.REST)
        ) {
            completed = max(completed, run.currentRound - if (run.phase == ConditioningPhase.WORK) 1 else 0)
        }
        return run.copy(
            startedAt = started,
            phaseStartedAt = if (run.phase == ConditioningPhase.COUNTDOWN) now else run.phaseStartedAt,
            completedRounds = completed,
            phase = ConditioningPhase.FINISHED,
            finishedAt = now,
            phaseEndsAt = null,
        )
    }

    fun displaySeconds(run: ConditioningRun, now: Double): Int {
        return when (run.mode) {
            ConditioningMode.FOR_TIME -> {
                if (run.phase == ConditioningPhase.COUNTDOWN) {
                    val endsAt = run.phaseEndsAt ?: return 0
                    return max(0, ceil(endsAt - now).toInt())
                }
                val start = run.startedAt ?: now
                val end = run.finishedAt ?: now
                val phaseStart = run.phaseStartedAt
                if (run.phase == ConditioningPhase.RUNNING && phaseStart != null && phaseStart > start) {
                    max(0, (end - phaseStart).toInt())
                } else {
                    max(0, (end - start).toInt())
                }
            }
            ConditioningMode.INTERVALS, ConditioningMode.AS_MANY_ROUNDS, ConditioningMode.STATION_ROTATION -> {
                if (run.phase == ConditioningPhase.FINISHED || run.phase == ConditioningPhase.SCORING) return 0
                val endsAt = run.phaseEndsAt ?: return 0
                max(0, ceil(endsAt - now).toInt())
            }
        }
    }

    fun scoreLine(run: ConditioningRun): String? {
        if (run.phase != ConditioningPhase.FINISHED && run.phase != ConditioningPhase.SCORING) return null
        return when (run.mode) {
            ConditioningMode.INTERVALS, ConditioningMode.STATION_ROTATION -> "${run.completedRounds}/${run.rounds} rounds"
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
        ConditioningMode.INTERVALS, ConditioningMode.STATION_ROTATION -> run.rounds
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
            ConditioningMode.STATION_ROTATION -> when (cleared.phase) {
                ConditioningPhase.WORK -> {
                    if (cleared.stationIndex < stationCount(cleared) - 1) {
                        cleared.copy(
                            stationIndex = cleared.stationIndex + 1,
                            phaseStartedAt = endedAt,
                            phaseEndsAt = endedAt + cleared.workSeconds,
                        )
                    } else {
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
                }
                ConditioningPhase.REST -> cleared.copy(
                    currentRound = cleared.currentRound + 1,
                    stationIndex = 0,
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
