package com.sweatbuddy.app.ui.today

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.MoreVert
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.AdaptationExplanation
import com.sweatbuddy.app.domain.AdaptationReason
import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.ui.guide.GlossaryTermDialog
import com.sweatbuddy.app.ui.guide.GuideContext
import com.sweatbuddy.app.ui.guide.MovementGuideDialog
import com.sweatbuddy.app.ui.guide.rememberMovementGuideCatalog
import com.sweatbuddy.app.ui.theme.SweatColors

/** One adapted slot on Today with a trailing actions menu. A null [onEquipmentTaken] hides that item. */
@Composable
internal fun TodaySlotRow(slot: AdaptedSlot, guideContext: GuideContext, onEquipmentTaken: (() -> Unit)? = null) {
    var menuOpen by remember { mutableStateOf(false) }
    var showGuide by remember { mutableStateOf(false) }
    var showAdaptedReason by remember { mutableStateOf(false) }
    var termKey by remember { mutableStateOf<String?>(null) }
    val adaptationNote = remember(slot, guideContext) {
        AdaptationExplanation.note(slot, guideContext.movements, guideContext.inventory)
    }

    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), horizontalArrangement = Arrangement.SpaceBetween) {
        Column(Modifier.weight(1f)) {
            Text("${slot.position}. ${slot.renderedMovementName}", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
            if (slot.wasAdapted) {
                Text(
                    "${slot.adaptedLabel} ⓘ",
                    color = SweatColors.steelBright,
                    fontSize = 12.sp,
                    modifier = Modifier.clickable { showAdaptedReason = true }.testTag("adapted-${slot.position}"),
                )
            } else {
                Text(slot.pattern, color = SweatColors.mutedText, fontSize = 12.sp)
            }
        }
        Text(slot.prescription, color = SweatColors.primaryText, textAlign = TextAlign.End, modifier = Modifier.width(120.dp))
        Box {
            IconButton(onClick = { menuOpen = true }, modifier = Modifier.testTag("slot-actions-${slot.position}")) {
                Icon(Icons.Outlined.MoreVert, contentDescription = "Actions for ${slot.renderedMovementName}", tint = SweatColors.steelBright)
            }
            DropdownMenu(expanded = menuOpen, onDismissRequest = { menuOpen = false }) {
                DropdownMenuItem(
                    text = { Text("Guide") },
                    onClick = {
                        menuOpen = false
                        showGuide = true
                    },
                    modifier = Modifier.testTag("slot-guide-${slot.position}"),
                )
                if (slot.prescription.contains("RPE", ignoreCase = true)) {
                    DropdownMenuItem(
                        text = { Text("What is RPE?") },
                        onClick = {
                            menuOpen = false
                            termKey = "rpe"
                        },
                    )
                }
                if (onEquipmentTaken != null) {
                    DropdownMenuItem(
                        text = { Text("Equipment taken") },
                        onClick = {
                            menuOpen = false
                            onEquipmentTaken()
                        },
                        modifier = Modifier.testTag("slot-equipment-taken-${slot.position}"),
                    )
                }
            }
        }
    }

    if (showGuide) {
        MovementGuideDialog(slot.renderedMovementKey, guideContext, adaptationNote) { showGuide = false }
    }
    if (showAdaptedReason) {
        AlertDialog(
            onDismissRequest = { showAdaptedReason = false },
            title = { Text(if (slot.reason == AdaptationReason.TAKEN_THIS_SESSION) "Swapped" else "Adapted") },
            text = { Text(adaptationNote ?: slot.adaptedLabel.orEmpty()) },
            confirmButton = {
                TextButton(onClick = {
                    showAdaptedReason = false
                    showGuide = true
                }) { Text("Open guide") }
            },
            dismissButton = { TextButton(onClick = { showAdaptedReason = false }) { Text("OK") } },
        )
    }
    termKey?.let { key ->
        rememberMovementGuideCatalog().term(key)?.let { term ->
            GlossaryTermDialog(term) { termKey = null }
        }
    }
}
