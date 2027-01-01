package com.sweatbuddy.app.ui.progress

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.ProgressBoardRow
import com.sweatbuddy.app.domain.ProgressGymFilter
import com.sweatbuddy.app.domain.ProgressGymOption
import com.sweatbuddy.app.domain.ProgressRange
import com.sweatbuddy.app.domain.ProgressRecordValue
import com.sweatbuddy.app.domain.ProgressService
import com.sweatbuddy.app.domain.ProgressSession
import com.sweatbuddy.app.domain.ProgressWeekGroup
import com.sweatbuddy.app.domain.ProgressWeekSummary
import com.sweatbuddy.app.domain.ProgressVolumeWeek
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.theme.SweatColors
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

internal object ProgressText {
    private fun formatter(pattern: String) = DateTimeFormatter.ofPattern(pattern, Locale.getDefault())

    fun day(millis: Long): String = formatter("EEE, MMM d").format(Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()))
    fun shortDay(millis: Long): String = formatter("MMM d").format(Instant.ofEpochMilli(millis).atZone(ZoneId.systemDefault()))
    fun shortDay(date: LocalDate): String = formatter("MMM d").format(date)

    fun weekTitle(weekStart: LocalDate): String {
        val current = Dates.mondayStart()
        return when (weekStart) {
            current -> "This week"
            current.minusWeeks(1) -> "Last week"
            else -> "Week of ${shortDay(weekStart)}"
        }
    }

    fun duration(seconds: Int?): String? {
        if (seconds == null || seconds <= 0) return null
        return "${maxOf(1, Math.round(seconds / 60.0).toInt())} min"
    }
}

private sealed interface ProgressRoute {
    data class Session(val id: String) : ProgressRoute
    data class Movement(val key: String) : ProgressRoute
    data object MondayReview : ProgressRoute
}

private const val BOARD_PREVIEW_COUNT = 6

/** Progress tab: this week, filters, PR board, weekly volume, and history. Read-only. */
@Composable
internal fun ProgressScreen(
    viewModel: ProgressViewModel = viewModel(),
    locked: Boolean = false,
    onUnlock: () -> Unit = {},
    mondayPaid: Boolean = true,
    onUnlockMonday: () -> Unit = {},
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    var stack by remember { mutableStateOf(listOf<ProgressRoute>()) }
    BackHandler(enabled = stack.isNotEmpty()) { stack = stack.dropLast(1) }
    val open: (ProgressRoute) -> Unit = { stack = stack + it }
    val back: () -> Unit = { stack = stack.dropLast(1) }

    when (val route = stack.lastOrNull()) {
        is ProgressRoute.Session -> viewModel.session(route.id)?.let {
            SessionDetailScreen(it, state.gymNames, state.effortScale, onBack = back)
        }
        is ProgressRoute.Movement -> viewModel.detail(route.key)?.let { detail ->
            MovementDetailScreen(
                detail = detail,
                gymNames = state.gymNames,
                filterLabel = state.filterLabel,
                onBack = back,
                onOpenSession = { open(ProgressRoute.Session(it)) },
            )
        }
        ProgressRoute.MondayReview -> MondayReviewScreen(
            paid = mondayPaid,
            onUnlock = onUnlockMonday,
            onBack = back,
        )
        null -> if (locked) {
            LockedProgressHome(onUnlock)
        } else {
            ProgressHome(
                state,
                viewModel,
                onOpenMovement = { open(ProgressRoute.Movement(it)) },
                onOpenSession = { open(ProgressRoute.Session(it)) },
                onOpenMondayReview = { open(ProgressRoute.MondayReview) },
            )
        }
    }
}

@Composable
private fun LockedProgressHome(onUnlock: () -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-progress"),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Column {
            Text("PROGRESS", color = SweatColors.primaryText, style = com.sweatbuddy.app.ui.theme.SweatType.display)
            Text("History, records, and trends", color = SweatColors.secondaryText)
        }
        com.sweatbuddy.app.ui.paywall.LockedFeatureCard(com.sweatbuddy.app.domain.PaidFeature.PROGRESS, onUnlock)
    }
}

@Composable
private fun ProgressHome(
    state: ProgressUiState,
    viewModel: ProgressViewModel,
    onOpenMovement: (String) -> Unit,
    onOpenSession: (String) -> Unit,
    onOpenMondayReview: () -> Unit,
) {
    var showAll by rememberSaveable { mutableStateOf(false) }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-progress"),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Column {
            Text("PROGRESS", color = SweatColors.primaryText, style = com.sweatbuddy.app.ui.theme.SweatType.display)
            Text("History, records, and trends", color = SweatColors.secondaryText)
        }
        if (!state.loaded) return@Column
        if (!state.hasLogs) {
            ProgressCard(Modifier.testTag("progress-empty")) {
                Text("Nothing logged yet", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(
                    "Finish a session from Today and log your sets. Your history, personal records, estimated 1RM, and weekly charts appear here after the first log.",
                    color = SweatColors.secondaryText,
                    fontSize = 14.sp,
                )
            }
            ProgressCard(
                Modifier
                    .clickable(onClick = onOpenMondayReview)
                    .testTag("progress-monday-review"),
            ) {
                Text("MONDAY REVIEW", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                Text("Last week's digest and one adjustment for this week", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            }
            return@Column
        }
        state.summary?.let { SummaryCard(it) }
        ProgressCard(
            Modifier
                .clickable(onClick = onOpenMondayReview)
                .testTag("progress-monday-review"),
        ) {
            Text("MONDAY REVIEW", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Text("Last week's digest and one adjustment for this week", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            Text("Open any day. On Monday this is last week's coaching review.", color = SweatColors.secondaryText, fontSize = 13.sp)
        }
        FilterRow(state, viewModel)
        if (state.filtered.isEmpty()) {
            ProgressCard {
                Text("No logs match", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text("Try another gym, a longer range, or All patterns.", color = SweatColors.secondaryText, fontSize = 14.sp)
            }
            return@Column
        }
        BoardSection(state.board, showAll, onToggle = { showAll = !showAll }, onOpenMovement)
        VolumeSection(state.volume)
        EffortSection(state.rpeWeeks, state.rpeMovements)
        HistorySection(state.history, state.gymNames, onOpenSession)
    }
}

@Composable
internal fun ProgressCard(modifier: Modifier = Modifier, content: @Composable ColumnScope.() -> Unit) {
    Column(
        modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.divider, RoundedCornerShape(14.dp))
            .background(SweatColors.charcoalMid.copy(alpha = 0.45f), RoundedCornerShape(14.dp))
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
        content = content,
    )
}

@Composable
internal fun SectionTitle(title: String, detail: String? = null) {
    Column {
        Text(title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
        if (detail != null) Text(detail, color = SweatColors.secondaryText, fontSize = 13.sp)
    }
}

@Composable
internal fun FromNotesBadge() {
    Text(
        "from notes",
        color = SweatColors.mutedText,
        fontSize = 11.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .border(1.dp, SweatColors.divider, RoundedCornerShape(50))
            .padding(horizontal = 6.dp, vertical = 1.dp)
            .testTag("from-notes"),
    )
}

@Composable
private fun SummaryCard(summary: ProgressWeekSummary) {
    ProgressCard(Modifier.testTag("progress-summary")) {
        Text("THIS WEEK · ALL GYMS", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        Row(Modifier.fillMaxWidth()) {
            Stat("${summary.sessionsDone}/${summary.sessionsPlanned}", "sessions", Modifier.weight(1f))
            Stat("${summary.completedSets}", "sets done", Modifier.weight(1f))
            Stat("${summary.conditioningMinutes}", "conditioning min", Modifier.weight(1f))
        }
    }
}

@Composable
private fun Stat(value: String, label: String, modifier: Modifier) {
    Column(modifier) {
        Text(value, color = SweatColors.primaryText, fontSize = 22.sp, fontWeight = FontWeight.Bold)
        Text(label, color = SweatColors.secondaryText, fontSize = 12.sp)
    }
}

@Composable
private fun FilterRow(state: ProgressUiState, viewModel: ProgressViewModel) {
    val filter = state.filter
    Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        FilterChip(
            text = state.gymOptions.firstOrNull { it.filter == filter.gym }?.label ?: "All gyms",
            active = filter.gym != ProgressGymFilter.All,
            tag = "progress-filter-gym",
            options = state.gymOptions.map(ProgressGymOption::label),
        ) { index -> viewModel.setFilter(filter.copy(gym = state.gymOptions[index].filter)) }
        FilterChip(
            text = filter.range.label,
            active = filter.range != ProgressRange.EIGHT_WEEKS,
            tag = "progress-filter-range",
            options = ProgressRange.entries.map { it.label },
        ) { index -> viewModel.setFilter(filter.copy(range = ProgressRange.entries[index])) }
        val patterns = listOf<MovementPattern?>(null) + MovementPattern.entries
        FilterChip(
            text = filter.pattern?.label?.replaceFirstChar { it.uppercase() } ?: "All patterns",
            active = filter.pattern != null,
            tag = "progress-filter-pattern",
            options = patterns.map { it?.label?.replaceFirstChar { c -> c.uppercase() } ?: "All patterns" },
        ) { index -> viewModel.setFilter(filter.copy(pattern = patterns[index])) }
    }
}

@Composable
private fun FilterChip(text: String, active: Boolean, tag: String, options: List<String>, onSelect: (Int) -> Unit) {
    var expanded by remember { mutableStateOf(false) }
    Box {
        Text(
            "$text ▾",
            color = if (active) Color.White else SweatColors.primaryText,
            fontWeight = FontWeight.SemiBold,
            fontSize = 14.sp,
            modifier = Modifier
                .border(1.dp, if (active) Color.Transparent else SweatColors.controlBorder, RoundedCornerShape(50))
                .background(
                    if (active) SweatColors.accent else Color.Transparent,
                    RoundedCornerShape(50),
                )
                .clickable { expanded = true }
                .padding(horizontal = 12.dp, vertical = 8.dp)
                .testTag(tag),
        )
        DropdownMenu(expanded = expanded, onDismissRequest = { expanded = false }) {
            options.forEachIndexed { index, option ->
                DropdownMenuItem(text = { Text(option) }, onClick = {
                    expanded = false
                    onSelect(index)
                })
            }
        }
    }
}

@Composable
private fun BoardSection(rows: List<ProgressBoardRow>, showAll: Boolean, onToggle: () -> Unit, onOpenMovement: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("PR board", "Your bests per movement. Estimated 1RM uses barbell sets of 1–10 reps.")
        if (rows.isEmpty()) Text("No loads, reps, or times to compare yet.", color = SweatColors.secondaryText)
        (if (showAll) rows else rows.take(BOARD_PREVIEW_COUNT)).forEach { row ->
            BoardRowCard(row, Modifier.clickable { onOpenMovement(row.movementKey) }.testTag("progress-record-${row.movementKey}"))
        }
        if (rows.size > BOARD_PREVIEW_COUNT) {
            Text(
                if (showAll) "Show fewer" else "Show all ${rows.size} movements",
                color = SweatColors.steelBright,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.clickable(onClick = onToggle).padding(vertical = 4.dp),
            )
        }
    }
}

@Composable
internal fun BoardRowCard(row: ProgressBoardRow, modifier: Modifier = Modifier, showsChevron: Boolean = true) {
    val cells = buildList<Pair<String, ProgressRecordValue>> {
        row.bestLoad?.let { add("BEST LOAD" to it) }
        row.bestOneRepMax?.let { add("EST. 1RM" to it) }
        row.mostReps?.let { add((if (row.bestLoad == null) "MOST REPS" else "REPS AT BEST") to it) }
        row.fastestTime?.let { add("FASTEST" to it) }
    }
    ProgressCard(modifier) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(row.movementName, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text(row.pattern.uppercase(), color = ProgressPalette.color(row.pattern), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            if (showsChevron) Text("  ›", color = SweatColors.mutedText)
        }
        cells.chunked(2).forEach { pair ->
            Row(Modifier.fillMaxWidth()) {
                pair.forEach { (label, value) ->
                    Column(Modifier.weight(1f)) {
                        Text(label, color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                        Text(value.text, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
                        if (value.isEstimated) FromNotesBadge()
                    }
                }
                if (pair.size == 1) Box(Modifier.weight(1f))
            }
        }
        Text(
            "Last logged ${ProgressText.shortDay(row.lastLogged)} · ${row.entryCount} ${if (row.entryCount == 1) "log" else "logs"}",
            color = SweatColors.secondaryText,
            fontSize = 12.sp,
        )
    }
}

@Composable
private fun VolumeSection(weeks: List<ProgressVolumeWeek>) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("Weekly volume", "Completed sets per pattern, Monday to Sunday.")
        ProgressCard {
            if (weeks.all { it.total == 0 }) {
                Text("No completed sets in this range.", color = SweatColors.secondaryText)
            } else {
                VolumeBarChart(weeks)
                weeks.lastOrNull()?.let { Text("This week: ${it.total} sets", color = SweatColors.secondaryText, fontSize = 12.sp) }
            }
        }
    }
}

@Composable
private fun EffortSection(
    weeks: List<com.sweatbuddy.app.domain.ProgressRPEWeek>,
    movements: List<com.sweatbuddy.app.domain.ProgressRPEMovement>,
) {
    val hasEffort = weeks.any { it.average != null } || movements.isNotEmpty()
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.testTag("progress-effort-trend")) {
        SectionTitle("Effort trend", "Average RPE by week and by movement. Only sets with logged effort count.")
        ProgressCard {
            if (!hasEffort) {
                Text("No effort logged in this range.", color = SweatColors.secondaryText)
            } else {
                if (weeks.any { it.average != null }) {
                    Text("BY WEEK", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    RpeWeekChart(weeks)
                }
                if (movements.isNotEmpty()) {
                    Text("BY MOVEMENT", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    RpeMovementChart(movements)
                }
            }
        }
    }
}

@Composable
private fun HistorySection(groups: List<ProgressWeekGroup>, gymNames: Map<String, String>, onOpenSession: (String) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle("History", "Tap a session to see its slots and sets.")
        groups.forEach { group ->
            Text(
                ProgressText.weekTitle(group.weekStart).uppercase(),
                color = SweatColors.mutedText,
                fontSize = 12.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.padding(top = 4.dp),
            )
            group.sessions.forEach { session ->
                HistoryRow(session, ProgressService.gymLabel(session.gymId, gymNames), Modifier.clickable { onOpenSession(session.id) }.testTag("progress-session-${session.id}"))
            }
        }
    }
}

@Composable
private fun HistoryRow(session: ProgressSession, gymName: String, modifier: Modifier) {
    val lines = ProgressService.topLines(session)
    val hidden = session.slots.count { it.summary.isNotEmpty() } - lines.size
    val meta = listOfNotNull(ProgressText.day(session.loggedAt), gymName, ProgressText.duration(session.durationSeconds)).joinToString(" · ")
    ProgressCard(modifier) {
        Row(Modifier.fillMaxWidth()) {
            Text(session.title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            Text("›", color = SweatColors.mutedText)
        }
        Text(meta, color = SweatColors.secondaryText, fontSize = 12.sp)
        if (lines.isEmpty()) Text("No sets logged", color = SweatColors.mutedText, fontSize = 12.sp)
        lines.forEach { line ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                Text(line.movementName, color = SweatColors.steelBright, fontSize = 14.sp)
                Text(line.summary, color = SweatColors.primaryText, fontSize = 14.sp, maxLines = 1)
                if (line.isFromNotes) FromNotesBadge()
            }
        }
        if (hidden > 0) Text("+$hidden more", color = SweatColors.mutedText, fontSize = 12.sp)
    }
}
