package app.reeldim.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.width
import androidx.compose.material3.LocalContentColor
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import app.reeldim.R
import androidx.compose.ui.unit.sp

private val Tabular = TextStyle(fontFeatureSettings = "tnum")

/**
 * The one expressive element: a dimmer scale from 0 to 100 with a detent at the target, the current
 * brightness, and — while a session holds the brightness — where it will return.
 */
@Composable
fun LightRuler(targetPercent: Int, currentPercent: Int?, returnPercent: Int?) {
    val lamp = MaterialTheme.colorScheme.primary
    val ink = LocalContentColor.current
    val track = MaterialTheme.colorScheme.surfaceVariant
    val tick = MaterialTheme.colorScheme.outlineVariant
    val description = buildList {
        add(stringResource(R.string.ruler_cd_target, targetPercent))
        currentPercent?.let { add(stringResource(R.string.ruler_cd_now, it)) }
        returnPercent?.let { add(stringResource(R.string.ruler_cd_return, it)) }
    }.joinToString(", ")
    Column(Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = description }) {
        Row(verticalAlignment = Alignment.Bottom) {
            Text("$targetPercent", color = lamp, fontSize = 64.sp, fontWeight = FontWeight.SemiBold, lineHeight = 64.sp, style = Tabular)
            Text("%", color = lamp, style = MaterialTheme.typography.headlineSmall, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.width(6.dp))
            Text(stringResource(R.string.ruler_target), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.weight(1f))
            Column(horizontalAlignment = Alignment.End, verticalArrangement = Arrangement.spacedBy(2.dp)) {
                returnPercent?.let { Text(stringResource(R.string.ruler_return, it), style = MaterialTheme.typography.bodyMedium.merge(Tabular)) }
                currentPercent?.let {
                    Text(stringResource(R.string.ruler_now, it), style = MaterialTheme.typography.bodyMedium.merge(Tabular), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
        Spacer(Modifier.height(12.dp))
        Canvas(Modifier.fillMaxWidth().height(22.dp)) {
            val w = size.width
            val mid = size.height / 2
            fun x(p: Int) = w * p / 100f
            drawRoundRect(track, Offset(0f, mid - 3.dp.toPx()), Size(w, 6.dp.toPx()), CornerRadius(3.dp.toPx()))
            drawRoundRect(lamp.copy(alpha = 0.35f), Offset(0f, mid - 3.dp.toPx()), Size(x(targetPercent), 6.dp.toPx()), CornerRadius(3.dp.toPx()))
            listOf(0, 25, 50, 75, 100).forEach { t ->
                val tx = x(t).coerceIn(0.5f, w - 0.5f)
                drawLine(tick, Offset(tx, mid - 5.dp.toPx()), Offset(tx, mid + 5.dp.toPx()), 1.dp.toPx())
            }
            drawRect(lamp, Offset(x(targetPercent) - 1.5.dp.toPx(), 0f), Size(3.dp.toPx(), size.height))
            returnPercent?.let { drawCircle(ink, 6.dp.toPx(), Offset(x(it), mid), style = Stroke(2.dp.toPx())) }
            currentPercent?.let { drawCircle(ink, 5.dp.toPx(), Offset(x(it), mid)) }
        }
        Row(Modifier.fillMaxWidth()) {
            Text("0", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            Spacer(Modifier.weight(1f))
            Text("100", style = MaterialTheme.typography.labelSmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}
