package app.reeldim.ui

import android.graphics.Bitmap
import android.graphics.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import kotlin.math.roundToInt

/** Real launcher artwork with the same monogram fallback used elsewhere. Decorative only. */
@Composable
internal fun AppIcon(packageName: String, label: String, size: Dp = 40.dp) {
    val context = LocalContext.current
    val pixels = (size.value * context.resources.displayMetrics.density).roundToInt().coerceAtLeast(1)
    val bitmap = remember(packageName, pixels) {
        runCatching {
            val drawable = context.packageManager.getApplicationIcon(packageName)
            Bitmap.createBitmap(pixels, pixels, Bitmap.Config.ARGB_8888).also { target ->
                val canvas = Canvas(target)
                drawable.setBounds(0, 0, pixels, pixels)
                drawable.draw(canvas)
            }
        }.getOrNull()
    }
    if (bitmap != null) {
        Image(
            bitmap = bitmap.asImageBitmap(),
            contentDescription = null,
            modifier = Modifier.size(size).clip(RoundedCornerShape(size * 0.22f)),
        )
    } else {
        Monogram(label, size)
    }
}

@Composable
internal fun Monogram(label: String, size: Dp = 36.dp) {
    Box(
        Modifier.size(size).clip(RoundedCornerShape(size * 0.22f))
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .clearAndSetSemantics {},
        contentAlignment = Alignment.Center,
    ) {
        Text(
            label.trim().take(1).uppercase().ifEmpty { "?" },
            style = MaterialTheme.typography.titleMedium,
        )
    }
}
