package app.reeldim

import android.content.Context
import android.content.SharedPreferences
import org.json.JSONArray
import org.json.JSONObject
import kotlin.math.roundToInt

/** One chosen app. The label is kept so the list still reads well if the app is uninstalled. */
data class ChosenApp(val id: String, val label: String)

/** Everything the user sets. The service and the screen share it in one process and listen for changes. */
class Prefs(context: Context) {
    private val app = context.applicationContext
    private val p: SharedPreferences = app.getSharedPreferences("molreel", Context.MODE_PRIVATE)

    init { migrateFrom101() }

    var enabled: Boolean
        get() = p.getBoolean(ENABLED, true)
        set(v) { p.edit().putBoolean(ENABLED, v).apply(); DimWidget.refresh(app) }

    /** Screen brightness to use inside a chosen app, 1–100 % of the system scale. */
    var strength: Int
        get() = p.getInt(STRENGTH, DEFAULT_STRENGTH).coerceIn(1, 100)
        set(v) = p.edit().putInt(STRENGTH, v.coerceIn(1, 100)).apply()

    /** The user agreed to the in-app accessibility disclosure (Play policy: before sending them to Settings). */
    var consented: Boolean
        get() = p.getBoolean(CONSENT, false)
        set(v) = p.edit().putBoolean(CONSENT, v).apply()

    var apps: List<ChosenApp>
        get() = decode(p.getString(APPS, null))
        set(v) {
            val list = v.distinctBy { it.id }
            // A removed app forgets its switch, so adding it again later starts on.
            val off = offIds.intersect(list.mapTo(HashSet()) { it.id })
            p.edit().putString(APPS, encode(list)).putStringSet(OFF, off).apply()
            DimWidget.refresh(app)
        }

    /** Chosen apps the user switched off. Nothing stored = every chosen app is on, so older installs need no migration. */
    var offIds: Set<String>
        get() = p.getStringSet(OFF, null)?.toSet() ?: emptySet()
        set(v) { p.edit().putStringSet(OFF, v.toSet()).apply(); DimWidget.refresh(app) }

    fun isOn(id: String): Boolean = id !in offIds

    /** Switches an app on or off. False when it stayed as it was because it needs Pro (the caller shows the paywall). */
    fun setAppOn(id: String, on: Boolean): Boolean {
        if (on && id in gatedIds()) return false
        offIds = if (on) offIds - id else offIds + id
        return true
    }

    /** The user's own order: it decides which app is the free one. */
    private fun onIds(): List<String> = apps.map { it.id }.filter { it !in offIds }

    /** Paid state. Reading it also moves the "latest time seen" mark, so a clock set back cannot reopen an ended trial. */
    var pro: ProState
        get() {
            val saved = ProState.decode(p.getString(PRO, null))
            val now = saved.seen(System.currentTimeMillis())
            if (now != saved) p.edit().putString(PRO, now.encode()).apply()
            return now
        }
        set(v) { p.edit().putString(PRO, v.encode()).apply(); DimWidget.refresh(app) }

    /** Apps that wait for Pro: they cannot be switched on (or, if they are on, they do not dim). Empty with Pro. */
    fun gatedIds(): Set<String> {
        val on = onIds()
        val pro = pro
        val now = System.currentTimeMillis()
        return apps.mapNotNullTo(HashSet()) { app -> app.id.takeIf { pro.gated(on, it, now) } }
    }

    /** Makes this the one app that dims without Pro, and switches it on. */
    fun makeFree(id: String) {
        offIds = offIds - id
        pro = pro.copy(freeTargetId = id)
    }

    /** Chosen apps that dim right now: chosen, switched on, and allowed by Pro (or the one free app). */
    fun activeIds(): Set<String> = DimRule.activeTargets(apps.map { it.id }, offIds, pro, System.currentTimeMillis())

    /** The saved place of home, or null while none is set. Only ever stored here; it is never sent anywhere. */
    /** The "how to remove away mode completely" note was shown once, when the switch was first turned off. */
    var offHintShown: Boolean
        get() = p.getBoolean(OFF_HINT, false)
        set(v) = p.edit().putBoolean(OFF_HINT, v).apply()

    /** What the widget tiles show by default (all widgets); damaged or missing reads as all automatic. */
    var widgetLayout: List<String>
        get() = WidgetLayout.decode(p.getString(WIDGET_LAYOUT, null))
        set(v) { p.edit().putString(WIDGET_LAYOUT, WidgetLayout.encode(WidgetLayout.clean(v))).apply(); DimWidget.refresh(app) }

    /** One widget's own tiles ("follow" = the app's), or null while it follows the app everywhere. */
    fun widgetOverride(id: Int): List<String>? = WidgetLayout.decodeOverride(p.getString("$WIDGET_OVERRIDE$id", null))

    fun setWidgetOverride(id: Int, codes: List<String>?) {
        val e = p.edit()
        if (codes == null) e.remove("$WIDGET_OVERRIDE$id") else e.putString("$WIDGET_OVERRIDE$id", WidgetLayout.encode(codes))
        e.apply()
        DimWidget.refresh(app)
    }

    var home: Pair<Double, Double>?
        get() = p.getString(HOME, null)?.split(',')?.mapNotNull { it.toDoubleOrNull() }?.takeIf { it.size == 2 }?.let { it[0] to it[1] }
        set(v) = p.edit().apply { if (v == null) remove(HOME) else putString(HOME, "${v.first},${v.second}") }.apply()

    /**
     * 1.0.1 wrote the system brightness itself. If it was updated while the screen was held dark, the old level and
     * mode are kept here so the screen can ask the user to put them back (1.1.0 cannot write brightness).
     */
    /** The dim level 1.0.1 left the screen at, and whether the user's own setting was auto-brightness. */
    var leftDim: Pair<Int, Boolean>?
        get() = p.getInt(LEFT_LEVEL, -1).takeIf { it >= 0 }?.let { it to p.getBoolean(LEFT_AUTO, false) }
        set(v) = p.edit().apply {
            if (v == null) remove(LEFT_LEVEL).remove(LEFT_AUTO) else putInt(LEFT_LEVEL, v.first).putBoolean(LEFT_AUTO, v.second)
        }.apply()

    fun listen(l: SharedPreferences.OnSharedPreferenceChangeListener) = p.registerOnSharedPreferenceChangeListener(l)
    fun stopListening(l: SharedPreferences.OnSharedPreferenceChangeListener) = p.unregisterOnSharedPreferenceChangeListener(l)

    /**
     * 1.0.1 kept its settings in a SQLite row together with notification hashes and a brightness journal.
     * Keep the chosen apps and the strength, then delete the old data: none of it is used any more.
     */
    private fun migrateFrom101() {
        if (p.getBoolean(MIGRATED, false)) return
        val old = app.getDatabasePath("reeldim.db")
        if (old.exists()) {
            runCatching {
                android.database.sqlite.SQLiteDatabase.openDatabase(old.path, null, android.database.sqlite.SQLiteDatabase.OPEN_READONLY).use { db ->
                    db.rawQuery("SELECT body FROM runtime WHERE id = 1", null).use { c ->
                        if (c.moveToFirst()) {
                            val state = JSONObject(c.getString(0))
                            val settings = state.getJSONObject("settings")
                            val list = settings.optJSONArray("targets")
                            val e = p.edit()
                                .putBoolean(ENABLED, settings.optBoolean("enabled", true))
                                .putInt(STRENGTH, (settings.optDouble("targetBrightness", DEFAULT_STRENGTH / 100.0) * 100).roundToInt().coerceIn(1, 100))
                            if (list != null) {
                                // Only apps that had something switched on; an app left with nothing on never dimmed.
                                e.putString(APPS, encode((0 until list.length()).map { list.getJSONObject(it) }
                                    .filter { it.optBoolean("entry") || it.optBoolean("notification") || it.optBoolean("verifiedWording") }
                                    .map { ChosenApp(it.getString("id"), it.optString("label", it.getString("id"))) }))
                            }
                            // Only states where 1.0.1 may still hold the brightness (not bypassed / handed to the user).
                            state.optJSONObject("session")
                                ?.takeIf { it.optString("state") in setOf("DIMMED", "PREPARING", "RESTORING", "RECOVERY_REQUIRED") }
                                ?.let { session ->
                                    val applied = session.optJSONObject("applied")
                                    val base = session.optJSONObject("baseline")
                                    if (applied != null && applied.has("level") && base != null) {
                                        e.putInt(LEFT_LEVEL, applied.getInt("level")).putBoolean(LEFT_AUTO, base.optString("mode") == "AUTO")
                                    }
                                }
                            e.apply()
                        }
                    }
                    // An interrupted brightness check also left a saved value behind.
                    if (!p.contains(LEFT_LEVEL)) {
                        runCatching {
                            db.rawQuery("SELECT target_level, mode FROM test_snapshot WHERE id = 1", null).use { c ->
                                if (c.moveToFirst() && !c.isNull(0)) leftDim = c.getInt(0) to (c.getString(1) == "AUTO")
                            }
                        }
                    }
                }
            }
            app.deleteDatabase("reeldim.db")
            java.io.File(app.noBackupFilesDir, "notification-key-secret").delete()
        }
        p.edit().putBoolean(MIGRATED, true).apply()
    }

    companion object {
        const val DEFAULT_STRENGTH = 15
        /** Most apps in the list (Pro; without it only one of them dims). */
        const val MAX_APPS = 20
        private const val ENABLED = "enabled"
        private const val STRENGTH = "strength"
        private const val CONSENT = "a11yConsent"
        private const val APPS = "apps"
        private const val OFF = "offApps"
        private const val PRO = "pro"
        private const val HOME = "homeLatLon"
        private const val OFF_HINT = "offHintShown"
        private const val WIDGET_LAYOUT = "widgetLayout"
        private const val WIDGET_OVERRIDE = "widgetOverride."
        private const val MIGRATED = "migrated101"
        private const val LEFT_LEVEL = "leftDimLevel"
        private const val LEFT_AUTO = "leftDimAuto"

        internal fun encode(list: List<ChosenApp>): String =
            JSONArray(list.map { JSONObject().put("id", it.id).put("label", it.label) }).toString()

        internal fun decode(text: String?): List<ChosenApp> = runCatching {
            val a = JSONArray(text ?: return emptyList())
            (0 until a.length()).map { a.getJSONObject(it).let { o -> ChosenApp(o.getString("id"), o.getString("label")) } }
        }.getOrDefault(emptyList())
    }
}
