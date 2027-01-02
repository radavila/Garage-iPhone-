package com.sweatbuddy.app.ui.session

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.ConditioningMode
import com.sweatbuddy.app.domain.ConditioningPhase
import com.sweatbuddy.app.domain.ConditioningRun
import com.sweatbuddy.app.domain.ConditioningTimer
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.domain.SetNumberFormat
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.theme.SweatColors
import com.sweatbuddy.app.ui.theme.SweatType

@Composable
internal fun ConditioningTimerPanel(
    run: ConditioningRun,
    now: Double,
    paid: Boolean,
    onUnlock: () -> Unit,
    onChange: (ConditioningRun) -> Unit,
    onStart: () -> Unit,
    onSkipCountdown: () -> Unit = {},
    onRoundDone: () -> Unit,
    onFinish: () -> Unit,
    onPartialReps: (Int) -> Unit,
    onStop: () -> Unit,
) {
    Column(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(16.dp))
            .background(SweatColors.cardFill, RoundedCornerShape(16.dp))
            .padding(16.dp)
            .testTag("conditioning-timer"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text("CONDITIONING TIMER", color = SweatColors.mutedText, style = SweatType.eyebrow)
        if (!paid) {
            Text(PaidFeature.CONDITIONING_TIMERS.lockMessage, color = SweatColors.secondaryText, fontSize = 14.sp)
            PrimaryButton("See plans", "unlock-conditioningTimers", onUnlock)
            return@Column
        }
        if (run.phase == ConditioningPhase.IDLE) {
            ConditioningMode.entries.forEach { mode ->
                val selected = run.mode == mode
                Text(
                    mode.label,
                    color = if (selected) Color.White else SweatColors.primaryText,
                    modifier = Modifier
                        .border(1.dp, if (selected) SweatColors.accent else SweatColors.controlBorder, RoundedCornerShape(50))
                        .background(if (selected) SweatColors.accent else Color.Transparent, RoundedCornerShape(50))
                        .clickable {
                            val next = run.copy(mode = mode, phase = ConditioningPhase.IDLE)
                            onChange(
                                if (mode == ConditioningMode.STATION_ROTATION) {
                                    next.copy(
                                        workSeconds = ConditioningTimer.STATION_WORK_SECONDS,
                                        restSeconds = ConditioningTimer.STATION_REST_SECONDS,
                                        rounds = ConditioningTimer.STATION_DEFAULT_ROUNDS,
                                    )
                                } else {
                                    next
                                },
                            )
                        }
                        .padding(horizontal = 12.dp, vertical = 8.dp),
                )
            }
            when (run.mode) {
                ConditioningMode.INTERVALS -> {
                    Stepper("Work ${run.workSeconds}s") { delta ->
                        onChange(run.copy(workSeconds = ConditioningTimer.clampedSeconds(run.workSeconds + delta)))
                    }
                    Stepper("Rest ${run.restSeconds}s") { delta ->
                        onChange(run.copy(restSeconds = ConditioningTimer.clampedSeconds(run.restSeconds + delta)))
                    }
                    Stepper("Rounds ${run.rounds}") { delta ->
                        onChange(run.copy(rounds = ConditioningTimer.clampedRounds(run.rounds + delta)))
                    }
                }
                ConditioningMode.AS_MANY_ROUNDS -> Stepper("Clock ${run.capSeconds / 60} min") { delta ->
                    onChange(run.copy(capSeconds = ConditioningTimer.clampedSeconds((run.capSeconds / 60 + delta) * 60)))
                }
                ConditioningMode.FOR_TIME -> Text(
                    "Count-up clock. Tap Round done as you finish each round, then Finish to save the time.",
                    color = SweatColors.secondaryText,
                    fontSize = 13.sp,
                )
                ConditioningMode.STATION_ROTATION -> {
                    Text(
                        "One minute per station, then rotate. Rest one minute between rounds. Station names come from this session.",
                        color = SweatColors.secondaryText,
                        fontSize = 13.sp,
                    )
                    Stepper("Rounds ${run.rounds}") { delta ->
                        onChange(
                            run.copy(
                                mode = ConditioningMode.STATION_ROTATION,
                                workSeconds = ConditioningTimer.STATION_WORK_SECONDS,
                                restSeconds = ConditioningTimer.STATION_REST_SECONDS,
                                rounds = ConditioningTimer.clampedRounds(run.rounds + delta),
                            ),
                        )
                    }
                }
            }
            PrimaryButton("Start timer", "conditioning-start", onStart)
        } else {
            if (run.phase == ConditioningPhase.COUNTDOWN) {
                Text("GET READY", color = SweatColors.mutedText, style = SweatType.eyebrow, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
                Text(
                    "${ConditioningTimer.displaySeconds(run, now)}",
                    style = SweatType.timerActive.copy(fontSize = 96.sp),
                    modifier = Modifier.fillMaxWidth().clickable(onClick = onSkipCountdown).testTag("conditioning-countdown"),
                    textAlign = TextAlign.Center,
                )
                Text("Tap to skip", color = SweatColors.mutedText, fontSize = 13.sp, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
            } else {
                Text(
                    SetNumberFormat.clock(ConditioningTimer.displaySeconds(run, now)),
                    style = SweatType.timerActive,
                    color = if (run.phase == ConditioningPhase.REST) SweatColors.secondaryText else SweatColors.accentBright,
                    modifier = Modifier.fillMaxWidth().testTag("conditioning-clock"),
                    textAlign = TextAlign.Center,
                )
            }
            if (run.mode == ConditioningMode.STATION_ROTATION && run.phase == ConditioningPhase.WORK) {
                Text(
                    run.currentStationName,
                    color = SweatColors.accentBright,
                    fontSize = 22.sp,
                    modifier = Modifier.fillMaxWidth().testTag("conditioning-station"),
                    textAlign = TextAlign.Center,
                )
            }
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally)) {
                val done = run.completedRounds
                repeat(ConditioningTimer.dotCount(run)) { index ->
                    Box(
                        Modifier
                            .size(34.dp)
                            .background(if (index < done) SweatColors.accent else Color.Transparent, CircleShape)
                            .border(2.dp, if (index < done) SweatColors.accent else SweatColors.controlBorder, CircleShape),
                    )
                }
            }
            if (run.showsRoundDone) {
                PrimaryButton("Round done", "conditioning-round-done", onRoundDone)
            }
            if (run.mode == ConditioningMode.FOR_TIME && run.phase == ConditioningPhase.RUNNING) {
                PrimaryButton("Finish", "conditioning-finish", onFinish)
            }
            if (run.phase == ConditioningPhase.SCORING) {
                var reps by remember { mutableStateOf("") }
                Text("Partial reps in the unfinished round", color = SweatColors.secondaryText, fontSize = 13.sp)
                OutlinedTextField(
                    value = reps,
                    onValueChange = { reps = it.filter(Char::isDigit).take(3) },
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
                    modifier = Modifier.fillMaxWidth().testTag("conditioning-partial-reps"),
                )
                PrimaryButton("Save score", "conditioning-save-score") { onPartialReps(reps.toIntOrNull() ?: 0) }
            }
            run.historyLine?.let {
                Text(it, color = SweatColors.primaryText, modifier = Modifier.testTag("conditioning-score"))
            }
            if (run.isActive || run.phase == ConditioningPhase.SCORING) {
                TextButton(onClick = onStop) { Text("Stop timer", color = SweatColors.accentBright) }
            }
        }
    }
}

@Composable
private fun Stepper(label: String, onDelta: (Int) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = SweatColors.primaryText)
        Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            Text("−", color = SweatColors.accentBright, modifier = Modifier.clickable { onDelta(-1) }.padding(8.dp))
            Text("+", color = SweatColors.accentBright, modifier = Modifier.clickable { onDelta(1) }.padding(8.dp))
        }
    }
}
