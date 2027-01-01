package com.sweatbuddy.app.ui.guide

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.GlossaryTerm
import com.sweatbuddy.app.ui.theme.SweatColors

/** More → Terms: the shared glossary. */
@Composable
internal fun GlossaryDialog(onDismiss: () -> Unit) {
    val catalog = rememberMovementGuideCatalog()
    GuideDialog(onDismiss) {
        GuideTopBar("Terms", onDone = onDismiss)
        Column(
            Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp).testTag("glossary"),
        ) {
            catalog.glossary.forEach { term ->
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(term.term, color = SweatColors.primaryText, fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                    Text(term.definition, color = SweatColors.secondaryText, fontSize = 14.sp)
                }
                HorizontalDivider(color = SweatColors.divider)
            }
            Spacer(Modifier.height(24.dp))
        }
    }
}

/** One glossary term explained in place. */
@Composable
internal fun GlossaryTermDialog(term: GlossaryTerm, onDismiss: () -> Unit) {
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(term.term) },
        text = { Text(term.definition) },
        confirmButton = { TextButton(onClick = onDismiss) { Text("OK") } },
    )
}
