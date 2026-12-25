package com.sweatbuddy.app.ui.theme

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color

object SweatColors {
    val charcoal = Color(0xFF17181A)
    val charcoalMid = Color(0xFF24262B)
    val steel = Color(0xFF8C99A8)
    val steelBright = Color(0xFFB3BFD1)
    val steelAccent = Color(0xFF738CA6)
    val divider = Color.White.copy(alpha = 0.12f)
    val secondaryText = Color.White.copy(alpha = 0.55f)
    val mutedText = Color.White.copy(alpha = 0.40f)
}

private val scheme = darkColorScheme(
    primary = SweatColors.steelAccent,
    onPrimary = Color.White,
    background = SweatColors.charcoal,
    onBackground = Color.White,
    surface = SweatColors.charcoalMid,
    onSurface = Color.White,
)

@Composable
fun SweatBuddyTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = scheme, content = content)
}

@Composable
fun SweatBackground(content: @Composable () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(
                Brush.linearGradient(
                    listOf(Color(0xFF292B30), SweatColors.charcoal, Color(0xFF0F1114)),
                ),
            ),
    ) {
        content()
    }
}
