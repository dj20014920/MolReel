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
 * Runs inside the notification-listener process; no foreground service is assumed (01 §5.5, TC-AND-017).
 */
class ForegroundWatcher(private val context: Context, private val engine: Engine) {
    private val handler = Handler(Looper.getMainLooper())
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
    private var pendingEntry: String? = null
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

    private val screenReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, intent: Intent) {
            when (intent.action) {
                Intent.ACTION_SCREEN_OFF -> {
                    screenOn = false
                    handler.removeCallbacks(tick)
                    engine.dispatch(EventKind.ScreenLockObserved)
                    lockReported = true
                }
                Intent.ACTION_SCREEN_ON -> {
                    screenOn = true
                    if (running) {
                        resetTracking()
                        handler.post(tick)
                    }
                }
            }
        }
    }

    fun onState(state: RuntimeState) {
        lastState = state
        val session = state.session
        val hasSession = session != null && session.state != SessionState.RECOVERY_REQUIRED
        val wants = state.settings.enabled && state.settings.targets.isNotEmpty() &&
            (hasSession || state.readiness == Readiness.READY)
        handler.post {
            if (wants && screenOn) start() else stop()
            replayPendingEntry()
        }
    }

    private fun start() {
        if (running) return
        running = true
        lockReported = false
        resetTracking()
        context.contentResolver.registerContentObserver(
            Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS), false, brightnessObserver,
        )
        context.contentResolver.registerContentObserver(
            Settings.System.getUriFor(Settings.System.SCREEN_BRIGHTNESS_MODE), false, brightnessObserver,
        )
        context.registerReceiver(screenReceiver, IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_SCREEN_ON)
        })
        handler.post(tick)
    }

    private fun stop() {
        if (!running) return
        running = false
        handler.removeCallbacks(tick)
        context.contentResolver.unregisterContentObserver(brightnessObserver)
        runCatching { context.unregisterReceiver(screenReceiver) }
        reported = null
        pendingEntry = null
    }

    private fun resetTracking() {
        // One-shot look at the recent past establishes what is in front right now.
        liveEventsFrom = System.currentTimeMillis()
        lastQuery = liveEventsFrom - LOOKBACK_MS
        foreground = null
        foregroundSince = liveEventsFrom
        reported = null
        pendingEntry = null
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
                UsageEvents.Event.ACTIVITY_RESUMED -> if (e.packageName !in transient && e.packageName != foreground) {
                    foreground = e.packageName
                    foregroundSince = e.timeStamp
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
            pendingEntry = pendingEntry,
            front = foreground,
            frontSince = foregroundSince,
            now = now,
            targets = targetIds,
            sessionTarget = state.session?.targetId,
            hasSession = state.session != null,
            exitConfirmMs = EXIT_CONFIRM_MS,
        )
        reported = transition.reported
        pendingEntry = transition.pendingEntry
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
            replayPendingEntry()
        }

        // Deadlines are evaluated lazily by the reducer; nudge it only when one has actually passed.
        val elapsed = SystemClock.elapsedRealtime()
        val s = (lastState ?: engine.state()).session ?: return
        val deadlinePassed = s.waitingDeadline?.let { elapsed > it } ?: false
        val bannerPassed = s.restoreDeadline?.let { elapsed > it } ?: false
        val issued = s.opId?.let { id -> (lastState ?: engine.state()).journal.firstOrNull { it.opId == id }?.issuedAt }
        val resultOverdue = issued != null && elapsed - issued > tuning.operationResultTimeoutMs
        if (deadlinePassed || bannerPassed || resultOverdue) engine.dispatch(EventKind.TimeAdvanced)
    }

    /** After a target switch, restore the previous session first, then enter the new target once. */
    private fun replayPendingEntry() {
        val pending = pendingEntry ?: return
        val state = engine.state()
        if (state.session != null || foreground != pending) return
        pendingEntry = null
        engine.dispatch(EventKind.TargetEntryObserved(pending), foregroundTargetAtStart = pending)
    }

    private fun markUsageUnavailable(now: Long, readiness: Readiness, reason: String) {
        if (usageUnavailable) return
        usageUnavailable = true
        liveEventsFrom = now
        lastQuery = now
        foreground = null
        reported = null
        pendingEntry = null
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
