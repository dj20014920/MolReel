package app.reeldim.engine

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.IBinder
import app.reeldim.R
import app.reeldim.ReelDimApplication
import app.reeldim.core.RuntimeState
import app.reeldim.core.EventKind
import app.reeldim.core.Readiness
import app.reeldim.ui.MainActivity

/** User-started monitoring. START_STICKY enables recovery when Android restarts a killed process. */
class MonitoringService : Service() {
    private val engine get() = (application as ReelDimApplication).engine
    private lateinit var watcher: ForegroundWatcher
    private val onState: (RuntimeState) -> Unit = { state ->
        watcher.onState(state)
        if ((!state.settings.enabled || state.settings.targets.none { it.entry || it.notification || it.verifiedWording }) &&
            state.session == null) stopSelf()
    }

    override fun onCreate() {
        super.onCreate()
        val manager = getSystemService(NotificationManager::class.java)
        manager.createNotificationChannel(NotificationChannel(CHANNEL, getString(R.string.monitoring_channel), NotificationManager.IMPORTANCE_LOW))
        val open = PendingIntent.getActivity(this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val notification = Notification.Builder(this, CHANNEL)
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .setContentTitle(getString(R.string.app_name))
            .setContentText(getString(R.string.monitoring_notification))
            .setContentIntent(open).setOngoing(true).setOnlyAlertOnce(true).build()
        if (Build.VERSION.SDK_INT >= 34) startForeground(ID, notification, ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE)
        else startForeground(ID, notification)
        connected = true
        watcher = ForegroundWatcher(this, engine)
        engine.addListener(onState)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Explicit starts can occur during an active preview; only sticky process recovery owns this path.
        if (intent == null) engine.restoreBrightnessTest()
        Capability.refresh(this, engine)
        onState(engine.state())
        return START_STICKY
    }

    override fun onDestroy() {
        connected = false
        engine.removeListener(onState)
        watcher.close()
        engine.dispatch(EventKind.CapabilityChanged(Readiness.DEGRADED, "MONITORING_STOPPED"))
        Capability.refresh(this, engine)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    companion object {
        private const val CHANNEL = "app-monitoring"
        private const val ID = 71
        @Volatile var connected = false
            private set

        /** Call only from a visible activity/user action, never a background notification callback. */
        fun start(context: Context): Boolean {
            if (connected) return true
            return runCatching { context.startForegroundService(Intent(context, MonitoringService::class.java)); true }.getOrDefault(false)
        }
    }
}
