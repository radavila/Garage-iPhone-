package com.sweatbuddy.app.ui.log

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.SwipeToDismissBox
import androidx.compose.material3.SwipeToDismissBoxValue
import androidx.compose.material3.Text
import androidx.compose.material3.rememberSwipeToDismissBoxState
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
import androidx.compose.ui.semantics.CustomAccessibilityAction
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.customActions
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.EffortScale
import com.sweatbuddy.app.domain.GymInventoryProfile
import com.sweatbuddy.app.domain.PlateInventory
import com.sweatbuddy.app.domain.PlateMath
import com.sweatbuddy.app.domain.SetEntry
import com.sweatbuddy.app.domain.SetKind
import com.sweatbuddy.app.domain.SetNumberFormat
import com.sweatbuddy.app.ui.theme.SweatColors

/** One set: load stepper and reps (or time / distance), optional effort chip, and a done check. Swipe left to delete. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun SetRow(
    index: Int,
    entry: SetEntry,
    effortScale: EffortScale,
    onChange: (SetEntry) -> Unit,
    onDelete: () -> Unit,
    /** Active gym inventory for barbell slots; shows plates per side under the load. */
    plateProfile: GymInventoryProfile? = null,
    /** Replaces the plain done toggle (the guided screen starts rest when a set is marked done). */
    onToggleDone: (() -> Unit)? = null,
) {
    val dismissState = rememberSwipeToDismissBoxState()
    LaunchedEffect(dismissState.currentValue) {
        if (dismissState.currentValue == SwipeToDismissBoxValue.EndToStart) onDelete()
    }
    SwipeToDismissBox(
        state = dismissState,
        enableDismissFromStartToEnd = false,
        backgroundContent = {
            Box(
                Modifier.fillMaxSize().background(Color(0xFFB3261E), RoundedCornerShape(10.dp)).padding(end = 16.dp),
                contentAlignment = Alignment.CenterEnd,
            ) {
                Icon(Icons.Outlined.Delete, contentDescription = null, tint = SweatColors.primaryText)
            }
        },
        modifier = Modifier.semantics {
            customActions = listOf(CustomAccessibilityAction("Delete set") { onDelete(); true })
        },
    ) {
        Column(Modifier.fillMaxWidth().background(SweatColors.charcoal)) {
            Row(
                Modifier.fillMaxWidth().padding(vertical = 3.dp).testTag("set-row-$index"),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Text("$index", color = SweatColors.mutedText, fontSize = 12.sp, modifier = Modifier.width(16.dp))
                when (entry.kind) {
                    SetKind.REPS -> {
                        LoadStepper(entry, onChange)
                        NumberField(
                            initial = entry.reps?.toString() ?: "",
                            key = entry.id + "reps",
                            placeholder = "reps",
                            width = 52.dp,
                            keyboard = KeyboardType.Number,
                            description = "Set $index reps",
                        ) { onChange(entry.copy(reps = it.toIntOrNull()?.takeIf { reps -> reps > 0 })) }
                    }
                    SetKind.TIME -> {
                        NumberField(
                            initial = entry.durationSeconds?.let { SetNumberFormat.clock(it) } ?: "",
                            key = entry.id + "time",
                            placeholder = "m:ss",
                            width = 84.dp,
                            keyboard = KeyboardType.Text,
                            description = "Set $index time",
                        ) { onChange(entry.copy(durationSeconds = parseDuration(it))) }
                        Spacer(Modifier.weight(1f))
                    }
                    SetKind.DISTANCE -> {
                        NumberField(
                            initial = entry.distanceMeters?.let { SetNumberFormat.number(it) } ?: "",
                            key = entry.id + "distance",
                            placeholder = "m",
                            width = 72.dp,
                            keyboard = KeyboardType.Decimal,
                            description = "Set $index distance in meters",
                        ) { onChange(entry.copy(distanceMeters = it.toDoubleOrNull()?.takeIf { m -> m > 0 })) }
                        NumberField(
                            initial = entry.durationSeconds?.let { SetNumberFormat.clock(it) } ?: "",
                            key = entry.id + "time",
                            placeholder = "time",
                            width = 72.dp,
                            keyboard = KeyboardType.Text,
                            description = "Set $index time",
                        ) { onChange(entry.copy(durationSeconds = parseDuration(it))) }
                        Spacer(Modifier.weight(1f))
                    }
                }
                if (effortScale != EffortScale.OFF) EffortChip(entry, effortScale, index, onChange)
                IconButton(
                    onClick = { onToggleDone?.invoke() ?: onChange(entry.copy(isCompleted = !entry.isCompleted)) },
                    modifier = Modifier.size(36.dp).testTag("set-done-$index"),
                ) {
                    Icon(
                        if (entry.isCompleted) Icons.Filled.CheckCircle else Icons.Outlined.Circle,
                        contentDescription = if (entry.isCompleted) "Set $index done" else "Mark set $index done",
                        tint = if (entry.isCompleted) SweatColors.success else SweatColors.mutedText,
                    )
                }
            }
            val load = entry.loadValue
            val inventory = if (entry.kind == SetKind.REPS && plateProfile != null) PlateInventory.from(plateProfile, entry.weightUnit) else null
            if (inventory != null && load != null) {
                PlateMathHint(load, inventory, Modifier.padding(start = 22.dp, bottom = 2.dp)) { total ->
                    onChange(entry.copy(loadValue = total))
                }
            }
        }
    }
}

/** Plates per side for a barbell load, or the closest loads this gym can build with one tap to use one. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun PlateMathHint(load: Double, inventory: PlateInventory, modifier: Modifier = Modifier, onUseLoad: (Double) -> Unit) {
    val result = remember(load, inventory) { PlateMath.solve(load, inventory) }
    val exact = result.exact
    FlowRow(modifier.testTag("plate-math"), horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.Center) {
        if (exact != null) {
            Text(PlateMath.text(exact, inventory.unit), color = SweatColors.secondaryText, fontSize = 12.sp)
        } else {
            Text("Closest here:", color = SweatColors.secondaryText, fontSize = 12.sp)
            listOfNotNull(result.below, result.above).forEach { option ->
                val label = "${SetNumberFormat.number(option.total)} ${inventory.unit.raw}"
                Text(
                    label,
                    color = SweatColors.steelBright,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clickable { onUseLoad(option.total) }
                        .semantics { contentDescription = "Use $label. ${PlateMath.text(option, inventory.unit)}" },
                )
            }
        }
    }
}

@Composable
private fun LoadStepper(entry: SetEntry, onChange: (SetEntry) -> Unit) {
    var text by remember(entry.id) { mutableStateOf(entry.loadValue?.let { SetNumberFormat.number(it) } ?: "") }
    LaunchedEffect(entry.loadValue) {
        if (text.toDoubleOrNull() != entry.loadValue) text = entry.loadValue?.let { SetNumberFormat.number(it) } ?: ""
    }
    fun step(delta: Double) {
        val next = maxOf(0.0, (entry.loadValue ?: 0.0) + delta).takeIf { it > 0 }
        text = next?.let { SetNumberFormat.number(it) } ?: ""
        onChange(entry.copy(loadValue = next))
    }
    Row(verticalAlignment = Alignment.CenterVertically) {
        Text(
            "−",
            color = SweatColors.steelBright,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.clickable { step(-entry.weightUnit.step) }.padding(horizontal = 6.dp, vertical = 6.dp)
                .semantics { contentDescription = "Decrease load" },
        )
        BoxedField(
            value = text,
            placeholder = entry.loadUnit,
            width = 58.dp,
            keyboard = KeyboardType.Decimal,
            description = "Load in ${entry.loadUnit}",
        ) {
            text = it
            onChange(entry.copy(loadValue = it.toDoubleOrNull()?.takeIf { value -> value > 0 }))
        }
        Text(
            "+",
            color = SweatColors.steelBright,
            fontWeight = FontWeight.Bold,
            modifier = Modifier.clickable { step(entry.weightUnit.step) }.padding(horizontal = 6.dp, vertical = 6.dp)
                .semantics { contentDescription = "Increase load" },
        )
    }
}

@Composable
private fun EffortChip(entry: SetEntry, scale: EffortScale, index: Int, onChange: (SetEntry) -> Unit) {
    var open by remember { mutableStateOf(false) }
    Box {
        Text(
            entry.rpe?.let { scale.labelForRpe(it) } ?: if (scale == EffortScale.RIR) "RIR" else "RPE",
            color = if (entry.rpe == null) SweatColors.mutedText else SweatColors.steelBright,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            textAlign = TextAlign.Center,
            maxLines = 1,
            modifier = Modifier
                .width(56.dp)
                .border(1.dp, SweatColors.divider, RoundedCornerShape(50))
                .clickable { open = true }
                .padding(vertical = 5.dp)
                .semantics { contentDescription = "Set $index effort" },
        )
        DropdownMenu(expanded = open, onDismissRequest = { open = false }) {
            scale.options.forEach { option ->
                DropdownMenuItem(text = { Text(option.label) }, onClick = {
                    onChange(entry.copy(rpe = option.rpe))
                    open = false
                })
            }
            if (entry.rpe != null) {
                DropdownMenuItem(text = { Text("Clear") }, onClick = {
                    onChange(entry.copy(rpe = null))
                    open = false
                })
            }
        }
    }
}

@Composable
private fun NumberField(
    initial: String,
    key: String,
    placeholder: String,
    width: Dp,
    keyboard: KeyboardType,
    description: String,
    onCommit: (String) -> Unit,
) {
    var text by remember(key) { mutableStateOf(initial) }
    BoxedField(text, placeholder, width, keyboard, description) {
        text = it
        onCommit(it.trim())
    }
}

@Composable
private fun BoxedField(
    value: String,
    placeholder: String,
    width: Dp,
    keyboard: KeyboardType,
    description: String,
    onChange: (String) -> Unit,
) {
    BasicTextField(
        value = value,
        onValueChange = onChange,
        singleLine = true,
        textStyle = TextStyle(color = SweatColors.primaryText, fontSize = 14.sp, textAlign = TextAlign.Center),
        keyboardOptions = KeyboardOptions(keyboardType = keyboard),
        modifier = Modifier
            .width(width)
            .border(1.dp, SweatColors.divider, RoundedCornerShape(10.dp))
            .background(SweatColors.charcoalMid, RoundedCornerShape(10.dp))
            .padding(vertical = 8.dp, horizontal = 4.dp)
            .semantics { contentDescription = description },
        decorationBox = { inner ->
            Box(contentAlignment = Alignment.Center) {
                if (value.isEmpty()) Text(placeholder, color = SweatColors.mutedText, fontSize = 14.sp)
                inner()
            }
        },
    )
}

/** `3:42`, `1:02:03`, or plain seconds. Same rule as iPhone `SetRowView.parseDuration`. */
internal fun parseDuration(text: String): Int? {
    val trimmed = text.trim()
    if (trimmed.isEmpty()) return null
    trimmed.toIntOrNull()?.let { return it.takeIf { seconds -> seconds > 0 } }
    val parts = trimmed.split(":").map { it.toIntOrNull() }
    if (parts.size !in 2..3 || parts.any { it == null }) return null
    val seconds = parts.filterNotNull().fold(0) { total, part -> total * 60 + part }
    return seconds.takeIf { it > 0 }
}
