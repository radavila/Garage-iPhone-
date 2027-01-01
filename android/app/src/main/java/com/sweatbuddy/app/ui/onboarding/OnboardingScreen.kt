package com.sweatbuddy.app.ui.onboarding

import androidx.activity.compose.BackHandler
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
import androidx.compose.foundation.layout.systemBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TrainingDaySchedule
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.domain.WeekPlanBlueprints
import com.sweatbuddy.app.domain.goalSummary
import com.sweatbuddy.app.domain.sessionLengthDetail
import com.sweatbuddy.app.domain.sessionLengthLabel
import com.sweatbuddy.app.domain.setupHint
import com.sweatbuddy.app.domain.LimitationAccess
import com.sweatbuddy.app.domain.LimitationFlag
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.ui.components.Field
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.more.LimitationFlagsEditor
import com.sweatbuddy.app.ui.guide.GlossaryTermDialog
import com.sweatbuddy.app.ui.guide.rememberMovementGuideCatalog
import com.sweatbuddy.app.ui.theme.SweatColors

private val dayNames = listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun")

/** Four-step first-run setup: goal, experience, gym, schedule. Also reopened from More. */
@Composable
fun OnboardingScreen(
    viewModel: OnboardingViewModel,
    entitlements: com.sweatbuddy.app.billing.EntitlementManager? = null,
    onDone: () -> Unit,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    var confirmSkip by remember { mutableStateOf(false) }
    val step = state.step

    BackHandler(enabled = step != OnboardingStep.GOAL) { viewModel.back() }

    Column(Modifier.fillMaxSize().systemBarsPadding().testTag("screen-onboarding")) {
        Row(
            Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp).height(40.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (step != OnboardingStep.GOAL) {
                Text(
                    "‹ Back",
                    color = SweatColors.steelBright,
                    modifier = Modifier.clickable { viewModel.back() }.padding(8.dp).testTag("onboarding-back"),
                )
            }
            Spacer(Modifier.weight(1f))
            Text(
                if (state.rerun) "Cancel" else "Skip",
                color = SweatColors.steelBright,
                modifier = Modifier
                    .clickable { if (state.rerun) viewModel.cancelRerun() else confirmSkip = true }
                    .padding(8.dp)
                    .testTag("onboarding-skip"),
            )
        }
        Column(Modifier.padding(horizontal = 20.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Step ${step.ordinal + 1} of ${OnboardingStep.entries.size}", color = SweatColors.secondaryText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                OnboardingStep.entries.forEach { item ->
                    Box(
                        Modifier.weight(1f).height(4.dp).background(
                            if (item.ordinal <= step.ordinal) SweatColors.steelBright else SweatColors.divider,
                            RoundedCornerShape(2.dp),
                        ),
                    )
                }
            }
        }

        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            when (step) {
                OnboardingStep.GOAL -> GoalStep(state, viewModel)
                OnboardingStep.EXPERIENCE -> ExperienceStep(state, viewModel)
                OnboardingStep.GYM -> GymStep(state, viewModel, entitlements)
                OnboardingStep.SCHEDULE -> ScheduleStep(state, viewModel)
                OnboardingStep.FLAGS -> FlagsStep(state, viewModel, entitlements)
            }
        }

        Column(
            Modifier.fillMaxWidth().background(SweatColors.charcoal.copy(alpha = 0.92f)).padding(horizontal = 20.dp, vertical = 12.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            state.error?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }
            val title = when {
                step != OnboardingStep.FLAGS -> "Continue"
                state.saving -> "Building your week…"
                state.rerun -> "Update my week"
                else -> "Generate my first week"
            }
            PrimaryButton(title, "onboarding-continue") {
                if (step == OnboardingStep.FLAGS) {
                    val addingGym = state.rerun && state.choices.existingGymId == null && state.existingGyms.isNotEmpty()
                    if (addingGym && entitlements != null && !entitlements.requestAddGym(state.existingGyms.size)) {
                        return@PrimaryButton
                    }
                    viewModel.finish(onDone)
                } else {
                    viewModel.next()
                }
            }
        }
    }

    if (confirmSkip) {
        AlertDialog(
            onDismissRequest = { confirmSkip = false },
            title = { Text("Skip setup?") },
            text = { Text("You’ll start with three sample gyms and a General conditioning week. Run setup again any time from More.") },
            confirmButton = {
                TextButton(onClick = {
                    confirmSkip = false
                    viewModel.skip(onDone)
                }, modifier = Modifier.testTag("confirm-skip")) { Text("Skip and use samples") }
            },
            dismissButton = { TextButton(onClick = { confirmSkip = false }) { Text("Keep setting up") } },
        )
    }
}

@Composable
private fun GoalStep(state: OnboardingUiState, viewModel: OnboardingViewModel) {
    if (!state.rerun) {
        Wordmark(40)
        Text("A few quick questions, then your first week is ready.", color = SweatColors.secondaryText, fontSize = 14.sp)
    }
    Heading("What’s your main goal?", "This sets your training methodology: how each week is shaped. You can change it any time in More.")
    TrainingMethodology.entries.forEach { option ->
        OptionCard(option.label, option.goalSummary, state.choices.methodology == option, "goal-${option.key}") {
            viewModel.selectGoal(option)
        }
    }
}

@Composable
private fun ExperienceStep(state: OnboardingUiState, viewModel: OnboardingViewModel) {
    Heading(
        "Where are you starting from?",
        "Pick what feels right. This is your choice, not a test, and Sweat Buddy never assesses or diagnoses. It only changes sets, minutes, effort, and loads.",
    )
    FitnessLevel.entries.forEach { option ->
        OptionCard(option.label, option.detail, state.choices.fitnessLevel == option, "fitness-${option.key}") {
            viewModel.selectFitness(option)
        }
    }
}

@Composable
private fun GymStep(
    state: OnboardingUiState,
    viewModel: OnboardingViewModel,
    entitlements: com.sweatbuddy.app.billing.EntitlementManager?,
) {
    val choices = state.choices
    Heading(
        "Where do you train?",
        "Your gym’s equipment is a hard limit. Sweat Buddy only plans what this gym has and swaps anything it doesn’t, without dropping a slot.",
    )
    var showAdapted by remember { mutableStateOf(false) }
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        Text("Swapped slots are marked Adapted on Today.", color = SweatColors.secondaryText, fontSize = 12.sp)
        Text(
            "ⓘ",
            color = SweatColors.steelBright,
            modifier = Modifier.clickable { showAdapted = true }.padding(4.dp).testTag("onboarding-adapted-info"),
        )
    }
    if (showAdapted) {
        rememberMovementGuideCatalog().term("adapted")?.let { term ->
            GlossaryTermDialog(term) { showAdapted = false }
        }
    }
    if (state.rerun && state.existingGyms.isNotEmpty()) {
        SectionLabel("Use a gym you already have")
        state.existingGyms.forEach { gym ->
            OptionCard(gym.gym.name, "${gym.enabledPieceCount} pieces of equipment", choices.existingGymId == gym.gym.id, "existing-gym-${gym.gym.id}") {
                viewModel.selectExistingGym(gym.gym.id)
            }
        }
        val canAdd = entitlements?.canAddGym(state.existingGyms.size) ?: true
        OptionCard(
            if (canAdd) "Add a new gym" else "Add a new gym  ·  Paid",
            if (canAdd) "Name it and pick a starting template." else "Extra gyms need Monthly or Sweat Buddy Lifetime.",
            choices.existingGymId == null,
            "new-gym",
        ) {
            if (canAdd) {
                viewModel.selectExistingGym(null)
            } else {
                entitlements?.requestAddGym(state.existingGyms.size)
            }
        }
    }
    if (choices.existingGymId != null) return

    SectionLabel("Gym name")
    Field(choices.gymName, choices.template.label, Modifier.fillMaxWidth().testTag("onboarding-gym-name")) {
        viewModel.setGymName(it)
    }
    SectionLabel("Starting template")
    GymTemplateKey.entries.forEach { template ->
        OptionCard(
            template.label,
            "${template.equipmentKeys.size} pieces · ${template.setupHint}",
            choices.template == template,
            "template-${template.key}",
        ) { viewModel.selectTemplate(template) }
    }
    Row(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.divider, RoundedCornerShape(12.dp))
            .clickable { viewModel.toggleEquipmentCheck() }
            .padding(14.dp)
            .testTag("onboarding-equipment-toggle"),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f)) {
            Text("Check equipment (optional)", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            Text("${choices.equipmentKeys.size} of ${state.catalog.size} selected. Edit details later in Gyms.", color = SweatColors.secondaryText, fontSize = 12.sp)
        }
        Text(if (state.showEquipment) "Hide" else "Show", color = SweatColors.steelBright)
    }
    if (state.showEquipment) {
        state.catalog.chunked(2).forEach { pair ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                pair.forEach { item ->
                    val on = item.key in choices.equipmentKeys
                    Text(
                        (if (on) "✓ " else "○ ") + item.name,
                        color = if (on) SweatColors.primaryText else SweatColors.secondaryText,
                        fontSize = 13.sp,
                        fontWeight = if (on) FontWeight.SemiBold else FontWeight.Normal,
                        maxLines = 1,
                        modifier = Modifier
                            .weight(1f)
                            .background(
                                if (on) SweatColors.steelAccent.copy(alpha = 0.22f) else SweatColors.charcoalMid.copy(alpha = 0.55f),
                                RoundedCornerShape(10.dp),
                            )
                            .clickable { viewModel.toggleEquipment(item.key) }
                            .padding(horizontal = 10.dp, vertical = 9.dp)
                            .testTag("equipment-${item.key}"),
                    )
                }
                if (pair.size == 1) Spacer(Modifier.weight(1f))
            }
        }
    }
}

@Composable
private fun ScheduleStep(state: OnboardingUiState, viewModel: OnboardingViewModel) {
    val choices = state.choices
    Heading("How often can you train?", "Pick days per week. Rest days are planned recovery, not missed days.")
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        TrainingDaySchedule.ALLOWED_DAYS.forEach { count ->
            val selected = choices.trainingDaysPerWeek == count
            Box(
                Modifier
                    .weight(1f)
                    .background(if (selected) SweatColors.steelAccent else SweatColors.charcoalMid.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
                    .border(1.dp, if (selected) SweatColors.steelBright.copy(alpha = 0.6f) else SweatColors.divider, RoundedCornerShape(12.dp))
                    .clickable { viewModel.setDays(count) }
                    .padding(vertical = 14.dp)
                    .testTag("days-$count"),
                contentAlignment = Alignment.Center,
            ) {
                Text("$count", color = if (selected) SweatColors.primaryText else SweatColors.secondaryText, fontWeight = FontWeight.Bold, fontSize = 20.sp)
            }
        }
    }
    val days = TrainingDaySchedule.trainingOffsets(choices.trainingDaysPerWeek).joinToString(" · ") { dayNames[it] }
    val titles = WeekPlanBlueprints.scheduledDayTitles(choices.methodology, choices.trainingDaysPerWeek).filter { it != "Rest" }
    Text("Training on $days. ${choices.methodology.label} week: ${titles.joinToString(", ")}.", color = SweatColors.secondaryText, fontSize = 13.sp)

    Text("Usual session length", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
    TimeBias.entries.forEach { bias ->
        OptionCard(bias.sessionLengthLabel, bias.sessionLengthDetail, choices.timeBias == bias, "length-${bias.key}") {
            viewModel.setTimeBias(bias)
        }
    }
    Text(
        if (state.rerun) {
            "Updating refreshes this week’s incomplete days. Completed sessions, results, and gyms stay."
        } else {
            "Sweat Buddy builds this week from your goal, level, and gym, then opens Today."
        },
        color = SweatColors.mutedText,
        fontSize = 12.sp,
    )
}

@Composable
private fun FlagsStep(
    state: OnboardingUiState,
    viewModel: OnboardingViewModel,
    entitlements: com.sweatbuddy.app.billing.EntitlementManager?,
) {
    val paid = entitlements?.canUse(PaidFeature.LIMITATION_FLAGS) ?: LimitationAccess.isEnabled
    if (!paid) {
        Text(
            "Limitation flags are part of Monthly and Sweat Buddy Lifetime. You can skip this step; the rest of setup stays free.",
            color = SweatColors.secondaryText,
            fontSize = 13.sp,
        )
    }
    LimitationFlagsEditor(
        selection = state.choices.limitationFlags,
        locked = !paid,
        onToggle = { flag -> viewModel.setLimitationFlags(LimitationFlag.toggling(flag, state.choices.limitationFlags)) },
        onLockedTap = { entitlements?.request(PaidFeature.LIMITATION_FLAGS) },
    )
}

@Composable
private fun Heading(title: String, detail: String) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(title, color = SweatColors.primaryText, fontSize = 26.sp, fontWeight = FontWeight.Bold)
        Text(detail, color = SweatColors.secondaryText, fontSize = 14.sp)
    }
}

@Composable
private fun SectionLabel(text: String) {
    Text(text.uppercase(), color = SweatColors.mutedText, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
}

@Composable
private fun OptionCard(title: String, detail: String, selected: Boolean, tag: String, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(if (selected) SweatColors.steelAccent.copy(alpha = 0.22f) else SweatColors.charcoalMid.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
            .border(1.dp, if (selected) SweatColors.steelAccent else SweatColors.divider, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(14.dp)
            .testTag(tag),
    ) {
        Text(title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
        Text(detail, color = SweatColors.secondaryText, fontSize = 12.sp)
    }
}
