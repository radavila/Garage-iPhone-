package com.sweatbuddy.app.ui.session

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import com.sweatbuddy.app.SweatBuddyApp
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/** **Set done**, **Skip rest**, and the rest-end alarm from the ongoing guided notification. */
class GuidedActionReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val action = intent.action ?: return
        val workoutId = intent.getStringExtra(GuidedNotifier.EXTRA_WORKOUT_ID) ?: return
        val controller = (context.applicationContext as SweatBuddyApp).guided
        val pending = goAsync()
        scope.launch {
            try {
                controller.handle(
                    action,
                    workoutId,
                    intent.getStringExtra(GuidedNotifier.EXTRA_SET_ID),
                    intent.getIntExtra(GuidedNotifier.EXTRA_COMPLETED_ROUNDS, -1).takeIf { it >= 0 },
                )
            } finally {
                pending.finish()
            }
        }
    }

    private companion object {
        val scope = CoroutineScope(SupervisorJob() + Dispatchers.Default)
    }
}
