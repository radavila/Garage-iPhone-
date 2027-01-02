package com.sweatbuddy.app.domain

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.abs
import kotlin.math.roundToInt

// Progress tab rules over value snapshots. iPhone mirrors them in `ProgressService.swift`, and
// `ProgressParityTest` uses the same input tables as `ProgressServiceTests`.

data class ProgressSlot(
    val id: String,
    val position: Int,
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    val plannedMovementKey: String? = null,
    val plannedMovementName: String? = null,
    val loadText: String = "",
    val notes: String = "",
    val sets: List<SetEntry> = emptyList(),
) {
    val effective: EffectiveSets.Result by lazy { EffectiveSets.resolve(sets, loadText) }

    /** Older rows have no planned key, so they are never marked Adapted. */
    val isAdapted: Boolean get() = plannedMovementKey != null && plannedMovementKey != movementKey

    /** `3×5 @ 185 lb` from set rows, or the person's own text on older logs. */
    val summary: String
        get() = if (effective.isEstimated) loadText.trim() else SetSummaryFormatter.summary(effective.sets)

    /** Shown with a **from notes** badge: an older log read from its free text. */
    val isFromNotes: Boolean get() = effective.isEstimated && summary.isNotEmpty()
}

data class ProgressSession(
    val id: String,
    val workoutId: String,
    val title: String,
    val loggedAt: Long,
    val gymId: String?,
    val durationSeconds: Int? = null,
    val score: Int = 0,
    val notes: String = "",
    val scalingLine: String? = null,
    val slots: List<ProgressSlot> = emptyList(),
    val warmUpStatus: String? = null,
    val warmUpJson: String? = null,
    val conditioningMode: String? = null,
    val conditioningScore: String? = null,
) {
    val warmUpLine: String?
        get() {
            val status = WarmUpStatus.from(warmUpStatus)
            if (warmUpStatus == null) return null
            val log = WarmUpLog.decode(warmUpJson)
            return if (log != null && (status == WarmUpStatus.COMPLETED || status == WarmUpStatus.PARTIAL)) {
                "${status.historyLine} · ${log.doneCount} of ${log.items.size}"
            } else {
                status.historyLine
            }
        }

    val conditioningLine: String?
        get() {
            val score = conditioningScore?.takeIf { it.isNotBlank() } ?: return null
            val label = when (conditioningMode) {
                "intervals" -> ConditioningMode.INTERVALS.label
                "asManyRounds" -> ConditioningMode.AS_MANY_ROUNDS.label
                "forTime" -> ConditioningMode.FOR_TIME.label
                "stationRotation" -> ConditioningMode.STATION_ROTATION.label
                else -> return null
            }
            return "$label · $score"
        }
}

data class ProgressPlannedDay(val scheduledDate: Long, val isRestDay: Boolean, val isCompleted: Boolean)

sealed interface ProgressGymFilter {
    data object All : ProgressGymFilter
    data class Gym(val id: String) : ProgressGymFilter

    /** Results whose gym has since been deleted. */
    data object Deleted : ProgressGymFilter

    /** Older results saved before the active gym was recorded. */
    data object Unknown : ProgressGymFilter

    fun matches(gymId: String?, knownGymIds: Set<String>): Boolean = when (this) {
        All -> true
        is Gym -> gymId == id
        Deleted -> gymId != null && gymId !in knownGymIds
        Unknown -> gymId == null
    }
}

data class ProgressGymOption(val filter: ProgressGymFilter, val label: String)

enum class ProgressRange(val label: String) {
    EIGHT_WEEKS("8 weeks"),
    SIX_MONTHS("6 months"),
    ALL("All"),
    ;

    /** Eight weeks is the current Monday week plus the seven before it. */
    fun start(now: Long, zone: ZoneId): Long? = when (this) {
        EIGHT_WEEKS -> ProgressCalendar.startMillis(ProgressCalendar.weekStart(now, zone).minusDays(49), zone)
        SIX_MONTHS -> ProgressCalendar.startMillis(ProgressCalendar.localDate(now, zone).minusMonths(6), zone)
        ALL -> null
    }
}

data class ProgressFilter(
    val gym: ProgressGymFilter = ProgressGymFilter.All,
    val range: ProgressRange = ProgressRange.EIGHT_WEEKS,
    val pattern: MovementPattern? = null,
)

object ProgressCalendar {
    fun localDate(millis: Long, zone: ZoneId): LocalDate = Instant.ofEpochMilli(millis).atZone(zone).toLocalDate()

    /** Monday of the week that holds [millis]. */
    fun weekStart(millis: Long, zone: ZoneId): LocalDate = Dates.mondayStart(localDate(millis, zone))

    fun startMillis(date: LocalDate, zone: ZoneId): Long = date.atStartOfDay(zone).toInstant().toEpochMilli()
}

data class ProgressWeekGroup(val weekStart: LocalDate, val sessions: List<ProgressSession>)

data class ProgressRecordValue(val text: String, val isEstimated: Boolean, val date: Long)

data class ProgressBoardRow(
    val movementKey: String,
    val movementName: String,
    val pattern: String,
    val isBarbell: Boolean,
    val bestLoad: ProgressRecordValue? = null,
    val bestOneRepMax: ProgressRecordValue? = null,
    val mostReps: ProgressRecordValue? = null,
    val fastestTime: ProgressRecordValue? = null,
    val lastLogged: Long,
    val entryCount: Int,
) {
    val hasRecords: Boolean get() = bestLoad != null || bestOneRepMax != null || mostReps != null || fastestTime != null
}

enum class ProgressMetric(val label: String) {
    ESTIMATED_ONE_REP_MAX("Estimated 1RM"),
    TOP_SET_LOAD("Top set load"),
    BEST_REPS("Best reps"),
    TIME("Time"),
}

data class ProgressPoint(val id: String, val date: Long, val value: Double, val isEstimated: Boolean)

data class ProgressMovementEntry(
    val id: String,
    val sessionId: String,
    val date: Long,
    val gymId: String?,
    val summary: String,
    val isFromNotes: Boolean,
    val isAdapted: Boolean,
)

data class ProgressMovementDetail(
    val row: ProgressBoardRow,
    val metric: ProgressMetric?,
    /** Unit of load metrics: the unit of the latest loaded set. */
    val unit: WeightUnit,
    /** Oldest first, for the chart. */
    val points: List<ProgressPoint>,
    /** Newest first, at most [ProgressService.RECENT_LIMIT]. */
    val recent: List<ProgressMovementEntry>,
) {
    fun valueText(value: Double): String = when (metric) {
        ProgressMetric.ESTIMATED_ONE_REP_MAX, ProgressMetric.TOP_SET_LOAD ->
            "${SetNumberFormat.number(Math.round(value).toDouble())} ${unit.raw}"
        ProgressMetric.BEST_REPS -> "${value.toInt()} reps"
        ProgressMetric.TIME -> SetNumberFormat.clock(value.toInt())
        null -> SetNumberFormat.number(value)
    }
}

data class ProgressVolumeWeek(val weekStart: LocalDate, val setsByPattern: Map<String, Int>) {
    val total: Int get() = setsByPattern.values.sum()
}

data class ProgressRPEWeek(val weekStart: LocalDate, val average: Double?, val setCount: Int)

data class ProgressRPEMovement(
    val movementKey: String,
    val movementName: String,
    val average: Double,
    val setCount: Int,
)

data class ProgressWeekSummary(
    val sessionsDone: Int,
    val sessionsPlanned: Int,
    val completedSets: Int,
    /** Measured time on monostructural sets only; planned minutes never count. */
    val conditioningMinutes: Int,
)

data class ProgressTopLine(val id: String, val movementName: String, val summary: String, val isFromNotes: Boolean)

object ProgressService {
    const val RECENT_LIMIT = 10
    const val MAX_VOLUME_WEEKS = 26
    private const val TOLERANCE = 0.001

    // Filters

    fun apply(
        filter: ProgressFilter,
        sessions: List<ProgressSession>,
        knownGymIds: Set<String>,
        now: Long,
        zone: ZoneId,
    ): List<ProgressSession> {
        val start = filter.range.start(now, zone)
        return sessions.mapNotNull { session ->
            if (!filter.gym.matches(session.gymId, knownGymIds)) return@mapNotNull null
            if (start != null && session.loggedAt < start) return@mapNotNull null
            val pattern = filter.pattern ?: return@mapNotNull session
            val slots = session.slots.filter { it.pattern == pattern.key }
            if (slots.isEmpty()) null else session.copy(slots = slots)
        }
    }

    /** All gyms, every saved gym by name, then Deleted gym and Unknown gym when results need them. */
    fun gymOptions(sessions: List<ProgressSession>, gymNames: Map<String, String>): List<ProgressGymOption> {
        val options = mutableListOf(ProgressGymOption(ProgressGymFilter.All, "All gyms"))
        gymNames.entries.sortedBy { it.value.lowercase() }.forEach {
            options += ProgressGymOption(ProgressGymFilter.Gym(it.key), it.value)
        }
        val known = gymNames.keys
        if (sessions.any { ProgressGymFilter.Deleted.matches(it.gymId, known) }) {
            options += ProgressGymOption(ProgressGymFilter.Deleted, "Deleted gym")
        }
        if (sessions.any { it.gymId == null }) {
            options += ProgressGymOption(ProgressGymFilter.Unknown, "Unknown gym")
        }
        return options
    }

    fun gymLabel(gymId: String?, gymNames: Map<String, String>): String =
        if (gymId == null) "Unknown gym" else gymNames[gymId] ?: "Deleted gym"

    // History

    /** Newest week first; sessions newest first within each week. */
    fun history(sessions: List<ProgressSession>, zone: ZoneId): List<ProgressWeekGroup> =
        sessions.groupBy { ProgressCalendar.weekStart(it.loggedAt, zone) }
            .map { (week, list) -> ProgressWeekGroup(week, list.sortedByDescending { it.loggedAt }) }
            .sortedByDescending { it.weekStart }

    fun topLines(session: ProgressSession, limit: Int = 3): List<ProgressTopLine> =
        session.slots.sortedBy { it.position }
            .filter { it.summary.isNotEmpty() }
            .take(limit)
            .map { ProgressTopLine(it.id, it.movementName, it.summary, it.isFromNotes) }

    // PR board

    private class Entry(val slot: ProgressSlot, val session: ProgressSession) {
        val sets: List<SetEntry> get() = slot.effective.sets
        val isEstimated: Boolean get() = slot.effective.isEstimated
    }

    private fun entries(sessions: List<ProgressSession>): Map<String, List<Entry>> =
        sessions.flatMap { session -> session.slots.map { Entry(it, session) } }
            .groupBy { it.slot.movementKey }
            .mapValues { (_, list) -> list.sortedBy { it.session.loggedAt } }

    /** One row per performed movement, most recently logged first. Movements with nothing readable are left out. */
    fun board(sessions: List<ProgressSession>, barbellKeys: Set<String>): List<ProgressBoardRow> =
        entries(sessions)
            .mapNotNull { (key, list) -> boardRow(key, list, key in barbellKeys) }
            .filter { it.hasRecords }
            .sortedWith(compareByDescending<ProgressBoardRow> { it.lastLogged }.thenBy { it.movementName })

    private fun boardRow(key: String, entries: List<Entry>, isBarbell: Boolean): ProgressBoardRow? {
        val latest = entries.lastOrNull() ?: return null
        var bestPounds: Double? = null
        var bestOneRepMaxPounds: Double? = null
        var bestLoad: ProgressRecordValue? = null
        var bestOneRepMax: ProgressRecordValue? = null
        for (entry in entries) {
            val top = heaviest(entry.sets)
            val pounds = top?.loadPounds
            if (top != null && pounds != null && pounds > (bestPounds ?: 0.0) + TOLERANCE) {
                bestPounds = pounds
                bestLoad = ProgressRecordValue(loadText(top), entry.isEstimated, entry.session.loggedAt)
            }
            val estimate = OneRepMaxEstimator.best(entry.sets, isBarbell)
            if (estimate != null && estimate.pounds > (bestOneRepMaxPounds ?: 0.0) + TOLERANCE) {
                bestOneRepMaxPounds = estimate.pounds
                bestOneRepMax = ProgressRecordValue(estimate.text, entry.isEstimated, entry.session.loggedAt)
            }
        }
        return ProgressBoardRow(
            movementKey = key,
            movementName = latest.slot.movementName,
            pattern = latest.slot.pattern,
            isBarbell = isBarbell,
            bestLoad = bestLoad,
            bestOneRepMax = bestOneRepMax,
            mostReps = mostReps(entries, bestPounds),
            fastestTime = fastestTime(entries),
            lastLogged = latest.session.loggedAt,
            entryCount = entries.size,
        )
    }

    /** Most reps at the best load; for unloaded movements, most reps in one set. */
    private fun mostReps(entries: List<Entry>, bestPounds: Double?): ProgressRecordValue? {
        var bestReps = 0
        var best: ProgressRecordValue? = null
        for (entry in entries) {
            val repSets = entry.sets.filter { it.kind == SetKind.REPS && (it.reps ?: 0) > 0 }
            val candidates = if (bestPounds != null) {
                repSets.filter { (it.loadPounds ?: -1.0) >= bestPounds - TOLERANCE }
            } else {
                repSets.filter { it.loadValue == null }
            }
            val top = candidates.maxByOrNull { it.reps ?: 0 } ?: continue
            val reps = top.reps ?: continue
            if (reps <= bestReps) continue
            bestReps = reps
            val text = if (bestPounds == null) "$reps reps" else "$reps × ${loadText(top)}"
            best = ProgressRecordValue(text, entry.isEstimated, entry.session.loggedAt)
        }
        return best
    }

    private data class TimedEffort(val seconds: Int, val meters: Double?, val isEstimated: Boolean, val date: Long)

    /** Distance sets with a time, plus times read from older notes (which match any distance). */
    private fun timedEfforts(entry: Entry): List<TimedEffort> = entry.sets.mapNotNull { set ->
        val seconds = set.durationSeconds?.takeIf { it > 0 } ?: return@mapNotNull null
        when {
            set.kind == SetKind.DISTANCE -> TimedEffort(seconds, set.distanceMeters, entry.isEstimated, entry.session.loggedAt)
            set.kind == SetKind.TIME && entry.isEstimated -> TimedEffort(seconds, null, true, entry.session.loggedAt)
            else -> null
        }
    }

    /** Fastest time over the distance logged most recently. */
    private fun fastestTime(entries: List<Entry>): ProgressRecordValue? {
        val efforts = entries.flatMap(::timedEfforts)
        val latest = efforts.lastOrNull() ?: return null
        val comparable = efforts.filter { effort ->
            val meters = latest.meters
            val effortMeters = effort.meters
            meters == null || effortMeters == null || abs(meters - effortMeters) < 1
        }
        val fastest = comparable.minByOrNull { it.seconds } ?: return null
        var text = SetNumberFormat.clock(fastest.seconds)
        (fastest.meters ?: latest.meters)?.let { text += " · ${SetNumberFormat.distance(it)}" }
        return ProgressRecordValue(text, fastest.isEstimated, fastest.date)
    }

    // Movement detail

    fun detail(movementKey: String, sessions: List<ProgressSession>, barbellKeys: Set<String>): ProgressMovementDetail? {
        val list = entries(sessions)[movementKey]?.takeIf { it.isNotEmpty() } ?: return null
        val isBarbell = movementKey in barbellKeys
        val row = boardRow(movementKey, list, isBarbell) ?: return null
        val unit = list.asReversed().firstNotNullOfOrNull { heaviest(it.sets)?.weightUnit } ?: WeightUnit.LB
        val metric = metric(list, isBarbell, row.pattern)
        val points = if (metric == null) emptyList() else list.mapNotNull { entry ->
            value(metric, entry, isBarbell, unit)?.let { ProgressPoint(entry.slot.id, entry.session.loggedAt, it, entry.isEstimated) }
        }
        val recent = list.asReversed().take(RECENT_LIMIT).map { entry ->
            ProgressMovementEntry(
                id = entry.slot.id,
                sessionId = entry.session.id,
                date = entry.session.loggedAt,
                gymId = entry.session.gymId,
                summary = entry.slot.summary,
                isFromNotes = entry.slot.isFromNotes,
                isAdapted = entry.slot.isAdapted,
            )
        }
        return ProgressMovementDetail(row, metric, unit, points, recent)
    }

    /** Barbell lifts chart estimated 1RM, other loaded movements their top set, conditioning its time, and bodyweight movements their best reps. */
    private fun metric(entries: List<Entry>, isBarbell: Boolean, pattern: String): ProgressMetric? {
        val sets = entries.flatMap { it.sets }
        if (isBarbell && OneRepMaxEstimator.best(sets, true) != null) return ProgressMetric.ESTIMATED_ONE_REP_MAX
        if (heaviest(sets) != null) return ProgressMetric.TOP_SET_LOAD
        val hasTime = entries.any { timeValue(it) != null }
        if (pattern == MovementPattern.MONOSTRUCTURAL.key && hasTime) return ProgressMetric.TIME
        if (sets.any { it.kind == SetKind.REPS && (it.reps ?: 0) > 0 }) return ProgressMetric.BEST_REPS
        return if (hasTime) ProgressMetric.TIME else null
    }

    private fun value(metric: ProgressMetric, entry: Entry, isBarbell: Boolean, unit: WeightUnit): Double? = when (metric) {
        ProgressMetric.ESTIMATED_ONE_REP_MAX -> OneRepMaxEstimator.best(entry.sets, isBarbell)?.let { convert(it.pounds, unit) }
        ProgressMetric.TOP_SET_LOAD -> heaviest(entry.sets)?.loadPounds?.let { convert(it, unit) }
        ProgressMetric.BEST_REPS -> entry.sets.filter { it.kind == SetKind.REPS }.mapNotNull { it.reps }.filter { it > 0 }.maxOrNull()?.toDouble()
        ProgressMetric.TIME -> timeValue(entry)?.toDouble()
    }

    /** Fastest timed effort, else the total of timed sets (for example `15:00` easy). */
    private fun timeValue(entry: Entry): Int? {
        timedEfforts(entry).minOfOrNull { it.seconds }?.let { return it }
        val total = entry.sets.filter { it.kind == SetKind.TIME }.mapNotNull { it.durationSeconds }.sum()
        return if (total > 0) total else null
    }

    // Weekly volume

    /**
     * Completed sets per pattern per Monday week, from the range start (or first log) to this week, at most
     * [MAX_VOLUME_WEEKS] weeks. Sets read from older notes count as estimates.
     */
    fun weeklyVolume(sessions: List<ProgressSession>, start: Long?, now: Long, zone: ZoneId): List<ProgressVolumeWeek> {
        if (sessions.isEmpty()) return emptyList()
        val current = ProgressCalendar.weekStart(now, zone)
        val earliestLog = sessions.minOf { it.loggedAt }
        val from = ProgressCalendar.weekStart(start ?: earliestLog, zone)
        val cap = current.minusWeeks((MAX_VOLUME_WEEKS - 1).toLong())
        var week = if (from.isAfter(cap)) from else cap
        val weeks = linkedMapOf<LocalDate, MutableMap<String, Int>>()
        while (!week.isAfter(current)) {
            weeks[week] = mutableMapOf()
            week = week.plusWeeks(1)
        }
        for (session in sessions) {
            val bucket = weeks[ProgressCalendar.weekStart(session.loggedAt, zone)] ?: continue
            for (slot in session.slots) {
                val count = slot.effective.sets.size
                if (count == 0) continue
                bucket[slot.pattern] = (bucket[slot.pattern] ?: 0) + count
            }
        }
        return weeks.map { (start, counts) -> ProgressVolumeWeek(start, counts.toMap()) }
    }

    /**
     * Average logged RPE per Monday week, same window and cap as weekly volume.
     * Sets without RPE, incomplete sets, and notes-only logs add nothing. No schema change.
     */
    fun weeklyRPE(sessions: List<ProgressSession>, start: Long?, now: Long, zone: ZoneId): List<ProgressRPEWeek> {
        if (sessions.isEmpty()) return emptyList()
        val current = ProgressCalendar.weekStart(now, zone)
        val earliestLog = sessions.minOf { it.loggedAt }
        val from = ProgressCalendar.weekStart(start ?: earliestLog, zone)
        val cap = current.minusWeeks((MAX_VOLUME_WEEKS - 1).toLong())
        var week = if (from.isAfter(cap)) from else cap
        val totals = linkedMapOf<LocalDate, Pair<Double, Int>>()
        while (!week.isAfter(current)) {
            totals[week] = 0.0 to 0
            week = week.plusWeeks(1)
        }
        for (session in sessions) {
            val bucketKey = ProgressCalendar.weekStart(session.loggedAt, zone)
            val currentBucket = totals[bucketKey] ?: continue
            var sum = currentBucket.first
            var count = currentBucket.second
            for (value in rpeValues(session)) {
                sum += value
                count += 1
            }
            totals[bucketKey] = sum to count
        }
        return totals.map { (startWeek, bucket) ->
            val average = if (bucket.second == 0) null else bucket.first / bucket.second
            ProgressRPEWeek(startWeek, average, bucket.second)
        }
    }

    /** Average logged RPE per performed movement, highest average first, then name. */
    fun rpeByMovement(sessions: List<ProgressSession>): List<ProgressRPEMovement> {
        data class Bucket(var name: String, var sum: Double, var count: Int)
        val totals = linkedMapOf<String, Bucket>()
        for (session in sessions) {
            for (slot in session.slots) {
                val values = slot.effective.sets.mapNotNull { it.rpe }
                if (values.isEmpty()) continue
                val bucket = totals.getOrPut(slot.movementKey) { Bucket(slot.movementName, 0.0, 0) }
                bucket.name = slot.movementName
                bucket.sum += values.sum()
                bucket.count += values.size
            }
        }
        return totals.map { (key, value) ->
            ProgressRPEMovement(key, value.name, value.sum / value.count, value.count)
        }.sortedWith(compareByDescending<ProgressRPEMovement> { it.average }.thenBy { it.movementName })
    }

    private fun rpeValues(session: ProgressSession): List<Double> =
        session.slots.flatMap { it.effective.sets }.mapNotNull { it.rpe }

    // Summary

    fun weekSummary(sessions: List<ProgressSession>, planned: List<ProgressPlannedDay>, now: Long, zone: ZoneId): ProgressWeekSummary {
        val start = ProgressCalendar.startMillis(ProgressCalendar.weekStart(now, zone), zone)
        val end = ProgressCalendar.startMillis(ProgressCalendar.weekStart(now, zone).plusWeeks(1), zone)
        fun inWeek(millis: Long) = millis in start until end

        val trainingDays = planned.filter { inWeek(it.scheduledDate) && !it.isRestDay }
        val slots = sessions.filter { inWeek(it.loggedAt) }.flatMap { it.slots }
        val sets = slots.sumOf { it.effective.sets.size }
        val seconds = slots.filter { it.pattern == MovementPattern.MONOSTRUCTURAL.key }
            .flatMap { it.effective.sets }
            .mapNotNull { it.durationSeconds }
            .sum()
        return ProgressWeekSummary(
            sessionsDone = trainingDays.count { it.isCompleted },
            sessionsPlanned = trainingDays.size,
            completedSets = sets,
            conditioningMinutes = (seconds / 60.0).roundToInt(),
        )
    }

    // Helpers

    fun heaviest(sets: List<SetEntry>): SetEntry? =
        sets.filter { (it.loadPounds ?: 0.0) > 0 }.maxByOrNull { it.loadPounds ?: 0.0 }

    private fun loadText(set: SetEntry): String = "${SetNumberFormat.number(set.loadValue ?: 0.0)} ${set.weightUnit.raw}"

    private fun convert(pounds: Double, unit: WeightUnit): Double =
        if (unit == WeightUnit.KG) pounds / WeightUnit.POUNDS_PER_KILOGRAM else pounds
}
