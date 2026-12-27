package com.sweatbuddy.app.ui.guide

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.sweatbuddy.app.R
import com.sweatbuddy.app.data.MovementEntity
import com.sweatbuddy.app.data.TodayState
import com.sweatbuddy.app.domain.MovementGuideCatalog
import com.sweatbuddy.app.domain.MovementGuideDocument
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.MovementRef
import com.sweatbuddy.app.ui.theme.SweatBackground
import com.sweatbuddy.app.ui.theme.SweatColors

/** Gym-aware inputs shared by every guide screen. */
internal data class GuideContext(
    val movements: Map<String, MovementRef>,
    val inventory: Set<String>,
    val gymName: String?,
) {
    companion object {
        fun from(today: TodayState?): GuideContext = GuideContext(
            movements = today?.movements.orEmpty().associate { it.key to it.toGuideRef() },
            inventory = today?.activeGym?.profile()?.enabledKeys.orEmpty(),
            gymName = today?.activeGym?.gym?.name,
        )

        private fun MovementEntity.toGuideRef() = MovementRef(key, name, pattern, equipmentList())
    }
}

/** Loads the bundled guide once per process. */
internal object MovementGuideStore {
    @Volatile private var cached: MovementGuideCatalog? = null

    fun get(context: Context): MovementGuideCatalog = cached ?: synchronized(this) {
        cached ?: load(context).also { cached = it }
    }

    private fun load(context: Context): MovementGuideCatalog = runCatching {
        context.assets.open(MovementGuideCatalog.ASSET_NAME).bufferedReader().use { MovementGuideCatalog.parse(it.readText()) }
    }.getOrElse { MovementGuideCatalog(MovementGuideDocument.EMPTY) }
}

@Composable
internal fun rememberMovementGuideCatalog(): MovementGuideCatalog {
    val context = LocalContext.current.applicationContext
    return remember(context) { MovementGuideStore.get(context) }
}

internal fun patternArtRes(pattern: MovementPattern): Int = when (pattern) {
    MovementPattern.SQUAT -> R.drawable.pattern_squat
    MovementPattern.HINGE -> R.drawable.pattern_hinge
    MovementPattern.PRESS -> R.drawable.pattern_press
    MovementPattern.PULL -> R.drawable.pattern_pull
    MovementPattern.MONOSTRUCTURAL -> R.drawable.pattern_monostructural
    MovementPattern.CORE -> R.drawable.pattern_core
}

@Composable
internal fun PatternArt(pattern: MovementPattern, size: Dp = 88.dp) {
    Box(
        Modifier
            .size(size)
            .background(SweatColors.charcoalMid, RoundedCornerShape(size * 0.22f))
            .border(1.dp, SweatColors.divider, RoundedCornerShape(size * 0.22f))
            .padding(size * 0.14f),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            painter = painterResource(patternArtRes(pattern)),
            contentDescription = "${pattern.label} pattern illustration",
            tint = SweatColors.steelBright,
            modifier = Modifier.fillMaxSize(),
        )
    }
}

/** Full-screen dialog chrome for guide screens. */
@Composable
internal fun GuideDialog(onDismiss: () -> Unit, content: @Composable () -> Unit) {
    Dialog(onDismissRequest = onDismiss, properties = DialogProperties(usePlatformDefaultWidth = false)) {
        SweatBackground {
            Column(Modifier.fillMaxSize()) { content() }
        }
    }
}
