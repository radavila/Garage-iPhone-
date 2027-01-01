package com.sweatbuddy.app.ui.theme

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.R

/**
 * Coal / molten-orange tokens from the Ferguson mockup (issue #33).
 * Dark-only. Later screens should read tokens from here.
 */
object SweatColors {
    val background = Color(0xFF141414)
    val cardFill = Color(0xFF22211F)
    val cardBorder = Color(0xFF35342F)
    val raisedFill = Color(0xFF2A2926)
    val controlBorder = Color(0xFF4A4A45)
    val primaryText = Color(0xFFF5F2EE)
    val secondaryText = Color(0xFFF5F2EE).copy(alpha = 0.60f)
    val mutedText = Color(0xFFF5F2EE).copy(alpha = 0.50f)
    val accent = Color(0xFFE83E08)
    val accentBright = Color(0xFFFF6A33)
    val success = Color(0xFF9ED69E)
    val progressTrack = Color(0xFF333333)
    val divider = Color.White.copy(alpha = 0.12f)
    val tabBarBorder = Color.White.copy(alpha = 0.14f)
    val tabWash = Color(0xFFFF4D12).copy(alpha = 0.14f)

    val charcoal = background
    val charcoalMid = cardFill
    val steel = secondaryText
    val steelBright = primaryText
    val steelAccent = accent
}

val BarlowFamily = FontFamily(
    Font(R.font.barlow_regular, FontWeight.Normal),
    Font(R.font.barlow_medium, FontWeight.Medium),
    Font(R.font.barlow_semibold, FontWeight.SemiBold),
    Font(R.font.barlow_bold, FontWeight.Bold),
    Font(R.font.barlow_extrabold, FontWeight.ExtraBold),
    Font(R.font.barlow_extrabold, FontWeight.Black),
)

val BarlowCondensedFamily = FontFamily(
    Font(R.font.barlow_condensed_bold, FontWeight.Bold),
    Font(R.font.barlow_condensed_extrabold, FontWeight.ExtraBold),
    Font(R.font.barlow_condensed_extrabold, FontWeight.Black),
)

object SweatType {
    val display = TextStyle(
        fontFamily = BarlowCondensedFamily,
        fontWeight = FontWeight.ExtraBold,
        fontSize = 30.sp,
        letterSpacing = 0.04.em,
        color = SweatColors.primaryText,
    )
    val workoutName = TextStyle(
        fontFamily = BarlowCondensedFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 28.sp,
        color = SweatColors.primaryText,
    )
    val timer = TextStyle(
        fontFamily = BarlowCondensedFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 46.sp,
        color = SweatColors.primaryText,
    )
    val timerActive = timer.copy(fontSize = 74.sp)
    val stat = TextStyle(
        fontFamily = BarlowCondensedFamily,
        fontWeight = FontWeight.Bold,
        fontSize = 31.sp,
        color = SweatColors.primaryText,
    )
    val body = TextStyle(
        fontFamily = BarlowFamily,
        fontWeight = FontWeight.Normal,
        fontSize = 14.sp,
        color = SweatColors.primaryText,
    )
    val eyebrow = TextStyle(
        fontFamily = BarlowFamily,
        fontWeight = FontWeight.ExtraBold,
        fontSize = 11.sp,
        letterSpacing = 0.12.em,
        color = SweatColors.mutedText,
    )
}

private val scheme = darkColorScheme(
    primary = SweatColors.accent,
    onPrimary = Color.White,
    background = SweatColors.background,
    onBackground = SweatColors.primaryText,
    surface = SweatColors.cardFill,
    onSurface = SweatColors.primaryText,
    secondary = SweatColors.accentBright,
    onSecondary = Color.White,
)

private val typography = Typography(
    displayLarge = SweatType.display,
    headlineLarge = SweatType.display,
    headlineMedium = SweatType.workoutName,
    titleLarge = SweatType.workoutName.copy(fontSize = 22.sp),
    bodyLarge = SweatType.body.copy(fontSize = 16.sp),
    bodyMedium = SweatType.body,
    bodySmall = SweatType.body.copy(fontSize = 12.sp, color = SweatColors.secondaryText),
    labelLarge = SweatType.body.copy(fontWeight = FontWeight.ExtraBold, fontSize = 14.sp),
    labelSmall = SweatType.eyebrow,
)

@Composable
fun SweatBuddyTheme(content: @Composable () -> Unit) {
    MaterialTheme(colorScheme = scheme, typography = typography, content = content)
}

@Composable
fun SweatBackground(content: @Composable () -> Unit) {
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(SweatColors.background),
    ) {
        content()
    }
}

fun Modifier.sweatCard(): Modifier = this
    .background(SweatColors.cardFill, RoundedCornerShape(16.dp))
    .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(16.dp))

fun Modifier.sweatRaisedCard(): Modifier = this
    .background(SweatColors.raisedFill, RoundedCornerShape(14.dp))
    .border(1.dp, SweatColors.cardBorder, RoundedCornerShape(14.dp))
