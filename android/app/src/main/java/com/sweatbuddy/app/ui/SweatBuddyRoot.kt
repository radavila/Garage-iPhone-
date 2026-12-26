package com.sweatbuddy.app.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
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
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.health.connect.client.PermissionController
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sweatbuddy.app.data.GymEquipmentEntity
import com.sweatbuddy.app.data.GymSnapshot
import com.sweatbuddy.app.domain.ConflictPolicy
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.EquipmentAttributeDefaults
import com.sweatbuddy.app.domain.EquipmentAttributeKind
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.FitnessLevel
import com.sweatbuddy.app.domain.LoadBias
import com.sweatbuddy.app.domain.MethodologySource
import com.sweatbuddy.app.domain.TimeBias
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.health.HealthAvailability
import com.sweatbuddy.app.health.HealthWritePhase
import com.sweatbuddy.app.ui.theme.SweatBackground
import com.sweatbuddy.app.ui.theme.SweatBuddyTheme
import com.sweatbuddy.app.ui.theme.SweatColors
import kotlinx.coroutines.delay

@Composable
fun SweatBuddyRoot(viewModel: AppViewModel, healthPermissions: Set<String>) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    SweatBuddyTheme {
        SweatBackground {
            if (!state.ready) {
                LoadingScreen()
            } else {
                MainShell(viewModel, state, healthPermissions)
            }
        }
    }
}

@Composable
private fun LoadingScreen() {
    var visible by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) {
        delay(40)
        visible = true
    }
    Column(
        modifier = Modifier.fillMaxSize(),
        verticalArrangement = Arrangement.Center,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Wordmark(56)
        Spacer(Modifier.height(16.dp))
        Text("Loading your training", color = SweatColors.secondaryText)
    }
}

@Composable
private fun MainShell(viewModel: AppViewModel, state: AppUiState, healthPermissions: Set<String>) {
    var tab by remember { mutableIntStateOf(0) }
    var gymEditorId by remember { mutableStateOf<String?>(null) }
    var showCreateGym by remember { mutableStateOf(false) }
    var showGymSwitcher by remember { mutableStateOf(false) }
    var confirmGenerate by remember { mutableStateOf(false) }

    val permissionLauncher = rememberLauncherForActivityResult(
        PermissionController.createRequestPermissionResultContract(),
    ) { granted -> viewModel.onHealthPermissionResult(granted) }

    val fileLauncher = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri: Uri? ->
        if (uri != null) viewModel.loadImportUri(uri)
    }

    Box(Modifier.fillMaxSize()) {
        Scaffold(
            containerColor = Color.Transparent,
            bottomBar = {
                if (state.logWorkout == null && gymEditorId == null) {
                    NavigationBar(containerColor = SweatColors.charcoal.copy(alpha = 0.96f)) {
                        val colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = SweatColors.steelBright,
                            selectedTextColor = SweatColors.steelBright,
                            unselectedIconColor = SweatColors.mutedText,
                            unselectedTextColor = SweatColors.mutedText,
                            indicatorColor = SweatColors.charcoalMid,
                        )
                        NavigationBarItem(tab == 0, { tab = 0 }, { Icon(Icons.Outlined.Place, "Today") }, label = { Text("Today") }, colors = colors, modifier = Modifier.testTag("tab-today"))
                        NavigationBarItem(tab == 1, { tab = 1 }, { Icon(Icons.Outlined.CalendarMonth, "Week") }, label = { Text("Week") }, colors = colors, modifier = Modifier.testTag("tab-week"))
                        NavigationBarItem(tab == 2, { tab = 2 }, { Icon(Icons.Outlined.FitnessCenter, "Gyms") }, label = { Text("Gyms") }, colors = colors, modifier = Modifier.testTag("tab-gyms"))
                        NavigationBarItem(tab == 3, { tab = 3 }, { Icon(Icons.Outlined.MoreHoriz, "More") }, label = { Text("More") }, colors = colors, modifier = Modifier.testTag("tab-more"))
                    }
                }
            },
        ) { padding ->
            Box(Modifier.padding(padding).fillMaxSize()) {
                when {
                    state.logWorkout != null -> LogScreen(viewModel, state)
                    gymEditorId != null -> GymEditScreen(viewModel, state, gymEditorId!!) { gymEditorId = null }
                    tab == 0 -> TodayScreen(
                        state,
                        onComplete = { viewModel.openLog(it) },
                        onSwitchGym = { showGymSwitcher = true },
                        onTimeBias = { id, bias -> viewModel.setTimeBias(id, bias) },
                        onLoadBias = { id, bias -> viewModel.setLoadBias(id, bias) },
                        onMethodology = { id, methodology -> viewModel.setMethodologyOverride(id, methodology) },
                    )
                    tab == 1 -> WeekScreen(state, onGenerate = {
                        viewModel.previewGenerate()
                        confirmGenerate = true
                    }, onMethodology = { id, methodology -> viewModel.setMethodologyOverride(id, methodology) })
                    tab == 2 -> GymsScreen(state, onOpen = { gymEditorId = it }, onCreate = { showCreateGym = true })
                    else -> MoreScreen(
                        viewModel = viewModel,
                        state = state,
                        onConnectHealth = { permissionLauncher.launch(healthPermissions) },
                        onChooseFile = { fileLauncher.launch(arrayOf("application/json", "text/plain")) },
                        onGenerate = {
                            viewModel.previewGenerate()
                        },
                        onConfirmGenerate = { confirmGenerate = true },
                    )
                }
            }
        }

        if (showGymSwitcher) {
            GymSwitcherDialog(state, onSelect = {
                viewModel.selectGym(it)
                showGymSwitcher = false
            }, onDismiss = { showGymSwitcher = false })
        }
        if (showCreateGym) {
            CreateGymDialog(
                onCreate = { name, template ->
                    viewModel.createGym(name, template) { id ->
                        showCreateGym = false
                        gymEditorId = id
                    }
                },
                onDismiss = { showCreateGym = false },
            )
        }
        if (confirmGenerate && state.generatePreview != null) {
            val preview = state.generatePreview!!
            AlertDialog(
                onDismissRequest = { confirmGenerate = false },
                title = { Text("Generate this week?") },
                text = {
                    Text("Refreshes ${preview.refreshCount} incomplete day(s) and inserts ${preview.insertCount} empty day(s). Keeps ${preview.keepCompletedCount} completed session(s) and their results.")
                },
                confirmButton = {
                    TextButton(onClick = {
                        confirmGenerate = false
                        viewModel.confirmGenerate()
                    }, modifier = Modifier.testTag("confirm-generate")) { Text("Generate week") }
                },
                dismissButton = {
                    TextButton(onClick = { confirmGenerate = false }) { Text("Cancel") }
                },
            )
        }
        if (state.showLoggedCard) {
            LoggedCard(onFinished = { viewModel.dismissLoggedCard() })
        }
        if (state.showScalingResult) {
            ScalingResultCard(state.scalingLine ?: "", onFinished = { viewModel.dismissScalingResult() })
        }
    }
}

@Composable
private fun Wordmark(size: Int = 44) {
    Text(
        "Sweat Buddy",
        color = Color.White,
        fontSize = size.sp,
        fontWeight = FontWeight.Black,
        modifier = Modifier.testTag("wordmark"),
    )
}

@Composable
private fun PrimaryButton(title: String, tag: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .background(SweatColors.steelAccent, RoundedCornerShape(14.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 16.dp)
            .testTag(tag),
        contentAlignment = Alignment.Center,
    ) {
        Text(title, color = Color.White, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun TodayScreen(
    state: AppUiState,
    onComplete: (String) -> Unit,
    onSwitchGym: () -> Unit,
    onTimeBias: (String, TimeBias) -> Unit,
    onLoadBias: (String, LoadBias) -> Unit,
    onMethodology: (String, TrainingMethodology?) -> Unit,
) {
    val today = state.today ?: return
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
            Text("No session yet", color = Color.White, fontWeight = FontWeight.SemiBold)
            Text("Seeding today’s workout… Active methodology: ${today.settings.methodology.label}.", color = SweatColors.secondaryText)
        } else {
            Text(workout.workout.title, color = Color.White, fontSize = 32.sp, fontWeight = FontWeight.Bold)
            val slotCount = if (today.adaptedSlots.isEmpty()) workout.orderedSlots.size else today.adaptedSlots.size
            Text("$slotCount slots · ~${workout.workout.estimatedMinutes} min", color = SweatColors.secondaryText)
            if (!workout.workout.isRestDay && !workout.workout.isCompleted) {
                Text("This workout", color = Color.White, fontWeight = FontWeight.SemiBold)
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
                            color = Color.White,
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
                Text("Rest day", color = Color.White, fontWeight = FontWeight.SemiBold)
                Text("No slots planned. Recover and check the Week tab for what’s next.", color = SweatColors.secondaryText)
            } else {
                today.adaptedSlots.forEach { slot ->
                    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
                        Column(Modifier.weight(1f)) {
                            Text("${slot.position}. ${slot.renderedMovementName}", color = Color.White, fontWeight = FontWeight.SemiBold)
                            Text(slot.adaptedLabel ?: slot.pattern, color = if (slot.wasAdapted) SweatColors.steelBright else SweatColors.mutedText, fontSize = 12.sp)
                        }
                        Text(slot.prescription, color = Color.White, textAlign = TextAlign.End, modifier = Modifier.width(140.dp))
                    }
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
                        Text(if (result != null) "Logged · ${result.score}" else "Completed", color = Color.White, fontWeight = FontWeight.SemiBold)
                        val gymName = today.gyms.firstOrNull { it.gym.id == result?.gymId }?.gym?.name
                        if (gymName != null) Text(gymName, color = SweatColors.secondaryText, fontSize = 12.sp)
                        workout.workout.completedAt?.let { Text(Dates.timeLabel(it), color = SweatColors.secondaryText, fontSize = 12.sp) }
                        result?.durationSeconds?.let { seconds ->
                            Text("${seconds / 60} min · ${result.timeDomain ?: ""}".trim(), color = SweatColors.secondaryText, fontSize = 12.sp)
                        }
                        result?.timeFit?.let { Text(result.scalingLine, color = SweatColors.secondaryText, fontSize = 12.sp) }
                    }
                } else {
                    PrimaryButton("Complete", "complete-session") { onComplete(workout.workout.id) }
                }
            }
        }
        Spacer(Modifier.height(24.dp))
    }
    val workoutId = today.workout?.workout?.id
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
private fun ScaleRow(
    title: String,
    subtitle: String,
    options: List<Pair<String, String>>,
    selection: String,
    onSelect: (String) -> Unit,
) {
    Text(title, color = Color.White, fontWeight = FontWeight.SemiBold)
    Text(subtitle, color = SweatColors.mutedText, fontSize = 12.sp)
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { (key, label) ->
            val selected = selection == key
            Box(
                Modifier
                    .weight(1f)
                    .background(if (selected) SweatColors.steelAccent else SweatColors.charcoalMid, RoundedCornerShape(10.dp))
                    .clickable { onSelect(key) }
                    .padding(vertical = 8.dp)
                    .testTag("scale-$title-$key"),
                contentAlignment = Alignment.Center,
            ) {
                Text(label, color = Color.White, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
            }
        }
    }
}

@Composable
private fun ScalingResultCard(line: String, onFinished: () -> Unit) {
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).clickable(onClick = onFinished).testTag("scaling-result"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.background(SweatColors.charcoalMid, RoundedCornerShape(22.dp)).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("Scaling", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            Text(line, color = SweatColors.secondaryText, textAlign = TextAlign.Center)
            Spacer(Modifier.height(8.dp))
            Text("Fitness level and the next workout stay as they are.", color = SweatColors.mutedText, fontSize = 12.sp, textAlign = TextAlign.Center)
            TextButton(onClick = onFinished) { Text("Completed") }
        }
    }
}

@Composable
private fun WeekScreen(
    state: AppUiState,
    onGenerate: () -> Unit,
    onMethodology: (String, TrainingMethodology?) -> Unit,
) {
    val letters = listOf("M", "T", "W", "T", "F", "S", "S")
    val todayIndex = Dates.dayIndexMonday()
    var weekWorkoutId by remember { mutableStateOf<String?>(null) }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-week"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Row(Modifier.fillMaxWidth()) {
            letters.forEachIndexed { index, letter ->
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(letter, color = if (index == todayIndex) SweatColors.steelBright else SweatColors.mutedText, fontWeight = if (index == todayIndex) FontWeight.Bold else FontWeight.Medium)
                    Box(Modifier.padding(top = 6.dp).height(2.dp).fillMaxWidth(0.5f).background(if (index == todayIndex) SweatColors.steelAccent else Color.Transparent))
                }
            }
        }
        Text("Week", color = Color.White, fontSize = 34.sp, fontWeight = FontWeight.Bold)
        Text("This week", color = SweatColors.secondaryText)
        PrimaryButton("Generate week", "generate-week", onGenerate)
        state.generateResult?.let {
            Text("Updated ${it.refreshed + it.inserted} day(s) for ${it.methodologyLabel}${it.gymName?.let { name -> " · $name" } ?: ""}. Kept ${it.keptCompleted} completed.", color = SweatColors.secondaryText, fontSize = 12.sp)
        }
        state.week.forEach { day ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(vertical = 12.dp)
                    .clickable {
                        val workout = day.workout
                        if (workout?.workout?.canEditScale == true) weekWorkoutId = workout.workout.id
                    },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.width(3.dp).height(28.dp).background(if (day.isToday) SweatColors.steelAccent else Color.Transparent))
                Spacer(Modifier.width(10.dp))
                Text(day.label, color = if (day.isToday) SweatColors.steelBright else SweatColors.steel, fontWeight = FontWeight.SemiBold, modifier = Modifier.width(40.dp))
                val workout = day.workout
                if (workout == null) {
                    Text("—", color = SweatColors.mutedText)
                } else {
                    Text(workout.workout.title, color = Color.White, fontWeight = FontWeight.SemiBold)
                    if (!workout.workout.isRestDay && workout.patternSummary.isNotBlank()) {
                        Text(" · ${workout.patternSummary}", color = SweatColors.secondaryText)
                    }
                    if (workout.workout.isCompleted) {
                        Icon(Icons.Filled.CheckCircle, contentDescription = "completed", tint = SweatColors.steelBright, modifier = Modifier.padding(start = 6.dp))
                    }
                }
            }
        }
    }
    weekWorkoutId?.let { id ->
        AlertDialog(
            onDismissRequest = { weekWorkoutId = null },
            title = { Text("This workout") },
            text = {
                Column {
                    Text("Use Settings default", modifier = Modifier.clickable {
                        onMethodology(id, null)
                        weekWorkoutId = null
                    }.padding(vertical = 8.dp))
                    TrainingMethodology.entries.forEach { option ->
                        Text(option.label, modifier = Modifier.clickable {
                            onMethodology(id, option)
                            weekWorkoutId = null
                        }.padding(vertical = 8.dp))
                    }
                }
            },
            confirmButton = { TextButton(onClick = { weekWorkoutId = null }) { Text("Cancel") } },
        )
    }
}

@Composable
private fun LogScreen(viewModel: AppViewModel, state: AppUiState) {
    val workout = state.logWorkout ?: return
    var score by remember { mutableStateOf("87") }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-log"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        TextButton(onClick = { viewModel.closeLog() }, modifier = Modifier.testTag("log-close")) { Text("Close", color = SweatColors.steelBright) }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Text("Log results", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        Text("${workout.workout.title} · ${Dates.weekdayShort(workout.workout.scheduledDate)}", color = SweatColors.secondaryText)
        androidx.compose.foundation.text.BasicTextField(
            value = score,
            onValueChange = { score = it.filter { ch -> ch.isDigit() }.take(4) },
            textStyle = androidx.compose.ui.text.TextStyle(color = Color.White, fontSize = 56.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            modifier = Modifier.fillMaxWidth().testTag("session-score"),
        )
        Text("Session score", color = SweatColors.secondaryText, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
        state.logDrafts.forEach { draft ->
            Column(Modifier.padding(vertical = 8.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("${draft.position}. ${draft.movementName}", color = Color.White, fontWeight = FontWeight.SemiBold)
                    Text(draft.pattern.uppercase(), color = SweatColors.mutedText, fontSize = 11.sp)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Field(draft.loadText, "Load / time", Modifier.weight(1f)) { viewModel.updateDraft(draft.id, load = it) }
                    Field(draft.notes, "Notes", Modifier.weight(1f)) { viewModel.updateDraft(draft.id, notes = it) }
                }
            }
        }
        PrimaryButton("SAVE RESULT", "save-result") { viewModel.saveLog(score, skip = false) }
        Text(
            "Skip",
            color = SweatColors.secondaryText,
            modifier = Modifier.fillMaxWidth().clickable { viewModel.saveLog(score, skip = true) }.padding(8.dp).testTag("skip-log"),
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
private fun Field(value: String, placeholder: String, modifier: Modifier = Modifier, onChange: (String) -> Unit) {
    androidx.compose.foundation.text.BasicTextField(
        value = value,
        onValueChange = onChange,
        textStyle = androidx.compose.ui.text.TextStyle(color = Color.White, fontSize = 14.sp),
        modifier = modifier
            .border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp))
            .background(SweatColors.charcoalMid, RoundedCornerShape(10.dp))
            .padding(10.dp),
        decorationBox = { inner ->
            if (value.isEmpty()) Text(placeholder, color = SweatColors.mutedText, fontSize = 14.sp)
            inner()
        },
    )
}

@Composable
private fun LoggedCard(onFinished: () -> Unit) {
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
            Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = SweatColors.steelBright, modifier = Modifier.height(72.dp).width(72.dp))
            Text("Session logged", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
private fun GymSwitcherDialog(state: AppUiState, onSelect: (String) -> Unit, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("Active gym") },
        text = {
            Column {
                state.gyms.forEach { gym ->
                    Row(
                        Modifier.fillMaxWidth().clickable { onSelect(gym.gym.id) }.padding(vertical = 10.dp).testTag("gym-option-${gym.gym.name}"),
                        horizontalArrangement = Arrangement.SpaceBetween,
                    ) {
                        Column {
                            Text(gym.gym.name, fontWeight = FontWeight.SemiBold)
                            Text(gym.gym.template?.label ?: "Custom", color = SweatColors.mutedText, fontSize = 12.sp)
                        }
                        if (gym.gym.id == state.today?.activeGym?.gym?.id) Text("✓", color = SweatColors.steelBright)
                    }
                }
                Text("Switching re-adapts today’s session", color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        },
        confirmButton = { TextButton(onClick = onDismiss) { Text("Done") } },
    )
}

@Composable
private fun GymsScreen(state: AppUiState, onOpen: (String) -> Unit, onCreate: () -> Unit) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-gyms"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.Bottom) {
            Wordmark(32)
            Spacer(Modifier.width(12.dp))
            Text("Gyms", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        }
        state.gyms.forEach { gym ->
            Column(Modifier.fillMaxWidth().clickable { onOpen(gym.gym.id) }.padding(vertical = 12.dp).testTag("gym-row-${gym.gym.name}")) {
                Text(gym.gym.name, color = Color.White, fontWeight = FontWeight.SemiBold)
                if (gym.gym.isDefault) Text("Default", color = SweatColors.steelBright, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                val active = if (gym.gym.id == state.today?.settings?.activeGymId) " · Active" else ""
                Text("${gym.gym.template?.label ?: "Custom"} · ${gym.enabledPieceCount} pieces$active", color = SweatColors.secondaryText, fontSize = 13.sp)
            }
        }
        Text("Create from template", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold, modifier = Modifier.clickable(onClick = onCreate).padding(vertical = 8.dp).testTag("create-gym"))
    }
}

@Composable
private fun CreateGymDialog(onCreate: (String, GymTemplateKey) -> Unit, onDismiss: () -> Unit) {
    var template by remember { mutableStateOf(GymTemplateKey.FULL_GARAGE_GYM) }
    var name by remember { mutableStateOf(GymTemplateKey.FULL_GARAGE_GYM.label) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("New gym") },
        text = {
            Column {
                GymTemplateKey.entries.forEach { option ->
                    Text(
                        option.label,
                        color = if (option == template) Color.White else SweatColors.secondaryText,
                        fontWeight = if (option == template) FontWeight.SemiBold else FontWeight.Normal,
                        modifier = Modifier.fillMaxWidth().clickable {
                            val previous = template.label
                            template = option
                            if (name.isBlank() || GymTemplateKey.entries.any { it.label == name } || name == previous) {
                                name = option.label
                            }
                        }.padding(vertical = 8.dp),
                    )
                }
                Field(name, "Gym name", Modifier.fillMaxWidth().padding(top = 8.dp)) { name = it }
            }
        },
        confirmButton = {
            TextButton(onClick = { onCreate(name.ifBlank { template.label }, template) }) { Text("Create gym") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun GymEditScreen(viewModel: AppViewModel, state: AppUiState, gymId: String, onBack: () -> Unit) {
    LaunchedEffect(gymId) { viewModel.prepareGymEditor(gymId) }
    val gym = state.gyms.firstOrNull { it.gym.id == gymId }
    var name by remember(gym?.gym?.name) { mutableStateOf(gym?.gym?.name.orEmpty()) }
    var confirmDelete by remember { mutableStateOf(false) }
    val catalogNames = remember(state.today) { emptyMap<String, String>() }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-gym-edit"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextButton(onClick = onBack) { Text("Back", color = SweatColors.steelBright) }
        if (gym == null) {
            Text("Gym not found", color = SweatColors.secondaryText)
            return
        }
        Field(name, "Gym name", Modifier.fillMaxWidth()) {
            name = it
            viewModel.renameGym(gymId, it)
        }
        Text(gym.gym.template?.label ?: "Custom inventory", color = SweatColors.secondaryText)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                if (gym.gym.isDefault) "Default gym" else "Set as default",
                color = SweatColors.steelBright,
                modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable { viewModel.setDefaultGym(gymId) }.padding(10.dp),
            )
            Text(
                "Use on Today",
                color = SweatColors.steelBright,
                modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable { viewModel.selectGym(gymId) }.padding(10.dp).testTag("use-on-today"),
            )
        }
        Text("Inventory", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Toggle gear, set quantity, and list the weights or heights this gym actually has. Programming uses those values when generating and adapting sessions.", color = SweatColors.secondaryText, fontSize = 13.sp)
        val sorted = gym.equipment.sortedWith(compareByDescending<GymEquipmentEntity> { it.enabled }.thenBy { it.equipmentKey })
        sorted.forEach { row ->
            EquipmentEditor(row, onChange = { viewModel.updateEquipment(it) })
        }
        Text(
            "Delete gym",
            color = Color(0xFFE57373),
            modifier = Modifier.fillMaxWidth().border(1.dp, Color(0xFFE57373).copy(alpha = 0.4f), RoundedCornerShape(12.dp)).clickable { confirmDelete = true }.padding(14.dp).testTag("delete-gym"),
            textAlign = TextAlign.Center,
        )
    }
    if (confirmDelete && gym != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete ${gym.gym.name}?") },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    viewModel.deleteGym(gymId)
                    onBack()
                }) { Text("Delete gym") }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
    catalogNames.size
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun EquipmentEditor(row: GymEquipmentEntity, onChange: (GymEquipmentEntity) -> Unit) {
    var draft by remember(row.id) { mutableStateOf("") }
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(row.equipmentKey, color = Color.White, fontWeight = FontWeight.Medium)
                val summary = row.attributeSummary()
                Text(if (row.enabled && summary != null) summary else row.equipmentKey, color = if (row.enabled && summary != null) SweatColors.steelBright else SweatColors.mutedText, fontSize = 12.sp)
            }
            Text("${row.quantity}", color = Color.White, modifier = Modifier.padding(horizontal = 8.dp))
            Switch(
                checked = row.enabled,
                onCheckedChange = { enabled ->
                    var next = row.copy(enabled = enabled, quantity = if (enabled && row.quantity == 0) 1 else row.quantity)
                    if (enabled) next = next.withDefaultsIfNeeded()
                    onChange(next)
                },
                colors = SwitchDefaults.colors(checkedTrackColor = SweatColors.steelAccent),
            )
        }
        if (row.enabled && row.attributeKind != EquipmentAttributeKind.NONE) {
            val units = EquipmentAttributeUnit.units(row.attributeKind)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                units.forEach { unit ->
                    Text(
                        unit.shortLabel,
                        color = if (row.attributeUnit == unit.raw) Color.White else SweatColors.mutedText,
                        modifier = Modifier.clickable { onChange(row.copy(attributeUnit = unit.raw)) }.padding(4.dp),
                    )
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                row.attributeValues().forEach { value ->
                    val unit = EquipmentAttributeUnit.from(row.attributeUnit) ?: EquipmentAttributeUnit.LB
                    Text(
                        "${EquipmentAttributeDefaults.formatValue(value)} ${unit.shortLabel} ×",
                        color = Color.White,
                        modifier = Modifier
                            .background(SweatColors.steelAccent.copy(alpha = 0.35f), RoundedCornerShape(20.dp))
                            .clickable {
                                onChange(row.copy(attributeValuesJson = GymEquipmentEntity.encodeValues(row.attributeValues().filter { kotlin.math.abs(it - value) > 0.001 })))
                            }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Field(draft, if (row.attributeKind == EquipmentAttributeKind.HEIGHT_SET) "Add height" else "Add weight", Modifier.weight(1f)) { draft = it }
                Text("Add", color = SweatColors.steelBright, modifier = Modifier.clickable {
                    val value = draft.replace(",", ".").toDoubleOrNull()
                    if (value != null && value > 0) {
                        onChange(row.copy(attributeValuesJson = GymEquipmentEntity.encodeValues(row.attributeValues() + value)))
                        draft = ""
                    }
                }.padding(8.dp))
            }
            if (row.attributeValues().isEmpty()) {
                Text("Fill typical set", color = SweatColors.steelBright, modifier = Modifier.clickable {
                    onChange(
                        row.copy(
                            attributeUnit = EquipmentAttributeDefaults.unit(row.equipmentKey).raw,
                            attributeValuesJson = GymEquipmentEntity.encodeValues(EquipmentAttributeDefaults.suggestedValues(row.equipmentKey)),
                        ),
                    )
                })
            }
        }
    }
}

@Composable
private fun MoreScreen(
    viewModel: AppViewModel,
    state: AppUiState,
    onConnectHealth: () -> Unit,
    onChooseFile: () -> Unit,
    onGenerate: () -> Unit,
    onConfirmGenerate: () -> Unit,
) {
    val methodology = state.today?.settings?.methodology ?: TrainingMethodology.DEFAULT
    val fitness = state.today?.settings?.fitnessLevel ?: FitnessLevel.DEFAULT
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-more"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Text("More", color = Color.White, fontSize = 34.sp, fontWeight = FontWeight.Bold)
        Text("Settings & catalog", color = SweatColors.secondaryText)
        Text("Training methodology", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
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
                Text(option.label, color = Color.White, fontWeight = FontWeight.SemiBold)
                Text(option.designIntent, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        }

        Text("Fitness level", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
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
                Text(option.label, color = Color.White, fontWeight = FontWeight.SemiBold)
                Text(option.detail, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        }

        Text("Generate week", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Build this week’s prescribed sessions from Settings methodology, fitness level, active gym equipment, and recent logged results. Per-day methodology overrides stay. Completed days stay put. Adaptation still happens on Today.", color = SweatColors.secondaryText, fontSize = 13.sp)
        PrimaryButton("Preview generation", "preview-generation", onGenerate)
        state.generatePreview?.let { preview ->
            Text("${preview.methodologyLabel}${preview.gymName?.let { " · $it" } ?: ""}", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
            Text("Refresh ${preview.refreshCount} · insert ${preview.insertCount} · keep completed ${preview.keepCompletedCount}", color = SweatColors.secondaryText, fontSize = 12.sp)
            preview.days.forEach { day ->
                Text("${day.dayLabel}  ${day.title} — ${day.detail}", color = Color.White, fontSize = 12.sp)
            }
            PrimaryButton("Confirm generate", "confirm-generate-more", onConfirmGenerate)
        }
        state.generateError?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }

        CoachImportSection(viewModel, state, onChooseFile)
        HealthSection(viewModel, state, onConnectHealth)

        val movements = state.today?.movements.orEmpty()
        Text("Movement catalog", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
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
        Text("Coach import", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Paste a Sweat Buddy coach JSON plan or import a .json file. Local data is kept by default — preview conflicts, then confirm. Plans and gyms move through garage.coach.import. Logged results and Health data are never imported.", color = SweatColors.secondaryText, fontSize = 13.sp)
        androidx.compose.foundation.text.BasicTextField(
            value = state.importText,
            onValueChange = { viewModel.setImportText(it) },
            textStyle = androidx.compose.ui.text.TextStyle(color = Color.White, fontSize = 12.sp, fontFamily = FontFamily.Monospace),
            modifier = Modifier.fillMaxWidth().height(120.dp).background(SweatColors.charcoal, RoundedCornerShape(10.dp)).padding(10.dp).testTag("coach-json"),
        )
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text("Choose file", color = Color.White, modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable(onClick = onChooseFile).padding(8.dp).testTag("choose-file"))
            Text("Load sample", color = Color.White, modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable { viewModel.loadSampleImport() }.padding(8.dp).testTag("load-sample"))
        }
        Text("If something already exists", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
        ConflictPolicy.entries.forEach { policy ->
            Column(Modifier.fillMaxWidth().clickable { viewModel.setImportPolicy(policy) }.padding(vertical = 4.dp).testTag("policy-${policy.name}")) {
                Text(policy.label, color = Color.White, fontWeight = FontWeight.SemiBold)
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
                Text("${item.title} — ${item.detail}", color = Color.White, fontSize = 12.sp)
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
        Text("Health Connect", color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Save completed Sweat Buddy sessions as workouts, and pull recent activity for a light overview. Sweat Buddy never requires Health Connect to train or log.", color = SweatColors.secondaryText, fontSize = 13.sp)
        when (health.availability) {
            HealthAvailability.UNAVAILABLE -> {
                Text("Not available", color = Color.White, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("health-unavailable"))
                Text(health.unavailableDetail.ifBlank { "Health Connect isn’t available on this device." }, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
            HealthAvailability.AVAILABLE -> when (health.writePhase) {
                HealthWritePhase.NOT_CONNECTED -> {
                    Text("Not connected", color = Color.White, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("health-not-connected"))
                    Text("Connect to allow Sweat Buddy to save workouts and read recent activity.", color = SweatColors.secondaryText, fontSize = 12.sp)
                    PrimaryButton("Connect Health Connect", "connect-health", onConnect)
                }
                HealthWritePhase.DENIED -> {
                    Text("Access denied", color = Color.White, fontWeight = FontWeight.SemiBold, modifier = Modifier.testTag("health-denied"))
                    Text("Allow Sweat Buddy in Health Connect, then return here.", color = SweatColors.secondaryText, fontSize = 12.sp)
                    PrimaryButton("Try again", "health-try-again", onConnect)
                }
                HealthWritePhase.AUTHORIZED -> {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween, verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("Save sessions to Health", color = Color.White, fontWeight = FontWeight.SemiBold)
                            Text("Writes a workout after you log or skip a completed session.", color = SweatColors.secondaryText, fontSize = 12.sp)
                        }
                        Switch(
                            checked = state.today?.settings?.healthSyncEnabled == true,
                            onCheckedChange = { viewModel.setHealthSync(it) },
                            colors = SwitchDefaults.colors(checkedTrackColor = SweatColors.steelAccent),
                        )
                    }
                    Text("Today from Health", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold)
                    Text("Exercise ${health.snapshot.exerciseMinutesToday?.let { "$it min" } ?: "—"} · Active energy ${health.snapshot.activeEnergyKcalToday?.let { "${it.toInt()} kcal" } ?: "—"}", color = Color.White)
                    if (health.snapshot.recentWorkouts.isEmpty()) {
                        Text("No recent workouts visible yet. Grant read access or complete a session.", color = SweatColors.mutedText, fontSize = 12.sp)
                    } else {
                        health.snapshot.recentWorkouts.take(5).forEach { workout ->
                            Text("${workout.name} · ${workout.durationMinutes} min", color = Color.White, fontSize = 13.sp)
                        }
                    }
                    health.lastError?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }
                }
            }
        }
        state.message?.let { Text(it, color = SweatColors.mutedText, fontSize = 12.sp) }
    }
}
