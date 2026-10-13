package app.reeldim.engine

import android.app.AppOpsManager
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager
import android.os.Process
import android.provider.Settings
import app.reeldim.core.EventKind
import app.reeldim.core.INSTAGRAM_PACKAGE
import app.reeldim.core.Readiness
import app.reeldim.notify.ReelListener

/** What has to be true before automatic dimming is offered as working (01 §3.1, §5.2). In order. */
enum class Requirement(val code: String) {
    INSTAGRAM("INSTAGRAM_MISSING"),
    NOTIFICATION_ACCESS("NOTIFICATION_ACCESS"),
    WRITE_SETTINGS("WRITE_SETTINGS"),
    USAGE_ACCESS("USAGE_ACCESS"),
    REEL_WORDING("REEL_WORDING"),
    BRIGHTNESS_TEST("BRIGHTNESS_TEST"),
}

object Capability {
    const val TEST_RUN = "TEST"

    fun missing(context: Context, engine: Engine): List<Requirement> = buildList {
        if (!instagramInstalled(context)) add(Requirement.INSTAGRAM)
        if (!notificationAccess(context)) add(Requirement.NOTIFICATION_ACCESS)
        if (!Settings.System.canWrite(context)) add(Requirement.WRITE_SETTINGS)
        if (!usageAccess(context)) add(Requirement.USAGE_ACCESS)
        if (engine.storage.templates().isEmpty()) add(Requirement.REEL_WORDING)
        if (TEST_RUN !in engine.storage.runs() || engine.storage.testSnapshot() != null) add(Requirement.BRIGHTNESS_TEST)
    }

    /**
     * READY needs every requirement plus a connected listener. A listener that was granted but is not
     * connected means detection silently stopped: DEGRADED, never "working" (FR-13).
     */
    fun refresh(context: Context, engine: Engine) {
        val missing = missing(context, engine)
        val (readiness, reason) = when {
            missing.isNotEmpty() -> Readiness.NEEDS_SETUP to missing.joinToString(",") { it.code }
            !ReelListener.connected -> Readiness.DEGRADED to "LISTENER_DISCONNECTED"
            else -> Readiness.READY to null
        }
        val current = engine.state()
        if (current.readiness != readiness || current.readinessReason != reason) {
            engine.dispatch(EventKind.CapabilityChanged(readiness, reason))
        }
    }

    private fun instagramInstalled(context: Context) = try {
        context.packageManager.getPackageInfo(INSTAGRAM_PACKAGE, 0)
        true
    } catch (_: PackageManager.NameNotFoundException) {
        false
    }

    private fun notificationAccess(context: Context): Boolean =
        context.getSystemService(NotificationManager::class.java)
            .isNotificationListenerAccessGranted(ComponentName(context, ReelListener::class.java))

    fun usageAccess(context: Context): Boolean {
        val ops = context.getSystemService(AppOpsManager::class.java)
        return ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName) ==
            AppOpsManager.MODE_ALLOWED
    }
}
