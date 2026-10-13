public enum Classification: String, Sendable {
    case reelShare = "REEL_SHARE"
    case nonReel = "NON_REEL"
    case unknown = "UNKNOWN"
    case groupAmbiguous = "GROUP_AMBIGUOUS"
}

public enum RemovalReason: String, Sendable {
    case click = "CLICK"
    case cancel = "CANCEL"
    case cancelAll = "CANCEL_ALL"
    case appCancel = "APP_CANCEL"
    case groupSummaryCanceled = "GROUP_SUMMARY_CANCELED"
    case other = "OTHER"
}

public struct NotificationInfo: Equatable, Sendable {
    public var packageName: String
    public var personalProfile: Bool
    /// Local HMAC of the OS notification key, never the raw key.
    public var key: String
    public var generation: Int
    public var classification: Classification
    public var isGroupSummary: Bool

    public init(packageName: String, personalProfile: Bool, key: String, generation: Int,
                classification: Classification, isGroupSummary: Bool) {
        self.packageName = packageName
        self.personalProfile = personalProfile
        self.key = key
        self.generation = generation
        self.classification = classification
        self.isGroupSummary = isGroupSummary
    }
}

public struct SettingsPatch: Equatable, Sendable {
    public var enabled: Bool?
    public var targetBrightness: Double?
    /// Double so that non-integer input can be rejected instead of silently truncated.
    public var iosValidityMs: Double?
    public var androidTemporaryManualConsent: Bool?

    public init(enabled: Bool? = nil, targetBrightness: Double? = nil, iosValidityMs: Double? = nil,
                androidTemporaryManualConsent: Bool? = nil) {
        self.enabled = enabled
        self.targetBrightness = targetBrightness
        self.iosValidityMs = iosValidityMs
        self.androidTemporaryManualConsent = androidTemporaryManualConsent
    }
}

public enum EventKind: Equatable, Sendable {
    case reelCandidateObserved
    case notificationUpdated(NotificationInfo)
    case notificationRemoved(key: String, generation: Int, reason: RemovalReason)
    case instagramEntryObserved
    case instagramExitObserved
    case otherAppForegroundConfirmed
    case screenLockObserved
    case settingsChanged(SettingsPatch)
    case capabilityChanged(Readiness, reason: String?)
    case brightnessObserved(sessionId: String, purpose: ReadPurpose, BrightnessReading?)
    case externalSettingChangeObserved(BrightnessReading)
    case snapshotPersisted(opId: String)
    case snapshotPersistFailed(opId: String)
    case journalPersisted(opId: String)
    case journalPersistFailed(opId: String)
    case operationIssued(opId: String)
    case operationVerified(opId: String, BrightnessReading)
    case operationFailedNoEffect(opId: String, BrightnessReading?)
    case operationIndeterminate(opId: String)
    /// instagramForeground: true / false / nil (unknown) as observed by the restarted process.
    case processRestarted(instagramForeground: Bool?)
    case clockDiscontinuity
    case timeAdvanced
    case manualRestoreRequested
    case recoveryDismissed
    case dataResetRequested

    public var name: String {
        switch self {
        case .reelCandidateObserved: "REEL_CANDIDATE_OBSERVED"
        case .notificationUpdated: "NOTIFICATION_UPDATED"
        case .notificationRemoved: "NOTIFICATION_REMOVED"
        case .instagramEntryObserved: "INSTAGRAM_ENTRY_OBSERVED"
        case .instagramExitObserved: "INSTAGRAM_EXIT_OBSERVED"
        case .otherAppForegroundConfirmed: "OTHER_APP_FOREGROUND_CONFIRMED"
        case .screenLockObserved: "SCREEN_LOCK_OBSERVED"
        case .settingsChanged: "SETTINGS_CHANGED"
        case .capabilityChanged: "CAPABILITY_CHANGED"
        case .brightnessObserved: "BRIGHTNESS_OBSERVED"
        case .externalSettingChangeObserved: "EXTERNAL_SETTING_CHANGE_OBSERVED"
        case .snapshotPersisted: "SNAPSHOT_PERSISTED"
        case .snapshotPersistFailed: "SNAPSHOT_PERSIST_FAILED"
        case .journalPersisted: "JOURNAL_PERSISTED"
        case .journalPersistFailed: "JOURNAL_PERSIST_FAILED"
        case .operationIssued: "OPERATION_ISSUED"
        case .operationVerified: "OPERATION_VERIFIED"
        case .operationFailedNoEffect: "OPERATION_FAILED_NO_EFFECT"
        case .operationIndeterminate: "OPERATION_INDETERMINATE"
        case .processRestarted: "PROCESS_RESTARTED"
        case .clockDiscontinuity: "CLOCK_DISCONTINUITY"
        case .timeAdvanced: "TIME_ADVANCED"
        case .manualRestoreRequested: "MANUAL_RESTORE_REQUESTED"
        case .recoveryDismissed: "RECOVERY_DISMISSED"
        case .dataResetRequested: "DATA_RESET_REQUESTED"
        }
    }
}

public struct Event: Equatable, Sendable {
    public var kind: EventKind
    /// Continuous monotonic milliseconds within `epoch` (boot session).
    public var at: Int
    public var epoch: String
    public var installationId: String

    public init(_ kind: EventKind, at: Int, epoch: String, installationId: String) {
        self.kind = kind
        self.at = at
        self.epoch = epoch
        self.installationId = installationId
    }
}

public enum Command: Equatable, Sendable {
    case readBrightness(sessionId: String, purpose: ReadPurpose)
    case persistSnapshot(opId: String, sessionId: String, baseline: BrightnessReading)
    case persistJournal(opId: String, sessionId: String)
    /// Executor must dispatch OPERATION_ISSUED inside its store transaction and write only
    /// when that dispatch returns WRITE_* commands for this opId.
    case issueOperation(opId: String)
    case writeBrightness(opId: String, level: Int)
    case writeAutoBrightnessMode(opId: String, mode: BrightnessMode)
    case showRecoveryStatus(reason: String)
    case recordDiagnostic(code: String, sessionId: String?)
    case wipeRuntimeData

    public var isOsWrite: Bool {
        switch self {
        case .writeBrightness, .writeAutoBrightnessMode: true
        default: false
        }
    }
}
