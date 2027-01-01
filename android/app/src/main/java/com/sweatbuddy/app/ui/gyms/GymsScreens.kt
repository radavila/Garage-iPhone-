package com.sweatbuddy.app.ui.gyms

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.data.GymEquipmentEntity
import com.sweatbuddy.app.domain.EquipmentAttributeDefaults
import com.sweatbuddy.app.domain.EquipmentAttributeKind
import com.sweatbuddy.app.domain.EquipmentAttributeUnit
import com.sweatbuddy.app.domain.GymTemplateKey
import com.sweatbuddy.app.domain.PlateInventory
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.AppViewModel
import com.sweatbuddy.app.ui.components.Field
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun GymsScreen(
    state: AppUiState,
    onOpen: (String) -> Unit,
    onCreate: () -> Unit,
    addLocked: Boolean = false,
) {
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-gyms"),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.Bottom) {
            Wordmark(32)
            Spacer(Modifier.width(12.dp))
            Text("Gyms", color = SweatColors.primaryText, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        }
        state.gyms.forEach { gym ->
            Column(Modifier.fillMaxWidth().clickable { onOpen(gym.gym.id) }.padding(vertical = 12.dp).testTag("gym-row-${gym.gym.name}")) {
                Text(gym.gym.name, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                if (gym.gym.isDefault) Text("Default", color = SweatColors.steelBright, fontSize = 12.sp, fontWeight = FontWeight.Bold)
                val active = if (gym.gym.id == state.today?.settings?.activeGymId) " · Active" else ""
                Text("${gym.gym.template?.label ?: "Custom"} · ${gym.enabledPieceCount} pieces$active", color = SweatColors.secondaryText, fontSize = 13.sp)
            }
        }
        Text(
            if (addLocked) "Create from template  ·  Paid" else "Create from template",
            color = SweatColors.steelBright,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.clickable(onClick = onCreate).padding(vertical = 8.dp).testTag("create-gym"),
        )
    }
}

@Composable
internal fun CreateGymDialog(onCreate: (String, GymTemplateKey) -> Unit, onDismiss: () -> Unit) {
    var template by remember { mutableStateOf(GymTemplateKey.FULL_GARAGE_GYM) }
    var name by remember { mutableStateOf(GymTemplateKey.FULL_GARAGE_GYM.label) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text("New gym") },
        text = {
            Column {
                GymTemplateKey.entries.forEach { option ->
                    Text(
                        option.label,
                        color = if (option == template) SweatColors.primaryText else SweatColors.secondaryText,
                        fontWeight = if (option == template) FontWeight.SemiBold else FontWeight.Normal,
                        modifier = Modifier.fillMaxWidth().clickable {
                            val previous = template.label
                            template = option
                            if (name.isBlank() || GymTemplateKey.entries.any { it.label == name } || name == previous) {
                                name = option.label
                            }
                        }.padding(vertical = 8.dp),
                    )
                }
                Field(name, "Gym name", Modifier.fillMaxWidth().padding(top = 8.dp)) { name = it }
            }
        },
        confirmButton = {
            TextButton(onClick = { onCreate(name.ifBlank { template.label }, template) }) { Text("Create gym") }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text("Cancel") } },
    )
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun GymEditScreen(viewModel: AppViewModel, state: AppUiState, gymId: String, onBack: () -> Unit) {
    LaunchedEffect(gymId) { viewModel.prepareGymEditor(gymId) }
    val gym = state.gyms.firstOrNull { it.gym.id == gymId }
    var name by remember(gym?.gym?.name) { mutableStateOf(gym?.gym?.name.orEmpty()) }
    var confirmDelete by remember { mutableStateOf(false) }
    val catalogNames = remember(state.today) { emptyMap<String, String>() }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-gym-edit"),
        verticalArrangement = Arrangement.spacedBy(12.dp),
    ) {
        TextButton(onClick = onBack) { Text("Back", color = SweatColors.steelBright) }
        if (gym == null) {
            Text("Gym not found", color = SweatColors.secondaryText)
            return
        }
        Field(name, "Gym name", Modifier.fillMaxWidth()) {
            name = it
            viewModel.renameGym(gymId, it)
        }
        Text(gym.gym.template?.label ?: "Custom inventory", color = SweatColors.secondaryText)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Text(
                if (gym.gym.isDefault) "Default gym" else "Set as default",
                color = SweatColors.steelBright,
                modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable { viewModel.setDefaultGym(gymId) }.padding(10.dp),
            )
            Text(
                "Use on Today",
                color = SweatColors.steelBright,
                modifier = Modifier.border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp)).clickable { viewModel.selectGym(gymId) }.padding(10.dp).testTag("use-on-today"),
            )
        }
        Text("Inventory", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("Toggle gear, set quantity, and list the weights or heights this gym actually has. Programming uses those values when generating and adapting sessions.", color = SweatColors.secondaryText, fontSize = 13.sp)
        val sorted = gym.equipment.sortedWith(compareByDescending<GymEquipmentEntity> { it.enabled }.thenBy { it.equipmentKey })
        val plateUnit = PlateInventory.plateUnit(gym.profile())
        sorted.forEach { row ->
            EquipmentEditor(row, plateUnit, onChange = { viewModel.updateEquipment(it) })
        }
        Text(
            "Delete gym",
            color = Color(0xFFE57373),
            modifier = Modifier.fillMaxWidth().border(1.dp, Color(0xFFE57373).copy(alpha = 0.4f), RoundedCornerShape(12.dp)).clickable { confirmDelete = true }.padding(14.dp).testTag("delete-gym"),
            textAlign = TextAlign.Center,
        )
    }
    if (confirmDelete && gym != null) {
        AlertDialog(
            onDismissRequest = { confirmDelete = false },
            title = { Text("Delete ${gym.gym.name}?") },
            confirmButton = {
                TextButton(onClick = {
                    confirmDelete = false
                    viewModel.deleteGym(gymId)
                    onBack()
                }) { Text("Delete gym") }
            },
            dismissButton = { TextButton(onClick = { confirmDelete = false }) { Text("Cancel") } },
        )
    }
    catalogNames.size
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun EquipmentEditor(row: GymEquipmentEntity, plateUnit: EquipmentAttributeUnit, onChange: (GymEquipmentEntity) -> Unit) {
    var draft by remember(row.id) { mutableStateOf("") }
    val isBarbell = row.equipmentKey == EquipmentAttributeDefaults.BARBELL_KEY
    Column(Modifier.fillMaxWidth().padding(vertical = 8.dp).testTag("equipment-${row.equipmentKey}")) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Text(row.equipmentKey, color = SweatColors.primaryText, fontWeight = FontWeight.Medium)
                val summary = row.attributeSummary()
                val defaultBar = "${EquipmentAttributeDefaults.formatValue(EquipmentAttributeDefaults.defaultBarWeight(plateUnit))} ${plateUnit.shortLabel}"
                val detail = when {
                    !row.enabled -> null
                    isBarbell && summary != null -> "Bars: $summary"
                    isBarbell -> "Bar: $defaultBar (default)"
                    else -> summary
                }
                Text(detail ?: row.equipmentKey, color = if (detail != null) SweatColors.steelBright else SweatColors.mutedText, fontSize = 12.sp)
            }
            Text("${row.quantity}", color = SweatColors.primaryText, modifier = Modifier.padding(horizontal = 8.dp))
            Switch(
                checked = row.enabled,
                onCheckedChange = { enabled ->
                    var next = row.copy(enabled = enabled, quantity = if (enabled && row.quantity == 0) 1 else row.quantity)
                    if (enabled) next = next.withDefaultsIfNeeded()
                    onChange(next)
                },
                colors = SwitchDefaults.colors(checkedTrackColor = SweatColors.steelAccent),
            )
        }
        if (row.enabled && row.attributeKind != EquipmentAttributeKind.NONE) {
            val units = EquipmentAttributeUnit.units(row.attributeKind)
            Text(EquipmentAttributeDefaults.editorTitle(row.equipmentKey), color = SweatColors.secondaryText, fontSize = 12.sp, fontWeight = FontWeight.Bold)
            Text(EquipmentAttributeDefaults.emptyHint(row.equipmentKey), color = SweatColors.mutedText, fontSize = 11.sp)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                units.forEach { unit ->
                    Text(
                        unit.shortLabel,
                        color = if (row.attributeUnit == unit.raw) SweatColors.primaryText else SweatColors.mutedText,
                        modifier = Modifier.clickable { onChange(row.copy(attributeUnit = unit.raw)) }.padding(4.dp),
                    )
                }
            }
            FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                row.attributeValues().forEach { value ->
                    val unit = EquipmentAttributeUnit.from(row.attributeUnit) ?: EquipmentAttributeUnit.LB
                    Text(
                        "${EquipmentAttributeDefaults.formatValue(value)} ${unit.shortLabel} ×",
                        color = SweatColors.primaryText,
                        modifier = Modifier
                            .background(SweatColors.steelAccent.copy(alpha = 0.35f), RoundedCornerShape(20.dp))
                            .clickable {
                                onChange(row.copy(attributeValuesJson = GymEquipmentEntity.encodeValues(row.attributeValues().filter { kotlin.math.abs(it - value) > 0.001 })))
                            }
                            .padding(horizontal = 8.dp, vertical = 4.dp),
                    )
                }
            }
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                val placeholder = when {
                    row.attributeKind == EquipmentAttributeKind.HEIGHT_SET -> "Add height"
                    isBarbell -> "Add bar"
                    else -> "Add weight"
                }
                Field(draft, placeholder, Modifier.weight(1f)) { draft = it }
                Text("Add", color = SweatColors.steelBright, modifier = Modifier.clickable {
                    val value = draft.replace(",", ".").toDoubleOrNull()
                    if (value != null && value > 0) {
                        onChange(row.copy(attributeValuesJson = GymEquipmentEntity.encodeValues(row.attributeValues() + value)))
                        draft = ""
                    }
                }.padding(8.dp))
            }
            if (row.attributeValues().isEmpty()) {
                Text("Fill typical set", color = SweatColors.steelBright, modifier = Modifier.clickable {
                    val (unit, values) = EquipmentAttributeDefaults.suggestedValues(row.equipmentKey, plateUnit)
                    onChange(row.copy(attributeUnit = unit.raw, attributeValuesJson = GymEquipmentEntity.encodeValues(values)))
                })
            }
        }
    }
}
