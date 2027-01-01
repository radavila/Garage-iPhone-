package com.sweatbuddy.app.ui.progress

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.ProgressMetric
import com.sweatbuddy.app.domain.ProgressMovementDetail
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.ProgressSession
import com.sweatbuddy.app.domain.ProgressSlot
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SetNumberFormat
import com.sweatbuddy.app.ui.theme.SweatColors
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** `185 lb × 5 · RIR 2`, `45 s`, `1000 m in 3:42`. Same wording as iPhone `ProgressFormat.setLine`. */
internal fun progressSetLine(set: SetEntry, effortScale: EffortScale): String {
    var text = when (set.kind) {
        SetKind.REPS -> when {
            set.loadValue != null && set.reps != null -> "${SetNumberFormat.number(set.loadValue)} ${set.weightUnit.raw} × ${set.reps}"
            set.loadValue != null -> "${SetNumberFormat.number(set.loadValue)} ${set.weightUnit.raw}"
            set.reps != null -> "${set.reps} reps"
            else -> "–"
        }
        SetKind.TIME -> {
            val seconds = set.durationSeconds ?: 0
            if (seconds < 60) "$seconds s" else SetNumberFormat.clock(seconds)
        }
        SetKind.DISTANCE -> {
            val distance = set.distanceMeters?.let(SetNumberFormat::distance).orEmpty()
            val seconds = set.durationSeconds
            when {
                seconds == null -> distance
                distance.isEmpty() -> SetNumberFormat.clock(seconds)
                else -> "$distance in ${SetNumberFormat.clock(seconds)}"
            }
        }
    }
    val rpe = set.rpe
    if (effortScale != EffortScale.OFF && rpe != null) text += " · ${effortScale.labelForRpe(rpe)}"
    return text
}

@Composable
private fun BackRow(onBack: () -> Unit) {
    Text(
        "‹ Progress",
        color = SweatColors.steelBright,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.clickable(onClick = onBack).padding(vertical = 6.dp).testTag("progress-back"),
    )
}

/** Read-only view of one logged session: slots, sets, Adapted marks, and the scaling line. */
@Composable
internal fun SessionDetailScreen(
    session: ProgressSession,
    gymNames: Map<String, String>,
    effortScale: EffortScale,
    onBack: () -> Unit,
) {
    val date = DateTimeFormatter.ofPattern("EEEE, MMM d, yyyy", Locale.getDefault())
        .format(Instant.ofEpochMilli(session.loggedAt).atZone(ZoneId.systemDefault()))
    val meta = listOfNotNull(date, ProgressService.gymLabel(session.gymId, gymNames), ProgressText.duration(session.durationSeconds))
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("progress-session-detail"),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        BackRow(onBack)
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(session.title, color = SweatColors.primaryText, fontSize = 30.sp, fontWeight = FontWeight.Bold)
            Text(meta.joinToString(" · "), color = SweatColors.secondaryText, fontSize = 14.sp)
            if (session.score > 0) Text("Score ${session.score}", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
            session.conditioningLine?.let { Text(it, color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold) }
            session.scalingLine?.let { Text(it, color = SweatColors.secondaryText, fontSize = 13.sp) }
            session.warmUpLine?.let { Text(it, color = SweatColors.secondaryText, fontSize = 13.sp) }
        }
        session.slots.sortedBy { it.position }.forEach { SlotCard(it, effortScale) }
        if (session.notes.isNotBlank()) {
            ProgressCard {
                Text("NOTES", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                Text(session.notes, color = SweatColors.primaryText, fontSize = 14.sp)
            }
        }
        Text("Past results are view-only.", color = SweatColors.mutedText, fontSize = 12.sp)
    }
}

@Composable
private fun SlotCard(slot: ProgressSlot, effortScale: EffortScale) {
    val effective = slot.effective
    ProgressCard {
        Row(Modifier.fillMaxWidth()) {
            Text("${slot.position}. ${slot.movementName}", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text(slot.pattern.uppercase(), color = ProgressPalette.color(slot.pattern), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        }
        if (slot.isAdapted) {
            Text(
                slot.plannedMovementName?.let { "Adapted · was $it" } ?: "Adapted",
                color = SweatColors.steelBright,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
            )
        }
        if (effective.isEstimated) {
            if (slot.summary.isEmpty()) {
                Text("No sets logged", color = SweatColors.mutedText, fontSize = 14.sp)
            } else {
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(slot.summary, color = SweatColors.primaryText, fontSize = 14.sp)
                    FromNotesBadge()
                }
                Text(
                    "Logged as text before set-level logging. Records and charts read it as an estimate.",
                    color = SweatColors.secondaryText,
                    fontSize = 12.sp,
                )
            }
        } else {
            effective.sets.forEachIndexed { index, set ->
                Row {
                    Text("Set ${index + 1}", color = SweatColors.mutedText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.width(48.dp))
                    Text(progressSetLine(set, effortScale), color = SweatColors.primaryText, fontSize = 14.sp)
                }
            }
        }
        if (slot.notes.isNotBlank()) Text(slot.notes, color = SweatColors.secondaryText, fontSize = 12.sp)
    }
}

/** One movement: a chart over time, its records, and the last 10 logs. */
@Composable
internal fun MovementDetailScreen(
    detail: ProgressMovementDetail,
    gymNames: Map<String, String>,
    filterLabel: String,
    onBack: () -> Unit,
    onOpenSession: (String) -> Unit,
) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("progress-movement-detail"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        BackRow(onBack)
        Column {
            Text(detail.row.movementName, color = SweatColors.primaryText, fontSize = 30.sp, fontWeight = FontWeight.Bold)
            Text("${detail.row.pattern.replaceFirstChar { it.uppercase() }} · $filterLabel", color = SweatColors.secondaryText, fontSize = 14.sp)
        }
        ProgressCard {
            val metric = detail.metric
            if (metric == null || detail.points.isEmpty()) {
                Text("Log loads, reps, or times for this movement to see a chart.", color = SweatColors.secondaryText)
            } else {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Text(metric.label.uppercase(), color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
                    Text(detail.valueText(detail.points.last().value), color = SweatColors.primaryText, fontSize = 20.sp, fontWeight = FontWeight.Bold)
                }
                TrendLineChart(detail.points, metric.label, detail::valueText)
                Text(caption(metric, detail), color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        }
        BoardRowCard(detail.row, showsChevron = false)
        SectionTitle("Recent logs", "Newest first, up to ${ProgressService.RECENT_LIMIT}.")
        detail.recent.forEach { entry ->
            Column(Modifier.fillMaxWidth().clickable { onOpenSession(entry.sessionId) }.padding(vertical = 6.dp)) {
                Text("${ProgressText.day(entry.date)} · ${ProgressService.gymLabel(entry.gymId, gymNames)}", color = SweatColors.secondaryText, fontSize = 12.sp)
                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(entry.summary.ifEmpty { "No sets logged" }, color = if (entry.summary.isEmpty()) SweatColors.mutedText else SweatColors.primaryText, fontSize = 14.sp)
                    if (entry.isFromNotes) FromNotesBadge()
                    if (entry.isAdapted) Text("Adapted", color = SweatColors.steelBright, fontSize = 12.sp)
                }
            }
            HorizontalDivider(color = SweatColors.divider)
        }
    }
}

private fun caption(metric: ProgressMetric, detail: ProgressMovementDetail): String {
    var text = when (metric) {
        ProgressMetric.ESTIMATED_ONE_REP_MAX ->
            "Estimated from your best set each session: load × (1 + reps ÷ 30), with reps in reserve added when you logged effort. An estimate, not a tested max."
        ProgressMetric.TOP_SET_LOAD -> "Heaviest completed set each session, in ${detail.unit.raw}."
        ProgressMetric.BEST_REPS -> "Most reps in one set each session."
        ProgressMetric.TIME -> "Fastest time each session; lower is faster."
    }
    if (detail.points.any { it.isEstimated }) text += " Hollow points are read from older notes."
    return text
}
