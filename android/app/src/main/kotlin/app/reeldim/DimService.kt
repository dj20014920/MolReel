package app.reeldim

import android.accessibilityservice.AccessibilityService
import android.app.KeyguardManager
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.SharedPreferences
import android.content.pm.PackageManager
import android.database.ContentObserver
import android.graphics.PixelFormat
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.view.accessibility.AccessibilityEvent
import androidx.core.content.ContextCompat

/**
 * Sees which app comes to the front (window changes only, never screen content) and, inside a chosen app,
 * holds the screen darker with an invisible 1×1 window that asks for a lower brightness.
 *
 * Measured on a Galaxy Z Flip (One UI 5.1): dimming starts 0.2–0.4 s after the app opens; usage-stats events
 * arrive ~1.7 s late there, which is why this replaced them. Releasing the request gives back exactly the
 * user's own brightness and auto-brightness; the system setting is never written, so a crash cannot leave it dark.
 */
class DimService : AccessibilityService() {
    private lateinit var prefs: Prefs
    private val main = Handler(Looper.getMainLooper())
    private var overlay: View? = null
    /** The window is asking for a lower brightness right now. */
    private var holding = false
    /** Package of the last full app screen seen in front. */
    private var front: String? = null
    /** App in which the user moved the brightness slider: leave the screen to them until another app's screen shows. */
    private var tookOver: String? = null
    /**
     * One provisional dim per app switch: set by an activity event, used by the next starting window. Off after a
     * reconnect (front unknown) so a chosen app's dialogs or floating windows cannot keep dimming on and off.
     */
    private var provisionalArmed = false
    /** The app just left, and when: its late window events must not dim the next screen. */
    private var left: Pair<String, Long>? = null
    private val activities = HashMap<String, Boolean>()
    /** A chosen app whose starting window appeared but whose screen has not yet. */
    private var provisional: String? = null
    private val dropProvisional = Runnable {
        provisional = null
        apply()
    }
    /** Chosen apps that are switched on, cached so a window event does not parse settings. */
    private var targets: Set<String> = emptySet()
    private var activeOrder: List<String> = emptyList()
    private var proOnlyTargets: Set<String> = emptySet()
    private var keywordTargets: Set<String> = emptySet()
    /** When the free Pro week next changes what may dim (a day passes, or it ends): [targets] is rebuilt then, with no setting touched. */
    private var recheckAt = Long.MAX_VALUE
    /** Brightness setting when the screen was dimmed, and when; a later different value is the user's own change. */
    private var dimmedFrom: Pair<Int?, Int?>? = null
    private var dimmedAt = 0L

    private val onScreenState = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    provisional = null
                    main.removeCallbacks(dropProvisional)
                    provisionalArmed = false
                    undim()
                }
                Intent.ACTION_USER_PRESENT -> {
                    val current = front
                    val now = SystemClock.elapsedRealtime()
                    if (current != null &&
                        current in keywordTargets &&
                        KeywordBridge.hasArmedClick(current, now) &&
                        !DimDecider.suppressKeywordAtHome(prefs.pro, System.currentTimeMillis())
                    ) {
                        KeywordBridge.onForegroundClick(current, now)
                    }
                    apply()
                }
            }
        }
    }

    private val onPrefs = SharedPreferences.OnSharedPreferenceChangeListener { _, key ->
        if (key == null || key in RELEVANT_KEYS) {
            val work = Runnable {
                refreshTargets()
                apply()
            }
            if (Looper.myLooper() == Looper.getMainLooper()) work.run() else main.post(work)
        }
    }

    private fun refreshTargets() {
        val off = prefs.offIds
        activeOrder = prefs.apps.map { it.id }.filter { it !in off }
        proOnlyTargets = prefs.proOnlyIds()
        targets = prefs.activeIds()
        keywordTargets = prefs.activeKeywordIds()
        KeywordBridge.pruneToWatched(keywordTargets)
        recheckAt = prefs.pro.nextTrialChange(System.currentTimeMillis()) ?: Long.MAX_VALUE
    }

    private fun onKeywordClick(pkg: String) {
        if (isLocked()) return
        if ((front == pkg || provisional == pkg) && pkg in keywordTargets) {
            if (DimDecider.suppressKeywordAtHome(prefs.pro, System.currentTimeMillis())) return
            if (KeywordBridge.onForegroundClick(pkg, SystemClock.elapsedRealtime())) {
                if (tookOver == pkg) tookOver = null
                apply()
            }
        }
    }

    private val onBrightness = object : ContentObserver(main) {
        override fun onChange(selfChange: Boolean) {
            // Our window never writes the setting. A value that differs from the one we dimmed from, once the
            // override has settled, is the user's own slider: leave the screen to them for this visit.
            if (!holding || SystemClock.elapsedRealtime() - dimmedAt < SETTLE_MS) return
            checkTakeOver()
        }
    }

    /** Also run once when the settle time ends, so a slider moved in the first second is not missed. */
    private val checkAfterSettle = Runnable { checkTakeOver() }

    private fun checkTakeOver() {
        if (!holding || readSetting() == dimmedFrom) return
        tookOver = provisional ?: front
        undim()
    }

    override fun onServiceConnected() {
        prefs = Prefs(this)
        refreshTargets()
        prefs.listen(onPrefs)
        KeywordBridge.setClickListener { pkg -> main.post { onKeywordClick(pkg) } }
        HomeMode.sync(this) // geofences are dropped on reboot; the service starts with the phone
        ContextCompat.registerReceiver(
            this,
            onScreenState,
            IntentFilter().apply {
                addAction(Intent.ACTION_SCREEN_OFF)
                addAction(Intent.ACTION_USER_PRESENT)
            },
            ContextCompat.RECEIVER_NOT_EXPORTED,
        )
        contentResolver.registerContentObserver(Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS), false, onBrightness)
        contentResolver.registerContentObserver(Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS_MODE), false, onBrightness)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) attach()
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent) {
        if (event.eventType != AccessibilityEvent.TYPE_WINDOW_STATE_CHANGED || !::prefs.isInitialized) return
        if (System.currentTimeMillis() >= recheckAt) {
            refreshTargets()
            DimWidget.refresh(this)
        }
        val pkg = event.packageName?.toString() ?: return
        val cls = event.className?.toString()
        val activity = isActivity(pkg, cls)
        if (activity && isTransientSystemActivity(pkg, cls)) {
            return
        }
        val move = DimRule.onWindow(pkg, activity, targets, prefs.enabled)
        if (move == Move.KEEP) {
            // A cold start shows the app's starting window (not an activity) ~0.05 s after launch and its real
            // screen up to ~1 s later. Dim on the starting window, and take it back if no screen of that app follows.
            val now = SystemClock.elapsedRealtime()
            val justLeft = left?.let { (p, at) -> p == pkg && now - at < LEFT_GRACE_MS } == true
            val modeAllowsProvisional = pkg !in keywordTargets || KeywordBridge.hasArmedClick(pkg, now)
            if (provisionalArmed && pkg in targets && modeAllowsProvisional && pkg != front && !justLeft && !isLocked() &&
                cls == STARTING_WINDOW_CLASS
            ) {
                provisionalArmed = false
                provisional = pkg
                main.removeCallbacks(dropProvisional)
                main.postDelayed(dropProvisional, PROVISIONAL_MS)
                apply()
            }
            return
        }
        provisional = null
        main.removeCallbacks(dropProvisional)
        val now = SystemClock.elapsedRealtime()
        if (pkg != front) {
            front?.let { left = it to now }
            provisionalArmed = true
            if (pkg in keywordTargets) KeywordBridge.onAppEntered(pkg, now) else KeywordBridge.onAppLeft(pkg)
        } else if (pkg in keywordTargets &&
            KeywordBridge.hasArmedClick(pkg, now) &&
            !isLocked() &&
            !DimDecider.suppressKeywordAtHome(prefs.pro, System.currentTimeMillis())
        ) {
            KeywordBridge.onAppEntered(pkg, now)
        }
        if (pkg != tookOver) tookOver = null
        front = pkg
        apply()
    }

    /** Brings the screen in line with the app in front (or just starting) and the current settings. */
    private fun apply() {
        val pkg = provisional ?: front
        val nowElapsed = SystemClock.elapsedRealtime()
        val nowWall = System.currentTimeMillis()
        // Nothing happens before the user agreed to the in-app disclosure, even if the service was switched on
        // straight from Settings (Play policy: consent before access).
        val wanted = if (pkg != null && pkg != tookOver && prefs.consented && !isLocked()) {
            DimDecider.shouldDim(
                enabled = prefs.enabled,
                activeIds = activeOrder,
                appId = pkg,
                mode = prefs.modeOf(pkg),
                pro = prefs.pro,
                nowMs = nowWall,
                proOnlyIds = proOnlyTargets,
                keywordSessionActive = KeywordBridge.isSessionActive(pkg) || KeywordBridge.hasArmedClick(pkg, nowElapsed),
                hasKeywords = prefs.keywordsOf(pkg).isNotEmpty(),
            )
        } else {
            false
        }
        val level = if (wanted) DimRule.level(readSetting().first, maxSetting, prefs.strength) else null
        if (level == null) undim() else dim(level)
    }

    /**
     * The 1×1 window stays attached while the service runs and only its brightness changes. A window added during an
     * app-launch animation was measured to take effect up to 2.3 s late on One UI; changing an attached window's
     * brightness relayouts it at once. Before Android 12 an always-present window of another app can mark touches
     * as partially obscured, so there it is attached only while dimming.
     */
    private fun attach(): View? {
        overlay?.takeIf { it.parent != null }?.let { return it } // parent (ViewRootImpl) is cleared when the system drops the window
        overlay?.let { old -> runCatching { getSystemService(WindowManager::class.java).removeViewImmediate(old) } }
        overlay = null
        val lp = WindowManager.LayoutParams(
            1, 1,
            WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            screenBrightness = WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
        val view = View(this)
        if (runCatching { getSystemService(WindowManager::class.java).addView(view, lp) }.isSuccess) overlay = view
        return overlay
    }

    private fun detach() {
        overlay?.let { runCatching { getSystemService(WindowManager::class.java).removeViewImmediate(it) } }
        overlay = null
    }

    /** Applies the value only if the system took it; a failed update is retried on a fresh window. */
    private fun setWindowBrightness(value: Float): Boolean {
        repeat(2) {
            val view = attach() ?: return false
            val current = view.layoutParams as WindowManager.LayoutParams
            if (current.screenBrightness == value) return true
            val next = WindowManager.LayoutParams().apply { copyFrom(current); screenBrightness = value }
            if (runCatching { getSystemService(WindowManager::class.java).updateViewLayout(view, next) }.isSuccess) return true
            detach()
        }
        return false
    }

    private fun dim(level: Float) {
        val wasHolding = holding
        holding = setWindowBrightness(level)
        if (holding && !wasHolding) {
            dimmedFrom = readSetting()
            dimmedAt = SystemClock.elapsedRealtime()
            main.removeCallbacks(checkAfterSettle)
            main.postDelayed(checkAfterSettle, SETTLE_MS)
        }
    }

    private fun undim() {
        if (!holding) return
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) detach()
        else if (!setWindowBrightness(WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE)) detach()
        holding = false
    }

    private fun readSetting(): Pair<Int?, Int?> = Pair(
        runCatching { Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS) }.getOrNull(),
        runCatching { Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE) }.getOrNull(),
    )

    /** Top of the brightness setting's scale: 255 on most phones, larger on some. */
    private val maxSetting: Int by lazy {
        val id = android.content.res.Resources.getSystem().getIdentifier("config_screenBrightnessSettingMaximum", "integer", "android")
        runCatching { android.content.res.Resources.getSystem().getInteger(id) }.getOrNull()?.takeIf { it > 0 } ?: 255
    }

    /** A full app screen, as opposed to the shade, a keyboard or a dialog. Unknown/hidden packages count as not. */
    private fun isActivity(pkg: String, cls: String?): Boolean {
        if (cls == null) return false
        return activities.getOrPut("$pkg/$cls") {
            try {
                packageManager.getActivityInfo(ComponentName(pkg, cls), 0)
                true
            } catch (_: PackageManager.NameNotFoundException) {
                false
            }
        }
    }

    private fun isLocked(): Boolean =
        getSystemService(KeyguardManager::class.java)?.isKeyguardLocked == true

    private fun isTransientSystemActivity(pkg: String, cls: String?): Boolean {
        if (pkg == "com.android.permissioncontroller" || pkg == "com.google.android.permissioncontroller") return true
        if (pkg == "android" && cls != null && ("ResolverActivity" in cls || "ChooserActivity" in cls)) return true
        if (pkg == "com.android.systemui" && cls != null && "PipMenuActivity" in cls) return true
        return false
    }

    override fun onInterrupt() = Unit

    override fun onDestroy() {
        KeywordBridge.setClickListener(null)
        main.removeCallbacks(dropProvisional)
        main.removeCallbacks(checkAfterSettle)
        runCatching { unregisterReceiver(onScreenState) }
        undim()
        detach()
        if (::prefs.isInitialized) prefs.stopListening(onPrefs)
        contentResolver.unregisterContentObserver(onBrightness)
        super.onDestroy()
    }

    companion object {
        private const val SETTLE_MS = 1_000L
        private const val PROVISIONAL_MS = 3_000L
        private const val LEFT_GRACE_MS = 1_500L
        /** Measured on One UI 5.1 for Instagram and Chrome cold starts. */
        private const val STARTING_WINDOW_CLASS = "android.widget.FrameLayout"
        private val RELEVANT_KEYS = setOf(
            Prefs.APPS,
            Prefs.OFF,
            Prefs.ENABLED,
            Prefs.CONSENT,
            Prefs.NOTIFY_CONSENT,
            Prefs.APP_MODES,
            Prefs.APP_KEYWORDS,
            Prefs.PRO,
        )

        fun component(context: Context) = ComponentName(context, DimService::class.java)

        /** On in Settings › Accessibility. */
        fun isOn(context: Context): Boolean {
            val on = Settings.Secure.getString(context.contentResolver, Settings.Secure.ENABLED_ACCESSIBILITY_SERVICES) ?: return false
            val me = component(context)
            return on.split(':').any { ComponentName.unflattenFromString(it) == me }
        }
    }
}
