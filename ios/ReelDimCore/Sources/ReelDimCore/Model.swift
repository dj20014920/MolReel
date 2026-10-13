// Domain model shared 1:1 with android/core (contracts/domain_contract.md).
// Brightness is an integer "level": iOS = normalized × 10000, Android = Settings.System raw value.

public enum Platform: String, Sendable, Codable {
    case ios = "IOS"
    case android = "ANDROID"
}

public enum Readiness: String, Sendable, Codable {
    case needsSetup = "NEEDS_SETUP"
    case ready = "READY"
    case degraded = "DEGRADED"
    case unsupported = "UNSUPPORTED"
}

public enum SessionState: String, Sendable, Codable {
    case waitingEntry = "WAITING_ENTRY"
    case preparing = "PREPARING"
    case dimmed = "DIMMED"
    case bypassed = "BYPASSED"
    case userControlled = "USER_CONTROLLED"
    case restoring = "RESTORING"
    case recoveryRequired = "RECOVERY_REQUIRED"
}

public enum BrightnessMode: String, Sendable, Codable {
    case auto = "AUTO"
    case manual = "MANUAL"
}

public struct BrightnessReading: Equatable, Sendable, Codable {
    public var level: Int
    public var mode: BrightnessMode?

    public init(level: Int, mode: BrightnessMode? = nil) {
        self.level = level
        self.mode = mode
    }
}

public struct Patch: Equatable, Sendable, Codable {
    public var level: Int?
    public var mode: BrightnessMode?

    public init(level: Int? = nil, mode: BrightnessMode? = nil) {
        self.level = level
        self.mode = mode
    }

    public var isEmpty: Bool { level == nil && mode == nil }
}

public struct Ownership: Equatable, Sendable, Codable {
    public var level: Bool
    public var mode: Bool

    public init(level: Bool, mode: Bool) {
        self.level = level
        self.mode = mode
    }
}

public enum OpType: String, Sendable, Codable {
    case dim = "DIM"
    case restore = "RESTORE"
}

public enum OpPhase: String, Sendable, Codable {
    case prepared = "PREPARED"
    case issued = "ISSUED"
    case committed = "COMMITTED"
    case cancelled = "CANCELLED"
    case failedNoEffect = "FAILED_NO_EFFECT"
    case indeterminate = "INDETERMINATE"

    public var isOpen: Bool { self == .prepared || self == .issued }
}

public struct JournalEntry: Equatable, Sendable, Codable {
    public var opId: String
    public var sessionId: String
    public var configRevision: Int
    public var type: OpType
    /// Observed values right before the operation. nil for a manual restore, which does not re-read first.
    public var preimage: BrightnessReading?
    public var patch: Patch
    public var phase: OpPhase
    public var issuedAt: Int?
    public var observed: BrightnessReading?
    public var manual: Bool

    public init(opId: String, sessionId: String, configRevision: Int, type: OpType, preimage: BrightnessReading?,
                patch: Patch, phase: OpPhase, issuedAt: Int?, observed: BrightnessReading?, manual: Bool) {
        self.opId = opId
        self.sessionId = sessionId
        self.configRevision = configRevision
        self.type = type
        self.preimage = preimage
        self.patch = patch
        self.phase = phase
        self.issuedAt = issuedAt
        self.observed = observed
        self.manual = manual
    }
}

/// Progress inside PREPARING / RESTORING.
public enum Stage: String, Sendable, Codable {
    case reading = "READING"
    case persisting = "PERSISTING"
    case awaitingIssue = "AWAITING_ISSUE"
    case issued = "ISSUED"
}

public enum ReadPurpose: String, Sendable, Codable {
    case dim = "DIM"
    case restore = "RESTORE"
}

public struct Session: Equatable, Sendable, Codable {
    public var sessionId: String
    public var state: SessionState
    public var configRevision: Int
    public var targetLevel: Int
    public var startedAt: Int
    public var trigger: String
    public var baseline: BrightnessReading?
    public var applied: Patch
    public var own: Ownership
    public var stage: Stage?
    public var opId: String?
    public var waitingDeadline: Int?
    /// Exit or OFF arrived while a dim write was in flight; restore once its result is known.
    public var cleanupRequested: Bool
    public var resetRequested: Bool

    public init(sessionId: String, state: SessionState, configRevision: Int, targetLevel: Int, startedAt: Int,
                trigger: String, baseline: BrightnessReading?, applied: Patch, own: Ownership, stage: Stage?, opId: String?,
                waitingDeadline: Int?, cleanupRequested: Bool, resetRequested: Bool) {
        self.sessionId = sessionId
        self.state = state
        self.configRevision = configRevision
        self.targetLevel = targetLevel
        self.startedAt = startedAt
        self.trigger = trigger
        self.baseline = baseline
        self.applied = applied
        self.own = own
        self.stage = stage
        self.opId = opId
        self.waitingDeadline = waitingDeadline
        self.cleanupRequested = cleanupRequested
        self.resetRequested = resetRequested
    }
}

public struct IosCandidate: Equatable, Sendable, Codable {
    public var candidateId: String
    public var observedAt: Int
    public var epoch: String
    public var installationId: String
}

public struct AndroidCandidate: Equatable, Sendable, Codable {
    public var key: String
    public var generation: Int
    public var observedAt: Int
}

public struct Settings: Equatable, Sendable, Codable {
    public var enabled = true
    public var targetBrightness = 0.15
    public var iosValidityMs = 45_000
    public var androidTemporaryManualConsent = false
    public var revision = 1

    public init() {}
}

public struct Tuning: Equatable, Sendable {
    public var entryConfirmationTimeoutMs = 10_000
    public var foregroundObservationMaxAgeMs = 2_000
    public var operationResultTimeoutMs = 15_000
    public var closedJournalRetention = 20

    public init() {}
}

public struct RuntimeState: Equatable, Sendable, Codable {
    public var platform: Platform
    public var installationId: String
    public var epoch: String
    public var settings = Settings()
    public var readiness = Readiness.needsSetup
    public var readinessReason: String? = "FIRST_RUN"
    /// Best-effort foreground knowledge from automation/usage events. nil = unknown.
    public var instagramForeground: Bool?
    public var foregroundObservedAt: Int?
    public var iosCandidate: IosCandidate?
    public var androidCandidates: [AndroidCandidate] = []
    public var session: Session?
    public var journal: [JournalEntry] = []
    public var seq = 0
    public var lastAt = 0

    public init(platform: Platform, installationId: String, epoch: String, at: Int = 0) {
        self.platform = platform
        self.installationId = installationId
        self.epoch = epoch
        self.lastAt = at
    }

    public var effectiveEnabled: Bool {
        settings.enabled && readiness == .ready && session?.state != .recoveryRequired
    }

    public var hasCandidate: Bool { iosCandidate != nil || !androidCandidates.isEmpty }

    /// IDLE / ARMED are derived: they only exist while there is no session.
    public var label: String {
        if let session { return session.state.rawValue }
        return hasCandidate ? "ARMED" : "IDLE"
    }
}
