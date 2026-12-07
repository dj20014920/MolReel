package app.reeldim.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.graphics.Color

/** A dim incandescent lamp; used only for the target and for "this app is holding the brightness". */
val LampLight = Color(0xFF9A5B0B)
val LampDark = Color(0xFFE3A548)

/** Semantic color tokens matching iOS grouped settings surfaces in light and dark mode. */
@Immutable
data class IosPalette(
    val isDark: Boolean,
    val groupedBg: Color,
    val cardBg: Color,
    val secondaryFill: Color,
    val tertiaryFill: Color,
    val separator: Color,
    val cardBorder: Color,
    val primaryText: Color,
    val secondaryText: Color,
    val tertiaryText: Color,
    val lamp: Color,
    val lampSoft: Color,
    val destructive: Color,
    val success: Color,
)

private val LightIosPalette = IosPalette(
    isDark = false,
    groupedBg = Color(0xFFF2F2F7),
    cardBg = Color(0xFFFFFFFF),
    secondaryFill = Color(0xFFEEEEF3),
    tertiaryFill = Color(0xFFE5E5EA),
    separator = Color(0x243C3C43),
    cardBorder = Color(0x0D000000),
    primaryText = Color(0xFF111113),
    secondaryText = Color(0xA6111113),
    tertiaryText = Color(0xFF8E8E93),
    lamp = LampLight,
    lampSoft = Color(0x189A5B0B),
    destructive = Color(0xFFFF3B30),
    success = Color(0xFF34C759),
)

private val DarkIosPalette = IosPalette(
    isDark = true,
    groupedBg = Color(0xFF000000),
    cardBg = Color(0xFF1C1C1E),
    secondaryFill = Color(0xFF2C2C2E),
    tertiaryFill = Color(0xFF3A3A3C),
    separator = Color(0x73545458),
    cardBorder = Color(0x1AFFFFFF),
    primaryText = Color(0xFFFFFFFF),
    secondaryText = Color(0xB3EBEBF5),
    tertiaryText = Color(0xFF8E8E93),
    lamp = LampDark,
    lampSoft = Color(0x26E3A548),
    destructive = Color(0xFFFF453A),
    success = Color(0xFF30D158),
)

val LocalIosPalette = staticCompositionLocalOf { LightIosPalette }

val MaterialTheme.ios: IosPalette
    @Composable get() = LocalIosPalette.current

@Composable
fun ReelDimTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val ios = if (dark) DarkIosPalette else LightIosPalette
    val colorScheme = if (dark) {
        darkColorScheme(
            primary = ios.lamp,
            onPrimary = Color.Black,
            primaryContainer = ios.lampSoft,
            onPrimaryContainer = ios.primaryText,
            secondary = ios.lamp,
            onSecondary = Color.Black,
            secondaryContainer = ios.secondaryFill,
            onSecondaryContainer = ios.primaryText,
            background = ios.groupedBg,
            onBackground = ios.primaryText,
            surface = ios.cardBg,
            onSurface = ios.primaryText,
            surfaceVariant = ios.secondaryFill,
            onSurfaceVariant = ios.secondaryText,
            surfaceContainerLowest = ios.groupedBg,
            surfaceContainerLow = ios.cardBg,
            surfaceContainer = ios.cardBg,
            surfaceContainerHigh = ios.cardBg,
            surfaceContainerHighest = ios.secondaryFill,
            outline = ios.tertiaryText,
            outlineVariant = ios.separator,
            error = ios.destructive,
            errorContainer = ios.destructive.copy(alpha = 0.16f),
            onErrorContainer = ios.primaryText,
        )
    } else {
        lightColorScheme(
            primary = ios.lamp,
            onPrimary = Color.White,
            primaryContainer = ios.lampSoft,
            onPrimaryContainer = ios.primaryText,
            secondary = ios.lamp,
            onSecondary = Color.White,
            secondaryContainer = ios.secondaryFill,
            onSecondaryContainer = ios.primaryText,
            background = ios.groupedBg,
            onBackground = ios.primaryText,
            surface = ios.cardBg,
            onSurface = ios.primaryText,
            surfaceVariant = ios.secondaryFill,
            onSurfaceVariant = ios.secondaryText,
            surfaceContainerLowest = ios.cardBg,
            surfaceContainerLow = ios.cardBg,
            surfaceContainer = ios.cardBg,
            surfaceContainerHigh = ios.cardBg,
            surfaceContainerHighest = ios.secondaryFill,
            outline = ios.tertiaryText,
            outlineVariant = ios.separator,
            error = ios.destructive,
            errorContainer = ios.destructive.copy(alpha = 0.10f),
            onErrorContainer = ios.primaryText,
        )
    }
    CompositionLocalProvider(LocalIosPalette provides ios) {
        MaterialTheme(colorScheme = colorScheme, content = content)
    }
}
