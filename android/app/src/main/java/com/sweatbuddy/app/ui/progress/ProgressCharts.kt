package com.sweatbuddy.app.ui.progress

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sweatbuddy.app.domain.MovementPattern
import com.sweatbuddy.app.domain.ProgressPoint
import com.sweatbuddy.app.domain.ProgressVolumeWeek
import com.sweatbuddy.app.ui.theme.SweatColors

internal object ProgressPalette {
    fun color(pattern: String): Color = when (MovementPattern.entries.firstOrNull { it.key == pattern }) {
        MovementPattern.SQUAT -> Color(0xFF8CADDB)
        MovementPattern.HINGE -> Color(0xFFC79E73)
        MovementPattern.PRESS -> Color(0xFF9EC79E)
        MovementPattern.PULL -> Color(0xFFBD99CC)
        MovementPattern.MONOSTRUCTURAL -> Color(0xFFDB8580)
        MovementPattern.CORE -> Color(0xFFCCC785)
        null -> SweatColors.steel
    }
}

/** Completed sets per pattern per week, as stacked bars drawn on a Canvas (no chart dependency). */
@OptIn(ExperimentalLayoutApi::class)
@Composable
internal fun VolumeBarChart(weeks: List<ProgressVolumeWeek>) {
    val maxTotal = (weeks.maxOfOrNull { it.total } ?: 0).coerceAtLeast(1)
    val patterns = MovementPattern.entries.filter { pattern -> weeks.any { (it.setsByPattern[pattern.key] ?: 0) > 0 } }
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Text("$maxTotal sets", color = SweatColors.mutedText, fontSize = 11.sp)
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(160.dp)
                .testTag("progress-volume-chart")
                .semantics { contentDescription = "Weekly completed sets by pattern" },
        ) {
            val slot = size.width / weeks.size.coerceAtLeast(1)
            val barWidth = slot * 0.62f
            drawLine(SweatColors.divider, Offset(0f, size.height), Offset(size.width, size.height), 1.dp.toPx())
            weeks.forEachIndexed { index, week ->
                var top = size.height
                val left = index * slot + (slot - barWidth) / 2
                MovementPattern.entries.forEach { pattern ->
                    val sets = week.setsByPattern[pattern.key] ?: 0
                    if (sets == 0) return@forEach
                    val height = size.height * sets / maxTotal
                    drawRect(ProgressPalette.color(pattern.key), Offset(left, top - height), Size(barWidth, height))
                    top -= height
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            weeks.firstOrNull()?.let { Text(ProgressText.shortDay(it.weekStart), color = SweatColors.secondaryText, fontSize = 11.sp) }
            weeks.lastOrNull()?.let { Text(ProgressText.shortDay(it.weekStart), color = SweatColors.secondaryText, fontSize = 11.sp) }
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
            patterns.forEach { pattern ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).background(ProgressPalette.color(pattern.key), CircleShape))
                    Text(" ${pattern.label}", color = SweatColors.secondaryText, fontSize = 11.sp)
                }
            }
        }
    }
}

/** Movement trend line; points read from older notes are drawn hollow. */
@Composable
internal fun TrendLineChart(points: List<ProgressPoint>, label: String, valueText: (Double) -> String) {
    val minValue = points.minOf { it.value }
    val maxValue = points.maxOf { it.value }
    val span = (maxValue - minValue).takeIf { it > 0 } ?: 1.0
    val line = SweatColors.steelBright
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(valueText(maxValue), color = SweatColors.mutedText, fontSize = 11.sp)
        Canvas(
            Modifier
                .fillMaxWidth()
                .height(160.dp)
                .testTag("progress-movement-chart")
                .semantics { contentDescription = "$label over time" },
        ) {
            val pad = 6.dp.toPx()
            val minDate = points.first().date
            val dateSpan = (points.last().date - minDate).coerceAtLeast(1)
            fun x(point: ProgressPoint) =
                if (points.size == 1) size.width / 2 else pad + (size.width - 2 * pad) * (point.date - minDate) / dateSpan
            fun y(point: ProgressPoint) = (pad + (size.height - 2 * pad) * (1 - (point.value - minValue) / span)).toFloat()

            drawLine(SweatColors.divider, Offset(0f, size.height), Offset(size.width, size.height), 1.dp.toPx())
            val path = Path()
            points.forEachIndexed { index, point ->
                if (index == 0) path.moveTo(x(point).toFloat(), y(point)) else path.lineTo(x(point).toFloat(), y(point))
            }
            drawPath(path, line, style = Stroke(width = 2.dp.toPx()))
            points.forEach { point ->
                val center = Offset(x(point).toFloat(), y(point))
                if (point.isEstimated) {
                    drawCircle(SweatColors.charcoal, 4.dp.toPx(), center)
                    drawCircle(SweatColors.mutedText, 4.dp.toPx(), center, style = Stroke(width = 1.5.dp.toPx()))
                } else {
                    drawCircle(line, 4.dp.toPx(), center)
                }
            }
        }
        Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
            Text(valueText(minValue), color = SweatColors.mutedText, fontSize = 11.sp)
            Text(
                "${ProgressText.shortDay(points.first().date)} – ${ProgressText.shortDay(points.last().date)}",
                color = SweatColors.secondaryText,
                fontSize = 11.sp,
            )
        }
    }
}
