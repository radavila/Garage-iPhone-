package com.sweatbuddy.app.ui.week

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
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
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.domain.TrainingMethodology
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.theme.SweatColors

@Composable
internal fun WeekScreen(
    state: AppUiState,
    onGenerate: () -> Unit,
    onMethodology: (String, TrainingMethodology?) -> Unit,
) {
    val letters = listOf("M", "T", "W", "T", "F", "S", "S")
    val todayIndex = Dates.dayIndexMonday()
    var weekWorkoutId by remember { mutableStateOf<String?>(null) }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-week"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Row(Modifier.fillMaxWidth()) {
            letters.forEachIndexed { index, letter ->
                Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(letter, color = if (index == todayIndex) SweatColors.steelBright else SweatColors.mutedText, fontWeight = if (index == todayIndex) FontWeight.Bold else FontWeight.Medium)
                    Box(Modifier.padding(top = 6.dp).height(2.dp).fillMaxWidth(0.5f).background(if (index == todayIndex) SweatColors.steelAccent else Color.Transparent))
                }
            }
        }
        Text("WEEK", color = SweatColors.primaryText, style = com.sweatbuddy.app.ui.theme.SweatType.display)
        Text("This week", color = SweatColors.secondaryText)
        PrimaryButton("Generate week", "generate-week", onGenerate)
        state.generateResult?.let {
            Text("Updated ${it.refreshed + it.inserted} day(s) for ${it.methodologyLabel}${it.gymName?.let { name -> " · $name" } ?: ""}. Kept ${it.keptCompleted} completed.", color = SweatColors.secondaryText, fontSize = 12.sp)
        }
        state.week.forEach { day ->
            Row(
                Modifier
                    .fillMaxWidth()
                    .padding(vertical = 12.dp)
                    .clickable {
                        val workout = day.workout
                        if (workout?.workout?.canEditScale == true) weekWorkoutId = workout.workout.id
                    },
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(Modifier.width(3.dp).height(28.dp).background(if (day.isToday) SweatColors.steelAccent else Color.Transparent))
                Spacer(Modifier.width(10.dp))
                Text(day.label, color = if (day.isToday) SweatColors.steelBright else SweatColors.steel, fontWeight = FontWeight.SemiBold, modifier = Modifier.width(40.dp))
                val workout = day.workout
                if (workout == null) {
                    Text("—", color = SweatColors.mutedText)
                } else {
                    Text(workout.workout.title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
                    if (!workout.workout.isRestDay && workout.patternSummary.isNotBlank()) {
                        Text(" · ${workout.patternSummary}", color = SweatColors.secondaryText)
                    }
                    if (workout.workout.isCompleted) {
                        Icon(Icons.Filled.CheckCircle, contentDescription = "completed", tint = SweatColors.success, modifier = Modifier.padding(start = 6.dp))
                    }
                }
            }
        }
    }
    weekWorkoutId?.let { id ->
        AlertDialog(
            onDismissRequest = { weekWorkoutId = null },
            title = { Text("This workout") },
            text = {
                Column {
                    Text("Use Settings default", modifier = Modifier.clickable {
                        onMethodology(id, null)
                        weekWorkoutId = null
                    }.padding(vertical = 8.dp))
                    TrainingMethodology.entries.forEach { option ->
                        Text(option.label, modifier = Modifier.clickable {
                            onMethodology(id, option)
                            weekWorkoutId = null
                        }.padding(vertical = 8.dp))
                    }
                }
            },
            confirmButton = { TextButton(onClick = { weekWorkoutId = null }) { Text("Cancel") } },
        )
    }
}
