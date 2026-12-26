package com.sweatbuddy.app.ui.today

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun TodaySlotRow(slot: AdaptedSlot) {
    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Column(Modifier.weight(1f)) {
            Text("${slot.position}. ${slot.renderedMovementName}", color = Color.White, fontWeight = FontWeight.SemiBold)
            Text(slot.adaptedLabel ?: slot.pattern, color = if (slot.wasAdapted) SweatColors.steelBright else SweatColors.mutedText, fontSize = 12.sp)
        }
        Text(slot.prescription, color = Color.White, textAlign = TextAlign.End, modifier = Modifier.width(140.dp))
    }
}
