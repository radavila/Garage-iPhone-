package com.sweatbuddy.app.ui.log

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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material3.Icon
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.Dates
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.AppViewModel
import com.sweatbuddy.app.ui.components.Field
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.components.Wordmark
import com.sweatbuddy.app.ui.theme.SweatColors
import kotlinx.coroutines.delay

@Composable
internal fun LogScreen(viewModel: AppViewModel, state: AppUiState) {
    val workout = state.logWorkout ?: return
    var score by remember { mutableStateOf("87") }
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp).testTag("screen-log"),
        verticalArrangement = Arrangement.spacedBy(16.dp),
    ) {
        TextButton(onClick = { viewModel.closeLog() }, modifier = Modifier.testTag("log-close")) { Text("Close", color = SweatColors.steelBright) }
        Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { Wordmark() }
        Text("Log results", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        Text("${workout.workout.title} · ${Dates.weekdayShort(workout.workout.scheduledDate)}", color = SweatColors.secondaryText)
        androidx.compose.foundation.text.BasicTextField(
            value = score,
            onValueChange = { score = it.filter { ch -> ch.isDigit() }.take(4) },
            textStyle = androidx.compose.ui.text.TextStyle(color = Color.White, fontSize = 56.sp, fontWeight = FontWeight.Bold, textAlign = TextAlign.Center),
            keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Number),
            modifier = Modifier.fillMaxWidth().testTag("session-score"),
        )
        Text("Session score", color = SweatColors.secondaryText, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
        state.logDrafts.forEach { draft ->
            Column(Modifier.padding(vertical = 8.dp)) {
                Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                    Text("${draft.position}. ${draft.movementName}", color = Color.White, fontWeight = FontWeight.SemiBold)
                    Text(draft.pattern.uppercase(), color = SweatColors.mutedText, fontSize = 11.sp)
                }
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    Field(draft.loadText, "Load / time", Modifier.weight(1f)) { viewModel.updateDraft(draft.id, load = it) }
                    Field(draft.notes, "Notes", Modifier.weight(1f)) { viewModel.updateDraft(draft.id, notes = it) }
                }
            }
        }
        PrimaryButton("SAVE RESULT", "save-result") { viewModel.saveLog(score, skip = false) }
        Text(
            "Skip",
            color = SweatColors.secondaryText,
            modifier = Modifier.fillMaxWidth().clickable { viewModel.saveLog(score, skip = true) }.padding(8.dp).testTag("skip-log"),
            textAlign = TextAlign.Center,
        )
    }
}

@Composable
internal fun LoggedCard(onFinished: () -> Unit) {
    LaunchedEffect(Unit) {
        delay(1400)
        onFinished()
    }
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).clickable(onClick = onFinished).testTag("session-logged"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.background(SweatColors.charcoalMid, RoundedCornerShape(22.dp)).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Icon(Icons.Filled.CheckCircle, contentDescription = null, tint = SweatColors.steelBright, modifier = Modifier.height(72.dp).width(72.dp))
            Text("Session logged", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
        }
    }
}

@Composable
internal fun ScalingResultCard(line: String, onFinished: () -> Unit) {
    Box(
        Modifier.fillMaxSize().background(Color.Black.copy(alpha = 0.42f)).clickable(onClick = onFinished).testTag("scaling-result"),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            Modifier.background(SweatColors.charcoalMid, RoundedCornerShape(22.dp)).padding(28.dp),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Text("Scaling", color = Color.White, fontSize = 22.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(8.dp))
            Text(line, color = SweatColors.secondaryText, textAlign = TextAlign.Center)
            Spacer(Modifier.height(8.dp))
            Text("Fitness level and the next workout stay as they are.", color = SweatColors.mutedText, fontSize = 12.sp, textAlign = TextAlign.Center)
            TextButton(onClick = onFinished) { Text("Completed") }
        }
    }
}
