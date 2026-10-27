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
import android.os.HandlerThread
import android.os.PowerManager
import android.os.SystemClock
import android.provider.Settings
import app.reeldim.core.EventKind
import app.reeldim.core.NO_TARGET
import app.reeldim.core.Readiness
import app.reeldim.core.RuntimeState
import app.reeldim.core.SessionState
import app.reeldim.core.Tuning

/**
 * App-level foreground tracking from usage events.
 *
 * Idle watching is what makes "dim when I open the app" possible for arbitrary targets, so this now runs while the
 * feature is enabled (1 s idle, 250 ms during a session) instead of only during a session. Polling stops when the
 * feature is off, no target is selected, the screen is off, or readiness is not READY.
 *
 * Owned by the user-started MonitoringService, independently of notification access.
 */
class ForegroundWatcher(private val context: Context, private val engine: Engine) {
    private val thread = HandlerThread("reeldim-foreground").apply { start() }
    private val handler = Handler(thread.looper)
    private val usage = context.getSystemService(UsageStatsManager::class.java)
    private val keyguard = context.getSystemService(KeyguardManager::class.java)
    private val power = context.getSystemService(PowerManager::class.java)
    private val tuning = Tuning()

    private var running = false
    private var screenOn = true
    private var lockReported = false
    private var lastQuery = 0L
    private var liveEventsFrom = 0L
    private var foreground: String? = null
    private var foregroundSince = 0L
    private var reported: String? = null
    private var usageUnavailable = false
    @Volatile private var lastState: RuntimeState? = null

    /** The shade comes and goes above an app without meaning "left" (TC-AND-015). */
    private val transient = setOf("com.android.systemui")

    private val tick = object : Runnable {
        override fun run() {
            if (!running) return
            poll()
            if (!running) return
            handler.postDelayed(this, if (lastState?.session != null) ACTIVE_POLL_MS else IDLE_POLL_MS)
        }
    }

    private val brightnessObserver = object : ContentObserver(handler) {
        override fun onChange(selfChange: Boolean) {
            // Our own writes echo here too; the reducer compares with what it applied, so only real changes release ownership.
            engine.readBrightness()?.let { engine.dispatch(EventKind.ExternalSettingChangeObserved(it)) }
        }
    }

    private var receiverRegistered = false

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenOn = false
                    stopPolling()
                    engine.dispatch(EventKind.ScreenLockObserved)
                    lockReported = true
                }
                Intent.ACTION_SCREEN_ON -> {
                    screenOn = true
                    lockReported = false
                    if (wanted(lastState)) {
                        resetTracking()
                        startPolling()
                    }
                }
            }
        }
    }

    fun onState(state: RuntimeState) {
        lastState = state
        val wants = wanted(state)
        handler.post {
            if (wants) {
                ensureReceiver()
                if (power?.isInteractive != false) startPolling() else stopPolling()
            } else {
                stopPolling()
                releaseReceiver()
            }
        }
    }

    fun close() {
        handler.post {
            stopPolling()
            releaseReceiver()
            thread.quitSafely()
        }
    }

    private fun wanted(state: RuntimeState?): Boolean {
        state ?: return false
        val session = state.session
        val hasSession = session != null && session.state != SessionState.RECOVERY_REQUIRED
        return state.settings.enabled && state.settings.targets.isNotEmpty() &&
            (hasSession || state.readiness == Readiness.READY)
    }

    /** The receiver must stay registered while the feature is enabled so screen-on can resume polling. */
    private fun ensureReceiver() {
        if (receiverRegistered) return
        receiverRegistered = true
        context.registerReceiver(screenReceiver, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
        })
    }

    private fun releaseReceiver() {
        if (!receiverRegistered) return
        receiverRegistered = false
        runCatching { context.unregisterReceiver(screenReceiver) }
    }

    private fun startPolling() {
        if (running) return
        running = true
        screenOn = true
        lockReported = false
        resetTracking()
        context.contentResolver.registerContentObserver(
            Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS), false, brightnessObserver,
        )
        context.contentResolver.registerContentObserver(
            Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS_MODE), false, brightnessObserver,
        )
        handler.post(tick)
    }

    private fun stopPolling() {
        if (!running) return
        running = false
        handler.removeCallbacks(tick)
        runCatching { context.contentResolver.unregisterContentObserver(brightnessObserver) }
        reported = null
    }

    private fun resetTracking() {
        // One-shot look at the recent past establishes what is in front right now.
        liveEventsFrom = System.currentTimeMillis()
        lastQuery = liveEventsFrom - LOOKBACK_MS
        foreground = null
        foregroundSince = liveEventsFrom
        reported = null
    }

    private fun poll() {
        if (!screenOn || power?.isInteractive == false) return
        if (keyguard?.isKeyguardLocked == true) {
            if (!lockReported) {
                lockReported = true
                engine.dispatch(EventKind.ScreenLockObserved)
            }
            return
        }
        lockReported = false

        val now = maxOf(System.currentTimeMillis(), lastQuery)
        if (!runCatching { Capability.usageAccess(context) }.getOrDefault(false)) {
            markUsageUnavailable(now, Readiness.NEEDS_SETUP, "USAGE_ACCESS")
            return
        }
        val recovered = usageUnavailable
        if (recovered) {
            usageUnavailable = false
            resetTracking()
            lastQuery = maxOf(0L, now - LOOKBACK_MS)
        }
        val events = try {
            usage.queryEvents(lastQuery, now)
        } catch (_: RuntimeException) {
            markUsageUnavailable(now, Readiness.DEGRADED, "USAGE_QUERY_FAILED")
            return
        }
        lastQuery = now
        if (recovered) Capability.refresh(context, engine)

        val e = UsageEvents.Event()
        while (events.hasNextEvent()) {
            events.getNextEvent(e)
            when (e.eventType) {
                UsageEvents.Event.ACTIVITY_RESUMED -> {
                    val packageName = e.packageName
                    if (!packageName.isNullOrEmpty() && packageName !in transient && packageName != foreground) {
                        foreground = packageName
                        foregroundSince = e.timeStamp
                    }
                }
                // Lookback is for foreground reconstruction, not replaying old locks into a new session.
                UsageEvents.Event.KEYGUARD_SHOWN -> if (isLiveLockEvent(e.timeStamp, liveEventsFrom) && !lockReported) {
                    lockReported = true
                    engine.dispatch(EventKind.ScreenLockObserved)
                }
            }
        }

        val state = lastState ?: engine.state()
        val targetIds = state.settings.targets.map { it.id }.toSet()
        val transition = ForegroundPolicy.transitions(
            reported = reported,
            front = foreground,
            frontSince = foregroundSince,
            now = now,
            targets = targetIds,
            exitConfirmMs = EXIT_CONFIRM_MS,
        )
        reported = transition.reported
        if (transition.events.isNotEmpty()) {
            for (item in transition.events) {
                when (item) {
                    is ForegroundEvent.TargetEntry -> engine.dispatch(
                        EventKind.TargetEntryObserved(item.targetId),
                        foregroundTargetAtStart = foreground ?: NO_TARGET,
                    )
                    ForegroundEvent.OtherApp -> engine.dispatch(
                        EventKind.OtherAppForegroundConfirmed,
                        foregroundTargetAtStart = foreground ?: NO_TARGET,
                    )
                }
            }
        }

        // Deadlines are evaluated lazily by the reducer; nudge it only when one has actually passed.
        val elapsed = SystemClock.elapsedRealtime()
        val current = lastState ?: engine.state()
        val s = current.session ?: return
        val deadlinePassed = s.waitingDeadline?.let { elapsed > it } ?: false
        val bannerPassed = current.notificationWindows.minOfOrNull { it.deadlineAt }?.let { elapsed > it } ?: false
        val issued = s.opId?.let { id -> (lastState ?: engine.state()).journal.firstOrNull { it.opId == id }?.issuedAt }
        val resultOverdue = issued != null && elapsed - issued > tuning.operationResultTimeoutMs
        if (deadlinePassed || bannerPassed || resultOverdue) engine.dispatch(EventKind.TimeAdvanced)
    }

    private fun markUsageUnavailable(now: Long, readiness: Readiness, reason: String) {
        if (usageUnavailable) return
        usageUnavailable = true
        liveEventsFrom = now
        lastQuery = now
        foreground = null
        reported = null
        engine.dispatch(EventKind.CapabilityChanged(readiness, reason))
    }

    private companion object {
        const val IDLE_POLL_MS = 1_000L
        const val ACTIVE_POLL_MS = 250L
        const val EXIT_CONFIRM_MS = 500L
        const val LOOKBACK_MS = 10 * 60 * 1000L
    }
}

internal fun isLiveLockEvent(eventWallMs: Long, watchStartedWallMs: Long): Boolean =
    eventWallMs >= watchStartedWallMs
