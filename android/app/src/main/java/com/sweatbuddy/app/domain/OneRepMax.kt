package com.sweatbuddy.app.domain

import kotlin.math.roundToLong

/**
 * Estimated one-rep max (Epley). iPhone mirrors this in `OneRepMaxEstimator.swift` with the same test table.
 * - Only completed barbell sets of 1–10 logged reps with a load count.
 * - Logged effort adds reps in reserve (`10 - RPE`, capped at 4) before the formula.
 * - A true single (one rep, nothing in reserve) is its own load.
 */
object OneRepMaxEstimator {
    const val MAX_REPS = 10
    const val MAX_RESERVE = 4.0

    data class Estimate(val value: Double, val unit: WeightUnit) {
        val pounds: Double get() = unit.pounds(value)

        /** `216 lb`, rounded to a whole number because it is an estimate. */
        val text: String get() = "${SetNumberFormat.number(value.roundToLong().toDouble())} ${unit.raw}"
    }

    fun effectiveReps(reps: Int, rpe: Double?): Double {
        if (rpe == null) return reps.toDouble()
        return reps + (10 - rpe).coerceIn(0.0, MAX_RESERVE)
    }

    fun estimate(set: SetEntry, isBarbell: Boolean): Estimate? {
        if (!isBarbell || !set.isCompleted || set.kind != SetKind.REPS) return null
        val reps = set.reps ?: return null
        if (reps !in 1..MAX_REPS) return null
        val load = set.loadValue ?: return null
        if (load <= 0) return null
        val effective = effectiveReps(reps, set.rpe)
        val value = if (effective <= 1) load else load * (1 + effective / 30)
        return Estimate(value, set.weightUnit)
    }

    fun best(sets: List<SetEntry>, isBarbell: Boolean): Estimate? =
        sets.mapNotNull { estimate(it, isBarbell) }.maxByOrNull { it.pounds }
}
