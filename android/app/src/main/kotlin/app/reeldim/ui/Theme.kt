package app.reeldim.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

/** A dim incandescent lamp; used only for the target and for "this app is holding the brightness". */
val LampLight = Color(0xFF9A5B0B)
val LampDark = Color(0xFFE3A548)

@Composable
fun ReelDimTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    MaterialTheme(
        colorScheme = if (dark) {
            darkColorScheme(primary = LampDark, onPrimary = Color.Black, secondary = LampDark)
        } else {
            lightColorScheme(primary = LampLight, onPrimary = Color.White, secondary = LampLight)
        },
        content = content,
    )
}
