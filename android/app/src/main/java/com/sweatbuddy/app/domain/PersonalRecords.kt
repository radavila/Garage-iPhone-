package com.sweatbuddy.app.domain

import kotlin.math.abs

// Port of the iPhone record rules in `PersonalRecordService.swift`; `PersonalRecordsParityTest` uses the same
// table as `PersonalRecordServiceTests`. First-ever values are a baseline, not a record.

data class PersonalRecord(
    val id: String,
    val kind: Kind,
    val title: String,
    val newValue: String,
    val previousBest: String,
    val movementName: String?,
) {
    enum class Kind { SCORE, LOAD, TIME, REPS }
}

object PersonalRecords {
    /** A score of 0 means the session was not scored, so it never sets or beats a best. */
    fun scoreRecord(resultId: String, score: Int, priorScores: List<Int>): PersonalRecord? {
        if (score <= 0) return null
        val best = priorScores.filter { it > 0 }.maxOrNull() ?: return null
        if (score <= best) return null
        return PersonalRecord("score-$resultId", PersonalRecord.Kind.SCORE, "Session score", "$score", "$best", null)
    }
}

/**
 * Per-movement record rules over effective sets (set rows first, then old text).
 * - Load: heaviest completed set.
 * - Reps: most reps at or above the previous best load (or most reps for unloaded sets).
 * - Time: fastest time over the same distance (old text times match any distance).
 */
object SlotRecordRules {
    private const val TOLERANCE = 0.001

    fun records(
        current: EffectiveSets.Result,
        prior: List<EffectiveSets.Result>,
        slotId: String,
        movementName: String,
    ): List<PersonalRecord> {
        val priorSets = prior.flatMap { it.sets }
        val found = mutableListOf<PersonalRecord>()
        loadRecord(current.sets, priorSets)?.let { (new, previous) ->
            found += PersonalRecord("load-$slotId", PersonalRecord.Kind.LOAD, movementName, new, previous, movementName)
        }
        repsRecord(current.sets, priorSets)?.let { (new, previous) ->
            found += PersonalRecord("reps-$slotId", PersonalRecord.Kind.REPS, movementName, new, previous, movementName)
        }
        timeRecord(current, prior)?.let { (new, previous) ->
            found += PersonalRecord("time-$slotId", PersonalRecord.Kind.TIME, movementName, new, previous, movementName)
        }
        return found
    }

    private fun heaviest(sets: List<SetEntry>): SetEntry? =
        sets.filter { it.loadPounds != null }.maxByOrNull { it.loadPounds ?: 0.0 }

    fun loadText(set: SetEntry): String = "${SetNumberFormat.number(set.loadValue ?: 0.0)} ${set.weightUnit.raw}"

    private fun loadRecord(current: List<SetEntry>, prior: List<SetEntry>): Pair<String, String>? {
        val top = heaviest(current) ?: return null
        val best = heaviest(prior) ?: return null
        val topPounds = top.loadPounds ?: return null
        val bestPounds = best.loadPounds ?: return null
        if (topPounds <= bestPounds + TOLERANCE) return null
        return loadText(top) to loadText(best)
    }

    private fun repsRecord(current: List<SetEntry>, prior: List<SetEntry>): Pair<String, String>? {
        val priorReps = prior.filter { it.kind == SetKind.REPS && it.reps != null }
        val currentReps = current.filter { it.kind == SetKind.REPS && it.reps != null }

        val bestPounds = heaviest(prior)?.loadPounds
        if (bestPounds != null) {
            val previous = priorReps.filter { (it.loadPounds ?: -1.0) >= bestPounds - TOLERANCE }.maxByOrNull { it.reps ?: 0 }
            val latest = currentReps.filter { (it.loadPounds ?: -1.0) >= bestPounds - TOLERANCE }.maxByOrNull { it.reps ?: 0 }
            val previousReps = previous?.reps ?: return null
            val latestReps = latest?.reps ?: return null
            if (latestReps <= previousReps) return null
            return "$latestReps × ${loadText(latest)}" to "$previousReps × ${loadText(previous)}"
        }

        val previous = priorReps.filter { it.loadValue == null }.mapNotNull { it.reps }.maxOrNull() ?: return null
        val latest = currentReps.filter { it.loadValue == null }.mapNotNull { it.reps }.maxOrNull() ?: return null
        if (latest <= previous) return null
        return "$latest" to "$previous"
    }

    private data class TimedEffort(val seconds: Int, val meters: Double?)

    private fun timedEfforts(result: EffectiveSets.Result): List<TimedEffort> = result.sets.mapNotNull { set ->
        val seconds = set.durationSeconds?.takeIf { it > 0 } ?: return@mapNotNull null
        when {
            set.kind == SetKind.DISTANCE -> TimedEffort(seconds, set.distanceMeters)
            set.kind == SetKind.TIME && result.isEstimated -> TimedEffort(seconds, null)
            else -> null
        }
    }

    private fun timeRecord(current: EffectiveSets.Result, prior: List<EffectiveSets.Result>): Pair<String, String>? {
        val fastest = timedEfforts(current).minByOrNull { it.seconds } ?: return null
        val comparable = prior.flatMap(::timedEfforts).filter { earlier ->
            val meters = fastest.meters
            val earlierMeters = earlier.meters
            meters == null || earlierMeters == null || abs(meters - earlierMeters) < 1
        }
        val best = comparable.minByOrNull { it.seconds } ?: return null
        if (fastest.seconds >= best.seconds) return null
        return SetNumberFormat.clock(fastest.seconds) to SetNumberFormat.clock(best.seconds)
    }
}
