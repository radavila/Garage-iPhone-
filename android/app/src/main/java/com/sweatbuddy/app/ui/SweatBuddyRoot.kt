package com.sweatbuddy.app.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.unit.dp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import androidx.compose.runtime.rememberCoroutineScope
import com.sweatbuddy.app.billing.EntitlementManager
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.onboarding.OnboardingScreen
import com.sweatbuddy.app.ui.onboarding.OnboardingViewModel
import com.sweatbuddy.app.ui.paywall.PaywallScreen
import com.sweatbuddy.app.ui.theme.SweatBackground
import com.sweatbuddy.app.ui.theme.SweatBuddyTheme
import com.sweatbuddy.app.ui.theme.SweatColors
import kotlinx.coroutines.delay

@Composable
fun SweatBuddyRoot(
    viewModel: AppViewModel,
    onboardingViewModel: OnboardingViewModel,
    healthPermissions: Set<String>,
    entitlements: EntitlementManager,
) {
    val state by viewModel.state.collectAsStateWithLifecycle()
    val onboarding by onboardingViewModel.state.collectAsStateWithLifecycle()
    val entitlementState by entitlements.state.collectAsStateWithLifecycle()
    val scope = rememberCoroutineScope()
    SweatBuddyTheme {
        SweatBackground {
            when {
                !state.ready || onboarding.needsOnboarding == null -> LoadingScreen()
                entitlementState.paywallVisible -> PaywallScreen(entitlements, scope)
                onboarding.visible -> OnboardingScreen(
                    onboardingViewModel,
                    entitlements = entitlements,
                    onDone = { viewModel.refresh() },
                )
                else -> MainShell(
                    viewModel,
                    state,
                    healthPermissions,
                    entitlements = entitlements,
                    onRunSetupAgain = { onboardingViewModel.startRerun() },
                )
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
