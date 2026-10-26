package app.reeldim.engine

import android.content.ContentResolver
import android.provider.Settings
import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessReading

/**
 * Settings.System brightness as raw values (01 §5.6). The raw target 38 is a request value, not a promise
 * of the same visual or physical brightness on every OEM.
 */
class Brightness(private val resolver: ContentResolver) {
    fun read(): BrightnessReading? = try {
        val level = Settings.System.getInt(resolver, Settings.System.SCREEN_BRIGHTNESS)
        val mode = Settings.System.getInt(resolver, Settings.System.SCREEN_BRIGHTNESS_MODE)
        val brightnessMode = brightnessModeFromSetting(mode) ?: return null
        BrightnessReading(
            level,
            brightnessMode,
        )
    } catch (_: Settings.SettingNotFoundException) {
        null
    } catch (_: SecurityException) {
        null
    }

    /** Throws SecurityException when WRITE_SETTINGS was revoked; the caller reports it as no effect. */
    fun writeLevel(level: Int) {
        check(Settings.System.putInt(resolver, Settings.System.SCREEN_BRIGHTNESS, level)) { "brightness write refused" }
    }

    fun writeMode(mode: BrightnessMode) {
        val value = if (mode == BrightnessMode.AUTO) {
            Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC
        } else {
            Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL
        }
        check(Settings.System.putInt(resolver, Settings.System.SCREEN_BRIGHTNESS_MODE, value)) { "mode write refused" }
    }
}

internal fun brightnessModeFromSetting(value: Int): BrightnessMode? = when (value) {
    Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL -> BrightnessMode.MANUAL
    Settings.System.SCREEN_BRIGHTNESS_MODE_AUTOMATIC -> BrightnessMode.AUTO
    else -> null
}
