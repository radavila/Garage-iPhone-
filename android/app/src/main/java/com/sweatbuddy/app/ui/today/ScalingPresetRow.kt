package com.sweatbuddy.app.ui.today

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.ScalingPreset
import com.sweatbuddy.app.ui.theme.SweatColors

/** One-tap Rx / Scaled / DB-only / Bodyweight row. Selected cell is solid accent. */
@Composable
internal fun ScalingPresetRow(
    selection: ScalingPreset,
    onSelect: (ScalingPreset) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            "SCALE TODAY",
            color = SweatColors.secondaryText,
            fontSize = 12.sp,
            fontWeight = FontWeight.ExtraBold,
        )
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            ScalingPreset.entries.forEach { preset ->
                val selected = selection == preset
                Box(
                    Modifier
                        .weight(1f)
                        .background(if (selected) SweatColors.accent else Color.Transparent, RoundedCornerShape(10.dp))
                        .border(
                            1.dp,
                            if (selected) Color.Transparent else SweatColors.controlBorder,
                            RoundedCornerShape(10.dp),
                        )
                        .clickable { onSelect(preset) }
                        .padding(vertical = 8.dp, horizontal = 2.dp)
                        .testTag("scaling-preset-${preset.key}"),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        preset.label.uppercase(),
                        color = if (selected) Color.White else SweatColors.primaryText,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.ExtraBold,
                        textAlign = TextAlign.Center,
                        maxLines = 1,
                    )
                }
            }
        }
    }
}
