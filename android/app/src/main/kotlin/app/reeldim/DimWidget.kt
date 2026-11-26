package app.reeldim

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.Paint
import android.graphics.PorterDuff
import android.graphics.PorterDuffXfermode
import android.graphics.RectF
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import app.reeldim.ui.MainActivity

/**
 * Home screen widget: the first tile switches everything, the other tiles switch one chosen app each, and an empty
 * tile opens the app picker. Taps change [Prefs] (the same state the app screen shows); every change to [Prefs]
 * calls [refresh], so the widget and the app cannot disagree.
 */
abstract class DimWidget(private val columns: Int) : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        manager.updateAppWidget(ids, build(context, columns))
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action != ACTION_TOGGLE) return super.onReceive(context, intent)
        val prefs = Prefs(context)
        val id = intent.getStringExtra(EXTRA_ID)
        if (id == null) prefs.enabled = !prefs.enabled else prefs.setAppOn(id, !prefs.isOn(id))
    }

    companion object {
        private const val ACTION_TOGGLE = "app.reeldim.widget.TOGGLE"
        private const val EXTRA_ID = "id"
        /** Set on the intent that opens the app straight at its app picker. */
        const val EXTRA_ADD_APPS = "addApps"

        private val CELLS = intArrayOf(R.id.cell0, R.id.cell1, R.id.cell2, R.id.cell3, R.id.cell4, R.id.cell5, R.id.cell6, R.id.cell7)
        private val ICONS = intArrayOf(0, R.id.icon1, R.id.icon2, R.id.icon3, R.id.icon4, R.id.icon5, R.id.icon6, R.id.icon7)
        private val MONOS = intArrayOf(0, R.id.mono1, R.id.mono2, R.id.mono3, R.id.mono4, R.id.mono5, R.id.mono6, R.id.mono7)
        private val LABELS = intArrayOf(R.id.label0, R.id.label1, R.id.label2, R.id.label3, R.id.label4, R.id.label5, R.id.label6, R.id.label7)

        /** Redraws every placed widget from the current settings. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            for ((provider, columns) in listOf(DimWidgetSmall::class.java to 2, DimWidgetMedium::class.java to 4)) {
                val ids = manager.getAppWidgetIds(ComponentName(context, provider))
                if (ids.isNotEmpty()) manager.updateAppWidget(ids, build(context, columns))
            }
        }

        private fun build(context: Context, columns: Int): RemoteViews {
            val prefs = Prefs(context)
            val enabled = prefs.enabled
            val views = RemoteViews(context.packageName, if (columns == 4) R.layout.widget_medium else R.layout.widget_small)
            WidgetCells.of(columns, prefs.apps, prefs.offIds).forEachIndexed { i, cell ->
                when (cell) {
                    WidgetCell.All -> {
                        views.setFloat(LABELS[i], "setAlpha", if (enabled) 1f else DIM_TEXT)
                        views.setOnClickPendingIntent(CELLS[i], toggle(context, null))
                        views.setContentDescription(CELLS[i], context.getString(R.string.widget_name))
                    }
                    is WidgetCell.App -> {
                        views.setInt(CELLS[i], "setBackgroundResource", R.drawable.widget_tile)
                        // Off apps look like the iPhone widget: gray, half-transparent; all of them fade when ALL is off.
                        views.setFloat(CELLS[i], "setAlpha", if (enabled) 1f else DIM_ALL_OFF)
                        val icon = icon(context, cell.id, cell.on)
                        views.setViewVisibility(ICONS[i], if (icon != null) View.VISIBLE else View.GONE)
                        views.setViewVisibility(MONOS[i], if (icon != null) View.GONE else View.VISIBLE)
                        if (icon != null) views.setImageViewBitmap(ICONS[i], icon) else views.setTextViewText(MONOS[i], cell.monogram)
                        val look = if (cell.on) 1f else DIM_ICON
                        views.setFloat(ICONS[i], "setAlpha", look)
                        views.setFloat(MONOS[i], "setAlpha", look)
                        views.setTextViewText(LABELS[i], label(context, cell))
                        views.setFloat(LABELS[i], "setAlpha", if (cell.on) 1f else DIM_TEXT)
                        views.setOnClickPendingIntent(CELLS[i], toggle(context, cell.id))
                        views.setContentDescription(CELLS[i], label(context, cell))
                    }
                    WidgetCell.Add -> {
                        views.setInt(CELLS[i], "setBackgroundResource", R.drawable.widget_tile_add)
                        views.setFloat(CELLS[i], "setAlpha", 1f)
                        views.setViewVisibility(ICONS[i], View.VISIBLE)
                        views.setViewVisibility(MONOS[i], View.GONE)
                        views.setImageViewResource(ICONS[i], R.drawable.ic_widget_plus)
                        views.setFloat(ICONS[i], "setAlpha", 1f)
                        views.setTextViewText(LABELS[i], context.getString(R.string.widget_add))
                        views.setFloat(LABELS[i], "setAlpha", 1f)
                        views.setOnClickPendingIntent(CELLS[i], addApps(context))
                        views.setContentDescription(CELLS[i], context.getString(R.string.widget_add))
                    }
                }
            }
            return views
        }

        /** The app's current name, so the widget matches the app screen; the stored name if it is gone. */
        private fun label(context: Context, cell: WidgetCell.App): String = runCatching {
            val pm = context.packageManager
            pm.getApplicationLabel(pm.getApplicationInfo(cell.id, 0)).toString().replace(" 🌙", "")
        }.getOrDefault(cell.label)

        /** Distinct data per tile: PendingIntents are told apart by action and data, not by extras. */
        private fun toggle(context: Context, id: String?): PendingIntent {
            val intent = Intent(context, DimWidgetSmall::class.java).setAction(ACTION_TOGGLE)
                .setData(Uri.Builder().scheme("molreel").authority("widget").appendPath("toggle").appendPath(id ?: "all").build())
                .apply { if (id != null) putExtra(EXTRA_ID, id) }
            return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        private fun addApps(context: Context): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .putExtra(EXTRA_ADD_APPS, true)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        /** The app's launcher artwork with rounded corners, gray when its switch is off; null if it cannot be loaded. */
        private fun icon(context: Context, id: String, on: Boolean): Bitmap? = runCatching {
            val px = context.resources.getDimensionPixelSize(R.dimen.widget_icon)
            val drawable = context.packageManager.getApplicationIcon(id).mutate()
            if (!on) drawable.colorFilter = ColorMatrixColorFilter(ColorMatrix().apply { setSaturation(0f) })
            Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888).also { bitmap ->
                val canvas = Canvas(bitmap)
                drawable.setBounds(0, 0, px, px)
                drawable.draw(canvas)
                val round = Paint(Paint.ANTI_ALIAS_FLAG).apply { xfermode = PorterDuffXfermode(PorterDuff.Mode.DST_IN) }
                canvas.drawRoundRect(RectF(0f, 0f, px.toFloat(), px.toFloat()), px * 0.22f, px * 0.22f, round)
            }
        }.getOrNull()

        private const val DIM_ALL_OFF = 0.22f
        private const val DIM_ICON = 0.5f
        private const val DIM_TEXT = 0.6f
    }
}
