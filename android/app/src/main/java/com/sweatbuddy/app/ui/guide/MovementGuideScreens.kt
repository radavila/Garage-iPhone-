package com.sweatbuddy.app.ui.guide

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.GuideOptionResolver
import com.sweatbuddy.app.domain.MovementGuide
import com.sweatbuddy.app.domain.MovementGuideOption
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.ResolvedGuideOption
import com.sweatbuddy.app.ui.theme.SweatColors

/** Guide opened from the Today slot row menu. */
@Composable
internal fun MovementGuideDialog(
    movementKey: String,
    context: GuideContext,
    adaptationNote: String? = null,
    onDismiss: () -> Unit,
) {
    GuideDialog(onDismiss) {
        GuideTopBar(context.movements[movementKey]?.name ?: "Movement guide", onDone = onDismiss)
        MovementGuideContent(movementKey, context, adaptationNote)
    }
}

@Composable
internal fun GuideTopBar(title: String, onBack: (() -> Unit)? = null, onDone: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (onBack != null) {
            Text("Back", color = SweatColors.steelBright, modifier = Modifier.clickable(onClick = onBack).padding(8.dp).testTag("guide-back"))
        } else {
            Spacer(Modifier.width(56.dp))
        }
        Text(title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f), textAlign = androidx.compose.ui.text.style.TextAlign.Center)
        Text("Done", color = SweatColors.steelBright, fontWeight = FontWeight.SemiBold, modifier = Modifier.clickable(onClick = onDone).padding(8.dp).testTag("guide-done"))
    }
}

@Composable
internal fun MovementGuideContent(movementKey: String, context: GuideContext, adaptationNote: String? = null) {
    val catalog = rememberMovementGuideCatalog()
    val guide = catalog.guide(movementKey)
    val name = context.movements[movementKey]?.name ?: movementKey
    Column(
        Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp).testTag("movement-guide"),
        verticalArrangement = Arrangement.spacedBy(20.dp),
    ) {
        if (guide == null) {
            Text("No guide yet", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            Text("This movement has no guide entry.", color = SweatColors.secondaryText)
            return@Column
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            PatternArt(guide.artPattern)
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(name, color = SweatColors.primaryText, fontSize = 22.sp, fontWeight = FontWeight.Bold)
                Text(guide.artPattern.label.uppercase(), color = SweatColors.steelBright, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                context.gymName?.let { Text(it, color = SweatColors.secondaryText, fontSize = 12.sp) }
            }
        }
        if (adaptationNote != null) {
            Column(
                Modifier.fillMaxWidth().background(SweatColors.steelAccent.copy(alpha = 0.22f), RoundedCornerShape(12.dp)).padding(14.dp),
            ) {
                Text("Why it was adapted", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                Text(adaptationNote, color = SweatColors.secondaryText, fontSize = 14.sp)
            }
        }
        Text(guide.summary, color = SweatColors.primaryText)
        GuideCues(guide)
        GuideFaults(guide)
        GuideOptions("Easier", guide.easier, context)
        GuideOptions("Harder", guide.harder, context)
        Text("Options are for reference and never change today’s slot.", color = SweatColors.mutedText, fontSize = 12.sp)
        Spacer(Modifier.height(24.dp))
    }
}

@Composable
private fun GuideCues(guide: MovementGuide) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("Cues")
        guide.cues.forEachIndexed { index, cue ->
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Text("${index + 1}", color = SweatColors.steelBright, fontWeight = FontWeight.Bold, modifier = Modifier.width(18.dp))
                Text(cue, color = SweatColors.primaryText, fontSize = 14.sp)
            }
        }
    }
}

@Composable
private fun GuideFaults(guide: MovementGuide) {
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle(if (guide.faults.size == 1) "Common fault" else "Common faults")
        guide.faults.forEach { fault ->
            Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
                Text(fault.fault, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 14.sp)
                Text("Fix: ${fault.fix}", color = SweatColors.secondaryText, fontSize = 14.sp)
            }
        }
    }
}

@Composable
private fun GuideOptions(title: String, options: List<MovementGuideOption>, context: GuideContext) {
    val resolved = GuideOptionResolver.resolve(options, context.movements, context.inventory)
    if (resolved.isEmpty()) return
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        SectionTitle(title)
        resolved.forEach { OptionRow(it) }
    }
}

@Composable
private fun OptionRow(option: ResolvedGuideOption) {
    Row(
        Modifier.fillMaxWidth().background(SweatColors.charcoalMid.copy(alpha = 0.6f), RoundedCornerShape(10.dp)).padding(12.dp),
        horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text(if (option.isAvailable) "✓" else "–", color = if (option.isAvailable) SweatColors.steelBright else SweatColors.mutedText, fontWeight = FontWeight.Bold)
        Column {
            Text(option.title, color = SweatColors.primaryText, fontSize = 14.sp, fontWeight = FontWeight.Medium)
            Text(
                option.availabilityLabel(),
                color = if (option.isAvailable) SweatColors.steelBright else SweatColors.mutedText,
                fontSize = 12.sp,
            )
        }
    }
}

@Composable
private fun SectionTitle(title: String) {
    Text(title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
}

/** More → Movement guide: every catalog movement, grouped by pattern. */
@Composable
internal fun MovementGuideListDialog(context: GuideContext, onDismiss: () -> Unit) {
    var selected by remember { mutableStateOf<String?>(null) }
    GuideDialog(onDismiss) {
        val key = selected
        if (key != null) {
            GuideTopBar(context.movements[key]?.name ?: "Movement guide", onBack = { selected = null }, onDone = onDismiss)
            MovementGuideContent(key, context)
        } else {
            GuideTopBar("Movement guide", onDone = onDismiss)
            Column(
                Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp).testTag("movement-guide-list"),
                verticalArrangement = Arrangement.spacedBy(20.dp),
            ) {
                Text(
                    "Cues, common faults, and easier or harder options for every movement. Availability is checked against ${context.gymName ?: "the active gym"}.",
                    color = SweatColors.secondaryText,
                    fontSize = 13.sp,
                )
                MovementPattern.entries.forEach { pattern ->
                    val rows = context.movements.values.filter { it.pattern == pattern.key }
                    if (rows.isNotEmpty()) {
                        Column {
                            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                                PatternArt(pattern, size = 32.dp)
                                Text(pattern.label.replaceFirstChar { it.uppercase() }, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                            }
                            rows.forEach { movement ->
                                Text(
                                    movement.name,
                                    color = SweatColors.primaryText,
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .clickable { selected = movement.key }
                                        .padding(vertical = 12.dp)
                                        .testTag("guide-${movement.key}"),
                                )
                                HorizontalDivider(color = SweatColors.divider)
                            }
                        }
                    }
                }
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}
