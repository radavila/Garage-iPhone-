package com.sweatbuddy.app.ui.today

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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.lifecycle.viewmodel.compose.viewModel
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.domain.AdaptationReason
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.MethodologySource
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.SessionOverlay
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.LimitationAccess
import com.sweatbuddy.app.domain.ScalingPreset
import com.sweatbuddy.app.domain.ScalingPresetMemory
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.WarmUpGenerator
import com.sweatbuddy.app.domain.WarmUpLog
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.components.GhostButton
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.guide.FormCheckDialog
import com.sweatbuddy.app.ui.guide.GuideContext
import com.sweatbuddy.app.ui.session.GuidedSessionScreen
import com.sweatbuddy.app.ui.session.GuidedSessionViewModel
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun TodayScreen(
    state: AppUiState,
    onComplete: (String) -> Unit,
    onSwitchGym: () -> Unit,
    onTimeBias: (String, TimeBias) -> Unit,
    onLoadBias: (String, LoadBias) -> Unit,
    onMethodology: (String, TrainingMethodology?) -> Unit,
    onTakenEquipment: (workoutId: String, listedKeys: List<String>, taken: Set<String>) -> Unit,
    onStartSession: (String) -> Unit,
    onWarmUp: (String, String?) -> Unit = { _, _ -> },
    onScalingPreset: (ScalingPreset) -> Unit = {},
    guidedViewModel: GuidedSessionViewModel = viewModel(),
) {
    val today = state.today ?: return
    var takenTarget by remember { mutableStateOf<TakenEquipmentTarget?>(null) }
    var guidedWorkoutId by rememberSaveable { mutableStateOf<String?>(null) }
    var showFormCheck by rememberSaveable { mutableStateOf(false) }
    var confirmMethodology by remember { mutableStateOf<TrainingMethodology?>(null) }
    var confirmDefault by remember { mutableStateOf(false) }
    Column(
        Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 20.dp, vertical = 12.dp)
            .testTag("screen-today"),
        verticalArrangement = Arrangement.spacedBy(18.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
            Text(Dates.dateLabel(), color = SweatColors.secondaryText)
            Row(
                modifier = Modifier
                    .border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp))
                    .clickable(onClick = onSwitchGym)
                    .padding(horizontal = 12.dp, vertical = 8.dp)
                    .testTag("gym-switcher"),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(today.activeGym?.gym?.name ?: "Select gym", color = SweatColors.steelBright, fontWeight = FontWeight.Medium)
            }
        }
        val workout = today.workout
        if (workout == null) {
            Text("No session yet", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            Text("Seeding today’s workout… Active methodology: ${today.settings.methodology.label}.", color = SweatColors.secondaryText)
        } else {
            Text(
                workout.workout.title.uppercase(),
                color = SweatColors.primaryText,
                style = com.sweatbuddy.app.ui.theme.SweatType.display,
            )
            val slotCount = if (today.adaptedSlots.isEmpty()) workout.orderedSlots.size else today.adaptedSlots.size
            Text("$slotCount slots · ~${workout.workout.estimatedMinutes} min", color = SweatColors.secondaryText)
            if (com.sweatbuddy.app.domain.LimitationAccess.isEnabled) {
                com.sweatbuddy.app.ui.more.LimitationFlagChips(today.settings.limitationFlags)
            }
            val warmUp = rememberWarmUp(today)
            if (!workout.workout.isRestDay && !workout.workout.isCompleted && warmUp != null) {
                LaunchedEffect(warmUp.encode()) {
                    if (workout.workout.warmUpJson != warmUp.encode()) onWarmUp(workout.workout.id, warmUp.encode())
                }
                if (warmUp.isOpen) {
                    WarmUpCard(
                        log = warmUp,
                        onToggle = { itemId ->
                            onWarmUp(workout.workout.id, WarmUpGenerator.toggling(warmUp, itemId).encode())
                        },
                        onSkip = {
                            onWarmUp(workout.workout.id, WarmUpGenerator.skipping(warmUp).encode())
                        },
                    )
                } else {
                    WarmUpSummaryRow(warmUp)
                }
            }
            if (!workout.workout.isRestDay && !workout.workout.isCompleted) {
                ScalingPresetRow(
                    selection = ScalingPresetMemory.preset(today.activeGym?.gym?.id, today.settings.scalingPresetByGym),
                    onSelect = onScalingPreset,
                )
                Text("This workout", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(
                    if (workout.workout.methodologySourceValue == MethodologySource.OVERRIDE) {
                        "Methodology override for this day. Settings stays the default."
                    } else {
                        "Using Settings default · ${today.settings.methodology.label}."
                    },
                    color = SweatColors.secondaryText,
                    fontSize = 12.sp,
                )
                if (workout.workout.canEditScale) {
                    Text(
                        if (workout.workout.methodologySourceValue == MethodologySource.OVERRIDE) workout.workout.methodology.label else "Use Settings default",
                        color = SweatColors.steelBright,
                        modifier = Modifier.clickable { confirmDefault = true }.testTag("workout-methodology"),
                    )
                    TrainingMethodology.entries.forEach { option ->
                        Text(
                            option.label,
                            color = SweatColors.primaryText,
                            modifier = Modifier.clickable { confirmMethodology = option }.padding(vertical = 4.dp).testTag("override-${option.key}"),
                        )
                    }
                    ScaleRow("Time", "~${workout.workout.estimatedMinutes} min planned", TimeBias.entries.map { it.key to it.label }, workout.workout.timeBias) {
                        onTimeBias(workout.workout.id, TimeBias.from(it))
                    }
                    ScaleRow("Load", "Snaps to this gym’s stored weights and heights", LoadBias.entries.map { it.key to it.label }, workout.workout.loadBias) {
                        onLoadBias(workout.workout.id, LoadBias.from(it))
                    }
                } else {
                    Text("Started sessions keep their plan. Scale and methodology stay put.", color = SweatColors.mutedText, fontSize = 12.sp)
                }
            }
            if (workout.workout.isRestDay) {
                Text("Rest day", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text("No slots planned. Recover and check the Week tab for what’s next.", color = SweatColors.secondaryText)
                GhostButton("Form check", "today-form-check") { showFormCheck = true }
            } else {
                val guideContext = remember(today) { GuideContext.from(today) }
                val canSwap = workout.workout.canSwapEquipment && today.activeGym != null
                if (canSwap) {
                    BusyGymButton(
                        takenCount = workout.workout.unavailableEquipmentKeys.size,
                        swappedCount = today.adaptedSlots.count { it.reason == AdaptationReason.TAKEN_THIS_SESSION },
                    ) { takenTarget = TakenEquipmentTarget.BusyGym }
                }
                today.adaptedSlots.forEach { slot ->
                    TodaySlotRow(
                        slot,
                        guideContext,
                        onEquipmentTaken = if (canSwap) {
                            { takenTarget = TakenEquipmentTarget.Slot(slot) }
                        } else {
                            null
                        },
                    )
                }
                if (workout.workout.isCompleted) {
                    Column(
                        Modifier
                            .fillMaxWidth()
                            .background(SweatColors.steelAccent.copy(alpha = 0.22f), RoundedCornerShape(14.dp))
                            .padding(16.dp)
                            .testTag("logged-banner"),
                    ) {
                        val result = today.result
                        val headline = when {
                            result == null -> "Completed"
                            result.score > 0 -> "Logged · ${result.score}"
                            else -> "Logged"
                        }
                        Text(headline, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                        val gymName = today.gyms.firstOrNull { it.gym.id == result?.gymId }?.gym?.name
                        if (gymName != null) Text(gymName, color = SweatColors.secondaryText, fontSize = 12.sp)
                        workout.workout.completedAt?.let { Text(Dates.timeLabel(it), color = SweatColors.secondaryText, fontSize = 12.sp) }
                        result?.durationSeconds?.let { seconds ->
                            Text("${seconds / 60} min · ${result.timeDomain ?: ""}".trim(), color = SweatColors.secondaryText, fontSize = 12.sp)
                        }
                        result?.timeFit?.let { Text(result.scalingLine, color = SweatColors.secondaryText, fontSize = 12.sp) }
                    }
                } else {
                    val resume = LogDraft.decode(workout.workout.logDraftJson)?.guided != null
                    PrimaryButton(if (resume) "Resume session" else "Start session", "start-session") {
                        onStartSession(workout.workout.id)
                        guidedWorkoutId = workout.workout.id
                    }
                    Text(
                        "Log without guide",
                        color = SweatColors.steelBright,
                        fontWeight = FontWeight.Medium,
                        textAlign = TextAlign.Center,
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { onComplete(workout.workout.id) }
                            .padding(vertical = 8.dp)
                            .testTag("complete-session"),
                    )
                }
                GhostButton("Form check", "today-form-check") { showFormCheck = true }
            }
        }
        Spacer(Modifier.height(24.dp))
    }
    if (showFormCheck) {
        val sessionKeys = today.adaptedSlots.map { it.renderedMovementKey }.ifEmpty {
            today.workout?.orderedSlots?.map { it.movementKey }.orEmpty()
        }
        FormCheckDialog(
            context = GuideContext.from(today),
            initialMovementKey = sessionKeys.firstOrNull(),
            sessionMovementKeys = sessionKeys,
            onDismiss = { showFormCheck = false },
        )
    }
    val guidedId = guidedWorkoutId
    if (guidedId != null && today.workout?.workout?.id == guidedId && today.workout.workout.isCompleted.not()) {
        GuidedSessionScreen(
            workoutId = guidedId,
            today = today,
            viewModel = guidedViewModel,
            onClose = { guidedWorkoutId = null },
            onFinish = {
                guidedWorkoutId = null
                onComplete(guidedId)
            },
            onTakenEquipment = onTakenEquipment,
            onWarmUp = onWarmUp,
        )
    }
    val workoutId = today.workout?.workout?.id
    val target = takenTarget
    val gym = today.activeGym
    if (workoutId != null && target != null && gym != null) {
        val gymKeys = gym.profile().enabledKeys
        val listed = when (target) {
            is TakenEquipmentTarget.Slot -> SessionOverlay.slotEquipmentKeys(
                target.slot,
                today.movements.map { MovementRef(it.key, it.name, it.pattern, it.equipmentList()) },
                gymKeys,
            )
            TakenEquipmentTarget.BusyGym -> busyGymKeys(gymKeys)
        }
        TakenEquipmentDialog(
            target = target,
            listedKeys = listed,
            gymName = gym.gym.name,
            gymKeys = gymKeys,
            currentlyTaken = today.workout?.workout?.unavailableEquipmentKeys.orEmpty(),
            onApply = { keys, taken ->
                onTakenEquipment(workoutId, keys, taken)
                takenTarget = null
            },
            onDismiss = { takenTarget = null },
        )
    }
    if (workoutId != null && (confirmMethodology != null || confirmDefault)) {
        AlertDialog(
            onDismissRequest = {
                confirmMethodology = null
                confirmDefault = false
            },
            title = { Text("Replace today’s slots?") },
            text = { Text("This rebuilds today’s incomplete session for the chosen methodology, fitness level, and active gym.") },
            confirmButton = {
                TextButton(onClick = {
                    onMethodology(workoutId, if (confirmDefault) null else confirmMethodology)
                    confirmMethodology = null
                    confirmDefault = false
                }) { Text("Replace today’s session") }
            },
            dismissButton = {
                TextButton(onClick = {
                    confirmMethodology = null
                    confirmDefault = false
                }) { Text("Cancel") }
            },
        )
    }
}

@Composable
internal fun rememberWarmUp(today: com.sweatbuddy.app.data.TodayState): WarmUpLog? {
    val workout = today.workout?.workout ?: return null
    if (workout.isRestDay) return null
    val patterns = if (today.adaptedSlots.isEmpty()) {
        today.workout?.orderedSlots.orEmpty().map { it.pattern }
    } else {
        today.adaptedSlots.map { it.pattern }
    }
    val equipment = (today.activeGym?.profile()?.enabledKeys ?: emptySet()) - workout.unavailableEquipmentKeys.toSet()
    val limitations = if (LimitationAccess.isEnabled) today.settings.limitationFlags else emptySet()
    return WarmUpGenerator.reconcile(
        WarmUpLog.decode(workout.warmUpJson),
        WarmUpGenerator.Input(patterns, equipment, limitations),
    )
}

@Composable
private fun ScaleRow(
    title: String,
    subtitle: String,
    options: List<Pair<String, String>>,
    selection: String,
    onSelect: (String) -> Unit,
) {
    Text(title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
    Text(subtitle, color = SweatColors.mutedText, fontSize = 12.sp)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { (key, label) ->
            val selected = selection == key
            Box(
                Modifier
                    .weight(1f)
                    .background(if (selected) SweatColors.accent else Color.Transparent, RoundedCornerShape(10.dp))
                    .border(1.dp, if (selected) Color.Transparent else SweatColors.controlBorder, RoundedCornerShape(10.dp))
                    .clickable { onSelect(key) }
                    .padding(vertical = 8.dp)
                    .testTag("scale-$title-$key"),
                contentAlignment = Alignment.Center,
            ) {
                Text(label, color = if (selected) Color.White else SweatColors.primaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}
