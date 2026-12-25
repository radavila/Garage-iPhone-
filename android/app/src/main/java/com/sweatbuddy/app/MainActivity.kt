package com.sweatbuddy.app

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.viewModels
import com.sweatbuddy.app.ui.AppViewModel
import com.sweatbuddy.app.ui.SweatBuddyRoot

class MainActivity : ComponentActivity() {
    private val viewModel: AppViewModel by viewModels()

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val app = application as SweatBuddyApp
        setContent {
            SweatBuddyRoot(viewModel = viewModel, healthPermissions = app.health.requestedPermissions)
        }
    }

    override fun onResume() {
        super.onResume()
        viewModel.refresh()
    }
}
