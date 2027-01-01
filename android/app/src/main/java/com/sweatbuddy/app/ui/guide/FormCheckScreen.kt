package com.sweatbuddy.app.ui.guide

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.FormCheckRules
import com.sweatbuddy.app.domain.GuideOptionResolver
import com.sweatbuddy.app.domain.MovementGuideFault
import com.sweatbuddy.app.domain.MovementGuideOption
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.ResolvedGuideOption
import com.sweatbuddy.app.ui.components.GhostButton
import com.sweatbuddy.app.ui.theme.BarlowCondensedFamily
import com.sweatbuddy.app.ui.theme.SweatColors

/** Form Check from Today or the guided session. Not a tab. */
@Composable
internal fun FormCheckDialog(
    context: GuideContext,
    initialMovementKey: String?,
    sessionMovementKeys: List<String>,
    onDismiss: () -> Unit,
) {
    GuideDialog(onDismiss) {
        GuideTopBar("Form check", onDone = onDismiss)
        FormCheckContent(context, initialMovementKey, sessionMovementKeys)
    }
}

@Composable
internal fun FormCheckContent(
    context: GuideContext,
    initialMovementKey: String?,
    sessionMovementKeys: List<String>,
) {
    val catalog = rememberMovementGuideCatalog()
    val catalogKeys = remember(context.movements) { context.movements.values.sortedBy { it.name }.map { it.key } }
    var selectedKey by rememberSaveable {
        mutableStateOf(
            FormCheckRules.initialMovementKey(initialMovementKey, sessionMovementKeys, catalogKeys).orEmpty(),
        )
    }
    var cueIndex by rememberSaveable { mutableIntStateOf(0) }
    val guide = catalog.guide(selectedKey)
    val name = context.movements[selectedKey]?.name ?: "Pick a movement"
    var menuOpen by remember { mutableStateOf(false) }

    Column(
        Modifier
            .fillMaxWidth()
            .verticalScroll(rememberScrollState())
            .padding(20.dp)
            .testTag("form-check"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Text(
            "FORM CHECK",
            color = SweatColors.primaryText,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.ExtraBold,
            fontSize = 30.sp,
        )
        Text(
            "One cue at a time. Options are checked against ${context.gymName ?: "the active gym"} and never change today’s slot.",
            color = SweatColors.secondaryText,
            fontSize = 14.sp,
        )
        Text("MOVEMENT", color = SweatColors.mutedText, fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
        if (sessionMovementKeys.isNotEmpty()) {
            Row(Modifier.horizontalScroll(rememberScrollState()), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                sessionMovementKeys.forEach { key ->
                    val movement = context.movements[key] ?: return@forEach
                    val selected = key == selectedKey
                    Text(
                        movement.name,
                        color = if (selected) Color.White else SweatColors.primaryText,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 13.sp,
                        modifier = Modifier
                            .background(if (selected) SweatColors.accent else Color.Transparent, RoundedCornerShape(50))
                            .border(1.dp, if (selected) Color.Transparent else SweatColors.controlBorder, RoundedCornerShape(50))
                            .clickable {
                                selectedKey = key
                                cueIndex = 0
                            }
                            .padding(horizontal = 12.dp, vertical = 8.dp)
                            .testTag("form-check-chip-$key"),
                    )
                }
            }
        }
        Column {
            Text(
                "$name ▾",
                color = SweatColors.primaryText,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .fillMaxWidth()
                    .border(1.dp, SweatColors.controlBorder, RoundedCornerShape(12.dp))
                    .clickable { menuOpen = true }
                    .padding(horizontal = 14.dp, vertical = 12.dp)
                    .testTag("form-check-movement"),
            )
            DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                MovementPattern.entries.forEach { pattern ->
                    val rows = context.movements.values.filter { it.pattern == pattern.key }.sortedBy { it.name.lowercase() }
                    rows.forEach { movement ->
                        DropdownMenuItem(
                            text = { Text(movement.name) },
                            onClick = {
                                selectedKey = movement.key
                                cueIndex = 0
                                menuOpen = false
                            },
                        )
                    }
                }
            }
        }
        val cue = guide?.let { FormCheckRules.cue(cueIndex, it.cues) }
        if (guide == null || cue == null) {
            Text("No guide yet", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            Text("This movement has no guide entry.", color = SweatColors.secondaryText)
        } else {
            Column(
                Modifier
                    .fillMaxWidth()
                    .background(SweatColors.accent, RoundedCornerShape(16.dp))
                    .padding(18.dp)
                    .testTag("form-check-cue"),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    "CUE ${FormCheckRules.cueLabel(cueIndex, guide.cues.size).uppercase()}",
                    color = Color.White.copy(alpha = 0.9f),
                    fontFamily = BarlowCondensedFamily,
                    fontWeight = FontWeight.ExtraBold,
                    fontSize = 16.sp,
                )
                Text(
                    cue.uppercase(),
                    color = Color.White,
                    fontFamily = BarlowCondensedFamily,
                    fontWeight = FontWeight.ExtraBold,
                    fontSize = 28.sp,
                )
            }
            GhostButton("Another cue", "form-check-another-cue") {
                cueIndex = FormCheckRules.nextCueIndex(cueIndex, guide.cues.size)
            }
            Faults(guide.faults)
            Options("Easier", guide.easier, context)
            Options("Harder", guide.harder, context)
        }
    }
}

@Composable
private fun Faults(faults: List<MovementGuideFault>) {
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            if (faults.size == 1) "COMMON FAULT" else "COMMON FAULTS",
            color = SweatColors.primaryText,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.Bold,
            fontSize = 20.sp,
        )
        faults.forEach { fault ->
            Column(
                Modifier
                    .fillMaxWidth()
                    .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(16.dp))
                    .background(SweatColors.cardFill, RoundedCornerShape(16.dp))
                    .padding(14.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Text(fault.fault, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                Text("Fix: ${fault.fix}", color = SweatColors.secondaryText, fontSize = 14.sp)
            }
        }
    }
}

@Composable
private fun Options(title: String, options: List<MovementGuideOption>, context: GuideContext) {
    val resolved = GuideOptionResolver.resolve(options, context.movements, context.inventory)
    if (resolved.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text(
            title.uppercase(),
            color = SweatColors.primaryText,
            fontFamily = BarlowCondensedFamily,
            fontWeight = FontWeight.Bold,
            fontSize = 20.sp,
        )
        resolved.forEach { OptionRow(it) }
    }
}

@Composable
private fun OptionRow(option: ResolvedGuideOption) {
    Row(
        Modifier
            .fillMaxWidth()
            .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(10.dp))
            .background(SweatColors.cardFill, RoundedCornerShape(10.dp))
            .padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(if (option.isAvailable) "✓" else "–", color = if (option.isAvailable) SweatColors.success else SweatColors.mutedText, fontWeight = FontWeight.Bold)
        Column {
            Text(option.title, color = SweatColors.primaryText, fontSize = 14.sp, fontWeight = FontWeight.Medium)
            Text(
                option.availabilityLabel(),
                color = if (option.isAvailable) SweatColors.success else SweatColors.mutedText,
                fontSize = 12.sp,
            )
        }
    }
}
