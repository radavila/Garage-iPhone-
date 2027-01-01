package com.sweatbuddy.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import androidx.lifecycle.lifecycleScope
import com.sweatbuddy.app.ui.AppViewModel
import com.sweatbuddy.app.ui.SweatBuddyRoot
import com.sweatbuddy.app.ui.onboarding.OnboardingViewModel
import com.sweatbuddy.app.ui.progress.MondayReviewNotifier
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private val viewModel: AppViewModel by viewModels()
    private val onboardingViewModel: OnboardingViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as SweatBuddyApp
        setContent {
            SweatBuddyRoot(
                viewModel = viewModel,
                onboardingViewModel = onboardingViewModel,
                healthPermissions = app.health.requestedPermissions,
                entitlements = app.entitlements,
            )
        }
    }

    override fun onResume() {
        super.onResume()
        viewModel.refresh()
        val app = application as SweatBuddyApp
        lifecycleScope.launch { app.entitlements.refresh() }
        MondayReviewNotifier.rescheduleIfEnabled(this)
    }
}
