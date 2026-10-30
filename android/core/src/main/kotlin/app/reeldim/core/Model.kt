package app.reeldim.core

// Domain model shared 1:1 with ios/ReelDimCore (contracts/domain_contract.md).
// Brightness is an integer "level": iOS = normalized × 10000, Android = Settings.System raw value.

enum class Platform { IOS, ANDROID }

enum class Readiness { NEEDS_SETUP, READY, DEGRADED, UNSUPPORTED }

enum class SessionState { WAITING_ENTRY, PREPARING, DIMMED, BYPASSED, USER_CONTROLLED, RESTORING, RECOVERY_REQUIRED }

enum class BrightnessMode { AUTO, MANUAL }

data class BrightnessReading(val level: Int, val mode: BrightnessMode? = null)

data class Patch(val level: Int? = null, val mode: BrightnessMode? = null) {
    val isEmpty: Boolean get() = level == null && mode == null
}

data class Ownership(val level: Boolean, val mode: Boolean)

enum class OpType { DIM, RESTORE }

enum class OpPhase {
    PREPARED, ISSUED, COMMITTED, CANCELLED, FAILED_NO_EFFECT, INDETERMINATE;

    val isOpen: Boolean get() = this == PREPARED || this == ISSUED
}

data class JournalEntry(
    val opId: String,
    val sessionId: String,
    val configRevision: Int,
    val type: OpType,
    /** Observed values right before the operation. null for a manual restore, which does not re-read first. */
    val preimage: BrightnessReading?,
    val patch: Patch,
    val phase: OpPhase,
    val issuedAt: Long?,
    val observed: BrightnessReading?,
    val manual: Boolean,
)

/** Progress inside PREPARING / RESTORING. */
enum class Stage { READING, PERSISTING, AWAITING_ISSUE, ISSUED }

enum class ReadPurpose { DIM, RESTORE }

/** Shared preset id. Android uses it as a package name; iOS uses it as a stable target id. */
const val INSTAGRAM_TARGET_ID = "com.instagram.android"

/** v1 name kept for the Instagram classifier and existing adapters. */
const val INSTAGRAM_PACKAGE = INSTAGRAM_TARGET_ID

/** `foregroundTarget` is empty when the observed app is known not to be one of our targets. */
const val NO_TARGET = ""
const val MAX_NOTIFICATION_WINDOWS = 128

/**
 * One app the user selected. `label` is display-only and never part of the canonical trace.
 * `verifiedWording` is the Instagram-only Reels trigger. It may be combined with the two generic
 * triggers.
 */
data class Target(
    val id: String,
    val label: String = id,
    val entry: Boolean = false,
    val notification: Boolean = false,
    val verifiedWording: Boolean = false,
) {
    /** The app's existing "사용 안 함" state; the iOS widget's per-app switch uses the same state. */
    val isActive: Boolean get() = entry || notification || verifiedWording
}

val INSTAGRAM_TARGET = Target(INSTAGRAM_TARGET_ID, "Instagram", verifiedWording = true)

enum class SessionTrigger { ENTRY, NOTIFICATION, LEGACY_CLICK, MANUAL }

data class Session(
    val sessionId: String,
    val state: SessionState,
    val configRevision: Int,
    val targetLevel: Int,
    val startedAt: Long,
    val trigger: String,
    val baseline: BrightnessReading?,
    val applied: Patch,
    val own: Ownership,
    val stage: Stage?,
    val opId: String?,
    val waitingDeadline: Long?,
    /** Exit or OFF arrived while a dim write was in flight; restore once its result is known. */
    val cleanupRequested: Boolean,
    val resetRequested: Boolean,
    val targetId: String = INSTAGRAM_TARGET_ID,
    val startedBy: SessionTrigger = SessionTrigger.LEGACY_CLICK,
    /** Notification key (HMAC) that started a NOTIFICATION session, cleared when it is promoted to ENTRY. */
    val notificationKey: String? = null,
    /** Observed heads-up banner duration; the session restores when it passes. */
    val restoreDeadline: Long? = null,
    /** Window whose first dim operation this notification session owns. */
    val notificationWindowId: String? = null,
)

data class IosCandidate(val candidateId: String, val observedAt: Long, val epoch: String, val installationId: String)

data class NotificationCandidate(val targetId: String, val key: String, val generation: Int, val observedAt: Long)

/** A bounded, target-scoped lease for one notification banner. `key` is an HMAC, never the OS key. */
data class NotificationWindow(
    val windowId: String,
    val targetId: String,
    val deadlineAt: Long,
    val key: String? = null,
    val generation: Int? = null,
    val operationId: String? = null,
    /** Only used to migrate v1/v2 session and operation tokens. */
    val legacySessionId: String? = null,
    /** Conservative overflow lease; it expires by deadline and cannot end another window early. */
    val overflow: Boolean = false,
)

data class Settings(
    val enabled: Boolean = true,
    val targetBrightness: Double = 0.15,
    val iosValidityMs: Int = 45_000,
    val androidTemporaryManualConsent: Boolean = false,
    val bannerVisibleMs: Int = 7_000,
    val targets: List<Target> = listOf(INSTAGRAM_TARGET),
    val revision: Int = 1,
)

data class Tuning(
    val entryConfirmationTimeoutMs: Long = 10_000,
    val foregroundObservationMaxAgeMs: Long = 2_000,
    val operationResultTimeoutMs: Long = 45_000,
    val closedJournalRetention: Int = 20,
)

data class RuntimeState(
    val platform: Platform,
    val installationId: String,
    val epoch: String,
    val settings: Settings = Settings(),
    val readiness: Readiness = Readiness.NEEDS_SETUP,
    val readinessReason: String? = "FIRST_RUN",
    /** Best-effort foreground knowledge. null = unknown, "" = known non-target app. */
    val foregroundTarget: String? = null,
    val foregroundObservedAt: Long? = null,
    val iosCandidate: IosCandidate? = null,
    val notificationCandidates: List<NotificationCandidate> = emptyList(),
    /** Target whose entry arrived while another session was restoring; started once the session ends. */
    val pendingEntryTarget: String? = null,
    /** App currently entered. Kept separately from the one brightness-owning session. */
    val entryHoldTarget: String? = null,
    /** Prevents a live notification burst from re-dimming after an override or bypass. */
    val notificationDimSuppressed: Boolean = false,
    val notificationWindows: List<NotificationWindow> = emptyList(),
    val session: Session? = null,
    val journal: List<JournalEntry> = emptyList(),
    val seq: Int = 0,
    val lastAt: Long = 0,
) {
    val effectiveEnabled: Boolean
        get() = settings.enabled && readiness == Readiness.READY && session?.state != SessionState.RECOVERY_REQUIRED

    val hasCandidate: Boolean get() = iosCandidate != null || notificationCandidates.isNotEmpty()

    fun target(id: String): Target? = settings.targets.firstOrNull { it.id == id }

    /** IDLE / ARMED are derived: they only exist while there is no session. */
    val label: String get() = session?.state?.name ?: if (hasCandidate) "ARMED" else "IDLE"

    // v1 read-only compatibility for sources that only inspect candidates.
    val androidCandidates: List<NotificationCandidate> get() = notificationCandidates
}
