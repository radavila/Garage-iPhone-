package com.sweatbuddy.app.domain

import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.roundToLong

// Guided session rules. iPhone mirrors these in `RestDefaults.swift` and `PlateMath.swift`;
// `GuidedSessionParityTest` uses the same input tables as the iPhone tests.

/** Rest between sets by methodology. Conditioning (monostructural) slots use the General conditioning value. */
object RestDefaults {
    const val CONDITIONING_SECONDS = 60
    const val STEP = 15
    const val MAX_SECONDS = 600

    fun seconds(methodology: TrainingMethodology): Int = when (methodology) {
        TrainingMethodology.STRENGTH -> 180
        TrainingMethodology.POWER -> 180
        TrainingMethodology.HYPERTROPHY -> 90
        TrainingMethodology.GENERAL_CONDITIONING -> CONDITIONING_SECONDS
        TrainingMethodology.ENDURANCE -> 45
        TrainingMethodology.HIIT_FAT_LOSS -> 30
    }

    fun seconds(methodology: TrainingMethodology, pattern: String): Int {
        val base = seconds(methodology)
        return if (pattern == MovementPattern.MONOSTRUCTURAL.key) minOf(base, CONDITIONING_SECONDS) else base
    }

    fun clamped(seconds: Int): Int = seconds.coerceIn(0, MAX_SECONDS)
}

/** The active gym's bars and plate sizes in one weight unit. Plate math only ever uses these values. */
data class PlateInventory(
    val unit: WeightUnit,
    /** Bar weights, heaviest first. Never empty: an empty Bar weights list reads as one default bar. */
    val bars: List<Double>,
    /** Plate sizes from `plates` and `bumper_plates`, heaviest first. Pairs of every size are assumed. */
    val plates: List<Double>,
) {
    companion object {
        val PLATE_KEYS = listOf("plates", "bumper_plates")

        /**
         * Null when the gym has no barbell (or it is taken this session). Pass a profile that already excludes
         * taken equipment so taken plates are not offered.
         */
        fun from(profile: GymInventoryProfile, unit: WeightUnit): PlateInventory? {
            val barKey = EquipmentAttributeDefaults.BARBELL_KEY
            if (barKey !in profile.enabledKeys) return null
            val plates = PLATE_KEYS.filter { it in profile.enabledKeys }.flatMap { key ->
                val from = profile.unit(key)
                profile.values(key).map { convert(it, from, unit) }
            }
            var bars = profile.values(barKey).map { convert(it, profile.unit(barKey), unit) }
            if (bars.isEmpty()) {
                val defaultUnit = plateUnit(profile)
                bars = listOf(convert(EquipmentAttributeDefaults.defaultBarWeight(defaultUnit), defaultUnit, unit))
            }
            return PlateInventory(unit, uniqueDescending(bars), uniqueDescending(plates))
        }

        /** The profile to run plate math with for a slot, or null when its movement does not use a barbell. */
        fun slotProfile(requiredEquipmentKeys: List<String>, profile: GymInventoryProfile?): GymInventoryProfile? {
            val barKey = EquipmentAttributeDefaults.BARBELL_KEY
            if (profile == null || barKey !in requiredEquipmentKeys || barKey !in profile.enabledKeys) return null
            return profile
        }

        /** Unit of the gym's first listed plates, which decides the default bar (45 lb or 20 kg). */
        fun plateUnit(profile: GymInventoryProfile): EquipmentAttributeUnit {
            for (key in PLATE_KEYS) {
                if (key !in profile.enabledKeys || !profile.hasDetailedAttributes(key)) continue
                val unit = profile.unit(key)
                if (unit == EquipmentAttributeUnit.KG || unit == EquipmentAttributeUnit.LB) return unit
            }
            return EquipmentAttributeUnit.LB
        }

        fun convert(value: Double, from: EquipmentAttributeUnit, to: WeightUnit): Double {
            val pounds = if (from == EquipmentAttributeUnit.KG) value * WeightUnit.POUNDS_PER_KILOGRAM else value
            val converted = if (to == WeightUnit.KG) pounds / WeightUnit.POUNDS_PER_KILOGRAM else pounds
            return (converted * 100).roundToLong() / 100.0
        }

        private fun uniqueDescending(values: List<Double>): List<Double> =
            values.filter { it > 0 }.sortedDescending().distinctBy { (it * 100).roundToLong() }
    }
}

/** One way to load the bar: the bar plus the same plates on each side, heaviest plate first. */
data class PlateLoad(val bar: Double, val perSide: List<Double>, val total: Double)

data class PlateMathResult(
    val target: Double,
    val unit: WeightUnit,
    /** The target built from this gym's bar and plates, when possible. */
    val exact: PlateLoad? = null,
    /** Nearest buildable totals below and above the target. */
    val below: PlateLoad? = null,
    val above: PlateLoad? = null,
) {
    /** The exact load, else the nearer of below and above (below on a tie). */
    val closest: PlateLoad?
        get() {
            if (exact != null) return exact
            return when {
                below != null && above != null -> if (target - below.total <= above.total - target) below else above
                else -> below ?: above
            }
        }

    /** `Per side: 45 + 25 + 5 · bar 45 lb`, `Just the bar · 45 lb`, or `Closest here: 180 lb or 185 lb`. */
    val hint: String
        get() {
            exact?.let { return PlateMath.text(it, unit) }
            val options = listOfNotNull(below, above).map { "${SetNumberFormat.number(it.total)} ${unit.raw}" }
            if (options.isEmpty()) return "No bar here"
            return "Closest here: " + options.joinToString(" or ")
        }
}

/** Plates per side from the gym's own plate sizes. Assumes pairs of every listed size and never uses an unlisted size. */
object PlateMath {
    /** Totals within this many units of the target count as exact, so lb/kg conversion rounding does not hide a match. */
    const val TOLERANCE = 0.05

    /** Highest total searched, in the inventory's unit. */
    const val MAX_TOTAL = 2_000.0

    fun solve(target: Double, inventory: PlateInventory): PlateMathResult {
        var result = PlateMathResult(target, inventory.unit)
        if (target <= 0 || inventory.bars.isEmpty()) return result

        val plateCents = inventory.plates.map(::cents).filter { it > 0 }
        val step = plateCents.fold(0) { a, b -> gcd(a, b) }
        val targetCents = cents(minOf(target, MAX_TOTAL))
        val toleranceCents = cents(TOLERANCE)
        val maxPlate = plateCents.maxOrNull() ?: 0

        for (bar in inventory.bars) {
            val barCents = cents(bar)
            val table = PerSideTable(plateCents, step, maxOf(0, (targetCents - barCents) / 2 + maxPlate))
            var exact: Int? = null
            var below: Int? = null
            var above: Int? = null
            for (perSide in table.reachable()) {
                val total = barCents + 2 * perSide
                when {
                    abs(total - targetCents) <= toleranceCents -> if (exact == null) exact = perSide
                    total < targetCents -> below = perSide
                    above == null -> above = perSide
                }
            }
            fun load(perSide: Int) = PlateLoad(bar, table.plates(perSide).map(::value), value(barCents + 2 * perSide))
            if (result.exact == null && exact != null) result = result.copy(exact = load(exact))
            if (below != null && (result.below?.let { cents(it.total) < barCents + 2 * below } != false)) {
                result = result.copy(below = load(below))
            }
            if (above != null && (result.above?.let { cents(it.total) > barCents + 2 * above } != false)) {
                result = result.copy(above = load(above))
            }
        }
        return result
    }

    /** `Per side: 45 + 25 + 5 · bar 45 lb` or `Just the bar · 45 lb`. */
    fun text(load: PlateLoad, unit: WeightUnit): String {
        val bar = "${SetNumberFormat.number(load.bar)} ${unit.raw}"
        if (load.perSide.isEmpty()) return "Just the bar · $bar"
        return "Per side: ${load.perSide.joinToString(" + ") { SetNumberFormat.number(it) }} · bar $bar"
    }

    private fun cents(value: Double): Int = (value * 100).roundToInt()
    private fun value(cents: Int): Double = cents / 100.0
    private tailrec fun gcd(a: Int, b: Int): Int = if (b == 0) a else gcd(b, a % b)

    /** Fewest plates for every reachable per-side weight, heaviest plates preferred on ties. */
    private class PerSideTable(plateCents: List<Int>, private val step: Int, maxPerSide: Int) {
        private val plates = plateCents.sortedDescending()
        private val counts: IntArray

        init {
            if (step <= 0) {
                counts = intArrayOf(0)
            } else {
                val slots = maxPerSide / step
                counts = IntArray(slots + 1) { Int.MAX_VALUE }
                counts[0] = 0
                for (index in 1..slots) {
                    for (plate in plates) {
                        val previous = index - plate / step
                        if (previous >= 0 && counts[previous] != Int.MAX_VALUE && counts[previous] + 1 < counts[index]) {
                            counts[index] = counts[previous] + 1
                        }
                    }
                }
            }
        }

        /** Reachable per-side weights in cents, lightest first. */
        fun reachable(): List<Int> = counts.indices.filter { counts[it] != Int.MAX_VALUE }.map { it * maxOf(step, 1) }

        fun plates(perSide: Int): List<Int> {
            if (step <= 0) return emptyList()
            var index = perSide / step
            val chosen = mutableListOf<Int>()
            while (index > 0) {
                val plate = plates.firstOrNull { plate ->
                    val previous = index - plate / step
                    previous >= 0 && counts[previous] != Int.MAX_VALUE && counts[previous] == counts[index] - 1
                } ?: break
                chosen += plate
                index -= plate / step
            }
            return chosen.sortedDescending()
        }
    }
}
