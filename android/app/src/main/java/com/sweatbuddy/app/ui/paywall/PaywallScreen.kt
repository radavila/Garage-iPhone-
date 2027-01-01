package com.sweatbuddy.app.ui.paywall

import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.activity.compose.LocalActivity
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.sweatbuddy.app.billing.EntitlementManager
import com.sweatbuddy.app.billing.EntitlementUiState
import com.sweatbuddy.app.domain.PaidFeature
import com.sweatbuddy.app.domain.SweatBuddyProducts
import com.sweatbuddy.app.ui.components.GhostButton
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.theme.BarlowCondensedFamily
import com.sweatbuddy.app.ui.theme.SweatColors
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch

private enum class PaywallPlan { MONTHLY, LIFETIME }

@Composable
internal fun PaywallScreen(
    entitlements: EntitlementManager,
    scope: CoroutineScope,
) {
    val state by entitlements.state.collectAsStateWithLifecycle()
    val activity = LocalActivity.current
    var selected by remember { mutableStateOf(PaywallPlan.LIFETIME) }

    Column(
        Modifier
            .fillMaxSize()
            .background(SweatColors.background)
            .verticalScroll(rememberScrollState())
            .padding(20.dp)
            .testTag("screen-paywall"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(
            "Close",
            color = SweatColors.primaryText,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.clickable { entitlements.dismissPaywall() }.testTag("paywall-close"),
        )
        Wordmark()
        Text(
            headline(state.paywallFeature),
            color = SweatColors.primaryText,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 30.sp,
        )
        FocalCard(selected, state)
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            PlanCard(
                title = "MONTHLY",
                lines = listOf(state.monthlyPrice, "Cancel any time"),
                selected = selected == PaywallPlan.MONTHLY,
                tag = "paywall-plan-monthly",
                modifier = Modifier.weight(1f),
            ) { selected = PaywallPlan.MONTHLY }
            PlanCard(
                title = "LIFETIME",
                lines = listOf(
                    "Sweat Buddy Lifetime",
                    "${state.lifetimePrice} one-time",
                    "Pays for itself in under 11 months",
                ),
                selected = selected == PaywallPlan.LIFETIME,
                tag = "paywall-plan-lifetime",
                modifier = Modifier.weight(1f),
            ) { selected = PaywallPlan.LIFETIME }
        }
        PrimaryButton(
            if (selected == PaywallPlan.MONTHLY) "Continue · Monthly" else "Continue · Lifetime",
            "paywall-cta",
        ) {
            val id = if (selected == PaywallPlan.MONTHLY) SweatBuddyProducts.MONTHLY else SweatBuddyProducts.LIFETIME
            val host = activity ?: return@PrimaryButton
            scope.launch { entitlements.purchase(host, id) }
        }
        GhostButton("Restore Purchases", "paywall-restore") {
            scope.launch { entitlements.restore() }
        }
        state.message?.let { Text(it, color = SweatColors.accentBright, fontSize = 13.sp) }
        Text(
            "Monthly is $28 per month and renews automatically until you cancel in Google Play at least 24 hours before the period ends. Sweat Buddy Lifetime is a $300 one-time purchase and does not renew.",
            color = SweatColors.secondaryText,
            fontSize = 12.sp,
        )
        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            LinkText("Terms", SweatBuddyProducts.TERMS_URL)
            LinkText("Privacy", SweatBuddyProducts.PRIVACY_URL)
        }
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun FocalCard(selected: PaywallPlan, state: EntitlementUiState) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.accent, RoundedCornerShape(16.dp))
            .padding(18.dp)
            .testTag("paywall-focal"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Text(
            if (selected == PaywallPlan.LIFETIME) "SWEAT BUDDY LIFETIME" else "MONTHLY",
            color = Color.White,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 22.sp,
        )
        Text(
            if (selected == PaywallPlan.LIFETIME) {
                "One payment. Paid features stay unlocked forever."
            } else {
                "Auto-renews every month until you cancel."
            },
            color = Color.White.copy(alpha = 0.9f),
        )
        Text(
            if (selected == PaywallPlan.LIFETIME) state.lifetimePrice else state.monthlyPrice,
            color = Color.White,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 28.sp,
        )
    }
}

@Composable
private fun PlanCard(
    title: String,
    lines: List<String>,
    selected: Boolean,
    tag: String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    Column(
        modifier
            .background(if (selected) SweatColors.accent.copy(alpha = 0.18f) else SweatColors.cardFill, RoundedCornerShape(16.dp))
            .border(if (selected) 2.dp else 1.dp, if (selected) SweatColors.accent else SweatColors.cardBorder, RoundedCornerShape(16.dp))
            .clickable(onClick = onClick)
            .padding(14.dp)
            .testTag(tag),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            title,
            color = if (selected) SweatColors.accentBright else SweatColors.primaryText,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 18.sp,
        )
        lines.forEach { line ->
            Text(line, color = SweatColors.primaryText, fontSize = 13.sp)
        }
    }
}

@Composable
internal fun LockedFeatureCard(feature: PaidFeature, onUnlock: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.cardFill, RoundedCornerShape(16.dp))
            .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(16.dp))
            .padding(18.dp)
            .testTag("locked-${feature.name.lowercase()}"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Text(
            feature.lockTitle.uppercase(),
            color = SweatColors.primaryText,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 22.sp,
        )
        Text(feature.lockMessage, color = SweatColors.secondaryText, fontSize = 14.sp)
        PrimaryButton("See plans", "unlock-${feature.name.lowercase()}", onUnlock)
    }
}

@Composable
internal fun MembershipSection(state: EntitlementUiState, onSeePlans: () -> Unit, onRestore: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.testTag("membership")) {
        Text("Membership", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text(
            when {
                state.snapshot.hasLifetime -> "Sweat Buddy Lifetime is active. Paid features stay unlocked forever."
                state.isPaid -> "Monthly is active. Extra gyms, Progress, limitation flags, and Monday review stay unlocked, including offline from the last saved entitlement."
                else -> "Free includes one gym, the generated week, the guided session, and logging. Progress and extra gyms need Monthly or Sweat Buddy Lifetime."
            },
            color = SweatColors.secondaryText,
            fontSize = 13.sp,
        )
        if (!state.isPaid) {
            PrimaryButton("See plans", "more-see-plans", onSeePlans)
        }
        GhostButton("Restore Purchases", "more-restore", onRestore)
    }
}

@Composable
private fun LinkText(label: String, url: String) {
    val context = LocalContext.current
    Text(
        label,
        color = SweatColors.accentBright,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier.clickable {
            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
        },
    )
}

private fun headline(feature: PaidFeature?): String = when (feature) {
    PaidFeature.PROGRESS -> "UNLOCK PROGRESS"
    PaidFeature.MULTI_GYM -> "ADD MORE GYMS"
    PaidFeature.MONDAY_REVIEW -> "UNLOCK MONDAY REVIEW"
    PaidFeature.LIMITATION_FLAGS -> "UNLOCK LIMITATION FLAGS"
    PaidFeature.CONDITIONING_TIMERS -> "UNLOCK TIMERS"
    null -> "UNLOCK SWEAT BUDDY"
}
