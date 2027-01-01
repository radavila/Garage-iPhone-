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
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.LimitationFlag
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
fun LimitationFlagsEditor(
    selection: Set<LimitationFlag>,
    locked: Boolean,
    onToggle: (LimitationFlag) -> Unit,
    onLockedTap: () -> Unit,
) {
    Column(Modifier.fillMaxWidth().testTag("limitation-flags-editor"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text(
            LimitationFlag.PROMPT.uppercase(),
            color = SweatColors.primaryText,
            fontWeight = FontWeight.Bold,
            fontSize = 26.sp,
        )
        Text(LimitationFlag.PROMPT_DETAIL, color = SweatColors.secondaryText, fontSize = 13.sp)
        LimitationFlag.entries.chunked(4).forEach { row ->
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                row.forEach { flag ->
                    val selected = LimitationFlag.isSelected(flag, selection)
                    Text(
                        flag.label,
                        color = if (selected) Color.White else SweatColors.primaryText,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 13.sp,
                        modifier = Modifier
                            .background(if (selected) SweatColors.accent else SweatColors.cardFill, RoundedCornerShape(999.dp))
                            .border(1.dp, if (selected) SweatColors.accent else SweatColors.controlBorder, RoundedCornerShape(999.dp))
                            .clickable {
                                if (locked) onLockedTap() else onToggle(flag)
                            }
                            .padding(horizontal = 14.dp, vertical = 8.dp)
                            .testTag("flag-${flag.key}"),
                    )
                }
            }
        }
    }
}

@Composable
fun LimitationFlagsSection(
    stored: Set<LimitationFlag>,
    paid: Boolean,
    onChange: (Set<LimitationFlag>) -> Unit,
    onLockedTap: () -> Unit,
) {
    Column(Modifier.fillMaxWidth().testTag("more-limitation-flags"), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Train around", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        if (!paid) {
            Text(
                "Limitation flags are part of Monthly and Sweat Buddy Lifetime. Free keeps the generated week, guided session, and logging.",
                color = SweatColors.secondaryText,
                fontSize = 13.sp,
            )
        }
        LimitationFlagsEditor(
            selection = stored,
            locked = !paid,
            onToggle = { flag -> onChange(LimitationFlag.toggling(flag, stored)) },
            onLockedTap = onLockedTap,
        )
    }
}

@Composable
fun LimitationFlagChips(flags: Set<LimitationFlag>) {
    if (flags.isEmpty()) return
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.testTag("today-limitation-flags")) {
        LimitationFlag.bodyAreas.filter { it in flags }.forEach { flag ->
            Text(
                flag.label,
                color = Color.White,
                fontWeight = FontWeight.SemiBold,
                fontSize = 12.sp,
                modifier = Modifier
                    .background(SweatColors.accent, RoundedCornerShape(999.dp))
                    .padding(horizontal = 10.dp, vertical = 5.dp)
                    .testTag("today-flag-${flag.key}"),
            )
        }
    }
}
