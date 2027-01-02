package com.sweatbuddy.app.ui.session

import android.Manifest
import android.content.Context
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.content.edit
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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sweatbuddy.app.data.GuidedPhase
import com.sweatbuddy.app.data.GuidedProgress
import com.sweatbuddy.app.data.GuidedSessionState
import com.sweatbuddy.app.data.LogDraft
import com.sweatbuddy.app.data.SlotLogDraft
import com.sweatbuddy.app.data.TodayState
import com.sweatbuddy.app.domain.AdaptationExplanation
import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.domain.RestDefaults
import com.sweatbuddy.app.domain.SessionOverlay
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SetNumberFormat
import com.sweatbuddy.app.domain.WeightUnit
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.guide.FormCheckDialog
import com.sweatbuddy.app.ui.guide.GuideContext
import com.sweatbuddy.app.ui.guide.MovementGuideDialog
import com.sweatbuddy.app.ui.log.SetRow
import com.sweatbuddy.app.ui.theme.SweatColors
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.domain.ConditioningRun
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.ui.today.TakenEquipmentDialog
import com.sweatbuddy.app.ui.today.TakenEquipmentTarget

/**
 * Full-screen guided session: one slot at a time with its set checklist, an automatic rest timer, plate math from
 * this gym's bar and plates, and Equipment taken. Progress lives in the Log draft, so Finish opens Log with the same sets.
 */
@Composable
internal fun GuidedSessionScreen(
    workoutId: String,
    today: TodayState,
    viewModel: GuidedSessionViewModel,
    onClose: () -> Unit,
    onFinish: () -> Unit,
    onTakenEquipment: (workoutId: String, listedKeys: List<String>, taken: Set<String>) -> Unit,
    onWarmUp: (String, String?) -> Unit = { _, _ -> },
) {
    LaunchedEffect(workoutId) { viewModel.open(workoutId) }
    LaunchedEffect(today.settings) { viewModel.cueSettings = today.settings.timerCueSettings }
    val unavailable = today.workout?.workout?.unavailableEquipmentKeys
    LaunchedEffect(unavailable) { viewModel.reload() }
    val state by viewModel.state.collectAsStateWithLifecycle()
    val now by viewModel.now.collectAsStateWithLifecycle()
    val context = LocalContext.current
    LaunchedEffect(viewModel) {
        viewModel.events.collect { event ->
            if (event != com.sweatbuddy.app.data.GuidedEvent.COUNTDOWN_ENDED) RestAlert.play(context)
        }
    }
    LaunchedEffect(viewModel) { viewModel.conditioningEvents.collect { RestAlert.play(context) } }
    val app = context.applicationContext as SweatBuddyApp
    val notificationPermission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) viewModel.republish()
    }
    LaunchedEffect(Unit) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !GuidedNotifier.canPost(context)) {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean(ASKED_NOTIFICATIONS, false)) {
                prefs.edit { putBoolean(ASKED_NOTIFICATIONS, true) }
                notificationPermission.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }

    var guideSlot by remember { mutableStateOf<AdaptedSlot?>(null) }
    var formCheckKey by remember { mutableStateOf<String?>(null) }
    var takenSlot by remember { mutableStateOf<AdaptedSlot?>(null) }
    var confirmSwap by remember { mutableStateOf<AdaptedSlot?>(null) }
    val warmUp = com.sweatbuddy.app.ui.today.rememberWarmUp(today)
    val guideContext = remember(today) { GuideContext.from(today) }
    val close = {
        viewModel.close()
        onClose()
    }

    Dialog(onDismissRequest = close, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        val view = LocalView.current
        DisposableEffect(view) {
            view.keepScreenOn = true
            onDispose { view.keepScreenOn = false }
        }
        val current = state?.takeIf { it.workoutId == workoutId }
        Column(Modifier.fillMaxSize().background(SweatColors.charcoal).testTag("screen-guided")) {
            val draft = current?.draft
            val slotIndex = draft?.let { GuidedSessionState.currentSlotIndex(it) }
            val finished = draft != null && draft.slots.isNotEmpty() && GuidedSessionState.isFinished(draft)
            Row(Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 4.dp), verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = close, modifier = Modifier.testTag("guided-close")) { Text("Close", color = SweatColors.steelBright) }
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(current?.title.orEmpty(), color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, maxLines = 1)
                    if (draft != null && slotIndex != null) {
                        Text("Slot ${slotIndex + 1} of ${draft.slots.size}", color = SweatColors.secondaryText, fontSize = 12.sp)
                    }
                }
                TextButton(
                    onClick = {
                        viewModel.close()
                        onFinish()
                    },
                    enabled = draft?.slots?.isNotEmpty() == true,
                    modifier = Modifier.testTag("guided-finish"),
                ) { Text("Finish", color = SweatColors.steelBright) }
            }
            if (current == null || draft == null || slotIndex == null) {
                Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
                    Text(if (current == null) "Loading…" else "This session has nothing to guide.", color = SweatColors.mutedText)
                }
                return@Column
            }
            val slot = draft.slots[slotIndex]
            val progress = GuidedSessionState.progress(draft)
            val render = today.adaptedSlots.firstOrNull { it.position == slot.position && it.renderedMovementKey == slot.movementKey }
                ?: today.adaptedSlots.firstOrNull { it.position == slot.position }
            val canSwap = today.workout?.workout?.canSwapEquipment == true && today.activeGym != null

            Column(
                Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 20.dp, vertical = 8.dp),
                verticalArrangement = Arrangement.spacedBy(16.dp),
            ) {
                if (warmUp != null) {
                    if (warmUp.isOpen) {
                        com.sweatbuddy.app.ui.today.WarmUpCard(
                            log = warmUp,
                            onToggle = { itemId ->
                                onWarmUp(workoutId, com.sweatbuddy.app.domain.WarmUpGenerator.toggling(warmUp, itemId).encode())
                            },
                            onSkip = {
                                onWarmUp(workoutId, com.sweatbuddy.app.domain.WarmUpGenerator.skipping(warmUp).encode())
                            },
                        )
                    } else {
                        com.sweatbuddy.app.ui.today.WarmUpSummaryRow(warmUp)
                    }
                }
                ProgressStrip(draft.slots, slotIndex) { viewModel.goTo(it) }
                SlotHeader(
                    slot = slot,
                    hintLine = current.hints[slot.position]?.line(),
                    onGuide = render?.let { { guideSlot = it } },
                    onFormCheck = render?.let { { formCheckKey = it.renderedMovementKey } },
                    onEquipmentTaken = if (canSwap && render != null) {
                        {
                            viewModel.flush()
                            if (slot.sets.any { it.isCompleted && it.hasValue }) confirmSwap = render else takenSlot = render
                        }
                    } else {
                        null
                    },
                )
                ConditioningTimerPanel(
                    run = draft.conditioning ?: ConditioningRun(),
                    now = now,
                    paid = app.entitlements.canUse(PaidFeature.CONDITIONING_TIMERS),
                    onUnlock = { app.entitlements.request(PaidFeature.CONDITIONING_TIMERS) },
                    onChange = { viewModel.setConditioning(it) },
                    onStart = { viewModel.startConditioning() },
                    onSkipCountdown = { viewModel.skipConditioningCountdown() },
                    onRoundDone = { viewModel.roundDone() },
                    onFinish = { viewModel.finishConditioning() },
                    onPartialReps = { viewModel.savePartialReps(it) },
                    onStop = { viewModel.stopConditioning() },
                )
                TimerPanel(
                    progress = progress,
                    now = now,
                    slotRestSeconds = GuidedSessionState.restSeconds(slot, current.methodology, progress),
                    finished = finished,
                    onAdjust = { viewModel.adjustRest(it) },
                    onSkipRest = { viewModel.skipRest() },
                    onStopWork = { viewModel.stopWork() },
                    onSkipCountdown = { viewModel.skipWorkCountdown() },
                )
                Checklist(slot, current, viewModel)
                GuidedSessionState.nextSlot(draft)?.let { UpNext(it) }
            }
            Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                PrimaryButton(primaryTitle(draft, finished), "guided-primary") {
                    if (finished) {
                        viewModel.close()
                        onFinish()
                    } else {
                        viewModel.primaryAction()
                    }
                }
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    TextButton(onClick = { viewModel.goTo(slotIndex - 1) }, enabled = slotIndex > 0) {
                        Text("‹ Previous", color = if (slotIndex > 0) SweatColors.steelBright else SweatColors.mutedText)
                    }
                    TextButton(onClick = { viewModel.goTo(slotIndex + 1) }, enabled = slotIndex < draft.slots.size - 1) {
                        Text("Next slot ›", color = if (slotIndex < draft.slots.size - 1) SweatColors.steelBright else SweatColors.mutedText)
                    }
                }
            }
        }

        guideSlot?.let { target ->
            val note = AdaptationExplanation.note(target, guideContext.movements, guideContext.inventory)
            MovementGuideDialog(target.renderedMovementKey, guideContext, note) { guideSlot = null }
        }
        formCheckKey?.let { key ->
            FormCheckDialog(
                context = guideContext,
                initialMovementKey = key,
                sessionMovementKeys = today.adaptedSlots.map { it.renderedMovementKey },
                onDismiss = { formCheckKey = null },
            )
        }
        confirmSwap?.let { target ->
            AlertDialog(
                onDismissRequest = { confirmSwap = null },
                title = { Text("Clear logged sets?") },
                text = { Text("If ${target.renderedMovementName} swaps, the sets logged for it are cleared. Sets never move to a different movement.") },
                confirmButton = {
                    TextButton(onClick = {
                        confirmSwap = null
                        takenSlot = target
                    }, modifier = Modifier.testTag("guided-confirm-swap")) { Text("Continue") }
                },
                dismissButton = { TextButton(onClick = { confirmSwap = null }) { Text("Cancel") } },
            )
        }
        val gym = today.activeGym
        val target = takenSlot
        if (target != null && gym != null) {
            val gymKeys = gym.profile().enabledKeys
            TakenEquipmentDialog(
                target = TakenEquipmentTarget.Slot(target),
                listedKeys = SessionOverlay.slotEquipmentKeys(
                    target,
                    today.movements.map { MovementRef(it.key, it.name, it.pattern, it.equipmentList()) },
                    gymKeys,
                ),
                gymName = gym.gym.name,
                gymKeys = gymKeys,
                currentlyTaken = unavailable.orEmpty(),
                onApply = { keys, taken ->
                    onTakenEquipment(workoutId, keys, taken)
                    takenSlot = null
                },
                onDismiss = { takenSlot = null },
            )
        }
    }
}

private const val PREFS = "guided_session"
private const val ASKED_NOTIFICATIONS = "askedNotificationPermission"

private fun primaryTitle(draft: LogDraft, finished: Boolean): String {
    if (finished) return "Finish"
    val slotIndex = GuidedSessionState.currentSlotIndex(draft) ?: return "Finish"
    val setIndex = GuidedSessionState.currentSetIndex(draft) ?: return "Next slot"
    val slot = draft.slots[slotIndex]
    val set = slot.sets[setIndex]
    val count = slot.sets.size
    val progress = GuidedSessionState.progress(draft)
    if (progress.workEndsAt != null || progress.workCountdownEndsAt != null) return "Done · set ${setIndex + 1} of $count"
    val seconds = set.durationSeconds
    if (set.kind == SetKind.TIME && seconds != null && seconds > 0) {
        return "Start ${SetNumberFormat.clock(seconds)} · set ${setIndex + 1} of $count"
    }
    return "Set done · ${setIndex + 1} of $count"
}

@Composable
private fun ProgressStrip(slots: List<SlotLogDraft>, currentIndex: Int, onSelect: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        slots.forEachIndexed { index, slot ->
            val done = GuidedSessionState.isSlotDone(slot)
            val color = when {
                done -> SweatColors.steelAccent
                index == currentIndex -> SweatColors.steelBright.copy(alpha = 0.55f)
                else -> SweatColors.charcoalMid
            }
            Box(
                Modifier
                    .weight(1f)
                    .clickable { onSelect(index) }
                    .padding(vertical = 6.dp)
                    .semantics { contentDescription = "Slot ${slot.position}, ${slot.movementName}${if (done) ", done" else ""}" }
                    .testTag("guided-strip-$index"),
            ) {
                Box(
                    Modifier
                        .fillMaxWidth()
                        .height(6.dp)
                        .background(color, RoundedCornerShape(50))
                        .border(1.dp, if (index == currentIndex) SweatColors.steelBright else Color.Transparent, RoundedCornerShape(50)),
                )
            }
        }
    }
}

@Composable
private fun SlotHeader(
    slot: SlotLogDraft,
    hintLine: String?,
    onGuide: (() -> Unit)?,
    onFormCheck: (() -> Unit)?,
    onEquipmentTaken: (() -> Unit)?,
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text("${slot.position}. ${slot.movementName}", color = SweatColors.primaryText, fontSize = 26.sp, fontWeight = FontWeight.Bold, modifier = Modifier.weight(1f))
            Text(slot.pattern.uppercase(), color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        }
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(slot.plannedPrescription, color = SweatColors.secondaryText, fontWeight = FontWeight.Medium)
            slot.adaptedLabel?.let { Text(it, color = SweatColors.steelBright, fontSize = 12.sp, fontWeight = FontWeight.SemiBold) }
        }
        hintLine?.let { Text(it, color = SweatColors.secondaryText, fontSize = 12.sp, modifier = Modifier.testTag("guided-last-time")) }
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                onGuide?.let { Pill("Guide", "guided-guide", it) }
                onFormCheck?.let { Pill("Form check", "guided-form-check", it) }
            }
            onEquipmentTaken?.let { Pill("Equipment taken", "guided-equipment-taken", it) }
        }
    }
}

@Composable
private fun Pill(label: String, tag: String, onClick: () -> Unit) {
    Text(
        label,
        color = SweatColors.steelBright,
        fontSize = 12.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .border(1.dp, SweatColors.divider, RoundedCornerShape(50))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 7.dp)
            .testTag(tag),
    )
}

@Composable
private fun TimerPanel(
    progress: GuidedProgress,
    now: Double,
    slotRestSeconds: Int,
    finished: Boolean,
    onAdjust: (Int) -> Unit,
    onSkipRest: () -> Unit,
    onStopWork: () -> Unit,
    onSkipCountdown: () -> Unit = {},
) {
    Column(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.divider, RoundedCornerShape(16.dp))
            .background(SweatColors.charcoalMid.copy(alpha = 0.6f), RoundedCornerShape(16.dp))
            .padding(16.dp)
            .testTag("guided-timer"),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        val restLeft = GuidedSessionState.remainingSeconds(progress.restEndsAt, now)
        val workLeft = GuidedSessionState.remainingSeconds(progress.workEndsAt, now)
        when {
            finished -> {
                Text("All sets done", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                Text("Finish to review and save your log.", color = SweatColors.secondaryText, fontSize = 12.sp)
            }
            progress.workCountdownEndsAt != null -> {
                val left = GuidedSessionState.remainingSeconds(progress.workCountdownEndsAt, now)
                Text("GET READY", color = SweatColors.mutedText, style = com.sweatbuddy.app.ui.theme.SweatType.eyebrow)
                Text(
                    "$left",
                    color = SweatColors.primaryText,
                    style = com.sweatbuddy.app.ui.theme.SweatType.timerActive.copy(fontSize = 96.sp),
                    modifier = Modifier.clickable(onClick = onSkipCountdown).testTag("timed-set-countdown"),
                )
                Text("Tap to skip", color = SweatColors.mutedText, fontSize = 13.sp)
            }
            progress.workEndsAt != null -> {
                Text("WORK", color = SweatColors.mutedText, style = com.sweatbuddy.app.ui.theme.SweatType.eyebrow)
                Text(SetNumberFormat.clock(workLeft), color = SweatColors.accentBright, style = com.sweatbuddy.app.ui.theme.SweatType.timerActive)
                TextButton(onClick = onStopWork) { Text("Stop timer", color = SweatColors.steelBright) }
            }
            progress.phase == GuidedPhase.REST && progress.restEndsAt != null -> {
                Text("REST", color = SweatColors.mutedText, style = com.sweatbuddy.app.ui.theme.SweatType.eyebrow)
                val total = progress.restTotalSeconds ?: 0
                Box(Modifier.size(150.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(
                        progress = { if (total > 0) restLeft.toFloat() / total else 0f },
                        modifier = Modifier.fillMaxSize(),
                        color = SweatColors.accentBright,
                        strokeWidth = 8.dp,
                        trackColor = SweatColors.progressTrack,
                        strokeCap = StrokeCap.Round,
                    )
                    Text(
                        SetNumberFormat.clock(restLeft),
                        color = SweatColors.primaryText,
                        style = com.sweatbuddy.app.ui.theme.SweatType.timerActive,
                        modifier = Modifier.testTag("guided-rest-countdown"),
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp), verticalAlignment = Alignment.CenterVertically) {
                    AdjustButton(-RestDefaults.STEP, onAdjust)
                    Text(
                        "Skip rest",
                        color = Color.White,
                        fontWeight = FontWeight.ExtraBold,
                        modifier = Modifier
                            .background(SweatColors.accent, RoundedCornerShape(50))
                            .clickable(onClick = onSkipRest)
                            .padding(horizontal = 16.dp, vertical = 10.dp)
                            .testTag("guided-skip-rest"),
                    )
                    AdjustButton(RestDefaults.STEP, onAdjust)
                }
            }
            else -> {
                Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                    Column(Modifier.weight(1f)) {
                        Text("Rest ${SetNumberFormat.clock(slotRestSeconds)} after each set", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                        Text("Starts when you mark a set done.", color = SweatColors.secondaryText, fontSize = 12.sp)
                    }
                    AdjustButton(-RestDefaults.STEP, onAdjust)
                    Spacer(Modifier.width(8.dp))
                    AdjustButton(RestDefaults.STEP, onAdjust)
                }
            }
        }
    }
}

@Composable
private fun AdjustButton(delta: Int, onAdjust: (Int) -> Unit) {
    val label = if (delta > 0) "+$delta s" else "−${-delta} s"
    Text(
        label,
        color = SweatColors.steelBright,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .border(1.dp, SweatColors.divider, RoundedCornerShape(50))
            .clickable { onAdjust(delta) }
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .semantics { contentDescription = if (delta > 0) "Add $delta seconds of rest" else "Remove ${-delta} seconds of rest" }
            .testTag("guided-rest-${if (delta > 0) "plus" else "minus"}"),
    )
}

@Composable
private fun Checklist(slot: SlotLogDraft, state: GuidedUiState, viewModel: GuidedSessionViewModel) {
    val currentSetId = GuidedSessionState.currentSetIndex(state.draft)?.let { slot.sets[it].id }
    Column(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.divider, RoundedCornerShape(14.dp))
            .background(SweatColors.charcoalMid.copy(alpha = 0.45f), RoundedCornerShape(14.dp))
            .padding(14.dp)
            .testTag("guided-checklist"),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text("Sets", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
            if (slot.sets.any { it.kind == SetKind.REPS }) {
                WeightUnit.entries.forEach { unit ->
                    Text(
                        unit.raw,
                        color = if (slot.loadUnit == unit.raw) SweatColors.primaryText else SweatColors.mutedText,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.clickable { viewModel.setUnit(slot.position, unit) }.padding(horizontal = 6.dp, vertical = 4.dp),
                    )
                }
            }
        }
        slot.sets.forEachIndexed { index, entry ->
            androidx.compose.runtime.key(entry.id) {
                Box(
                    Modifier.border(
                        1.dp,
                        if (entry.id == currentSetId) SweatColors.steelBright.copy(alpha = 0.7f) else Color.Transparent,
                        RoundedCornerShape(10.dp),
                    ).padding(horizontal = 4.dp),
                ) {
                    SetRow(
                        index = index + 1,
                        entry = entry,
                        effortScale = state.effortScale,
                        onChange = { updated -> viewModel.updateSet(slot.position, entry.id) { updated } },
                        onDelete = { viewModel.deleteSet(slot.position, entry.id) },
                        plateProfile = state.plateProfiles[slot.movementKey],
                        onToggleDone = { viewModel.toggleSet(slot.id, entry.id) },
                    )
                }
            }
        }
        Text(
            "+ Set",
            color = SweatColors.steelBright,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.clickable { viewModel.addSet(slot.position) }.padding(vertical = 6.dp).testTag("guided-add-set"),
        )
    }
}

@Composable
private fun UpNext(slot: SlotLogDraft) {
    Row(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.divider, RoundedCornerShape(12.dp))
            .padding(12.dp)
            .testTag("guided-up-next"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("UP NEXT", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.Bold)
        Text("${slot.position}. ${slot.movementName}", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        Text(slot.plannedPrescription, color = SweatColors.secondaryText, fontSize = 12.sp)
    }
}
