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
)

data class IosCandidate(val candidateId: String, val observedAt: Long, val epoch: String, val installationId: String)

data class AndroidCandidate(val key: String, val generation: Int, val observedAt: Long)

data class Settings(
    val enabled: Boolean = true,
    val targetBrightness: Double = 0.15,
    val iosValidityMs: Int = 45_000,
    val androidTemporaryManualConsent: Boolean = false,
    val revision: Int = 1,
)

data class Tuning(
    val entryConfirmationTimeoutMs: Long = 10_000,
    val foregroundObservationMaxAgeMs: Long = 2_000,
    val operationResultTimeoutMs: Long = 15_000,
    val closedJournalRetention: Int = 20,
)

data class RuntimeState(
    val platform: Platform,
    val installationId: String,
    val epoch: String,
    val settings: Settings = Settings(),
    val readiness: Readiness = Readiness.NEEDS_SETUP,
    val readinessReason: String? = "FIRST_RUN",
    /** Best-effort foreground knowledge from automation/usage events. null = unknown. */
    val instagramForeground: Boolean? = null,
    val foregroundObservedAt: Long? = null,
    val iosCandidate: IosCandidate? = null,
    val androidCandidates: List<AndroidCandidate> = emptyList(),
    val session: Session? = null,
    val journal: List<JournalEntry> = emptyList(),
    val seq: Int = 0,
    val lastAt: Long = 0,
) {
    val effectiveEnabled: Boolean
        get() = settings.enabled && readiness == Readiness.READY && session?.state != SessionState.RECOVERY_REQUIRED

    val hasCandidate: Boolean get() = iosCandidate != null || androidCandidates.isNotEmpty()

    /** IDLE / ARMED are derived: they only exist while there is no session. */
    val label: String get() = session?.state?.name ?: if (hasCandidate) "ARMED" else "IDLE"
}
