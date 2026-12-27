package com.sweatbuddy.app.domain

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale
import java.util.UUID
import kotlin.math.abs
import kotlin.math.roundToInt

// Set-level logging rules. iPhone mirrors these in `SetEntry.swift`, `SetLoggingRules.swift`, and
// `LastTimeService.swift`; `SetLoggingParityTest` uses the same input tables as the iPhone tests.

@Serializable
enum class SetKind(val key: String) {
    REPS("reps"),
    TIME("time"),
    DISTANCE("distance"),
    ;

    companion object {
        fun from(key: String?): SetKind = entries.firstOrNull { it.key == key } ?: REPS
    }
}

enum class WeightUnit(val raw: String, val step: Double) {
    LB("lb", 5.0),
    KG("kg", 2.5),
    ;

    fun pounds(value: Double): Double = if (this == KG) value * POUNDS_PER_KILOGRAM else value

    companion object {
        const val POUNDS_PER_KILOGRAM = 2.2046226218

        fun from(raw: String?): WeightUnit = when (raw?.lowercase()) {
            "kg", "kgs" -> KG
            else -> LB
        }
    }
}

@Serializable
data class SetEntry(
    val id: String = UUID.randomUUID().toString(),
    val kind: SetKind = SetKind.REPS,
    val reps: Int? = null,
    val loadValue: Double? = null,
    val loadUnit: String = WeightUnit.LB.raw,
    val durationSeconds: Int? = null,
    val distanceMeters: Double? = null,
    /** Canonical effort as RPE (6–10 in half steps). Reps in reserve is `10 - rpe`. */
    val rpe: Double? = null,
    val isCompleted: Boolean = false,
) {
    val hasValue: Boolean
        get() = reps != null || loadValue != null || durationSeconds != null || distanceMeters != null

    val weightUnit: WeightUnit get() = WeightUnit.from(loadUnit)

    val loadPounds: Double? get() = loadValue?.let { weightUnit.pounds(it) }

    fun duplicated(completed: Boolean = false): SetEntry =
        copy(id = UUID.randomUUID().toString(), isCompleted = completed)
}

/** How Log shows effort. Effort is stored as RPE either way. */
enum class EffortScale(val key: String, val label: String, val detail: String) {
    RIR("rir", "Reps in reserve", "How many more good reps you had left. 0 means none."),
    RPE("rpe", "RPE", "Rate of perceived exertion from 6 to 10. 10 is a maximal effort."),
    OFF("off", "Off", "Hide effort on set rows."),
    ;

    data class Option(val label: String, val rpe: Double)

    val options: List<Option>
        get() = when (this) {
            RIR -> listOf(
                Option("RIR 0", 10.0),
                Option("RIR 1", 9.0),
                Option("RIR 2", 8.0),
                Option("RIR 3", 7.0),
                Option("RIR 4+", 6.0),
            )
            RPE -> (0..8).map { step -> 6.0 + step * 0.5 }.map { Option("RPE ${SetNumberFormat.number(it)}", it) }
            OFF -> emptyList()
        }

    fun labelForRpe(rpe: Double): String = when (this) {
        RIR -> {
            val reserve = 10 - rpe
            if (reserve >= 4) "RIR 4+" else "RIR ${SetNumberFormat.number(maxOf(0.0, reserve))}"
        }
        RPE, OFF -> "RPE ${SetNumberFormat.number(rpe)}"
    }

    companion object {
        val DEFAULT = RIR
        fun from(key: String?): EffortScale = entries.firstOrNull { it.key == key } ?: DEFAULT
    }
}

object SetNumberFormat {
    const val METERS_PER_MILE = 1609.344

    fun number(value: Double): String {
        if (value == Math.rint(value) && abs(value) < 1_000_000) return value.toLong().toString()
        return String.format(Locale.US, "%.2f", value).trimEnd('0').trimEnd('.')
    }

    fun clock(seconds: Int): String {
        val total = maxOf(0, seconds)
        val hours = total / 3600
        val minutes = (total % 3600) / 60
        val secs = total % 60
        return if (hours > 0) {
            String.format(Locale.US, "%d:%02d:%02d", hours, minutes, secs)
        } else {
            String.format(Locale.US, "%d:%02d", minutes, secs)
        }
    }

    fun distance(meters: Double): String {
        val miles = meters / METERS_PER_MILE
        val whole = Math.rint(miles)
        if (whole >= 1 && abs(miles - whole) < 0.001) {
            return if (whole == 1.0) "1 mile" else "${whole.toInt()} miles"
        }
        return "${number(meters)} m"
    }
}

private object SetRegex {
    private val cache = mutableMapOf<String, Regex>()

    fun first(pattern: String, text: String): List<String>? {
        val regex = synchronized(cache) { cache.getOrPut(pattern) { Regex(pattern, RegexOption.IGNORE_CASE) } }
        val match = regex.find(text) ?: return null
        return match.groupValues
    }

    fun load(text: String): Pair<Double, WeightUnit>? {
        val match = first("""(\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)(?![a-z])""", text) ?: return null
        val value = match[1].toDoubleOrNull() ?: return null
        return value to WeightUnit.from(match[2])
    }

    fun rpe(text: String): Double? = first("""RPE\s*(\d+(?:\.\d+)?)""", text)?.get(1)?.toDoubleOrNull()

    fun seconds(value: String, unit: String): Int? {
        val number = value.toDoubleOrNull()?.takeIf { it > 0 } ?: return null
        return if (unit.lowercase().startsWith("m")) (number * 60).roundToInt() else number.roundToInt()
    }

    fun meters(value: String, unit: String): Double? {
        val number = value.toDoubleOrNull()?.takeIf { it > 0 } ?: return null
        return when (unit.lowercase()) {
            "km" -> number * 1000
            "mi", "mile", "miles" -> number * SetNumberFormat.METERS_PER_MILE
            else -> number
        }
    }

    /** Same rules as iPhone `SlotValueParser.parseTime`. */
    fun timeSeconds(text: String): Int? {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return null
        first("""\b(\d+):(\d{2})(?::(\d{2}))?\b""", trimmed)?.let { match ->
            val first = match[1].toIntOrNull() ?: 0
            val second = match[2].toIntOrNull() ?: 0
            val third = match[3].toIntOrNull()
            return if (third != null) first * 3600 + second * 60 + third else first * 60 + second
        }
        first("""\b(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds)\b""", trimmed)?.let { match ->
            return match[1].toDoubleOrNull()?.roundToInt()
        }
        first("""\b(\d+(?:\.\d+)?)\s*(min|mins|minutes)\b""", trimmed)?.let { match ->
            return match[1].toDoubleOrNull()?.let { (it * 60).roundToInt() }
        }
        return null
    }
}

/** Prescription text → planned set rows for Log. */
object PrescriptionParser {
    const val MAX_SETS = 20

    fun plannedSets(prescription: String, defaultUnit: WeightUnit = WeightUnit.LB): List<SetEntry> {
        val text = prescription.trim()
        val unit = defaultUnit.raw

        SetRegex.first("""^(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds|min|mins|minutes)\b""", text)?.let { m ->
            val count = setCount(m[1])
            val seconds = SetRegex.seconds(m[2], m[3])
            if (count != null && seconds != null) {
                return List(count) { SetEntry(kind = SetKind.TIME, loadUnit = unit, durationSeconds = seconds) }
            }
        }
        SetRegex.first("""^(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b""", text)?.let { m ->
            val count = setCount(m[1])
            val meters = SetRegex.meters(m[2], m[3])
            if (count != null && meters != null) {
                return List(count) { SetEntry(kind = SetKind.DISTANCE, loadUnit = unit, distanceMeters = meters) }
            }
        }
        SetRegex.first("""^(\d+)\s*[x×]\s*(\d+)\b""", text)?.let { m ->
            val count = setCount(m[1])
            val reps = m[2].toIntOrNull()
            if (count != null && reps != null) {
                val load = SetRegex.load(text)
                val rpe = SetRegex.rpe(text)
                return List(count) {
                    SetEntry(
                        kind = SetKind.REPS,
                        reps = reps,
                        loadValue = load?.first,
                        loadUnit = (load?.second ?: defaultUnit).raw,
                        rpe = rpe,
                    )
                }
            }
        }
        SetRegex.first("""^(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b""", text)?.let { m ->
            SetRegex.meters(m[1], m[2])?.let { meters ->
                return listOf(SetEntry(kind = SetKind.DISTANCE, loadUnit = unit, distanceMeters = meters))
            }
        }
        SetRegex.first("""^(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds|min|mins|minutes)\b""", text)?.let { m ->
            SetRegex.seconds(m[1], m[2])?.let { seconds ->
                return listOf(SetEntry(kind = SetKind.TIME, loadUnit = unit, durationSeconds = seconds))
            }
        }
        SetRegex.first("""^(\d+):(\d{2})$""", text)?.let { m ->
            val minutes = m[1].toIntOrNull()
            val seconds = m[2].toIntOrNull()
            if (minutes != null && seconds != null) {
                return listOf(SetEntry(kind = SetKind.TIME, loadUnit = unit, durationSeconds = minutes * 60 + seconds))
            }
        }
        // Unparseable (often coach-imported) text: one free entry row.
        return listOf(SetEntry(kind = SetKind.REPS, loadUnit = unit))
    }

    internal fun setCount(raw: String): Int? = raw.toIntOrNull()?.takeIf { it in 1..MAX_SETS }
}

/** Completed sets → the `slot_results.loadText` summary. */
object SetSummaryFormatter {
    fun summary(sets: List<SetEntry>): String {
        val done = sets.filter { it.isCompleted && it.hasValue }
        if (done.isEmpty()) return ""
        return listOf(
            repsSummary(done.filter { it.kind == SetKind.REPS }),
            timeSummary(done.filter { it.kind == SetKind.TIME }),
            distanceSummary(done.filter { it.kind == SetKind.DISTANCE }),
        ).filter { it.isNotEmpty() }.joinToString(" · ")
    }

    private fun repsSummary(sets: List<SetEntry>): String {
        if (sets.isEmpty()) return ""
        val count = sets.size
        val reps = sets.map { it.reps }
        val loads = sets.map { it.loadValue }
        val hasLoad = loads.any { it != null }
        val sameReps = reps.toSet().size == 1
        val sameLoad = loads.toSet().size == 1

        if (!hasLoad) {
            val first = reps[0]
            if (sameReps && first != null) return "$count×$first"
            return reps.joinToString("/") { it?.toString() ?: "–" }
        }
        val units = sets.filter { it.loadValue != null }.map { it.weightUnit }.toSet()
        if (units.size != 1 || loads.any { it == null }) return sets.joinToString(", ") { setText(it) }
        val unit = units.first().raw
        val values = loads.filterNotNull()
        val firstReps = reps[0]

        if (sameLoad && sameReps) {
            val load = "${SetNumberFormat.number(values[0])} $unit"
            if (firstReps != null) return "$count×$firstReps @ $load"
            return if (count == 1) load else "$count × $load"
        }
        if (sameReps && firstReps != null) {
            return "${values.joinToString("/") { SetNumberFormat.number(it) }} $unit × $firstReps"
        }
        if (sameLoad) {
            return "${SetNumberFormat.number(values[0])} $unit × ${reps.joinToString("/") { it?.toString() ?: "–" }}"
        }
        return sets.joinToString(", ") { setText(it) }
    }

    private fun setText(set: SetEntry): String {
        val load = set.loadValue
        val reps = set.reps
        return when {
            load != null && reps != null -> "${SetNumberFormat.number(load)} ${set.weightUnit.raw} × $reps"
            load != null -> "${SetNumberFormat.number(load)} ${set.weightUnit.raw}"
            reps != null -> "$reps"
            else -> "–"
        }
    }

    private fun timeSummary(sets: List<SetEntry>): String {
        val durations = sets.mapNotNull { it.durationSeconds }
        if (durations.isEmpty()) return ""
        if (durations.size == 1) {
            val only = durations[0]
            return if (only < 60) "$only s" else SetNumberFormat.clock(only)
        }
        if (durations.toSet().size == 1) {
            val each = durations[0]
            return if (each < 60 || each % 60 != 0) "${durations.size}×$each s" else "${durations.size}×${each / 60} min"
        }
        if (durations.all { it < 60 }) return durations.joinToString("/") + " s"
        return durations.joinToString("/") { SetNumberFormat.clock(it) }
    }

    private fun distanceSummary(sets: List<SetEntry>): String {
        if (sets.isEmpty()) return ""
        val distances = sets.map { it.distanceMeters }
        val first = distances[0]
        if (sets.size > 1 && distances.toSet().size == 1 && first != null && sets.all { it.durationSeconds == null }) {
            return "${sets.size}×${SetNumberFormat.distance(first)}"
        }
        return sets.map { set ->
            var text = set.distanceMeters?.let { SetNumberFormat.distance(it) } ?: ""
            set.durationSeconds?.let { seconds ->
                text = if (text.isEmpty()) SetNumberFormat.clock(seconds) else "$text in ${SetNumberFormat.clock(seconds)}"
            }
            text
        }.filter { it.isNotEmpty() }.joinToString(", ")
    }
}

/**
 * Read-time estimate of sets from old free-text `loadText`. Never written back to the database.
 * Results are shown as **from notes**; ambiguous text such as `225 lb` gets a load with no reps.
 */
object LegacyLoadInterpreter {
    fun interpret(text: String): List<SetEntry> {
        val trimmed = text.trim()
        if (trimmed.isEmpty()) return emptyList()

        SetRegex.first("""(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(s|sec|secs|seconds|min|mins|minutes)\b""", trimmed)?.let { m ->
            val count = PrescriptionParser.setCount(m[1])
            val seconds = SetRegex.seconds(m[2], m[3])
            if (count != null && seconds != null) {
                return List(count) { done(SetEntry(kind = SetKind.TIME, durationSeconds = seconds)) }
            }
        }
        SetRegex.first("""(\d+)\s*[x×]\s*(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b""", trimmed)?.let { m ->
            val count = PrescriptionParser.setCount(m[1])
            val meters = SetRegex.meters(m[2], m[3])
            if (count != null && meters != null) {
                return List(count) { done(SetEntry(kind = SetKind.DISTANCE, distanceMeters = meters)) }
            }
        }
        SetRegex.first("""(?<![\d.])(\d+)\s*[x×]\s*(\d+)(?![\d.])""", trimmed)?.let { m ->
            val count = PrescriptionParser.setCount(m[1])
            val reps = m[2].toIntOrNull()
            if (count != null && reps != null) {
                val load = SetRegex.load(trimmed)
                val rpe = SetRegex.rpe(trimmed)
                return List(count) {
                    done(
                        SetEntry(
                            kind = SetKind.REPS,
                            reps = reps,
                            loadValue = load?.first,
                            loadUnit = (load?.second ?: WeightUnit.LB).raw,
                            rpe = rpe,
                        ),
                    )
                }
            }
        }
        SetRegex.first("""((?:\d+(?:\.\d+)?/)*\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)\s*[x×]\s*((?:\d+/)*\d+)""", trimmed)?.let { m ->
            val loads = m[1].split("/").mapNotNull { it.toDoubleOrNull() }
            val reps = m[3].split("/").mapNotNull { it.toIntOrNull() }
            val unit = WeightUnit.from(m[2])
            val pairs = when {
                loads.size == reps.size -> loads.zip(reps)
                loads.size == 1 -> reps.map { loads[0] to it }
                reps.size == 1 -> loads.map { it to reps[0] }
                else -> emptyList()
            }
            if (pairs.isNotEmpty() && pairs.size <= PrescriptionParser.MAX_SETS) {
                return pairs.map { (load, rep) ->
                    done(SetEntry(kind = SetKind.REPS, reps = rep, loadValue = load, loadUnit = unit.raw))
                }
            }
        }
        SetRegex.load(trimmed)?.let { (value, unit) ->
            return listOf(done(SetEntry(kind = SetKind.REPS, loadValue = value, loadUnit = unit.raw)))
        }
        SetRegex.first("""\b(\d+(?:\.\d+)?)\s*(m|km|mi|mile|miles|meters|metres)\b""", trimmed)?.let { m ->
            SetRegex.meters(m[1], m[2])?.let { meters ->
                return listOf(
                    done(SetEntry(kind = SetKind.DISTANCE, durationSeconds = SetRegex.timeSeconds(trimmed), distanceMeters = meters)),
                )
            }
        }
        SetRegex.timeSeconds(trimmed)?.let { seconds ->
            return listOf(done(SetEntry(kind = SetKind.TIME, durationSeconds = seconds)))
        }
        SetRegex.first("""^(\d+)$""", trimmed)?.let { m ->
            m[1].toIntOrNull()?.let { reps -> return listOf(done(SetEntry(kind = SetKind.REPS, reps = reps))) }
        }
        return emptyList()
    }

    private fun done(entry: SetEntry) = entry.copy(isCompleted = true)
}

/** Sets a slot result counts: completed set rows, else the old text read by [LegacyLoadInterpreter]. */
object EffectiveSets {
    data class Result(val sets: List<SetEntry>, val isEstimated: Boolean)

    fun resolve(sets: List<SetEntry>, loadText: String): Result {
        val done = sets.filter { it.isCompleted && it.hasValue }
        if (done.isNotEmpty()) return Result(done, isEstimated = false)
        return Result(LegacyLoadInterpreter.interpret(loadText), isEstimated = true)
    }
}

data class LoggedSlotSnapshot(
    val resultId: String,
    val workoutId: String,
    val movementKey: String,
    val loggedAt: Long,
    val gymId: String?,
    val sets: List<SetEntry>,
    val loadText: String,
)

data class LastTimeHint(
    val summary: String,
    val sets: List<SetEntry>,
    val isEstimated: Boolean,
    /** Set only when the earlier log was at a different gym than the active one. */
    val gymName: String?,
    val loggedAt: Long,
) {
    /** `Last time: 3×5 @ 185 lb · Home Garage · Dec 19` */
    fun line(locale: Locale = Locale.getDefault(), zone: ZoneId = ZoneId.systemDefault()): String {
        val parts = mutableListOf("Last time: $summary")
        if (!gymName.isNullOrBlank()) parts += gymName
        parts += DateTimeFormatter.ofPattern("MMM d", locale).format(Instant.ofEpochMilli(loggedAt).atZone(zone))
        return parts.joinToString(" · ")
    }
}

object LastTimeService {
    fun hint(
        movementKey: String,
        history: List<LoggedSlotSnapshot>,
        activeGymId: String?,
        gymNames: Map<String, String>,
        excludingWorkoutId: String? = null,
    ): LastTimeHint? {
        val candidates = history
            .filter { it.movementKey == movementKey && it.workoutId != excludingWorkoutId }
            .sortedByDescending { it.loggedAt }
        for (candidate in candidates) {
            val effective = EffectiveSets.resolve(candidate.sets, candidate.loadText)
            val text = candidate.loadText.trim()
            val summary = if (effective.isEstimated) text else SetSummaryFormatter.summary(effective.sets)
            if (summary.isEmpty()) continue
            val gymName = candidate.gymId?.takeIf { it != activeGymId }?.let { gymNames[it] }
            return LastTimeHint(summary, effective.sets, effective.isEstimated, gymName, candidate.loggedAt)
        }
        return null
    }
}
