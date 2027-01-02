package com.sweatbuddy.app.ui.more

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.TimerCueSettings
import com.sweatbuddy.app.ui.theme.SweatColors

/** More → Timer cues. */
@Composable
internal fun TimerCueSection(settings: TimerCueSettings, onChange: (TimerCueSettings) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp), modifier = Modifier.testTag("timer-cue-settings")) {
        Text("Timer cues", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text(
            "Countdown, beeps, and spoken cues for conditioning timers and timed sets. Music ducks while a cue plays.",
            color = SweatColors.secondaryText,
            fontSize = 13.sp,
        )
        cueSwitch("Start countdown", settings.countdownEnabled) { onChange(settings.copy(countdownEnabled = it)) }
        if (settings.countdownEnabled) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                lengthChip(5, settings.countdownSeconds == 5) { onChange(settings.copy(countdownSeconds = 5)) }
                lengthChip(10, settings.countdownSeconds == 10) { onChange(settings.copy(countdownSeconds = 10)) }
            }
        }
        cueSwitch("Beeps", settings.beepsEnabled) { onChange(settings.copy(beepsEnabled = it)) }
        cueSwitch("Voice cues", settings.voiceEnabled) { onChange(settings.copy(voiceEnabled = it)) }
        if (settings.voiceEnabled) {
            Text("Voice rate", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            Slider(
                value = settings.voiceRate.toFloat(),
                onValueChange = { onChange(settings.copy(voiceRate = it.toDouble())) },
                valueRange = 0.5f..1.5f,
            )
        }
        cueSwitch("Stay quiet when the phone is silenced", settings.respectSilentSwitch) {
            onChange(settings.copy(respectSilentSwitch = it))
        }
    }
}

@Composable
private fun cueSwitch(label: String, checked: Boolean, onChecked: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween) {
        Text(label, color = SweatColors.primaryText, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChecked)
    }
}

@Composable
private fun lengthChip(seconds: Int, selected: Boolean, onClick: () -> Unit) {
    Text(
        "$seconds s",
        color = if (selected) Color.White else SweatColors.primaryText,
        modifier = Modifier
            .border(1.dp, if (selected) SweatColors.accent else SweatColors.controlBorder, RoundedCornerShape(50))
            .background(if (selected) SweatColors.accent else Color.Transparent, RoundedCornerShape(50))
            .clickable(onClick = onClick)
            .padding(horizontal = 12.dp, vertical = 8.dp)
            .testTag("timer-countdown-$seconds"),
    )
}
