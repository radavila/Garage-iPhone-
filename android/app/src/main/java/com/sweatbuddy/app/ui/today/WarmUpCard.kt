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
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.WarmUpItem
import com.sweatbuddy.app.domain.WarmUpLog
import com.sweatbuddy.app.domain.WarmUpStatus
import com.sweatbuddy.app.ui.theme.BarlowCondensedFamily
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun WarmUpCard(
    log: WarmUpLog,
    interactive: Boolean = true,
    onToggle: (String) -> Unit = {},
    onSkip: () -> Unit = {},
) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.accent, RoundedCornerShape(16.dp))
            .padding(16.dp)
            .testTag("warmup-card"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(
                "WARM-UP",
                color = Color.White,
                fontFamily = BarlowCondensedFamily,
                fontWeight = FontWeight.ExtraBold,
                fontSize = 22.sp,
            )
            Text("~${log.estimatedMinutes} min", color = Color.White.copy(alpha = 0.9f), fontSize = 13.sp, fontWeight = FontWeight.SemiBold)
        }
        Text("Check each piece off. Skip never counts as a missed workout.", color = Color.White.copy(alpha = 0.85f), fontSize = 13.sp)
        log.items.forEach { item ->
            WarmUpRow(item, interactive && log.statusValue != WarmUpStatus.SKIPPED) { onToggle(item.id) }
        }
        if (interactive && log.isOpen) {
            Box(
                Modifier
                    .fillMaxWidth()
                    .border(1.dp, Color.White.copy(alpha = 0.7f), RoundedCornerShape(12.dp))
                    .clickable(onClick = onSkip)
                    .padding(vertical = 10.dp)
                    .testTag("warmup-skip"),
                contentAlignment = Alignment.Center,
            ) {
                Text("Skip", color = Color.White, fontWeight = FontWeight.ExtraBold)
            }
        }
    }
}

@Composable
private fun WarmUpRow(item: WarmUpItem, interactive: Boolean, onToggle: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(enabled = interactive, onClick = onToggle)
            .padding(vertical = 4.dp)
            .testTag("warmup-item-${item.key}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier
                .size(28.dp)
                .background(if (item.done) Color.White else Color.Black.copy(alpha = 0.22f), CircleShape),
            contentAlignment = Alignment.Center,
        ) {
            if (item.done) {
                Text("✓", color = SweatColors.accent, fontWeight = FontWeight.ExtraBold, fontSize = 14.sp)
            }
        }
        Column(Modifier.weight(1f)) {
            Text(item.name, color = Color.White, fontWeight = FontWeight.SemiBold, fontSize = 15.sp)
            Text(item.prescription, color = Color.White.copy(alpha = 0.85f), fontSize = 13.sp)
        }
    }
}

@Composable
internal fun WarmUpSummaryRow(log: WarmUpLog) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.cardFill, RoundedCornerShape(16.dp))
            .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(16.dp))
            .padding(14.dp)
            .testTag("warmup-summary"),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(log.statusValue.historyLine, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
        if (log.statusValue == WarmUpStatus.PARTIAL || log.statusValue == WarmUpStatus.COMPLETED) {
            Text("${log.doneCount} of ${log.items.size} checked", color = SweatColors.secondaryText, fontSize = 12.sp)
        }
    }
}
