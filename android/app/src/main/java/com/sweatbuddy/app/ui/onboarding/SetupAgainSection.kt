package com.sweatbuddy.app.ui.onboarding

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.data.UserSettingsEntity
import com.sweatbuddy.app.domain.sessionLengthLabel
import com.sweatbuddy.app.ui.components.PrimaryButton
import com.sweatbuddy.app.ui.theme.SweatColors

/** More → Run setup again. Reopens onboarding without deleting gyms, results, or completed days. */
@Composable
internal fun SetupAgainSection(settings: UserSettingsEntity, onRunSetupAgain: () -> Unit) {
    val days = if (settings.trainingDaysPerWeek > 0) "${settings.trainingDaysPerWeek} days a week" else "the methodology’s built-in week"
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.charcoalMid.copy(alpha = 0.55f), RoundedCornerShape(14.dp))
            .border(1.dp, SweatColors.divider, RoundedCornerShape(14.dp))
            .padding(16.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Text("Setup", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text(
            "Answer the setup questions again to change your goal, level, gym, training days, and what to train around. Gyms, results, and completed days stay.",
            color = SweatColors.secondaryText,
            fontSize = 13.sp,
        )
        Text(
            "Now: ${settings.methodology.label}, ${settings.fitnessLevel.label}, $days, ${settings.defaultTimeBiasValue.sessionLengthLabel.lowercase()}.",
            color = SweatColors.steelBright,
            fontSize = 12.sp,
        )
        PrimaryButton("Run setup again", "run-setup-again", onRunSetupAgain)
    }
}
