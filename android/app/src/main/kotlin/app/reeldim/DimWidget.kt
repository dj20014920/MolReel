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
import android.graphics.Typeface
import android.text.SpannableString
import android.text.SpannableStringBuilder
import android.text.style.AbsoluteSizeSpan
import android.text.style.ForegroundColorSpan
import android.text.style.StyleSpan
import android.util.TypedValue
import android.text.style.TypefaceSpan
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
        // Each widget draws from its own tiles (its override laid over the app's layout).
        ids.forEach { manager.updateAppWidget(it, build(context, columns, it)) }
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val prefs = Prefs(context)
        ids.forEach { prefs.setWidgetOverride(it, null) }
    }

    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == ACTION_AWAY) {
            val prefs = Prefs(context)
            // The way (silent, vibrate, ...) stays as chosen; only the switch changes.
            if (prefs.pro.hasPro(System.currentTimeMillis())) prefs.pro = prefs.pro.let { it.copy(muteOnLeave = !it.muteOnLeave) }
            return
        }
        if (intent.action != ACTION_TOGGLE) return super.onReceive(context, intent)
        val prefs = Prefs(context)
        val id = intent.getStringExtra(EXTRA_ID)
        // An app that waits for Pro stays as it is here; its tile opens the paywall instead (see build).
        if (id == null) prefs.enabled = !prefs.enabled else prefs.setAppOn(id, !prefs.isOn(id))
    }

    companion object {
        private const val ACTION_TOGGLE = "app.reeldim.widget.TOGGLE"
        private const val ACTION_AWAY = "app.reeldim.widget.AWAY"
        private const val EXTRA_ID = "id"
        /** Set on the intent that opens the app straight at its app picker. */
        const val EXTRA_ADD_APPS = "addApps"
        /** Set on the intent that opens the app straight at the paywall, for this app. */
        const val EXTRA_PAYWALL_APP = "paywallApp"
        /** Set on the intent that opens the app straight at the paywall (no particular app). */
        const val EXTRA_PAYWALL = "paywall"

        private val CELLS = intArrayOf(R.id.cell0, R.id.cell1, R.id.cell2, R.id.cell3, R.id.cell4, R.id.cell5, R.id.cell6, R.id.cell7)
        private val ICONS = intArrayOf(R.id.icon0, R.id.icon1, R.id.icon2, R.id.icon3, R.id.icon4, R.id.icon5, R.id.icon6, R.id.icon7)
        private val MONOS = intArrayOf(R.id.mono0, R.id.mono1, R.id.mono2, R.id.mono3, R.id.mono4, R.id.mono5, R.id.mono6, R.id.mono7)
        private val LABELS = intArrayOf(R.id.label0, R.id.label1, R.id.label2, R.id.label3, R.id.label4, R.id.label5, R.id.label6, R.id.label7)

        /** Redraws every placed widget from the current settings. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            for ((provider, columns) in listOf(DimWidgetSmall::class.java to 2, DimWidgetMedium::class.java to 4)) {
                manager.getAppWidgetIds(ComponentName(context, provider)).forEach { manager.updateAppWidget(it, build(context, columns, it)) }
            }
        }

        private fun build(context: Context, columns: Int, widgetId: Int): RemoteViews {
            val prefs = Prefs(context)
            val enabled = prefs.enabled
            val views = RemoteViews(context.packageName, if (columns == 4) R.layout.widget_medium else R.layout.widget_small)
            val pro = prefs.pro
            val away = if (pro.hasPro(System.currentTimeMillis())) pro.leaveMode to pro.muteOnLeave else null
            WidgetCells.of(columns, prefs.apps, prefs.offIds, prefs.gatedIds(), away,
                WidgetLayout.overlaid(prefs.widgetLayout, prefs.widgetOverride(widgetId))).forEachIndexed { i, cell ->
                when (cell) {
                    WidgetCell.All -> {
                        views.setInt(CELLS[i], "setBackgroundResource", R.drawable.widget_tile)
                        views.setFloat(CELLS[i], "setAlpha", 1f)
                        views.setViewVisibility(ICONS[i], View.GONE)
                        views.setViewVisibility(MONOS[i], View.GONE)
                        // "ALL" (as before), and under it the days left of the free week.
                        val days = pro.trialDaysLeft(System.currentTimeMillis())
                        val text = SpannableStringBuilder("ALL")
                        text.setSpan(TypefaceSpan("sans-serif-black"), 0, 3, 0)
                        text.setSpan(StyleSpan(Typeface.BOLD), 0, 3, 0)
                        if (days != null) {
                            text.append('\n').append(context.getString(R.string.widget_trial_days, days))
                            text.setSpan(AbsoluteSizeSpan(9, true), 4, text.length, 0)
                            text.setSpan(TypefaceSpan("sans-serif"), 4, text.length, 0)
                            text.setSpan(ForegroundColorSpan(context.getColor(R.color.widget_secondary)), 4, text.length, 0)
                        }
                        views.setTextViewText(LABELS[i], text)
                        views.setTextViewTextSize(LABELS[i], TypedValue.COMPLEX_UNIT_SP, 22f)
                        views.setInt(LABELS[i], "setMaxLines", if (days != null) 2 else 1)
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
                        val name = label(context, cell)
                        views.setInt(LABELS[i], "setMaxLines", 1)
                        views.setTextViewTextSize(LABELS[i], TypedValue.COMPLEX_UNIT_SP, 11f)
                        views.setTextViewText(LABELS[i], medium(if (cell.locked) "🔒 $name" else name))
                        views.setFloat(LABELS[i], "setAlpha", if (cell.on && !cell.locked) 1f else DIM_TEXT)
                        // An app waiting for Pro opens the paywall for itself instead of toggling.
                        views.setOnClickPendingIntent(CELLS[i], if (cell.locked) paywall(context, cell.id) else toggle(context, cell.id))
                        views.setContentDescription(CELLS[i], if (cell.locked) context.getString(R.string.widget_locked_cd, name) else name)
                    }
                    is WidgetCell.Away -> {
                        views.setInt(CELLS[i], "setBackgroundResource", R.drawable.widget_tile)
                        // Going quiet does not depend on the master switch, so this tile never fades with it.
                        views.setFloat(CELLS[i], "setAlpha", 1f)
                        views.setViewVisibility(ICONS[i], View.VISIBLE)
                        views.setViewVisibility(MONOS[i], View.GONE)
                        views.setImageViewResource(ICONS[i], when (cell.mode) {
                            LeaveMode.SOUND -> R.drawable.ic_away_sound
                            LeaveMode.SILENT -> R.drawable.ic_away_silent
                            LeaveMode.VIBRATE -> R.drawable.ic_away_vibrate
                            LeaveMode.DND -> R.drawable.ic_away_dnd
                        })
                        val look = if (cell.on && !cell.locked) 1f else DIM_ICON
                        val name = context.getString(R.string.widget_away)
                        views.setFloat(ICONS[i], "setAlpha", look)
                        views.setInt(LABELS[i], "setMaxLines", 1)
                        views.setTextViewTextSize(LABELS[i], TypedValue.COMPLEX_UNIT_SP, 11f)
                        views.setTextViewText(LABELS[i], medium(if (cell.locked) "🔒 $name" else name))
                        views.setFloat(LABELS[i], "setAlpha", if (cell.on && !cell.locked) 1f else DIM_TEXT)
                        // Without Pro a hand-placed going-out tile is locked and opens the paywall.
                        views.setOnClickPendingIntent(CELLS[i], if (cell.locked) paywall(context, null) else away(context))
                        views.setContentDescription(CELLS[i], if (cell.locked) context.getString(R.string.widget_locked_cd, name)
                        else context.getString(if (cell.on) R.string.widget_away_on_cd else R.string.widget_away_off_cd))
                    }
                    WidgetCell.Empty -> {
                        views.setInt(CELLS[i], "setBackgroundResource", 0)
                        views.setFloat(CELLS[i], "setAlpha", 1f)
                        views.setViewVisibility(ICONS[i], View.GONE)
                        views.setViewVisibility(MONOS[i], View.GONE)
                        views.setInt(LABELS[i], "setMaxLines", 1)
                        views.setTextViewTextSize(LABELS[i], TypedValue.COMPLEX_UNIT_SP, 11f)
                        views.setTextViewText(LABELS[i], "")
                        views.setOnClickPendingIntent(CELLS[i], null)
                        views.setContentDescription(CELLS[i], null)
                    }
                    WidgetCell.Add -> {
                        views.setInt(LABELS[i], "setMaxLines", 1)
                        views.setTextViewTextSize(LABELS[i], TypedValue.COMPLEX_UNIT_SP, 11f)
                        views.setInt(CELLS[i], "setBackgroundResource", R.drawable.widget_tile_add)
                        views.setFloat(CELLS[i], "setAlpha", 1f)
                        views.setViewVisibility(ICONS[i], View.VISIBLE)
                        views.setViewVisibility(MONOS[i], View.GONE)
                        views.setImageViewResource(ICONS[i], R.drawable.ic_widget_plus)
                        views.setFloat(ICONS[i], "setAlpha", 1f)
                        views.setTextViewText(LABELS[i], medium(context.getString(R.string.widget_add)))
                        views.setFloat(LABELS[i], "setAlpha", 1f)
                        views.setOnClickPendingIntent(CELLS[i], addApps(context))
                        views.setContentDescription(CELLS[i], context.getString(R.string.widget_add))
                    }
                }
            }
            return views
        }

        /** The normal tile caption (the first tile's text view is styled for "ALL", and any tile can be first now). */
        private fun medium(text: String) = SpannableString(text).apply { setSpan(TypefaceSpan("sans-serif-medium"), 0, length, 0) }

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

        private fun away(context: Context): PendingIntent {
            val intent = Intent(context, DimWidgetSmall::class.java).setAction(ACTION_AWAY)
                .setData(Uri.Builder().scheme("molreel").authority("widget").appendPath("away").build())
            return PendingIntent.getBroadcast(context, 0, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        }

        private fun paywall(context: Context, id: String?): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .apply { if (id != null) putExtra(EXTRA_PAYWALL_APP, id) else putExtra(EXTRA_PAYWALL, true) }
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            // One request code per app: the extra alone does not tell PendingIntents apart.
            return PendingIntent.getActivity(context, id?.hashCode() ?: 1, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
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
