package app.reeldim.engine

import android.app.AppOpsManager
import android.app.NotificationManager
import android.app.usage.UsageStatsManager
import android.content.ComponentName
import android.content.Context
import android.os.Process
import android.provider.Settings
import app.reeldim.ReelDimApplication
import app.reeldim.core.EventKind
import app.reeldim.core.Readiness
import app.reeldim.notify.ReelListener
import app.reeldim.notify.TargetNotificationListener

/** What has to be true before automatic dimming is offered as working (01 §3.1, §5.2). In order. */
enum class Requirement(val code: String) {
    TARGETS("TARGETS"),
    NOTIFICATION_ACCESS("NOTIFICATION_ACCESS"),
    MONITORING("MONITORING"),
    WRITE_SETTINGS("WRITE_SETTINGS"),
    USAGE_ACCESS("USAGE_ACCESS"),
    VERIFIED_WORDING("VERIFIED_WORDING"),
    SENDER_SELECTION("SENDER_SELECTION"),
    BRIGHTNESS_TEST("BRIGHTNESS_TEST"),
    ENVIRONMENT_REVALIDATION("ENVIRONMENT_REVALIDATION"),
    ENVIRONMENT_CONTEXT("ENVIRONMENT_CONTEXT"),
}

object Capability {
    const val TEST_RUN = "TEST"

    private data class EnvironmentCheck(val context: EnvironmentContext?, val observation: EnvironmentObservation)

    fun missing(context: Context, engine: Engine): List<Requirement> {
        val environment = checkEnvironment(context, engine)
        val missing = missing(context, engine, environment)
        updateReadiness(context, engine, environment, missing)
        return missing
    }

    private fun missing(context: Context, engine: Engine, environment: EnvironmentCheck): List<Requirement> = buildList {
        val state = engine.state()
        val targets = state.settings.targets.filter { it.entry || it.notification || it.verifiedWording }
        val verified = targets.any { it.verifiedWording }
        if (targets.isEmpty()) add(Requirement.TARGETS)
        if (targets.any { it.notification || it.verifiedWording } && !notificationAccess(context)) add(Requirement.NOTIFICATION_ACCESS)
        if (targets.isNotEmpty() && !MonitoringService.connected) add(Requirement.MONITORING)
        if ((targets.isNotEmpty() || state.session != null || engine.testSnapshot() != null) && !Settings.System.canWrite(context)) add(Requirement.WRITE_SETTINGS)
        // Even notification-only sessions need exit observation after a notification tap.
        if (targets.isNotEmpty() && !usageAccess(context)) add(Requirement.USAGE_ACCESS)
        val current = environment.context
        if (current == null || environment.observation == EnvironmentObservation.UNAVAILABLE) {
            add(Requirement.ENVIRONMENT_CONTEXT)
        }
        if (verified) {
            val verifiedTemplates = if (current == null) emptyList() else engine.templates(current).filter { it.verified }
            if (verifiedTemplates.isEmpty()) add(Requirement.VERIFIED_WORDING)
            val selection = engine.senderSelection()
            if (selection.selectedOnly && selection.sender == null) add(Requirement.SENDER_SELECTION)
        }
        if ((verified && (current == null || !engine.hasBrightnessTestRun(current))) || engine.testSnapshot() != null) {
            add(Requirement.BRIGHTNESS_TEST)
        }
        // Generic writes verify themselves; manual wording/test evidence belongs to the legacy preset.
        if (verified && environment.observation in REVALIDATION_OBSERVATIONS) add(Requirement.ENVIRONMENT_REVALIDATION)
    }

    /**
     * READY needs every requirement plus a connected listener. A listener that was granted but is not
     * connected means detection silently stopped: DEGRADED, never "working" (FR-13).
     */
    fun refresh(context: Context, engine: Engine): EnvironmentObservation {
        val environment = checkEnvironment(context, engine)
        val missing = missing(context, engine, environment)
        updateReadiness(context, engine, environment, missing)
        return environment.observation
    }

    private fun updateReadiness(
        context: Context,
        engine: Engine,
        environment: EnvironmentCheck,
        missing: List<Requirement>,
    ) {
        val (readiness, reason) = when {
            !engine.hasReliableInstallationIdentity() -> Readiness.UNSUPPORTED to "INSTALL_IDENTITY_UNAVAILABLE"
            !engine.hasReliableBootIdentity() -> Readiness.UNSUPPORTED to "BOOT_IDENTITY_UNAVAILABLE"
            (context.applicationContext as? ReelDimApplication)?.hasReliableNotificationKey != true ->
                Readiness.UNSUPPORTED to "NOTIFICATION_KEY_UNAVAILABLE"
            engine.persistenceUnavailable -> Readiness.DEGRADED to "RUNTIME_STORE_UNAVAILABLE"
            environment.context == null -> Readiness.UNSUPPORTED to "ENVIRONMENT_CONTEXT_UNAVAILABLE"
            environment.observation == EnvironmentObservation.UNAVAILABLE -> Readiness.DEGRADED to "RUNTIME_STORE_UNAVAILABLE"
            environment.observation in REVALIDATION_OBSERVATIONS &&
                engine.state().settings.targets.any { it.verifiedWording } ->
                Readiness.NEEDS_SETUP to "ENVIRONMENT_REVALIDATION_REQUIRED"
            missing.isNotEmpty() -> Readiness.NEEDS_SETUP to missing.joinToString(",") { it.code }
            !usageQueryWorks(context) -> Readiness.DEGRADED to "USAGE_QUERY_FAILED"
            engine.state().settings.targets.any { it.notification || it.verifiedWording } &&
                !TargetNotificationListener.connected -> Readiness.DEGRADED to "LISTENER_DISCONNECTED"
            else -> Readiness.READY to null
        }
        val current = engine.state()
        if (current.readiness != readiness || current.readinessReason != reason) {
            engine.dispatch(EventKind.CapabilityChanged(readiness, reason))
        }
    }

    private fun checkEnvironment(context: Context, engine: Engine): EnvironmentCheck {
        val current = AndroidEnvironmentContext.capture(context, engine.installationId)
            ?: return EnvironmentCheck(null, EnvironmentObservation.UNAVAILABLE)
        val requireTemplates = engine.state().settings.targets.any { it.verifiedWording }
        var observation = engine.observeEnvironment(current)
        if (observation in REVALIDATION_OBSERVATIONS && !engine.persistenceUnavailable) {
            val currentBrightnessTest = engine.hasBrightnessTestRun(current)
            val templatesReady = !requireTemplates || engine.templates(current).any { it.verified }
            if (templatesReady && currentBrightnessTest && engine.testSnapshot() == null &&
                engine.completeEnvironmentRevalidation(current, requireTemplates)
            ) {
                observation = engine.observeEnvironment(current)
            }
        }
        return EnvironmentCheck(current, observation)
    }

    private fun notificationAccess(context: Context): Boolean =
        context.getSystemService(NotificationManager::class.java)
            .isNotificationListenerAccessGranted(ComponentName(context, ReelListener::class.java))

    fun usageAccess(context: Context): Boolean {
        return try {
            val ops = context.getSystemService(AppOpsManager::class.java)
            ops.unsafeCheckOpNoThrow(AppOpsManager.OPSTR_GET_USAGE_STATS, Process.myUid(), context.packageName) ==
                AppOpsManager.MODE_ALLOWED
        } catch (_: RuntimeException) {
            false
        }
    }

    private fun usageQueryWorks(context: Context): Boolean = try {
        val now = System.currentTimeMillis()
        context.getSystemService(UsageStatsManager::class.java).queryEvents(now - 1, now)
        true
    } catch (_: RuntimeException) {
        false
    }

    private val REVALIDATION_OBSERVATIONS = setOf(
        EnvironmentObservation.CHANGED,
        EnvironmentObservation.REVALIDATION_PENDING,
        EnvironmentObservation.LEGACY_UNVERIFIABLE,
    )
}
