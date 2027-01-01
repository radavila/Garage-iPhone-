package com.sweatbuddy.app.ui.today

import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.tween
import androidx.compose.animation.expandVertically
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.shrinkVertically
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.KeyboardArrowDown
import androidx.compose.material.icons.filled.LocalFireDepartment
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.rotate
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.WarmUpCardPresentation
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
    var userExpanded by remember(log.fingerprint) { mutableStateOf<Boolean?>(null) }
    val expanded = userExpanded ?: WarmUpCardPresentation.startsExpanded(log)
    val chevronRotation by animateFloatAsState(
        targetValue = if (expanded) 180f else 0f,
        animationSpec = tween(durationMillis = 250),
        label = "warmup-chevron",
    )

    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.cardFill, RoundedCornerShape(16.dp))
            .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(16.dp))
            .padding(14.dp)
            .testTag("warmup-card"),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        if (!expanded) {
            CollapsedWarmUpRow(
                log = log,
                chevronRotation = chevronRotation,
                onExpand = { userExpanded = true },
            )
        }
        AnimatedVisibility(
            visible = expanded,
            enter = expandVertically(tween(250)) + fadeIn(tween(250)),
            exit = shrinkVertically(tween(250)) + fadeOut(tween(250)),
        ) {
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                ExpandedWarmUpHeader(
                    log = log,
                    chevronRotation = chevronRotation,
                    onCollapse = { userExpanded = false },
                )
                WarmUpProgressBar(log)
                Column {
                    log.items.forEachIndexed { index, item ->
                        WarmUpRow(item, interactive && log.statusValue != WarmUpStatus.SKIPPED) { onToggle(item.id) }
                        if (index < log.items.lastIndex) {
                            Box(
                                Modifier
                                    .fillMaxWidth()
                                    .padding(start = 36.dp)
                                    .height(1.dp)
                                    .background(SweatColors.divider),
                            )
                        }
                    }
                }
                if (interactive && log.isOpen) {
                    Text(
                        "Skip warm-up",
                        color = SweatColors.secondaryText,
                        fontSize = 13.sp,
                        modifier = Modifier
                            .clickable(onClick = onSkip)
                            .padding(vertical = 4.dp)
                            .testTag("warmup-skip"),
                    )
                }
            }
        }
    }
}

@Composable
private fun CollapsedWarmUpRow(
    log: WarmUpLog,
    chevronRotation: Float,
    onExpand: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .clickable(onClick = onExpand)
            .testTag("warmup-expand")
            .semantics {
                contentDescription = "Warm-up, ${WarmUpCardPresentation.collapsedSubtitle(log)}"
            },
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Icon(
            Icons.Filled.LocalFireDepartment,
            contentDescription = null,
            tint = SweatColors.accentBright,
            modifier = Modifier.size(22.dp),
        )
        Column(Modifier.weight(1f)) {
            Text("Warm-up", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 16.sp)
            Text(
                WarmUpCardPresentation.collapsedSubtitle(log),
                color = SweatColors.primaryText.copy(alpha = 0.60f),
                fontSize = 13.sp,
            )
        }
        if (log.doneCount > 0) {
            Text(
                WarmUpCardPresentation.progressLabel(log),
                color = SweatColors.secondaryText,
                fontWeight = FontWeight.SemiBold,
                fontSize = 13.sp,
            )
        }
        Icon(
            Icons.Filled.KeyboardArrowDown,
            contentDescription = null,
            tint = SweatColors.secondaryText,
            modifier = Modifier.rotate(chevronRotation),
        )
    }
}

@Composable
private fun ExpandedWarmUpHeader(
    log: WarmUpLog,
    chevronRotation: Float,
    onCollapse: () -> Unit,
) {
    Row(
        Modifier
            .fillMaxWidth()
            .clickable(onClick = onCollapse),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(
            "WARM-UP · ~${log.estimatedMinutes} MIN",
            color = SweatColors.accentBright,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 13.sp,
            letterSpacing = 1.5.sp,
        )
        Spacer(Modifier.weight(1f))
        Text(
            WarmUpCardPresentation.progressLabel(log),
            color = SweatColors.secondaryText,
            fontWeight = FontWeight.SemiBold,
            fontSize = 13.sp,
        )
        Spacer(Modifier.width(6.dp))
        Icon(
            Icons.Filled.KeyboardArrowDown,
            contentDescription = null,
            tint = SweatColors.secondaryText,
            modifier = Modifier.rotate(chevronRotation),
        )
    }
}

@Composable
private fun WarmUpProgressBar(log: WarmUpLog) {
    val total = log.items.size.coerceAtLeast(1)
    val fraction = log.doneCount.toFloat() / total.toFloat()
    Box(
        Modifier
            .fillMaxWidth()
            .height(4.dp)
            .background(SweatColors.progressTrack, RoundedCornerShape(2.dp)),
    ) {
        Box(
            Modifier
                .fillMaxWidth(fraction)
                .height(4.dp)
                .background(SweatColors.accentBright, RoundedCornerShape(2.dp)),
        )
    }
}

@Composable
private fun WarmUpRow(item: WarmUpItem, interactive: Boolean, onToggle: () -> Unit) {
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 40.dp)
            .clickable(enabled = interactive, onClick = onToggle)
            .testTag("warmup-item-${item.key}"),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        Box(
            Modifier
                .size(24.dp)
                .then(
                    if (item.done) {
                        Modifier.background(SweatColors.accent, CircleShape)
                    } else {
                        Modifier.border(1.5.dp, SweatColors.controlBorder, CircleShape)
                    },
                ),
            contentAlignment = Alignment.Center,
        ) {
            if (item.done) {
                Text("✓", color = Color.White, fontWeight = FontWeight.ExtraBold, fontSize = 12.sp)
            }
        }
        Text(
            item.name,
            color = SweatColors.primaryText.copy(alpha = if (item.done) 0.55f else 1f),
            fontWeight = FontWeight.SemiBold,
            fontSize = 15.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Text(
            item.prescription,
            color = SweatColors.secondaryText,
            fontSize = 13.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            textAlign = TextAlign.End,
        )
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
