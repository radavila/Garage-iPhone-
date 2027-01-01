package com.sweatbuddy.app.ui.more

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.ui.theme.SweatColors

/** More → Logging: how Log shows effort on set rows. */
@Composable
internal fun LoggingSection(selected: EffortScale, onSelect: (EffortScale) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Text("Logging", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text(
            "Effort on each set is optional. It is saved the same way whichever scale you pick, so you can switch any time.",
            color = SweatColors.secondaryText,
            fontSize = 13.sp,
        )
        EffortScale.entries.forEach { option ->
            val isSelected = option == selected
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(
                        if (isSelected) SweatColors.steelAccent.copy(alpha = 0.22f) else SweatColors.charcoalMid.copy(alpha = 0.55f),
                        RoundedCornerShape(12.dp),
                    )
                    .border(1.dp, if (isSelected) SweatColors.steelAccent else SweatColors.divider, RoundedCornerShape(12.dp))
                    .clickable { onSelect(option) }
                    .padding(14.dp)
                    .testTag("effort-${option.key}"),
            ) {
                Text(option.label, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(option.detail, color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        }
    }
}
