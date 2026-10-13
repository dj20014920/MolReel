package app.reeldim.core

enum class Classification { REEL_SHARE, NON_REEL, UNKNOWN, GROUP_AMBIGUOUS }

enum class RemovalReason { CLICK, CANCEL, CANCEL_ALL, APP_CANCEL, GROUP_SUMMARY_CANCELED, OTHER }

data class NotificationInfo(
    val packageName: String,
    val personalProfile: Boolean,
    /** Local HMAC of the OS notification key, never the raw key. */
    val key: String,
    val generation: Int,
    val classification: Classification,
    val isGroupSummary: Boolean,
)

data class SettingsPatch(
    val enabled: Boolean? = null,
    val targetBrightness: Double? = null,
    /** Double so that non-integer input can be rejected instead of silently truncated. */
    val iosValidityMs: Double? = null,
    val androidTemporaryManualConsent: Boolean? = null,
)

sealed class EventKind(val name: String) {
    data object ReelCandidateObserved : EventKind("REEL_CANDIDATE_OBSERVED")
    data class NotificationUpdated(val info: NotificationInfo) : EventKind("NOTIFICATION_UPDATED")
    data class NotificationRemoved(val key: String, val generation: Int, val reason: RemovalReason) : EventKind("NOTIFICATION_REMOVED")
    data object InstagramEntryObserved : EventKind("INSTAGRAM_ENTRY_OBSERVED")
    data object InstagramExitObserved : EventKind("INSTAGRAM_EXIT_OBSERVED")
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
    /** instagramForeground: true / false / null (unknown) as observed by the restarted process. */
    data class ProcessRestarted(val instagramForeground: Boolean?) : EventKind("PROCESS_RESTARTED")
    data object ClockDiscontinuity : EventKind("CLOCK_DISCONTINUITY")
    data object TimeAdvanced : EventKind("TIME_ADVANCED")
    data object ManualRestoreRequested : EventKind("MANUAL_RESTORE_REQUESTED")
    data object RecoveryDismissed : EventKind("RECOVERY_DISMISSED")
    data object DataResetRequested : EventKind("DATA_RESET_REQUESTED")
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
