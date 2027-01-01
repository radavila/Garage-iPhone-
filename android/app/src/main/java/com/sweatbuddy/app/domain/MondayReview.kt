package com.sweatbuddy.app.domain

import java.time.DayOfWeek
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import kotlin.math.max
import kotlin.math.min

enum class MondayReviewDecision { ACCEPTED, KEPT }

enum class MondayRpeTrend(val label: String) {
    EASIER("Easier than the week before"),
    HARDER("Harder than the week before"),
    STEADY("About the same as the week before"),
    UNKNOWN("Not enough effort data"),
}

data class MondayReviewBest(val movementKey: String, val movementName: String, val text: String)

data class MondayReviewWarmUp(
    val completed: Int,
    val partial: Int,
    val skipped: Int,
    val notStarted: Int,
    val sessions: Int,
) {
    val line: String get() = if (sessions == 0) "No warm-up recorded" else "Warm-up completed $completed of $sessions"
}

sealed interface MondayAdjustmentKind {
    data class DropDays(val from: Int, val to: Int, val missed: Int) : MondayAdjustmentKind
    data class AddLoad(val movementKey: String, val movementName: String, val deltaPounds: Double) : MondayAdjustmentKind
    data class HoldLoad(val movementName: String) : MondayAdjustmentKind
    data object KeepPlan : MondayAdjustmentKind
}

data class MondayAdjustment(val kind: MondayAdjustmentKind, val title: String, val detail: String)

data class MondayReviewPatternStat(val pattern: String, val sets: Int, val volumePounds: Double)

data class MondayReview(
    val reviewWeekStart: LocalDate,
    val comingWeekStart: LocalDate,
    val summary: ProgressWeekSummary,
    val patterns: List<MondayReviewPatternStat>,
    val newBests: List<MondayReviewBest>,
    val rpeThisWeek: Double?,
    val rpePriorWeek: Double?,
    val rpeTrend: MondayRpeTrend,
    val warmUp: MondayReviewWarmUp?,
    val currentDaysPerWeek: Int,
    val adjustment: MondayAdjustment,
)

/** Same tables as iPhone `MondayReviewService`. Session counts reuse `ProgressService.weekSummary`. */
object MondayReviewService {
    const val LOAD_STEP_POUNDS = 5.0
    const val HOLD_RPE = 8.5
    const val EASY_RPE = 7.5

    fun reviewWeekStart(now: Long, zone: ZoneId): LocalDate =
        ProgressCalendar.weekStart(now, zone).minusWeeks(1)

    fun comingWeekStart(now: Long, zone: ZoneId): LocalDate = ProgressCalendar.weekStart(now, zone)

    fun isMonday(now: Long, zone: ZoneId): Boolean =
        Instant.ofEpochMilli(now).atZone(zone).dayOfWeek == DayOfWeek.MONDAY

    fun shouldAskNotificationPermission(hasCompletedOnboarding: Boolean, hasOpenedReview: Boolean): Boolean =
        hasCompletedOnboarding && hasOpenedReview

    fun build(
        sessions: List<ProgressSession>,
        planned: List<ProgressPlannedDay>,
        trainingDaysPerWeek: Int,
        now: Long,
        zone: ZoneId,
    ): MondayReview {
        val reviewStart = reviewWeekStart(now, zone)
        val comingStart = comingWeekStart(now, zone)
        val reviewNow = ProgressCalendar.startMillis(reviewStart.plusDays(3), zone)
        val priorStart = reviewStart.minusWeeks(1)
        val summary = ProgressService.weekSummary(sessions, planned, reviewNow, zone)
        val reviewSessions = sessions.filter { inWeek(it.loggedAt, reviewStart, zone) }
        val priorSessions = sessions.filter { inWeek(it.loggedAt, priorStart, zone) }
        val patterns = patternStats(reviewSessions)
        val bests = newBests(reviewSessions, sessions, ProgressCalendar.startMillis(reviewStart, zone))
        val rpeThis = averageRpe(reviewSessions)
        val rpePrior = averageRpe(priorSessions)
        val days = currentDays(trainingDaysPerWeek, summary.sessionsPlanned)
        return MondayReview(
            reviewWeekStart = reviewStart,
            comingWeekStart = comingStart,
            summary = summary,
            patterns = patterns,
            newBests = bests,
            rpeThisWeek = rpeThis,
            rpePriorWeek = rpePrior,
            rpeTrend = rpeTrend(rpeThis, rpePrior),
            warmUp = warmUpSummary(reviewSessions),
            currentDaysPerWeek = days,
            adjustment = propose(summary, days, rpeThis, bests, reviewSessions),
        )
    }

    fun propose(
        summary: ProgressWeekSummary,
        currentDays: Int,
        rpe: Double?,
        newBests: List<MondayReviewBest>,
        sessions: List<ProgressSession>,
    ): MondayAdjustment {
        val missed = max(0, summary.sessionsPlanned - summary.sessionsDone)
        if (missed >= 2 && currentDays > 2) {
            val to = max(2, min(currentDays - 1, max(summary.sessionsDone, 2)))
            if (to < currentDays) {
                val title = if (missed == 2) {
                    "Two missed sessions — dropping to $to days this week?"
                } else {
                    "$missed missed sessions — dropping to $to days this week?"
                }
                return MondayAdjustment(
                    MondayAdjustmentKind.DropDays(currentDays, to, missed),
                    title,
                    "Accept rebuilds this week at $to training days. Completed days stay. Keep as-is leaves the plan alone.",
                )
            }
        }
        if (rpe != null && rpe >= HOLD_RPE) {
            val name = focusMovement(sessions)?.second ?: "top sets"
            return MondayAdjustment(
                MondayAdjustmentKind.HoldLoad(name),
                "Effort ran high — holding ${name.lowercase()} loads this week?",
                "Accept keeps this week's loads as prescribed. Keep as-is also leaves the plan alone.",
            )
        }
        val easyEnough = rpe == null || rpe <= EASY_RPE || newBests.isNotEmpty()
        val focus = focusMovement(sessions)
        if (missed < 2 && easyEnough && focus != null && focus.third > 0) {
            val next = focus.third + LOAD_STEP_POUNDS
            return MondayAdjustment(
                MondayAdjustmentKind.AddLoad(focus.first, focus.second, LOAD_STEP_POUNDS),
                "Add 5 lb to ${focus.second.lowercase()} top set",
                "Last top set ${SetNumberFormat.number(focus.third)} lb. Accept writes ${SetNumberFormat.number(next)} lb onto this week's ${focus.second.lowercase()} work.",
            )
        }
        return MondayAdjustment(
            MondayAdjustmentKind.KeepPlan,
            "Keep this week's plan as written",
            "Nothing in last week calls for a change. Accept and Keep as-is both leave the generated week alone.",
        )
    }

    fun bumpLoad(prescription: String, targetPounds: Double, unit: WeightUnit = WeightUnit.LB): String {
        val display = if (unit == WeightUnit.KG) targetPounds / WeightUnit.POUNDS_PER_KILOGRAM else targetPounds
        val stamp = "${SetNumberFormat.number(display)} ${unit.raw}"
        val pattern = Regex("""(\d+(?:\.\d+)?)\s*(lb|lbs|kg|kgs|#)\b""", RegexOption.IGNORE_CASE)
        if (pattern.containsMatchIn(prescription)) {
            return pattern.replaceFirst(prescription, stamp)
        }
        val trimmed = prescription.trim()
        return if (trimmed.isEmpty()) stamp else "$trimmed · $stamp"
    }

    fun patternStats(sessions: List<ProgressSession>): List<MondayReviewPatternStat> {
        val sets = mutableMapOf<String, Int>()
        val volume = mutableMapOf<String, Double>()
        for (session in sessions) {
            for (slot in session.slots) {
                val completed = slot.effective.sets.filter { it.isCompleted }
                if (completed.isEmpty()) continue
                sets[slot.pattern] = (sets[slot.pattern] ?: 0) + completed.size
                for (set in completed) {
                    val pounds = set.loadPounds
                    val reps = set.reps
                    if (pounds != null && reps != null && reps > 0) {
                        volume[slot.pattern] = (volume[slot.pattern] ?: 0.0) + pounds * reps
                    }
                }
            }
        }
        return MovementPattern.entries.mapNotNull { pattern ->
            val count = sets[pattern.key] ?: 0
            if (count == 0) null
            else MondayReviewPatternStat(pattern.key, count, volume[pattern.key] ?: 0.0)
        }
    }

    fun newBests(
        reviewSessions: List<ProgressSession>,
        allSessions: List<ProgressSession>,
        reviewStart: Long,
    ): List<MondayReviewBest> {
        val prior = mutableMapOf<String, Double>()
        for (session in allSessions.filter { it.loggedAt < reviewStart }) {
            for (slot in session.slots) {
                val top = ProgressService.heaviest(slot.effective.sets)?.loadPounds ?: continue
                prior[slot.movementKey] = max(prior[slot.movementKey] ?: 0.0, top)
            }
        }
        val weekBest = mutableMapOf<String, Pair<String, Double>>()
        for (session in reviewSessions) {
            for (slot in session.slots) {
                val top = ProgressService.heaviest(slot.effective.sets)?.loadPounds ?: continue
                if (top > (weekBest[slot.movementKey]?.second ?: 0.0)) {
                    weekBest[slot.movementKey] = slot.movementName to top
                }
            }
        }
        return weekBest.mapNotNull { (key, value) ->
            if (value.second > (prior[key] ?: 0.0) + 0.001) {
                MondayReviewBest(key, value.first, "${SetNumberFormat.number(value.second)} lb")
            } else {
                null
            }
        }.sortedBy { it.movementName }
    }

    fun averageRpe(sessions: List<ProgressSession>): Double? {
        val values = sessions.flatMap { it.slots }.flatMap { it.effective.sets }.mapNotNull { it.rpe }
        if (values.isEmpty()) return null
        return values.average()
    }

    fun rpeTrend(thisWeek: Double?, priorWeek: Double?): MondayRpeTrend {
        if (thisWeek == null || priorWeek == null) return MondayRpeTrend.UNKNOWN
        val delta = thisWeek - priorWeek
        return when {
            delta >= 0.3 -> MondayRpeTrend.HARDER
            delta <= -0.3 -> MondayRpeTrend.EASIER
            else -> MondayRpeTrend.STEADY
        }
    }

    fun warmUpSummary(sessions: List<ProgressSession>): MondayReviewWarmUp? {
        val marked = sessions.filter { it.warmUpStatus != null }
        if (marked.isEmpty()) return null
        var completed = 0
        var partial = 0
        var skipped = 0
        var notStarted = 0
        for (session in marked) {
            when (WarmUpStatus.from(session.warmUpStatus)) {
                WarmUpStatus.COMPLETED -> completed++
                WarmUpStatus.PARTIAL -> partial++
                WarmUpStatus.SKIPPED -> skipped++
                else -> notStarted++
            }
        }
        return MondayReviewWarmUp(completed, partial, skipped, notStarted, marked.size)
    }

    private fun currentDays(trainingDaysPerWeek: Int, planned: Int): Int {
        if (trainingDaysPerWeek > 0) return TrainingDaySchedule.clamp(trainingDaysPerWeek)
        if (planned > 0) return planned.coerceIn(2, 6)
        return 6
    }

    private fun focusMovement(sessions: List<ProgressSession>): Triple<String, String, Double>? {
        var bestSquat: Triple<String, String, Double>? = null
        var bestAny: Triple<String, String, Double>? = null
        for (session in sessions) {
            for (slot in session.slots) {
                val pounds = ProgressService.heaviest(slot.effective.sets)?.loadPounds ?: continue
                val row = Triple(slot.movementKey, slot.movementName, pounds)
                if (pounds > (bestAny?.third ?: 0.0)) bestAny = row
                if (slot.pattern == MovementPattern.SQUAT.key && pounds > (bestSquat?.third ?: 0.0)) bestSquat = row
            }
        }
        return bestSquat ?: bestAny
    }

    private fun inWeek(millis: Long, start: LocalDate, zone: ZoneId): Boolean {
        val from = ProgressCalendar.startMillis(start, zone)
        val to = ProgressCalendar.startMillis(start.plusWeeks(1), zone)
        return millis in from until to
    }
}
