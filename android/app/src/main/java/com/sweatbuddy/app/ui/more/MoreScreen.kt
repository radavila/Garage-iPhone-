package com.sweatbuddy.app.ui.more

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
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.ConflictPolicy
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.health.HealthAvailability
import com.sweatbuddy.app.health.HealthWritePhase
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.billing.EntitlementUiState
import com.sweatbuddy.app.ui.AppViewModel
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.onboarding.SetupAgainSection
import com.sweatbuddy.app.ui.paywall.MembershipSection
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun MoreScreen(
    viewModel: AppViewModel,
    state: AppUiState,
    onConnectHealth: () -> Unit,
    onChooseFile: () -> Unit,
    onGenerate: () -> Unit,
    onConfirmGenerate: () -> Unit,
    onRunSetupAgain: () -> Unit = {},
    entitlementState: EntitlementUiState = EntitlementUiState(),
    onSeePlans: () -> Unit = {},
    onRestore: () -> Unit = {},
    onUnlockFlags: () -> Unit = {},
) {
    val methodology = state.today?.settings?.methodology ?: TrainingMethodology.DEFAULT
    val fitness = state.today?.settings?.fitnessLevel ?: FitnessLevel.DEFAULT
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-more"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Text("More", color = SweatColors.primaryText, fontSize = 34.sp, fontWeight = FontWeight.Bold)
        Text("Settings & catalog", color = SweatColors.secondaryText)
        MembershipSection(entitlementState, onSeePlans, onRestore)
        Text("Training methodology", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Settings default for new seeds and Generate week. Today and Week can override one incomplete workout. Changing it does not rewrite past results.", color = SweatColors.secondaryText, fontSize = 13.sp)
        TrainingMethodology.entries.forEach { option ->
            val selected = option == methodology
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(if (selected) SweatColors.steelAccent.copy(alpha = 0.22f) else SweatColors.charcoalMid.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
                    .border(1.dp, if (selected) SweatColors.steelAccent else SweatColors.divider, RoundedCornerShape(12.dp))
                    .clickable { viewModel.setMethodology(option) }
                    .padding(14.dp)
                    .testTag("methodology-${option.key}"),
            ) {
                Text(option.label, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(option.designIntent, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        }

        Text("Fitness level", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("You choose this preference. Sweat Buddy does not test or infer a medical category. Changing it retunes today’s incomplete unstarted session. Other days wait for Generate week.", color = SweatColors.secondaryText, fontSize = 13.sp)
        FitnessLevel.entries.forEach { option ->
            val selected = option == fitness
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(if (selected) SweatColors.steelAccent.copy(alpha = 0.22f) else SweatColors.charcoalMid.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
                    .border(1.dp, if (selected) SweatColors.steelAccent else SweatColors.divider, RoundedCornerShape(12.dp))
                    .clickable { viewModel.setFitnessLevel(option) }
                    .padding(14.dp)
                    .testTag("fitness-${option.key}"),
            ) {
                Text(option.label, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(option.detail, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        }

        LimitationFlagsSection(
            stored = state.today?.settings?.limitationFlags.orEmpty(),
            paid = entitlementState.isPaid,
            onChange = { viewModel.setLimitationFlags(it) },
            onLockedTap = onUnlockFlags,
        )

        LearnSection(state)

        state.today?.settings?.let { SetupAgainSection(it, onRunSetupAgain) }
        LoggingSection(state.today?.settings?.effortScale ?: EffortScale.DEFAULT) { viewModel.setEffortScale(it) }
        TimerCueSection(state.today?.settings?.timerCueSettings ?: com.sweatbuddy.app.domain.TimerCueSettings.DEFAULT) {
            viewModel.setTimerCueSettings(it)
        }

        Text("Generate week", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Build this week’s prescribed sessions from Settings methodology, fitness level, active gym equipment, and recent logged results. Per-day methodology overrides stay. Completed days stay put. Adaptation still happens on Today.", color = SweatColors.secondaryText, fontSize = 13.sp)
        PrimaryButton("Preview generation", "preview-generation", onGenerate)
        state.generatePreview?.let { preview ->
            Text("${preview.methodologyLabel}${preview.gymName?.let { " · $it" } ?: ""}", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
            Text("Refresh ${preview.refreshCount} · insert ${preview.insertCount} · keep completed ${preview.keepCompletedCount}", color = SweatColors.secondaryText, fontSize = 12.sp)
            preview.days.forEach { day ->
                Text("${day.dayLabel}  ${day.title} — ${day.detail}", color = SweatColors.primaryText, fontSize = 12.sp)
            }
            PrimaryButton("Confirm generate", "confirm-generate-more", onConfirmGenerate)
        }
        state.generateError?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }

        CoachImportSection(viewModel, state, onChooseFile)
        HealthSection(viewModel, state, onConnectHealth)

        val movements = state.today?.movements.orEmpty()
        Text("Movement catalog", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("${movements.size} seeded movements across patterns.", color = SweatColors.secondaryText, fontSize = 13.sp)
        MovementPattern.entries.forEach { pattern ->
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                Text(pattern.label, color = SweatColors.steelBright)
                Text("${movements.count { it.pattern == pattern.key }}", color = SweatColors.secondaryText)
            }
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun CoachImportSection(viewModel: AppViewModel, state: AppUiState, onChooseFile: () -> Unit) {
    Column(
        Modifier.fillMaxWidth().border(1.dp, SweatColors.divider, RoundedCornerShape(14.dp)).padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("Coach import", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Paste a Sweat Buddy coach JSON plan or import a .json file. Local data is kept by default — preview conflicts, then confirm. Plans and gyms move through garage.coach.import. Logged results and Health data are never imported.", color = SweatColors.secondaryText, fontSize = 13.sp)
        androidx.compose.foundation.text.BasicTextField(
            value = state.importText,
            onValueChange = { viewModel.setImportText(it) },
            textStyle = androidx.compose.ui.text.TextStyle(color = SweatColors.primaryText, fontSize = 12.sp, fontFamily = FontFamily.Monospace),
            modifier = Modifier.fillMaxWidth().height(120.dp).background(SweatColors.charcoal, RoundedCornerShape(10.dp)).padding(10.dp).testTag("coach-json"),
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Choose file", color = SweatColors.primaryText, modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable(onClick = onChooseFile).padding(8.dp).testTag("choose-file"))
            Text("Load sample", color = SweatColors.primaryText, modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable { viewModel.loadSampleImport() }.padding(8.dp).testTag("load-sample"))
        }
        Text("If something already exists", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
        ConflictPolicy.entries.forEach { policy ->
            Column(Modifier.fillMaxWidth().clickable { viewModel.setImportPolicy(policy) }.padding(vertical = 4.dp).testTag("policy-${policy.name}")) {
                Text(policy.label, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(policy.detail, color = SweatColors.secondaryText, fontSize = 12.sp)
                if (policy == state.importPolicy) Text("Selected", color = SweatColors.steelBright, fontSize = 12.sp)
            }
        }
        PrimaryButton("Preview import", "preview-import") { viewModel.previewImport() }
        state.importError?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }
        state.importPreview?.let { preview ->
            Text(preview.document.sourceLabel ?: "Import preview", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
            Text("Workouts: +${preview.insertWorkoutCount}, replace ${preview.replaceWorkoutCount}, skip ${preview.skipWorkoutCount}. Gyms: +${preview.insertGymCount}, replace ${preview.replaceGymCount}, skip ${preview.skipGymCount}.", color = SweatColors.secondaryText, fontSize = 12.sp)
            preview.items.take(12).forEach { item ->
                Text("${item.title} — ${item.detail}", color = SweatColors.primaryText, fontSize = 12.sp)
            }
            val actions = preview.insertWorkoutCount + preview.replaceWorkoutCount + preview.insertGymCount + preview.replaceGymCount
            PrimaryButton(if (actions == 0) "Nothing to import" else "Confirm import ($actions)", "confirm-import") {
                if (actions > 0) viewModel.confirmImport()
            }
        }
        state.importResult?.let { result ->
            Text("Import finished", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("import-finished"))
            Text("Workouts +${result.insertedWorkouts} / replaced ${result.replacedWorkouts} / skipped ${result.skippedWorkouts}. Gyms +${result.insertedGyms} / replaced ${result.replacedGyms} / skipped ${result.skippedGyms}.", color = SweatColors.secondaryText, fontSize = 12.sp)
        }
    }
}

@Composable
private fun HealthSection(viewModel: AppViewModel, state: AppUiState, onConnect: () -> Unit) {
    val health = state.health
    Column(
        Modifier.fillMaxWidth().border(1.dp, SweatColors.divider, RoundedCornerShape(14.dp)).padding(16.dp).testTag("health-section"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("Health Connect", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Save completed Sweat Buddy sessions as workouts, and pull recent activity for a light overview. Sweat Buddy never requires Health Connect to train or log.", color = SweatColors.secondaryText, fontSize = 13.sp)
        when (health.availability) {
            HealthAvailability.UNAVAILABLE -> {
                Text("Not available", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("health-unavailable"))
                Text(health.unavailableDetail.ifBlank { "Health Connect isn’t available on this device." }, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
            HealthAvailability.AVAILABLE -> when (health.writePhase) {
                HealthWritePhase.NOT_CONNECTED -> {
                    Text("Not connected", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("health-not-connected"))
                    Text("Connect to allow Sweat Buddy to save workouts and read recent activity.", color = SweatColors.secondaryText, fontSize = 12.sp)
                    PrimaryButton("Connect Health Connect", "connect-health", onConnect)
                }
                HealthWritePhase.DENIED -> {
                    Text("Access denied", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("health-denied"))
                    Text("Allow Sweat Buddy in Health Connect, then return here.", color = SweatColors.secondaryText, fontSize = 12.sp)
                    PrimaryButton("Try again", "health-try-again", onConnect)
                }
                HealthWritePhase.AUTHORIZED -> {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Save sessions to Health", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                            Text("Writes a workout after you log or skip a completed session.", color = SweatColors.secondaryText, fontSize = 12.sp)
                        }
                        Switch(
                            checked = state.today?.settings?.healthSyncEnabled == true,
                            onCheckedChange = { viewModel.setHealthSync(it) },
                            colors = SwitchDefaults.colors(checkedTrackColor = SweatColors.steelAccent),
                        )
                    }
                    Text("Today from Health", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
                    Text("Exercise ${health.snapshot.exerciseMinutesToday?.let { "$it min" } ?: "—"} · Active energy ${health.snapshot.activeEnergyKcalToday?.let { "${it.toInt()} kcal" } ?: "—"}", color = SweatColors.primaryText)
                    if (health.snapshot.recentWorkouts.isEmpty()) {
                        Text("No recent workouts visible yet. Grant read access or complete a session.", color = SweatColors.mutedText, fontSize = 12.sp)
                    } else {
                        health.snapshot.recentWorkouts.take(5).forEach { workout ->
                            Text("${workout.name} · ${workout.durationMinutes} min", color = SweatColors.primaryText, fontSize = 13.sp)
                        }
                    }
                    health.lastError?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }
                }
            }
        }
        state.message?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }
    }
}
