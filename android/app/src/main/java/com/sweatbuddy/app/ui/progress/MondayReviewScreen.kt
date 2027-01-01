package com.sweatbuddy.app.ui.progress

import android.Manifest
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.SweatBuddyApp
import com.sweatbuddy.app.data.MondayReviewStore
import com.sweatbuddy.app.domain.MondayReview
import com.sweatbuddy.app.domain.MondayReviewDecision
import com.sweatbuddy.app.domain.MondayReviewService
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.domain.SetNumberFormat
import com.sweatbuddy.app.ui.components.GhostButton
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.paywall.LockedFeatureCard
import com.sweatbuddy.app.ui.theme.BarlowCondensedFamily
import com.sweatbuddy.app.ui.theme.SweatColors
import com.sweatbuddy.app.ui.theme.SweatType
import kotlinx.coroutines.launch
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

@Composable
internal fun MondayReviewScreen(
    paid: Boolean,
    onUnlock: () -> Unit,
    onBack: () -> Unit,
) {
    val context = LocalContext.current
    val app = context.applicationContext as SweatBuddyApp
    val store = remember { MondayReviewStore(context) }
    val scope = rememberCoroutineScope()
    var review by remember { mutableStateOf<MondayReview?>(null) }
    var decision by remember { mutableStateOf<MondayReviewDecision?>(null) }
    var reminderOn by remember { mutableStateOf(store.reminderEnabled) }
    var status by remember { mutableStateOf<String?>(null) }
    val zone = ZoneId.systemDefault()

    suspend fun reload() {
        val snap = app.progress.snapshot(app.progress.latestResults())
        val settingsDays = app.database.dao().settings()?.trainingDaysPerWeek ?: 0
        val built = MondayReviewService.build(
            snap.sessions,
            snap.planned,
            settingsDays,
            System.currentTimeMillis(),
            zone,
        )
        review = built
        decision = store.decision(built.reviewWeekStart)
        store.hasOpenedReview = true
    }

    LaunchedEffect(Unit) { reload() }

    val permission = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) {
            store.reminderEnabled = true
            reminderOn = true
            MondayReviewNotifier.schedule(context)
        }
    }

    Column(
        Modifier.fillMaxSize().background(SweatColors.background).verticalScroll(rememberScrollState()).padding(20.dp).testTag("monday-review"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Wordmark()
        Text("MONDAY REVIEW", style = SweatType.display)
        TextButton(onClick = onBack, modifier = Modifier.testTag("monday-review-back")) {
            Text("Back", color = SweatColors.primaryText)
        }
        if (!paid) {
            LockedFeatureCard(PaidFeature.MONDAY_REVIEW, onUnlock)
            return@Column
        }
        val current = review ?: return@Column
        FocalCard(current)
        ProgressCard {
            Text("SESSIONS", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Text(
                "${current.summary.sessionsDone} of ${current.summary.sessionsPlanned} planned sessions logged",
                color = SweatColors.primaryText,
                fontWeight = FontWeight.SemiBold,
            )
        }
        ProgressCard {
            Text("SETS AND VOLUME", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            if (current.patterns.isEmpty()) {
                Text("No completed sets last week.", color = SweatColors.secondaryText, fontSize = 14.sp)
            } else {
                current.patterns.forEach { row ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(row.pattern.uppercase(), color = SweatColors.primaryText, fontFamily = BarlowCondensedFamily, fontWeight = FontWeight.ExtraBold, fontSize = 18.sp)
                        Text(
                            buildString {
                                append("${row.sets} sets")
                                if (row.volumePounds > 0) append(" · ${SetNumberFormat.number(row.volumePounds)} lb")
                            },
                            color = SweatColors.secondaryText,
                        )
                    }
                }
            }
        }
        ProgressCard {
            Text("NEW BESTS", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            if (current.newBests.isEmpty()) {
                Text("No new best loads last week.", color = SweatColors.secondaryText, fontSize = 14.sp)
            } else {
                current.newBests.forEach { best ->
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                        Text(best.movementName, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                        Text(best.text, color = SweatColors.primaryText, fontFamily = BarlowCondensedFamily, fontSize = 20.sp)
                    }
                }
            }
        }
        ProgressCard {
            Text("EFFORT", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Text(
                current.rpeThisWeek?.let { String.format(Locale.US, "%.1f avg RPE", it) } ?: "— avg RPE",
                color = SweatColors.primaryText,
                fontFamily = BarlowCondensedFamily,
                fontSize = 28.sp,
            )
            Text(current.rpeTrend.label, color = SweatColors.secondaryText, fontSize = 14.sp)
        }
        current.warmUp?.let { warmUp ->
            ProgressCard(Modifier.testTag("monday-review-warmup")) {
                Text("WARM-UP", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                Text(warmUp.line, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(
                    "Skipped ${warmUp.skipped} · partly done ${warmUp.partial}. A skipped warm-up is never a missed workout.",
                    color = SweatColors.secondaryText,
                    fontSize = 13.sp,
                )
            }
        }
        ProgressCard {
            Text("THIS WEEK", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Text(current.adjustment.title, color = SweatColors.primaryText, fontFamily = BarlowCondensedFamily, fontWeight = FontWeight.ExtraBold, fontSize = 22.sp)
            Text(current.adjustment.detail, color = SweatColors.secondaryText, fontSize = 14.sp)
            when (decision) {
                MondayReviewDecision.ACCEPTED -> Text("Accepted.", color = SweatColors.primaryText, modifier = Modifier.testTag("monday-review-decision"))
                MondayReviewDecision.KEPT -> Text("Kept as-is.", color = SweatColors.primaryText, modifier = Modifier.testTag("monday-review-decision"))
                null -> {
                    PrimaryButton("Accept", "monday-review-accept") {
                        scope.launch {
                            status = app.mondayReview.accept(current)
                            store.save(MondayReviewDecision.ACCEPTED, current.reviewWeekStart)
                            decision = MondayReviewDecision.ACCEPTED
                            reload()
                        }
                    }
                    GhostButton("Keep as-is", "monday-review-keep") {
                        store.save(MondayReviewDecision.KEPT, current.reviewWeekStart)
                        decision = MondayReviewDecision.KEPT
                        status = "Kept this week's plan as-is."
                    }
                }
            }
        }
        ProgressCard {
            Text("REMINDER", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
            Text(
                "Optional Monday morning note. Sweat Buddy asks for notification permission here, not on first launch.",
                color = SweatColors.secondaryText,
                fontSize = 13.sp,
            )
            if (reminderOn) {
                GhostButton("Turn off Monday reminder", "monday-review-reminder-off") {
                    store.reminderEnabled = false
                    reminderOn = false
                    MondayReviewNotifier.cancel(context)
                }
            } else {
                GhostButton("Remind me Monday morning", "monday-review-reminder") {
                    if (!MondayReviewService.shouldAskNotificationPermission(
                            hasCompletedOnboarding = true,
                            hasOpenedReview = store.hasOpenedReview,
                        )
                    ) {
                        return@GhostButton
                    }
                    if (MondayReviewNotifier.canPost(context)) {
                        store.reminderEnabled = true
                        reminderOn = true
                        MondayReviewNotifier.schedule(context)
                    } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                        permission.launch(Manifest.permission.POST_NOTIFICATIONS)
                    }
                }
            }
        }
        status?.let { Text(it, color = SweatColors.secondaryText, fontSize = 13.sp) }
        val weekLabel = current.reviewWeekStart.format(DateTimeFormatter.ofPattern("MMM d", Locale.getDefault()))
        Text("Week of $weekLabel · last week", color = SweatColors.secondaryText, fontSize = 13.sp)
    }
}

@Composable
private fun FocalCard(review: MondayReview) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.accent, RoundedCornerShape(16.dp))
            .padding(18.dp)
            .testTag("monday-review-focal"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("LAST WEEK", color = Color.White, fontFamily = BarlowCondensedFamily, fontWeight = FontWeight.ExtraBold, fontSize = 22.sp)
        Row(Modifier.fillMaxWidth()) {
            FocalStat("${review.summary.sessionsDone}/${review.summary.sessionsPlanned}", "sessions", Modifier.weight(1f))
            FocalStat("${review.summary.completedSets}", "sets", Modifier.weight(1f))
            FocalStat("${review.summary.conditioningMinutes}", "cond. min", Modifier.weight(1f))
        }
        Text(review.adjustment.title, color = Color.White, fontWeight = FontWeight.SemiBold)
    }
}

@Composable
private fun FocalStat(value: String, label: String, modifier: Modifier = Modifier) {
    Column(modifier) {
        Text(value, color = Color.White, style = SweatType.stat)
        Text(label.uppercase(), color = Color.White.copy(alpha = 0.85f), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
    }
}
