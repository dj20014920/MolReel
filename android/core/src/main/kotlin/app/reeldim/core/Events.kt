package app.reeldim.core

enum class Classification { REEL_SHARE, NON_REEL, UNKNOWN, GROUP_AMBIGUOUS, NOT_REQUIRED }

enum class RemovalReason { CLICK, CANCEL, CANCEL_ALL, APP_CANCEL, GROUP_SUMMARY_CANCELED, OTHER }

data class NotificationInfo(
    val packageName: String,
    val personalProfile: Boolean,
    /** Local HMAC of the OS notification key, never the raw key. */
    val key: String,
    val generation: Int,
    val classification: Classification,
    val isGroupSummary: Boolean,
    /** Target the notification belongs to. Defaults to the package name for v1 sources. */
    val targetId: String = packageName,
)

data class SettingsPatch(
    val enabled: Boolean? = null,
    val targetBrightness: Double? = null,
    /** Double so that non-integer input can be rejected instead of silently truncated. */
    val iosValidityMs: Double? = null,
    val androidTemporaryManualConsent: Boolean? = null,
    val bannerVisibleMs: Double? = null,
    val targets: List<Target>? = null,
)

sealed class EventKind(val name: String) {
    data object ReelCandidateObserved : EventKind("REEL_CANDIDATE_OBSERVED")
    data class NotificationUpdated(val info: NotificationInfo) : EventKind("NOTIFICATION_UPDATED")
    data class NotificationRemoved(
        val key: String,
        val generation: Int,
        val reason: RemovalReason,
        val targetId: String = "",
    ) : EventKind("NOTIFICATION_REMOVED")
    data class TargetEntryObserved(val targetId: String) : EventKind("TARGET_ENTRY_OBSERVED")
    data class TargetExitObserved(val targetId: String) : EventKind("TARGET_EXIT_OBSERVED")
    /** iOS generic notification trigger: no notification key or content is available. */
    data class TargetNotificationObserved(val targetId: String) : EventKind("TARGET_NOTIFICATION_OBSERVED")
    /** iOS banner window ended; restores only if the session id still matches. */
    data class NotificationWindowEnded(val sessionId: String) : EventKind("NOTIFICATION_WINDOW_ENDED")
    /** End exactly one iOS banner lease. Delayed tokens cannot end a newer window. */
    data class NotificationWindowLeaseEnded(val windowId: String) : EventKind("NOTIFICATION_WINDOW_LEASE_ENDED")
    data object OtherAppForegroundConfirmed : EventKind("OTHER_APP_FOREGROUND_CONFIRMED")
    data object ScreenLockObserved : EventKind("SCREEN_LOCK_OBSERVED")
    data class SettingsChanged(val patch: SettingsPatch) : EventKind("SETTINGS_CHANGED")
    data class CapabilityChanged(val readiness: Readiness, val reason: String?) : EventKind("CAPABILITY_CHANGED")
    data class BrightnessObserved(val sessionId: String, val purpose: ReadPurpose, val observation: BrightnessReading?) : EventKind("BRIGHTNESS_OBSERVED")
    data class ExternalSettingChangeObserved(val observation: BrightnessReading) : EventKind("EXTERNAL_SETTING_CHANGE_OBSERVED")
    data class SnapshotPersisted(val opId: String) : EventKind("SNAPSHOT_PERSISTED")
    data class SnapshotPersistFailed(val opId: String) : EventKind("SNAPSHOT_PERSIST_FAILED")
    data class JournalPersisted(val opId: String) : EventKind("JOURNAL_PERSISTED")
    data class JournalPersistFailed(val opId: String) : EventKind("JOURNAL_PERSIST_FAILED")
    data class OperationIssued(val opId: String) : EventKind("OPERATION_ISSUED")
    data class OperationVerified(val opId: String, val observation: BrightnessReading) : EventKind("OPERATION_VERIFIED")
    data class OperationFailedNoEffect(val opId: String, val observation: BrightnessReading?) : EventKind("OPERATION_FAILED_NO_EFFECT")
    data class OperationIndeterminate(val opId: String) : EventKind("OPERATION_INDETERMINATE")
    /** foregroundTarget: a target id, "" for a known non-target app, or null when unknown. */
    data class ProcessRestarted(val foregroundTarget: String?) : EventKind("PROCESS_RESTARTED")
    data object ClockDiscontinuity : EventKind("CLOCK_DISCONTINUITY")
    data object TimeAdvanced : EventKind("TIME_ADVANCED")
    data object ManualRestoreRequested : EventKind("MANUAL_RESTORE_REQUESTED")
    data object RecoveryDismissed : EventKind("RECOVERY_DISMISSED")
    data object DataResetRequested : EventKind("DATA_RESET_REQUESTED")

    companion object {
        /** v1 scenario/app compatibility aliases; they reduce to the same target-scoped events. */
        val InstagramEntryObserved: EventKind get() = TargetEntryObserved(INSTAGRAM_TARGET_ID)
        val InstagramExitObserved: EventKind get() = TargetExitObserved(INSTAGRAM_TARGET_ID)

        fun ProcessRestarted(instagramForeground: Boolean?): EventKind = ProcessRestarted(
            foregroundTarget = when (instagramForeground) {
                true -> INSTAGRAM_TARGET_ID
                false -> NO_TARGET
                null -> null
            },
        )
    }
}

/** `at` is continuous monotonic milliseconds within `epoch` (boot session). */
data class Event(val kind: EventKind, val at: Long, val epoch: String, val installationId: String)

sealed class Command {
    data class ReadBrightness(val sessionId: String, val purpose: ReadPurpose) : Command()
    data class PersistSnapshot(val opId: String, val sessionId: String, val baseline: BrightnessReading) : Command()
    data class PersistJournal(val opId: String, val sessionId: String) : Command()

    /**
     * Executor must dispatch OPERATION_ISSUED inside its store transaction and write only
     * when that dispatch returns WRITE_* commands for this opId.
     */
    data class IssueOperation(val opId: String) : Command()
    data class WriteBrightness(val opId: String, val level: Int) : Command()
    data class WriteAutoBrightnessMode(val opId: String, val mode: BrightnessMode) : Command()
    data class ShowRecoveryStatus(val reason: String) : Command()
    data class RecordDiagnostic(val code: String, val sessionId: String?) : Command()
    data object WipeRuntimeData : Command()

    val isOsWrite: Boolean get() = this is WriteBrightness || this is WriteAutoBrightnessMode
}
