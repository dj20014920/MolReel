package app.reeldim.ui

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Color as AndroidColor
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import app.reeldim.DimWidgetMedium

/**
 * Opens from a widget's own settings (long press on the widget). Edits only that widget's tiles. The widget stays on the
 * home screen whatever the user does here (the result is OK from the start), so backing out never cancels placing it.
 */
class WidgetConfigActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.auto(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.auto(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT),
        )
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id))
        if (id == AppWidgetManager.INVALID_APPWIDGET_ID) return finish()
        val provider = AppWidgetManager.getInstance(this).getAppWidgetInfo(id)?.provider
        val columns = if (provider == ComponentName(this, DimWidgetMedium::class.java)) 4 else 2
        setContent { ReelDimTheme { WidgetLayoutScreen(id, columns, onDone = ::finish) } }
    }
}
