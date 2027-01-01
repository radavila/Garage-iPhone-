package com.sweatbuddy.app.ui.more

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.ui.AppUiState
import com.sweatbuddy.app.ui.guide.GlossaryDialog
import com.sweatbuddy.app.ui.guide.GuideContext
import com.sweatbuddy.app.ui.guide.MovementGuideListDialog
import com.sweatbuddy.app.ui.theme.SweatColors

/** More → Movement guide and Terms entry points. */
@Composable
internal fun LearnSection(state: AppUiState) {
    var showGuide by remember { mutableStateOf(false) }
    var showTerms by remember { mutableStateOf(false) }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("Learn", color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
        Text("On-device how-to for every movement, and plain-language terms. Works offline.", color = SweatColors.secondaryText, fontSize = 13.sp)
        LearnRow("Movement guide", "Cues, faults, easier and harder options", "open-movement-guide") { showGuide = true }
        LearnRow("Terms", "Score, RPE, 5×5, time domain, and more", "open-terms") { showTerms = true }
    }
    if (showGuide) {
        MovementGuideListDialog(GuideContext.from(state.today)) { showGuide = false }
    }
    if (showTerms) {
        GlossaryDialog { showTerms = false }
    }
}

@Composable
private fun LearnRow(title: String, detail: String, tag: String, onClick: () -> Unit) {
    Column(
        Modifier
            .fillMaxWidth()
            .background(SweatColors.charcoalMid.copy(alpha = 0.55f), RoundedCornerShape(12.dp))
            .border(1.dp, SweatColors.divider, RoundedCornerShape(12.dp))
            .clickable(onClick = onClick)
            .padding(14.dp)
            .testTag(tag),
    ) {
        Text(title, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold)
        Text(detail, color = SweatColors.secondaryText, fontSize = 12.sp)
    }
}
