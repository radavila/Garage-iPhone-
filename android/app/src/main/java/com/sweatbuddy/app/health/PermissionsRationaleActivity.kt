package com.sweatbuddy.app.health

import com.sweatbuddy.app.ui.theme.SweatColors
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.Text
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.ui.theme.SweatBuddyTheme

class PermissionsRationaleActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            SweatBuddyTheme {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(24.dp),
                ) {
                    Text("Health Connect", color = SweatColors.primaryText, fontSize = 28.sp)
                    Text(
                        text = "Sweat Buddy saves completed training sessions as workouts in Health Connect, and reads recent workouts and activity only to show them in Settings. Sweat Buddy never needs Health Connect to train or log. Health samples stay on this device. They are not part of coach import or a later sync.",
                        color = SweatColors.primaryText.copy(alpha = 0.7f),
                        modifier = Modifier.padding(top = 16.dp),
                    )
                }
            }
        }
    }
}
