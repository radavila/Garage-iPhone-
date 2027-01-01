package com.sweatbuddy.app.ui

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.FitnessCenter
import androidx.compose.material.icons.outlined.MoreHoriz
import androidx.compose.material.icons.outlined.Place
import androidx.compose.material.icons.outlined.ShowChart
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.health.connect.client.PermissionController
import androidx.compose.runtime.rememberCoroutineScope
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sweatbuddy.app.billing.EntitlementManager
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.ui.gyms.CreateGymDialog
import kotlinx.coroutines.launch
import com.sweatbuddy.app.ui.gyms.GymEditScreen
import com.sweatbuddy.app.ui.gyms.GymsScreen
import com.sweatbuddy.app.ui.log.LogScreen
import com.sweatbuddy.app.ui.log.LoggedCard
import com.sweatbuddy.app.ui.log.ScalingResultCard
import com.sweatbuddy.app.ui.more.MoreScreen
import com.sweatbuddy.app.data.MondayReviewStore
import com.sweatbuddy.app.domain.MondayReviewService
import com.sweatbuddy.app.ui.progress.MondayReviewScreen
import com.sweatbuddy.app.ui.progress.ProgressScreen
import java.time.ZoneId
import com.sweatbuddy.app.ui.theme.SweatColors
import com.sweatbuddy.app.ui.today.GymSwitcherDialog
import com.sweatbuddy.app.ui.today.TodayScreen
import com.sweatbuddy.app.ui.week.WeekScreen

@Composable
internal fun MainShell(
    viewModel: AppViewModel,
    state: AppUiState,
    healthPermissions: Set<String>,
    entitlements: EntitlementManager,
    onRunSetupAgain: () -> Unit = {},
) {
    var tab by remember { mutableIntStateOf(0) }
    var gymEditorId by remember { mutableStateOf<String?>(null) }
    var showCreateGym by remember { mutableStateOf(false) }
    var showGymSwitcher by remember { mutableStateOf(false) }
    var confirmGenerate by remember { mutableStateOf(false) }
    var showMondayReview by remember { mutableStateOf(false) }
    val context = androidx.compose.ui.platform.LocalContext.current
    val entitlementState by entitlements.state.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    androidx.compose.runtime.LaunchedEffect(entitlementState.isPaid, state.ready) {
        if (!entitlementState.isPaid) return@LaunchedEffect
        val zone = ZoneId.systemDefault()
        val now = System.currentTimeMillis()
        if (!MondayReviewService.isMonday(now, zone)) return@LaunchedEffect
        val store = MondayReviewStore(context)
        val week = MondayReviewService.reviewWeekStart(now, zone)
        if (store.decision(week) == null) showMondayReview = true
    }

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
                    NavigationBar(containerColor = SweatColors.background) {
                        val colors = NavigationBarItemDefaults.colors(
                            selectedIconColor = SweatColors.accentBright,
                            selectedTextColor = SweatColors.accentBright,
                            unselectedIconColor = SweatColors.primaryText.copy(alpha = 0.55f),
                            unselectedTextColor = SweatColors.primaryText.copy(alpha = 0.55f),
                            indicatorColor = SweatColors.tabWash,
                        )
                        NavigationBarItem(tab == 0, { tab = 0 }, { Icon(Icons.Outlined.Place, "Today") }, label = { Text("Today") }, colors = colors, modifier = Modifier.testTag("tab-today"))
                        NavigationBarItem(tab == 1, { tab = 1 }, { Icon(Icons.Outlined.CalendarMonth, "Week") }, label = { Text("Week") }, colors = colors, modifier = Modifier.testTag("tab-week"))
                        NavigationBarItem(tab == 2, { tab = 2 }, { Icon(Icons.Outlined.ShowChart, "Progress") }, label = { Text("Progress") }, colors = colors, modifier = Modifier.testTag("tab-progress"))
                        NavigationBarItem(tab == 3, { tab = 3 }, { Icon(Icons.Outlined.FitnessCenter, "Gyms") }, label = { Text("Gyms") }, colors = colors, modifier = Modifier.testTag("tab-gyms"))
                        NavigationBarItem(tab == 4, { tab = 4 }, { Icon(Icons.Outlined.MoreHoriz, "More") }, label = { Text("More") }, colors = colors, modifier = Modifier.testTag("tab-more"))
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
                        onTakenEquipment = { id, keys, taken -> viewModel.setTakenEquipment(id, keys, taken) },
                        onStartSession = { viewModel.startSession(it) },
                        onWarmUp = { id, json -> viewModel.saveWarmUp(id, json) },
                        onScalingPreset = { viewModel.setScalingPreset(it) },
                    )
                    tab == 1 -> WeekScreen(state, onGenerate = {
                        viewModel.previewGenerate()
                        confirmGenerate = true
                    }, onMethodology = { id, methodology -> viewModel.setMethodologyOverride(id, methodology) })
                    tab == 2 -> ProgressScreen(
                        locked = !entitlementState.isPaid,
                        onUnlock = { entitlements.request(PaidFeature.PROGRESS) },
                        mondayPaid = entitlements.canUse(PaidFeature.MONDAY_REVIEW),
                        onUnlockMonday = { entitlements.request(PaidFeature.MONDAY_REVIEW) },
                    )
                    tab == 3 -> GymsScreen(
                        state,
                        onOpen = { gymEditorId = it },
                        onCreate = {
                            if (entitlements.requestAddGym(state.gyms.size)) showCreateGym = true
                        },
                        addLocked = !entitlements.canAddGym(state.gyms.size),
                    )
                    else -> MoreScreen(
                        viewModel = viewModel,
                        state = state,
                        entitlementState = entitlementState,
                        onConnectHealth = { permissionLauncher.launch(healthPermissions) },
                        onChooseFile = { fileLauncher.launch(arrayOf("application/json", "text/plain")) },
                        onGenerate = {
                            viewModel.previewGenerate()
                        },
                        onConfirmGenerate = { confirmGenerate = true },
                        onRunSetupAgain = onRunSetupAgain,
                        onSeePlans = { entitlements.request(PaidFeature.PROGRESS) },
                        onRestore = { scope.launch { entitlements.restore() } },
                        onUnlockFlags = { entitlements.request(PaidFeature.LIMITATION_FLAGS) },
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
        if (showMondayReview) {
            MondayReviewScreen(
                paid = entitlements.canUse(PaidFeature.MONDAY_REVIEW),
                onUnlock = { entitlements.request(PaidFeature.MONDAY_REVIEW) },
                onBack = { showMondayReview = false },
            )
        }
    }
}
