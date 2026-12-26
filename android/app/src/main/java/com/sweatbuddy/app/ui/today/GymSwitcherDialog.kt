package com.sweatbuddy.app.ui.today

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun GymSwitcherDialog(state: AppUiState, onSelect: (String) -> Unit, onDismiss: () -> Unit) {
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
