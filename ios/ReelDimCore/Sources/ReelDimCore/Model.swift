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
    /// Set when the executor reports that it ran the write but no independent read verified it yet.
    /// This is EFFECT_CLAIMED, not COMMITTED: `phase` stays `.issued` until a later reading decides.
    public var claimedAt: Int?

    public var effectClaimed: Bool { phase == .issued && claimedAt != nil }

    public init(opId: String, sessionId: String, configRevision: Int, type: OpType, preimage: BrightnessReading?,
                patch: Patch, phase: OpPhase, issuedAt: Int?, observed: BrightnessReading?, manual: Bool,
                claimedAt: Int? = nil) {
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
        self.claimedAt = claimedAt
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

/// Shared preset id. Android uses it as a package name; iOS uses it as a stable target id.
public let instagramTargetId = "com.instagram.android"
/// `foregroundTarget` is empty when the observed app is known not to be one of our targets.
public let noTarget = ""
public let maxNotificationWindows = 128

public struct Target: Equatable, Sendable, Codable, Hashable {
    public var id: String
    /// Display only; never part of the canonical trace.
    public var label: String
    public var entry: Bool
    public var notification: Bool
    /// Instagram-only Reels trigger. It may be combined with the two generic triggers.
    public var verifiedWording: Bool

    public init(id: String, label: String? = nil, entry: Bool = false, notification: Bool = false,
                verifiedWording: Bool = false) {
        self.id = id
        self.label = label ?? id
        self.entry = entry
        self.notification = notification
        self.verifiedWording = verifiedWording
    }

    /// The app's existing "사용 안 함" state. The widget's per-app switch toggles this without
    /// adding a second source of truth to the persisted schema.
    public var isActive: Bool { entry || notification || verifiedWording }
}

public let instagramTarget = Target(id: instagramTargetId, label: "Instagram", verifiedWording: true)

public enum SessionTrigger: String, Sendable, Codable {
    case entry = "ENTRY"
    case notification = "NOTIFICATION"
    case legacyClick = "LEGACY_CLICK"
    case manual = "MANUAL"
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
    public var targetId: String
    public var startedBy: SessionTrigger
    /// Notification key (HMAC) that started a NOTIFICATION session, cleared when promoted to ENTRY.
    public var notificationKey: String?
    /// Observed heads-up banner duration; the session restores when it passes.
    public var restoreDeadline: Int?
    /// Window whose first dim operation this notification session owns.
    public var notificationWindowId: String?

    public init(sessionId: String, state: SessionState, configRevision: Int, targetLevel: Int, startedAt: Int,
                trigger: String, baseline: BrightnessReading?, applied: Patch, own: Ownership, stage: Stage?, opId: String?,
                waitingDeadline: Int?, cleanupRequested: Bool, resetRequested: Bool,
                targetId: String = instagramTargetId, startedBy: SessionTrigger = .legacyClick,
                notificationKey: String? = nil, restoreDeadline: Int? = nil,
                notificationWindowId: String? = nil) {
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
        self.targetId = targetId
        self.startedBy = startedBy
        self.notificationKey = notificationKey
        self.restoreDeadline = restoreDeadline
        self.notificationWindowId = notificationWindowId
    }

    enum CodingKeys: String, CodingKey {
        case sessionId, state, configRevision, targetLevel, startedAt, trigger, baseline, applied, own, stage, opId
        case waitingDeadline, cleanupRequested, resetRequested, targetId, startedBy, notificationKey, restoreDeadline
        case notificationWindowId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try c.decode(String.self, forKey: .sessionId)
        state = try c.decode(SessionState.self, forKey: .state)
        configRevision = try c.decode(Int.self, forKey: .configRevision)
        targetLevel = try c.decode(Int.self, forKey: .targetLevel)
        startedAt = try c.decode(Int.self, forKey: .startedAt)
        trigger = try c.decode(String.self, forKey: .trigger)
        baseline = try c.decodeIfPresent(BrightnessReading.self, forKey: .baseline)
        applied = try c.decode(Patch.self, forKey: .applied)
        own = try c.decode(Ownership.self, forKey: .own)
        stage = try c.decodeIfPresent(Stage.self, forKey: .stage)
        opId = try c.decodeIfPresent(String.self, forKey: .opId)
        waitingDeadline = try c.decodeIfPresent(Int.self, forKey: .waitingDeadline)
        cleanupRequested = try c.decodeIfPresent(Bool.self, forKey: .cleanupRequested) ?? false
        resetRequested = try c.decodeIfPresent(Bool.self, forKey: .resetRequested) ?? false
        targetId = try c.decodeIfPresent(String.self, forKey: .targetId) ?? instagramTargetId
        startedBy = try c.decodeIfPresent(SessionTrigger.self, forKey: .startedBy) ?? .legacyClick
        notificationKey = try c.decodeIfPresent(String.self, forKey: .notificationKey)
        restoreDeadline = try c.decodeIfPresent(Int.self, forKey: .restoreDeadline)
        notificationWindowId = try c.decodeIfPresent(String.self, forKey: .notificationWindowId)
    }
}

public struct IosCandidate: Equatable, Sendable, Codable {
    public var candidateId: String
    public var observedAt: Int
    public var epoch: String
    public var installationId: String

    public init(candidateId: String, observedAt: Int, epoch: String, installationId: String) {
        self.candidateId = candidateId
        self.observedAt = observedAt
        self.epoch = epoch
        self.installationId = installationId
    }
}

public struct NotificationCandidate: Equatable, Sendable, Codable {
    public var targetId: String
    public var key: String
    public var generation: Int
    public var observedAt: Int

    public init(targetId: String = instagramTargetId, key: String, generation: Int, observedAt: Int) {
        self.targetId = targetId
        self.key = key
        self.generation = generation
        self.observedAt = observedAt
    }

    enum CodingKeys: String, CodingKey { case targetId, key, generation, observedAt }

    /// v1 candidates had no target id; they belong to the Instagram preset.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        targetId = try c.decodeIfPresent(String.self, forKey: .targetId) ?? instagramTargetId
        key = try c.decode(String.self, forKey: .key)
        generation = try c.decode(Int.self, forKey: .generation)
        observedAt = try c.decode(Int.self, forKey: .observedAt)
    }
}

/// A bounded, target-scoped lease for one notification banner. `key` is an HMAC, never the OS key.
public struct NotificationWindow: Equatable, Sendable, Codable {
    public var windowId: String
    public var targetId: String
    public var deadlineAt: Int
    public var key: String?
    public var generation: Int?
    public var operationId: String?
    /// Only used to migrate v1/v2 session and operation tokens.
    public var legacySessionId: String?
    /// Conservative overflow lease; it expires by deadline and cannot end another window early.
    public var overflow: Bool

    public init(windowId: String, targetId: String, deadlineAt: Int, key: String? = nil, generation: Int? = nil,
                operationId: String? = nil, legacySessionId: String? = nil, overflow: Bool = false) {
        self.windowId = windowId
        self.targetId = targetId
        self.deadlineAt = deadlineAt
        self.key = key
        self.generation = generation
        self.operationId = operationId
        self.legacySessionId = legacySessionId
        self.overflow = overflow
    }
}

/// v1 name used by older test sources.
public typealias AndroidCandidate = NotificationCandidate

public struct Settings: Equatable, Sendable, Codable {
    public var enabled = true
    public var targetBrightness = 0.15
    public var iosValidityMs = 45_000
    public var androidTemporaryManualConsent = false
    public var bannerVisibleMs = 7_000
    public var targets: [Target] = [instagramTarget]
    public var revision = 1

    public init() {}

    /// The widget/app switches: master on, and this app registered and switched on.
    public func dims(targetId: String) -> Bool { enabled && targets.contains { $0.id == targetId && $0.entry } }

    enum CodingKeys: String, CodingKey {
        case enabled, targetBrightness, iosValidityMs, androidTemporaryManualConsent, bannerVisibleMs, targets, revision
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        targetBrightness = try c.decodeIfPresent(Double.self, forKey: .targetBrightness) ?? 0.15
        iosValidityMs = try c.decodeIfPresent(Int.self, forKey: .iosValidityMs) ?? 45_000
        androidTemporaryManualConsent = try c.decodeIfPresent(Bool.self, forKey: .androidTemporaryManualConsent) ?? false
        bannerVisibleMs = try c.decodeIfPresent(Int.self, forKey: .bannerVisibleMs) ?? 7_000
        targets = (try c.decodeIfPresent([Target].self, forKey: .targets) ?? [instagramTarget]).sorted { $0.id < $1.id }
        revision = try c.decodeIfPresent(Int.self, forKey: .revision) ?? 1
    }
}

public struct Tuning: Equatable, Sendable {
    public var entryConfirmationTimeoutMs = 10_000
    public var foregroundObservationMaxAgeMs = 2_000
    public var operationResultTimeoutMs = 45_000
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
    /// Best-effort foreground knowledge. nil = unknown, "" = known non-target app.
    public var foregroundTarget: String?
    public var foregroundObservedAt: Int?
    public var iosCandidate: IosCandidate?
    public var notificationCandidates: [NotificationCandidate] = []
    /// Target whose entry arrived while another session was restoring; started once the session ends.
    public var pendingEntryTarget: String?
    /// App currently entered. Kept separately from the one brightness-owning session.
    public var entryHoldTarget: String?
    /// Prevents a live notification burst from re-dimming after an override or bypass.
    public var notificationDimSuppressed = false
    public var notificationWindows: [NotificationWindow] = []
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

    public var hasCandidate: Bool { iosCandidate != nil || !notificationCandidates.isEmpty }

    public func target(_ id: String) -> Target? { settings.targets.first { $0.id == id } }

    /// IDLE / ARMED are derived: they only exist while there is no session.
    public var label: String {
        if let session { return session.state.rawValue }
        return hasCandidate ? "ARMED" : "IDLE"
    }

    // MARK: - v1 compatibility

    public var instagramForeground: Bool? {
        get {
            guard let fg = foregroundTarget else { return nil }
            return fg == instagramTargetId
        }
        set {
            switch newValue {
            case .some(true): foregroundTarget = instagramTargetId
            case .some(false): foregroundTarget = noTarget
            case .none: foregroundTarget = nil
            }
        }
    }

    public var androidCandidates: [NotificationCandidate] { notificationCandidates }

    enum CodingKeys: String, CodingKey {
        case platform, installationId, epoch, settings, readiness, readinessReason, foregroundTarget
        case foregroundObservedAt, iosCandidate, notificationCandidates, pendingEntryTarget, entryHoldTarget
        case notificationDimSuppressed, notificationWindows, session, journal, seq, lastAt
    }

    /// v1 keys, decoded only when the new ones are absent. Kept out of CodingKeys so encoding stays synthesized.
    enum LegacyCodingKeys: String, CodingKey {
        case instagramForeground, androidCandidates
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let legacy = try decoder.container(keyedBy: LegacyCodingKeys.self)
        platform = try c.decode(Platform.self, forKey: .platform)
        installationId = try c.decode(String.self, forKey: .installationId)
        epoch = try c.decode(String.self, forKey: .epoch)
        settings = try c.decodeIfPresent(Settings.self, forKey: .settings) ?? Settings()
        readiness = try c.decodeIfPresent(Readiness.self, forKey: .readiness) ?? .needsSetup
        readinessReason = try c.decodeIfPresent(String.self, forKey: .readinessReason)
        if let fg = try c.decodeIfPresent(String.self, forKey: .foregroundTarget) {
            foregroundTarget = fg
        } else if let old = try legacy.decodeIfPresent(Bool.self, forKey: .instagramForeground) {
            foregroundTarget = old ? instagramTargetId : noTarget
        } else {
            foregroundTarget = nil
        }
        foregroundObservedAt = try c.decodeIfPresent(Int.self, forKey: .foregroundObservedAt)
        iosCandidate = try c.decodeIfPresent(IosCandidate.self, forKey: .iosCandidate)
        if let candidates = try c.decodeIfPresent([NotificationCandidate].self, forKey: .notificationCandidates) {
            notificationCandidates = candidates
        } else {
            notificationCandidates = try legacy.decodeIfPresent([NotificationCandidate].self, forKey: .androidCandidates) ?? []
        }
        pendingEntryTarget = try c.decodeIfPresent(String.self, forKey: .pendingEntryTarget)
        session = try c.decodeIfPresent(Session.self, forKey: .session)
        entryHoldTarget = try c.decodeIfPresent(String.self, forKey: .entryHoldTarget)
        notificationDimSuppressed = try c.decodeIfPresent(Bool.self, forKey: .notificationDimSuppressed) ?? false
        notificationWindows = try c.decodeIfPresent([NotificationWindow].self, forKey: .notificationWindows) ?? []
        journal = try c.decodeIfPresent([JournalEntry].self, forKey: .journal) ?? []
        seq = try c.decodeIfPresent(Int.self, forKey: .seq) ?? 0
        lastAt = try c.decodeIfPresent(Int.self, forKey: .lastAt) ?? 0

    }

    /// Applies only to SQLite schema v1/v2 after the row schema has been checked by Store.
    /// Inferring these fields while decoding a schema-v3 snapshot would resurrect ended holds.
    public mutating func migrateLegacyRuntimeState() {
        if notificationWindows.isEmpty, let current = session, current.startedBy == .notification,
           current.state != .restoring, current.state != .recoveryRequired, current.state != .bypassed {
            let id = "legacy:\(current.sessionId)"
            let dimOp = journal.last { $0.sessionId == current.sessionId && $0.type == .dim }?.opId
            notificationWindows = [NotificationWindow(
                windowId: id, targetId: current.targetId,
                deadlineAt: current.restoreDeadline ?? (lastAt + settings.bannerVisibleMs),
                key: current.notificationKey, operationId: dimOp, legacySessionId: current.sessionId)]
            session?.notificationWindowId = id
        }
        if entryHoldTarget == nil, let current = session, current.state != .restoring,
           current.state != .recoveryRequired,
           current.startedBy == .entry || (current.startedBy == .legacyClick && foregroundTarget == current.targetId) {
            entryHoldTarget = current.targetId
        }
    }
}
