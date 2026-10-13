package app.reeldim.engine

import android.app.KeyguardManager
import android.app.usage.UsageEvents
import android.app.usage.UsageStatsManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.database.ContentObserver
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import app.reeldim.core.EventKind
import app.reeldim.core.INSTAGRAM_PACKAGE
import app.reeldim.core.RuntimeState
import app.reeldim.core.SessionState
import app.reeldim.core.Tuning

/**
 * App-level foreground tracking from usage events, active only while a session exists (01 §5.5):
 * 250 ms queries, exit after another app holds the foreground for 500 ms. IDLE/ARMED never poll (TC-SYS-005).
 * Runs inside the notification listener's process; no foreground service is assumed (01 §5.5, TC-AND-017).
 */
class ForegroundWatcher(private val context: Context, private val engine: Engine) {
    private val handler = Handler(Looper.getMainLooper())
    private val usage = context.getSystemService(UsageStatsManager::class.java)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)
    private val tuning = Tuning()
    private var running = false
    private var lastQuery = 0L
    private var liveEventsFrom = 0L
    private var foreground: String? = null
    private var foregroundSince = 0L
    private var reported: String? = null

    /** The notification shade comes and goes above Instagram without meaning "left Instagram" (TC-AND-015). */
    private val transient = setOf("com.android.systemui")

    private val tick = object : Runnable {
        override fun run() {
            if (!running) return
            poll()
            handler.postDelayed(this, POLL_MS)
        }
    }

    private val brightnessObserver = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) {
            // Our own writes echo here too; the reducer compares with what it applied, so only real changes release ownership.
            engine.readBrightness()?.let { engine.dispatch(EventKind.ExternalSettingChangeObserved(it)) }
        }
    }

    private val screenOff = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) {
            engine.dispatch(EventKind.ScreenLockObserved)
        }
    }

    fun onState(state: RuntimeState) {
        val active = state.session?.state.let { it != null && it != SessionState.RECOVERY_REQUIRED }
        handler.post { if (active) start() else stop() }
    }

    private fun start() {
        if (running) return
        running = true
        // One-shot look at the recent past establishes what is in front right now.
        liveEventsFrom = System.currentTimeMillis()
        lastQuery = liveEventsFrom - LOOKBACK_MS
        foreground = null
        reported = null
        context.contentResolver.registerContentObserver(Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS), false, brightnessObserver)
        context.contentResolver.registerContentObserver(Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS_MODE), false, brightnessObserver)
        context.registerReceiver(screenOff, IntentFilter(Intent.ACTION_SCREEN_OFF))
        handler.post(tick)
    }

    private fun stop() {
        if (!running) return
        running = false
        handler.removeCallbacks(tick)
        context.contentResolver.unregisterContentObserver(brightnessObserver)
        context.unregisterReceiver(screenOff)
    }

    private fun poll() {
        if (keyguard.isKeyguardLocked) {
            engine.dispatch(EventKind.ScreenLockObserved)
            return
        }
        // Usage events are stamped with wall-clock time; never let a backward clock step invert the window.
        val now = maxOf(System.currentTimeMillis(), lastQuery)
        val events = usage.queryEvents(lastQuery, now)
        lastQuery = now
        val e = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            when (e.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> if (e.packageName !in transient && e.packageName != foreground) {
                    foreground = e.packageName
                    foregroundSince = e.timeStamp
                }
                // Lookback is for foreground reconstruction, not replaying old locks into a new session.
                UsageEvents.Event.KEYGUARD_SHOWN -> if (isLiveLockEvent(e.timeStamp, liveEventsFrom)) {
                    engine.dispatch(EventKind.ScreenLockObserved)
                }
            }
        }
        val front = foreground
        if (front == INSTAGRAM_PACKAGE && reported != INSTAGRAM_PACKAGE) {
            reported = INSTAGRAM_PACKAGE
            engine.dispatch(EventKind.InstagramEntryObserved)
        } else if (front != null && front != INSTAGRAM_PACKAGE && reported != front && now - foregroundSince >= EXIT_CONFIRM_MS) {
            reported = front
            engine.dispatch(EventKind.OtherAppForegroundConfirmed)
        }
        // Deadlines are evaluated lazily by the reducer; nudge it only when one has actually passed.
        val state = engine.state()
        val s = state.session ?: return
        val elapsed = SystemClock.elapsedRealtime()
        val deadlinePassed = s.waitingDeadline?.let { elapsed > it } ?: false
        val issued = s.opId?.let { id -> state.journal.firstOrNull { it.opId == id }?.issuedAt }
        val resultOverdue = issued != null && elapsed - issued > tuning.operationResultTimeoutMs
        if (deadlinePassed || resultOverdue) engine.dispatch(EventKind.TimeAdvanced)
    }

    private companion object {
        const val POLL_MS = 250L
        const val EXIT_CONFIRM_MS = 500L
        const val LOOKBACK_MS = 10 * 60 * 1000L
    }
}

internal fun isLiveLockEvent(eventWallMs: Long, watchStartedWallMs: Long): Boolean =
    eventWallMs >= watchStartedWallMs
