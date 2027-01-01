package com.sweatbuddy.app.ui.today

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import com.sweatbuddy.app.domain.AdaptedSlot
import com.sweatbuddy.app.domain.SeedCatalog
import com.sweatbuddy.app.domain.SessionOverlay
import com.sweatbuddy.app.ui.theme.SweatColors

/** What the taken-equipment dialog edits: one slot's gear or the whole gym. */
internal sealed interface TakenEquipmentTarget {
    data class Slot(val slot: AdaptedSlot) : TakenEquipmentTarget
    data object BusyGym : TakenEquipmentTarget
}

/** Session-only “Equipment taken” (one slot) and “Busy gym” (whole gym) toggles. Never edits the gym. */
@Composable
internal fun TakenEquipmentDialog(
    target: TakenEquipmentTarget,
    listedKeys: List<String>,
    gymName: String,
    gymKeys: Set<String>,
    currentlyTaken: List<String>,
    onApply: (listedKeys: List<String>, taken: Set<String>) -> Unit,
    onDismiss: () -> Unit,
) {
    var taken by remember(target) { mutableStateOf(currentlyTaken.toSet()) }
    val title = when (target) {
        is TakenEquipmentTarget.Slot -> "Equipment taken"
        TakenEquipmentTarget.BusyGym -> "Busy gym"
    }
    val explanation = when (target) {
        is TakenEquipmentTarget.Slot -> if (listedKeys.isEmpty()) {
            "${target.slot.renderedMovementName} needs only floor space, so there is nothing to mark taken. Use Busy gym for the full list."
        } else {
            "${target.slot.renderedMovementName} uses this gear. Mark what’s taken and the slot swaps within the ${target.slot.pattern} pattern."
        }
        TakenEquipmentTarget.BusyGym ->
            "Mark what’s taken right now. Every slot re-adapts within its pattern using only what’s free here, and no slot is dropped."
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column(
                Modifier.heightIn(max = 460.dp).verticalScroll(rememberScrollState()).testTag("taken-equipment-dialog"),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(explanation, color = SweatColors.secondaryText, fontSize = 13.sp)
                if (target == TakenEquipmentTarget.BusyGym) {
                    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        SessionOverlay.Preset.entries.forEach { preset ->
                            Box(
                                Modifier
                                    .weight(1f)
                                    .background(SweatColors.charcoalMid, RoundedCornerShape(10.dp))
                                    .border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp))
                                    .clickable { taken = SessionOverlay.keys(preset, gymKeys).toSet() }
                                    .padding(vertical = 8.dp)
                                    .testTag("busy-preset-${preset.name.lowercase()}"),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(preset.label, color = SweatColors.steelBright, fontSize = 12.sp, fontWeight = FontWeight.SemiBold)
                            }
                        }
                    }
                    Text(
                        "Quiet corner keeps only floor space, dumbbells, kettlebells, bands, and mats. Cardio taken marks the rower, bike, and ski erg. Reset frees everything.",
                        color = SweatColors.mutedText,
                        fontSize = 12.sp,
                    )
                }
                listedKeys.forEach { key ->
                    Row(
                        Modifier.fillMaxWidth().testTag("taken-row-$key"),
                        horizontalArrangement = Arrangement.SpaceBetween,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(equipmentName(key), color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                        Switch(
                            checked = key in taken,
                            onCheckedChange = { isTaken -> taken = if (isTaken) taken + key else taken - key },
                            colors = SwitchDefaults.colors(checkedTrackColor = SweatColors.steelAccent),
                            modifier = Modifier.testTag("taken-switch-$key"),
                        )
                    }
                }
                Text("Today’s session only. $gymName’s equipment list does not change.", color = SweatColors.secondaryText, fontSize = 12.sp)
            }
        },
        confirmButton = {
            TextButton(
                onClick = { onApply(listedKeys, taken) },
                enabled = listedKeys.isNotEmpty(),
                modifier = Modifier.testTag("taken-apply"),
            ) { Text("Apply") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

/** Today entry point for the Busy gym dialog, with a count of what is taken this session. */
@Composable
internal fun BusyGymButton(takenCount: Int, swappedCount: Int, onClick: () -> Unit) {
    val summary = if (takenCount == 0) {
        "Something taken? Swap for this session only."
    } else {
        "$takenCount taken · ${if (swappedCount == 1) "1 slot swapped" else "$swappedCount slots swapped"}"
    }
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.charcoalMid, RoundedCornerShape(12.dp))
            .border(1.dp, SweatColors.divider, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(12.dp)
            .testTag("busy-gym"),
    ) {
        Text("Busy gym", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
        Text(summary, color = SweatColors.secondaryText, fontSize = 12.sp)
    }
}

private val catalogNames: Map<String, String> = SeedCatalog.equipment.associate { it.key to it.name }
private val catalogOrder: Map<String, Int> = SeedCatalog.equipment.withIndex().associate { it.value.key to it.index }

internal fun equipmentName(key: String): String =
    catalogNames[key] ?: SessionOverlay.shortName(key).replaceFirstChar { it.uppercase() }

/** Busy gym list in catalog order. */
internal fun busyGymKeys(gymKeys: Set<String>): List<String> =
    SessionOverlay.takeableKeys(gymKeys).sortedWith(compareBy({ catalogOrder[it] ?: Int.MAX_VALUE }, { it }))
