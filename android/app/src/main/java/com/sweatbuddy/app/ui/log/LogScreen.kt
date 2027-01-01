package com.sweatbuddy.app.ui.log

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.lifecycle.viewmodel.compose.viewModel
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.LastTimeHint
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.WeightUnit
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.AppViewModel
import com.sweatbuddy.app.ui.components.Field
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.theme.SweatColors
import kotlinx.coroutines.delay

@Composable
internal fun LogScreen(viewModel: AppViewModel, state: AppUiState, logViewModel: LogViewModel = viewModel()) {
    val workout = state.logWorkout ?: return
    LaunchedEffect(workout.workout.id) { logViewModel.open(workout.workout.id) }
    val session by logViewModel.session.collectAsStateWithLifecycle()
    val current = session?.takeIf { it.workoutId == workout.workout.id }

    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-log"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        TextButton(
            onClick = {
                logViewModel.close()
                viewModel.closeLog()
            },
            modifier = Modifier.testTag("log-close"),
        ) { Text("Close", color = SweatColors.steelBright) }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Text("Log results", color = SweatColors.primaryText, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        Text("${workout.workout.title} · ${Dates.weekdayShort(workout.workout.scheduledDate)}", color = SweatColors.secondaryText)

        if (current == null) {
            Text("Loading…", color = SweatColors.mutedText)
            return@Column
        }
        val draft = current.draft

        androidx.compose.foundation.text.BasicTextField(
            value = draft.scoreText,
            onValueChange = { logViewModel.setScore(it) },
            textStyle = androidx.compose.ui.text.TextStyle(color = SweatColors.primaryText, fontSize = 56.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            modifier = Modifier.fillMaxWidth().testTag("session-score"),
            decorationBox = { inner ->
                Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) {
                    if (draft.scoreText.isEmpty()) {
                        Text("—", color = SweatColors.mutedText, fontSize = 56.sp, fontWeight = FontWeight.Bold)
                    }
                    inner()
                }
            },
        )
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally) {
            Text("Session score (optional)", color = SweatColors.secondaryText)
            Text(
                "Your own 1–100 rating of the session; leave blank if you don’t score.",
                color = SweatColors.mutedText,
                fontSize = 12.sp,
                textAlign = TextAlign.Center,
            )
            draft.conditioning?.historyLine?.let {
                Text(it, color = SweatColors.primaryText, fontSize = 14.sp)
            }
        }

        draft.slots.forEach { slot ->
            SlotLogCard(slot, current.hints[slot.position], current.effortScale, logViewModel, current.plateProfiles[slot.movementKey])
        }

        Text(
            "Only sets marked done count toward last time and records.",
            color = SweatColors.mutedText,
            fontSize = 12.sp,
            textAlign = TextAlign.Center,
            modifier = Modifier.fillMaxWidth(),
        )
        PrimaryButton("SAVE RESULT", "save-result") {
            val finished = logViewModel.finish() ?: draft
            viewModel.saveLog(finished.scoreText, skip = false, drafts = finished.slots)
        }
        Text(
            "Skip",
            color = SweatColors.secondaryText,
            modifier = Modifier.fillMaxWidth().clickable {
                val finished = logViewModel.finish() ?: draft
                viewModel.saveLog(finished.scoreText, skip = true, drafts = emptyList())
            }.padding(8.dp).testTag("skip-log"),
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun SlotLogCard(
    slot: SlotLogDraft,
    hint: LastTimeHint?,
    effortScale: EffortScale,
    logViewModel: LogViewModel,
    plateProfile: GymInventoryProfile?,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.divider, RoundedCornerShape(14.dp))
            .background(SweatColors.charcoalMid.copy(alpha = 0.45f), RoundedCornerShape(14.dp))
            .padding(14.dp)
            .testTag("slot-card-${slot.position}"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("${slot.position}. ${slot.movementName}", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            if (slot.sets.any { it.kind == SetKind.REPS }) {
                UnitMenu(slot) { logViewModel.setUnit(slot.position, it) }
                Spacer(Modifier.width(8.dp))
            }
            Text(slot.pattern.uppercase(), color = SweatColors.mutedText, fontSize = 11.sp)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            Text(slot.plannedPrescription, color = SweatColors.secondaryText, fontSize = 12.sp)
            slot.adaptedLabel?.let { Text(it, color = SweatColors.steelBright, fontSize = 12.sp) }
        }
        hint?.let { last ->
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(last.line(), color = SweatColors.secondaryText, fontSize = 12.sp, modifier = Modifier.testTag("last-time-${slot.position}"))
                    if (last.isEstimated) Text("From notes", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                }
                if (last.sets.isNotEmpty()) {
                    TextButton(onClick = { logViewModel.fillFromLastTime(slot.position) }) {
                        Text("Fill", color = SweatColors.steelBright, fontSize = 12.sp)
                    }
                }
            }
        }
        slot.sets.forEachIndexed { index, entry ->
            androidx.compose.runtime.key(entry.id) {
                SetRow(
                    index = index + 1,
                    entry = entry,
                    effortScale = effortScale,
                    onChange = { updated -> logViewModel.updateSet(slot.position, entry.id) { updated } },
                    onDelete = { logViewModel.deleteSet(slot.position, entry.id) },
                    plateProfile = plateProfile,
                )
            }
        }
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            CardAction("+ Set", "add-set-${slot.position}") { logViewModel.addSet(slot.position) }
            CardAction("Copy last set", "copy-set-${slot.position}") { logViewModel.copyLastSet(slot.position) }
            Spacer(Modifier.weight(1f))
            val allDone = slot.sets.isNotEmpty() && slot.sets.all { it.isCompleted }
            CardAction(if (allDone) "Clear done" else "All done", "all-done-${slot.position}") { logViewModel.toggleAllDone(slot.position) }
        }
        Field(slot.notes, "Notes", Modifier.fillMaxWidth()) { logViewModel.setNotes(slot.position, it) }
    }
}

@Composable
private fun CardAction(label: String, tag: String, onClick: () -> Unit) {
    Text(
        label,
        color = SweatColors.steelBright,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.clickable(onClick = onClick).padding(horizontal = 6.dp, vertical = 8.dp).testTag(tag),
    )
}

@Composable
private fun UnitMenu(slot: SlotLogDraft, onSelect: (WeightUnit) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Text(
            slot.loadUnit,
            color = SweatColors.steelBright,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier
                .border(1.dp, SweatColors.divider, RoundedCornerShape(50))
                .clickable { open = true }
                .padding(horizontal = 8.dp, vertical = 3.dp),
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            WeightUnit.entries.forEach { unit ->
                DropdownMenuItem(text = { Text(unit.raw) }, onClick = {
                    onSelect(unit)
                    open = false
                })
            }
        }
    }
}

@Composable
internal fun LoggedCard(onFinished: () -> Unit) {
    LaunchedEffect(Unit) {
        delay(1400)
        onFinished()
    }
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).clickable(onClick = onFinished).testTag("session-logged"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.background(SweatColors.charcoalMid, RoundedCornerShape(22.dp)).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = SweatColors.success, modifier = Modifier.height(72.dp).width(72.dp))
            Text("Session logged", color = SweatColors.primaryText, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
internal fun ScalingResultCard(line: String, onFinished: () -> Unit) {
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).clickable(onClick = onFinished).testTag("scaling-result"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.background(SweatColors.charcoalMid, RoundedCornerShape(22.dp)).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("Scaling", color = SweatColors.primaryText, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            Text(line, color = SweatColors.secondaryText, textAlign = TextAlign.Center)
            Spacer(Modifier.height(8.dp))
            Text("Fitness level and the next workout stay as they are.", color = SweatColors.mutedText, fontSize = 12.sp, textAlign = TextAlign.Center)
            TextButton(onClick = onFinished) { Text("Completed") }
        }
    }
}
