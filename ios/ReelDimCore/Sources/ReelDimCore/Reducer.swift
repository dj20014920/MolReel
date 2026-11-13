import Foundation

public let instagramPackage = instagramTargetId

public enum SettingsValidation {
    public static let targetRange = 0.01...1.0
    public static let iosValidityRangeMs = 0.0...300_000.0
    public static let bannerRangeMs = 1_000.0...8_000.0
    public static let maxTargets = 20

    /// Returns the list of invalid field names; empty means the patch is acceptable as a whole.
    public static func problems(_ p: SettingsPatch) -> [String] {
        var bad: [String] = []
        if let t = p.targetBrightness, !(t.isFinite && targetRange.contains(t)) { bad.append("targetBrightness") }
        if let v = p.iosValidityMs, !(v.isFinite && v.rounded(.towardZero) == v && iosValidityRangeMs.contains(v)) {
            bad.append("iosValidityMs")
        }
        if let v = p.bannerVisibleMs, !(v.isFinite && v.rounded(.towardZero) == v && bannerRangeMs.contains(v)) {
            bad.append("bannerVisibleMs")
        }
        if let targets = p.targets {
            let ids = targets.map(\.id)
            if targets.count > maxTargets || ids.contains(where: { $0.isEmpty }) || Set(ids).count != ids.count {
                bad.append("targets")
            }
            for t in targets {
                // Reels is an Instagram-only trigger; it may be combined with the generic ones.
                if t.verifiedWording && t.id != instagramTargetId { bad.append("targets") }
            }
        }
        var seen = Set<String>()
        return bad.filter { seen.insert($0).inserted }
    }
}

public enum Levels {
    public static func target(_ settings: Settings, _ platform: Platform) -> Int {
        switch platform {
        case .ios: Int((settings.targetBrightness * 10_000 + 0.5).rounded(.down))
        case .android: min(max(Int((settings.targetBrightness * 255 + 0.5).rounded(.down)), 1), 255)
        }
    }

    public static func tolerance(_ platform: Platform) -> Int {
        platform == .ios ? 100 : 1
    }

    /// iOS Auto-Brightness keeps moving the level after our write (iPhone 16 Pro, 2026-10-29: 15 % crept to 22 % in
    /// 8 s inside Instagram; darker rooms pull it down). Up to 10 points above our dim (never past the user's own
    /// level) or 5 below is that drift, not the user. A bigger move is the user's slider (TC-REC-011); when drift
    /// itself goes that far, the screen is already near the user's level.
    public static func userChangedLevel(_ now: Int, applied: Int, baseline: Int?, _ platform: Platform) -> Bool {
        let tol = tolerance(platform)
        guard platform == .ios, let baseline, baseline > applied else { return abs(now - applied) > tol }
        return now < applied - 500 || now > min(applied + 1_000, baseline + tol)
    }

    static func isValid(_ o: BrightnessReading, _ platform: Platform) -> Bool {
        switch platform {
        case .ios: (0...10_000).contains(o.level) && o.mode == nil
        case .android: (0...255).contains(o.level) && o.mode != nil
        }
    }
}

public func reduce(_ state: RuntimeState, _ event: Event, tuning: Tuning = Tuning()) -> (RuntimeState, [Command]) {
    var r = Reducer(s: state, tuning: tuning, at: event.at)
    r.handle(event)
    r.pruneJournal()
    return (r.s, r.out)
}

struct Reducer {
    var s: RuntimeState
    let tuning: Tuning
    let at: Int
    var out: [Command] = []

    // MARK: - Entry point

    mutating func handle(_ e: Event) {
        switch e.kind {
        case .processRestarted(let fg):
            processRestarted(e, foreground: fg)
            maybeStartPendingEntry()
            maybeStartPendingNotification()
            return
        case .clockDiscontinuity where e.installationId == s.installationId:
            clockDiscontinuity(e)
            return
        default:
            break
        }
        guard e.installationId == s.installationId else { return diag("FOREIGN_EVENT_IGNORED") }
        guard e.epoch == s.epoch else { return diag("STALE_EPOCH_EVENT_IGNORED") }
        s.lastAt = max(s.lastAt, e.at)
        advanceTime()

        switch e.kind {
        case .reelCandidateObserved: reelCandidateObserved()
        case .notificationUpdated(let info): notificationUpdated(info)
        case .notificationRemoved(let key, let gen, let reason, let targetId): notificationRemoved(key, gen, reason, targetId)
        case .targetEntryObserved(let id): targetEntry(id)
        case .targetExitObserved(let id): targetExit(id)
        case .targetNotificationObserved(let id, let shownAgo): targetNotificationObserved(id, shownAgoMs: shownAgo)
        case .notificationWindowEnded(let sid): notificationWindowEnded(sid)
        case .notificationWindowLeaseEnded(let windowId): notificationWindowLeaseEnded(windowId)
        case .otherAppForegroundConfirmed: exitObserved(lock: false)
        case .screenLockObserved: exitObserved(lock: true)
        case .settingsChanged(let patch): settingsChanged(patch)
        case .capabilityChanged(let readiness, let reason): capabilityChanged(readiness, reason)
        case .brightnessObserved(let sid, let purpose, let obs): brightnessObserved(sid, purpose, obs)
        case .externalSettingChangeObserved(let obs): externalChange(obs)
        case .snapshotPersisted(let opId): persisted(opId, snapshot: true)
        case .journalPersisted(let opId): persisted(opId, snapshot: false)
        case .snapshotPersistFailed(let opId): persistFailed(opId, snapshot: true)
        case .journalPersistFailed(let opId): persistFailed(opId, snapshot: false)
        case .operationIssued(let opId): operationIssued(opId)
        case .operationEffectClaimed(let opId): operationEffectClaimed(opId)
        case .operationVerified(let opId, let obs): operationResult(opId, .verified(obs))
        case .operationFailedNoEffect(let opId, let obs): operationResult(opId, .noEffect(obs))
        case .operationIndeterminate(let opId): operationResult(opId, .indeterminate)
        case .timeAdvanced: break
        case .manualRestoreRequested: manualRestore(reset: false)
        case .recoveryDismissed: recoveryDismissed()
        case .dataResetRequested: dataReset()
        case .processRestarted, .clockDiscontinuity: diag("FOREIGN_EVENT_IGNORED")
        }
        maybeStartPendingEntry()
        maybeStartPendingNotification()
    }

    // MARK: - Time

    /// Deadlines are evaluated lazily from event time; there is no background timer.
    mutating func advanceTime() {
        if let c = s.iosCandidate, at - c.observedAt > s.settings.iosValidityMs {
            s.iosCandidate = nil
            diag("CANDIDATE_EXPIRED")
        }
        let expired = s.notificationWindows.filter { at > $0.deadlineAt || ($0.overflow && at >= $0.deadlineAt) }
        if !expired.isEmpty {
            let expiredIds = Set(expired.map(\.windowId))
            s.notificationWindows.removeAll { expiredIds.contains($0.windowId) }
            diag("BANNER_HIDDEN")
            reconcileSessionHold("BANNER_HIDDEN")
        }
        guard let session = s.session else { return }
        if session.state == .waitingEntry, let deadline = session.waitingDeadline, at > deadline {
            endSession("ENTRY_NOT_CONFIRMED")
            return
        }
        if session.stage == .issued, let opId = session.opId, let i = opIndex(opId),
           s.journal[i].claimedAt == nil,
           let issuedAt = s.journal[i].issuedAt, at - issuedAt > tuning.operationResultTimeoutMs {
            s.journal[i].phase = .indeterminate
            toRecovery("OPERATION_RESULT_TIMEOUT")
        }
    }

    // MARK: - Candidates

    mutating func reelCandidateObserved() {
        guard s.platform == .ios else { return diag("PLATFORM_EVENT_IGNORED") }
        guard s.effectiveEnabled else { return diag("CANDIDATE_IGNORED_NOT_READY") }
        // With Instagram's own banner trigger on, that banner session may already be running when the
        // Reels shortcut arrives. The candidate must survive it so a later tap still dims.
        let bannerSession = s.session?.startedBy == .notification && s.target(instagramTargetId)?.notification == true
        guard s.session == nil || bannerSession else { return diag("CANDIDATE_IGNORED_ACTIVE_SESSION") }
        guard s.foregroundTarget != instagramTargetId else { return diag("LATE_CANDIDATE") }
        s.iosCandidate = IosCandidate(candidateId: nextId("c"), observedAt: at, epoch: s.epoch,
                                      installationId: s.installationId)
        diag("CANDIDATE_RECORDED")
    }

    mutating func notificationUpdated(_ n: NotificationInfo) {
        guard s.platform == .android else { return diag("PLATFORM_EVENT_IGNORED") }
        guard let target = s.target(n.targetId) else { return diag("NOTIFICATION_NOT_TARGET") }
        if target.verifiedWording {
            legacyNotificationUpdated(n, target)
            // Reels and the banner trigger are independent; without the banner trigger Reels is all there is.
            guard target.notification else { return }
        }
        guard n.packageName == target.id, !n.key.isEmpty else { return diag("NOTIFICATION_NOT_TARGET") }
        guard target.notification else {
            // The app is selected but its notification trigger is off: nothing to track.
            return diag("NOTIFICATION_IGNORED_NOT_CONFIGURED")
        }
        guard s.effectiveEnabled else { return diag("CANDIDATE_IGNORED_NOT_READY") }
        let windowId = upsertAndroidWindow(n)
        attachOpenNotificationDimToWindows()
        diag("NOTIFICATION_WINDOW_RECORDED")
        preserveDimForNewWindow()
        if s.notificationDimSuppressed { return diag("NOTIFICATION_DIM_SUPPRESSED") }
        if s.session == nil { maybeStartPendingNotification(windowId) }
        else { diag("NOTIFICATION_DURING_SESSION") }
    }

    /// Legacy Instagram: the notification only arms a candidate; a click plus entry dims.
    mutating func legacyNotificationUpdated(_ n: NotificationInfo, _ target: Target) {
        guard n.packageName == target.id, n.personalProfile else { return diag("NOTIFICATION_NOT_TARGET") }
        s.notificationCandidates.removeAll { $0.key == n.key }
        guard n.classification == .reelShare, !n.isGroupSummary else {
            return diag(n.isGroupSummary ? "NOTIFICATION_GROUP_AMBIGUOUS" : "NOTIFICATION_NOT_REEL_\(n.classification.rawValue)")
        }
        guard s.effectiveEnabled else { return diag("CANDIDATE_IGNORED_NOT_READY") }
        s.notificationCandidates.append(NotificationCandidate(targetId: target.id, key: n.key,
                                                              generation: n.generation, observedAt: at))
        s.notificationCandidates.sort { ($0.key, $0.targetId) < ($1.key, $1.targetId) }
        diag("CANDIDATE_RECORDED")
    }

    mutating func notificationRemoved(_ key: String, _ generation: Int, _ reason: RemovalReason, _ targetId: String) {
        guard s.platform == .android else { return diag("PLATFORM_EVENT_IGNORED") }
        if let targetHint = activeRemovalTarget(targetId, key, generation) {
            removeAndroidWindow(targetHint, key, generation)
            // The banner window owns this click; a Reels candidate for the same notification is used up.
            s.notificationCandidates.removeAll { $0.key == key }
            if reason == .click { promoteEntryHold(targetHint) }
            reconcileSessionHold(reason == .click ? "NOTIFICATION_CLICK" : "NOTIFICATION_REMOVED")
            return
        }
        let candidate = s.notificationCandidates.first { $0.key == key }
        s.notificationCandidates.removeAll { $0.key == key }
        guard reason == .click else { return }
        guard let candidate, candidate.generation == generation else { return diag("CLICK_NOT_REEL_CANDIDATE") }
        guard let target = s.target(candidate.targetId) else { return diag("NOTIFICATION_NOT_TARGET") }
        // Generic apps dim on entry; the click itself is not a legacy reel confirmation.
        guard target.verifiedWording else { return diag("CLICK_WITHOUT_LEGACY_TARGET") }
        guard s.session == nil else { return diag("CLICK_DURING_SESSION") }
        guard s.effectiveEnabled else { return diag("CLICK_IGNORED_NOT_READY") }
        guard noOpenOperation() else { return diag("BLOCKED_BY_OPEN_OPERATION") }
        openSession(.waitingEntry, targetId: target.id, startedBy: .legacyClick, notificationKey: key)
        s.session!.waitingDeadline = at + tuning.entryConfirmationTimeoutMs
        diag("CLICK_ACCEPTED")
        if s.foregroundTarget == target.id, let seen = s.foregroundObservedAt,
           at - seen <= tuning.foregroundObservationMaxAgeMs {
            s.entryHoldTarget = target.id
            s.session!.startedBy = .entry
            s.session!.notificationKey = nil
            beginPreparing()
        }
    }

    // MARK: - Entry / exit

    mutating func targetEntry(_ targetId: String) {
        let target = s.target(targetId)
        s.foregroundTarget = targetId
        s.foregroundObservedAt = at
        guard let target else { return diag("TARGET_NOT_CONFIGURED") }
        let promotesWindow = s.notificationWindows.contains { $0.targetId == targetId }
        guard target.entry || target.verifiedWording || promotesWindow else { return diag("ENTRY_IGNORED_NOT_CONFIGURED") }

        if let current = s.session {
            guard current.targetId == targetId else {
                if s.effectiveEnabled && (target.entry || target.verifiedWording || promotesWindow) {
                    s.entryHoldTarget = targetId
                    s.pendingEntryTarget = targetId
                } else {
                    s.entryHoldTarget = nil
                    s.pendingEntryTarget = nil
                }
                return cleanup("TARGET_SWITCH")
            }
            s.pendingEntryTarget = nil
            s.entryHoldTarget = targetId
            // A verified iOS target consumes its candidate on entry whatever happens next.
            if target.verifiedWording && s.platform == .ios { s.iosCandidate = nil }
            if current.startedBy == .notification {
                promoteNotificationSession()
                return
            }
            if current.state == .restoring {
                guard cancelUnissuedRestore() else {
                    s.pendingEntryTarget = targetId
                    return diag("ENTRY_QUEUED_DURING_ISSUED_RESTORE")
                }
                s.session!.startedBy = .entry
                s.session!.notificationKey = nil
                s.session!.restoreDeadline = nil
                return diag("RESTORE_CANCELLED_ENTRY_RESUMED")
            }
            s.session!.startedBy = .entry
            s.session!.notificationKey = nil
            s.session!.restoreDeadline = nil
            switch current.state {
            case .waitingEntry:
                beginPreparing()
            case .recoveryRequired:
                out.append(.showRecoveryStatus(reason: "PENDING_RECOVERY"))
            default:
                diag("ENTRY_DURING_SESSION")
            }
            return
        }

        if s.pendingEntryTarget == targetId { s.pendingEntryTarget = nil }
        // Reels alone needs its candidate. "When opened" or a live banner already covers this entry.
        if target.verifiedWording && !target.entry && !promotesWindow { return verifiedEntry(target) }
        if target.verifiedWording && s.platform == .ios { s.iosCandidate = nil }
        guard s.effectiveEnabled else { return diag("ENTRY_IGNORED_NOT_READY") }
        guard target.entry || promotesWindow else { return diag("ENTRY_IGNORED_NOT_CONFIGURED") }
        guard noOpenOperation() else { return diag("BLOCKED_BY_OPEN_OPERATION") }
        s.entryHoldTarget = targetId
        openSession(.preparing, targetId: target.id, startedBy: .entry, notificationKey: nil)
        diag("ENTRY_DIM_ACCEPTED")
        beginPreparing()
    }

    mutating func verifiedEntry(_ target: Target) {
        guard s.platform != .android else { return diag("ENTRY_WITHOUT_CLICK") }
        // Every candidate recorded before this entry is used up by it, whatever the outcome.
        let candidate = s.iosCandidate
        s.iosCandidate = nil
        guard let candidate else { return diag("ENTRY_WITHOUT_CANDIDATE") }
        guard candidate.installationId == s.installationId, candidate.epoch == s.epoch else {
            return diag("CANDIDATE_FOREIGN")
        }
        let age = at - candidate.observedAt
        guard age >= 0 else { return diag("CLOCK_ORDER_ERROR") }
        guard age <= s.settings.iosValidityMs else { return diag("CANDIDATE_EXPIRED") }
        guard s.effectiveEnabled else { return diag("ENTRY_IGNORED_NOT_READY") }
        guard noOpenOperation() else { return diag("BLOCKED_BY_OPEN_OPERATION") }
        s.entryHoldTarget = target.id
        openSession(.preparing, targetId: target.id, startedBy: .legacyClick,
                    notificationKey: candidate.candidateId)
        beginPreparing()
    }

    mutating func targetExit(_ targetId: String) {
        if s.entryHoldTarget == targetId { s.entryHoldTarget = nil }
        if s.pendingEntryTarget == targetId { s.pendingEntryTarget = nil }
        if s.foregroundTarget == targetId {
            s.foregroundTarget = noTarget
            s.foregroundObservedAt = at
        }
        if let current = s.session, current.targetId != targetId {
            reconcileSessionHold("EXIT")
            return diag("EXIT_OTHER_TARGET")
        }
        if s.session?.state == .restoring { return diag("DUPLICATE_EXIT") }
        reconcileSessionHold("EXIT")
    }

    mutating func exitObserved(lock: Bool) {
        s.foregroundTarget = nil
        s.foregroundObservedAt = at
        if lock {
            s.entryHoldTarget = nil
            s.pendingEntryTarget = nil
            s.notificationWindows.removeAll()
            s.notificationDimSuppressed = false
        } else {
            s.entryHoldTarget = nil
            s.pendingEntryTarget = nil
        }
        guard let session = s.session else { return }
        switch session.state {
        case .waitingEntry:
            // Another app is expected in front until the target finishes launching; only a lock cancels.
            if lock { endSession("ENTRY_CANCELLED_SCREEN_LOCK") }
        case .preparing, .dimmed, .userControlled, .bypassed:
            reconcileSessionHold(lock ? "SCREEN_LOCK" : "EXIT")
        case .restoring:
            diag("DUPLICATE_EXIT")
        case .recoveryRequired:
            out.append(.showRecoveryStatus(reason: "PENDING_RECOVERY"))
        }
    }

    /// Exit / OFF / lock: release whatever the session holds without starting anything new.
    mutating func cleanup(_ cause: String) {
        guard let session = s.session else { return }
        switch session.state {
        case .waitingEntry:
            endSession("\(cause)_BEFORE_ENTRY")
        case .preparing:
            if session.stage == .issued {
                s.session!.cleanupRequested = true
                diag("\(cause)_DURING_ISSUED_OPERATION")
            } else {
                endSession("\(cause)_BEFORE_DIM")
            }
        case .dimmed, .userControlled:
            startRestore()
        case .bypassed:
            endSession("\(cause)_BYPASSED")
        case .restoring, .recoveryRequired:
            break
        }
    }

    // MARK: - Notification-only triggers

    mutating func targetNotificationObserved(_ targetId: String, shownAgoMs: Int = 0) {
        guard let target = s.target(targetId) else { return diag("TARGET_NOT_CONFIGURED") }
        guard target.notification else { return diag("NOTIFICATION_IGNORED_NOT_CONFIGURED") }
        guard s.effectiveEnabled else { return diag("CANDIDATE_IGNORED_NOT_READY") }
        // iOS held this run back (Shortcuts' rate limiter delays by up to 30 s): its banner has already gone.
        if shownAgoMs >= s.settings.bannerVisibleMs { return diag("NOTIFICATION_BANNER_ALREADY_GONE") }
        let windowId = addIosWindow(target.id, shownAgoMs: shownAgoMs)
        attachOpenNotificationDimToWindows()
        diag("NOTIFICATION_WINDOW_RECORDED")
        preserveDimForNewWindow()
        if s.notificationDimSuppressed { return diag("NOTIFICATION_DIM_SUPPRESSED") }
        if s.session == nil { maybeStartPendingNotification(windowId) }
        else { diag("NOTIFICATION_DURING_SESSION") }
    }

    mutating func notificationWindowEnded(_ sessionId: String) {
        if let window = s.notificationWindows.first(where: { $0.legacySessionId == sessionId }) {
            if window.overflow { return diag("OVERFLOW_WINDOW_END_IGNORED") }
            s.notificationWindows.removeAll { $0.windowId == window.windowId }
            reconcileSessionHold("BANNER_HIDDEN")
            return
        }
        guard let current = s.session else { return diag("NO_SESSION") }
        guard current.sessionId == sessionId else { return diag("STALE_SESSION_TOKEN") }
        guard current.startedBy == .notification else { return diag("NOTIFICATION_WINDOW_CANCELLED") }
        if let window = s.notificationWindows.first(where: { $0.windowId == current.notificationWindowId }), window.overflow {
            return diag("OVERFLOW_WINDOW_END_IGNORED")
        }
        if let windowId = current.notificationWindowId { s.notificationWindows.removeAll { $0.windowId == windowId } }
        reconcileSessionHold("BANNER_HIDDEN")
    }

    mutating func notificationWindowLeaseEnded(_ windowId: String) {
        guard let window = s.notificationWindows.first(where: { $0.windowId == windowId }) else { return diag("STALE_WINDOW_TOKEN") }
        if window.overflow { return diag("OVERFLOW_WINDOW_END_IGNORED") }
        s.notificationWindows.removeAll { $0.windowId == windowId }
        reconcileSessionHold("BANNER_HIDDEN")
    }

    mutating func promoteNotificationSession() {
        guard s.session?.startedBy == .notification else { return diag("NOT_NOTIFICATION_SESSION") }
        let targetId = s.session!.targetId
        s.entryHoldTarget = targetId
        if s.session!.state == .restoring {
            guard cancelUnissuedRestore() else {
                s.pendingEntryTarget = targetId
                return diag("ENTRY_QUEUED_DURING_ISSUED_RESTORE")
            }
        }
        s.pendingEntryTarget = nil
        s.session!.startedBy = .entry
        s.session!.notificationKey = nil
        s.session!.restoreDeadline = nil
        consumeBannersOnEntry(targetId)
        diag("NOTIFICATION_CLICK_PROMOTED")
    }

    /// A start time in the future is not trusted; such a window keeps the whole banner time.
    mutating func addIosWindow(_ targetId: String, shownAgoMs: Int = 0) -> String {
        let id = nextId("w")
        let shownAgo = (0..<s.settings.bannerVisibleMs).contains(shownAgoMs) ? shownAgoMs : 0
        let deadline = deadlineAt()
        addBoundedWindow(NotificationWindow(windowId: id, targetId: targetId,
                                            deadlineAt: deadline == Int.max ? deadline : deadline - shownAgo))
        return s.notificationWindows.contains(where: { $0.windowId == id }) ? id : "overflow:\(targetId)"
    }

    mutating func upsertAndroidWindow(_ n: NotificationInfo) -> String {
        let deadline = deadlineAt()
        if let index = s.notificationWindows.firstIndex(where: {
            !$0.overflow && $0.targetId == n.targetId && $0.key == n.key
        }) {
            let old = s.notificationWindows[index]
            if old.generation == n.generation {
                s.notificationWindows[index].deadlineAt = deadline
                return old.windowId
            }
            s.notificationWindows.remove(at: index)
        }
        let id = nextId("w")
        addBoundedWindow(NotificationWindow(windowId: id, targetId: n.targetId, deadlineAt: deadline,
                                           key: n.key, generation: n.generation))
        return s.notificationWindows.contains(where: { $0.windowId == id }) ? id : "overflow:\(n.targetId)"
    }

    mutating func addBoundedWindow(_ window: NotificationWindow) {
        if window.overflow { return }
        if s.notificationWindows.filter({ !$0.overflow }).count < maxNotificationWindows {
            s.notificationWindows.append(window)
            return
        }
        let overflowId = "overflow:\(window.targetId)"
        if let index = s.notificationWindows.firstIndex(where: { $0.windowId == overflowId }) {
            s.notificationWindows[index].deadlineAt = max(s.notificationWindows[index].deadlineAt, window.deadlineAt)
        } else {
            s.notificationWindows.append(NotificationWindow(windowId: overflowId, targetId: window.targetId,
                                                            deadlineAt: window.deadlineAt, overflow: true))
        }
    }

    func deadlineAt() -> Int {
        let (deadline, overflow) = at.addingReportingOverflow(s.settings.bannerVisibleMs)
        return overflow ? Int.max : deadline
    }

    func activeRemovalTarget(_ targetId: String, _ key: String, _ generation: Int) -> String? {
        s.notificationWindows.first(where: { window in
            !window.overflow && window.key == key && (window.generation == generation || window.generation == nil) &&
                (targetId.isEmpty || window.targetId == targetId)
        })?.targetId
    }

    mutating func removeAndroidWindow(_ targetId: String, _ key: String, _ generation: Int) {
        s.notificationWindows.removeAll {
            !$0.overflow && $0.targetId == targetId && $0.key == key && ($0.generation == generation || $0.generation == nil)
        }
    }

    mutating func promoteEntryHold(_ targetId: String) {
        s.entryHoldTarget = targetId
        s.foregroundTarget = targetId
        s.foregroundObservedAt = at
        guard let current = s.session else {
            s.pendingEntryTarget = targetId
            return
        }
        guard current.targetId == targetId else {
            s.pendingEntryTarget = targetId
            cleanup("TARGET_SWITCH")
            return
        }
        if current.state == .restoring {
            guard cancelUnissuedRestore() else {
                s.pendingEntryTarget = targetId
                return diag("ENTRY_QUEUED_DURING_ISSUED_RESTORE")
            }
        }
        s.pendingEntryTarget = nil
        s.session!.startedBy = .entry
        s.session!.notificationKey = nil
        s.session!.restoreDeadline = nil
        consumeBannersOnEntry(targetId)
        diag("NOTIFICATION_CLICK_PROMOTED")
    }

    /// Opening the app takes over that app's banners: leaving it restores, and their timer no longer holds the dim
    /// (banner tapped, app left 2 s later, the restore waited for the banner timer; iPhone 12 Pro, 2026-10-30).
    /// Another app's banner still showing keeps its own hold.
    mutating func consumeBannersOnEntry(_ targetId: String) {
        s.notificationWindows.removeAll { $0.targetId == targetId }
    }

    mutating func cancelUnissuedRestore() -> Bool {
        guard let current = s.session, current.state == .restoring, current.stage != .issued else { return false }
        if let opId = current.opId, let index = opIndex(opId), s.journal[index].manual { return false }
        cancelPreparedOperation()
        s.session!.state = .dimmed
        s.session!.stage = nil
        s.session!.opId = nil
        s.session!.restoreDeadline = nil
        return true
    }

    mutating func preserveDimForNewWindow() {
        guard !s.notificationDimSuppressed, s.session?.state == .restoring else { return }
        if cancelUnissuedRestore() { diag("RESTORE_CANCELLED_NEW_NOTIFICATION") }
    }

    /// Every live notification token may validate the one unresolved dim operation.
    mutating func attachOpenNotificationDimToWindows() {
        guard let current = s.session, current.notificationWindowId != nil,
              let opId = current.opId,
              let op = s.journal.first(where: { $0.opId == opId }), op.type == .dim, op.phase.isOpen else { return }
        s.notificationWindows = s.notificationWindows.map { window in
            NotificationWindow(windowId: window.windowId, targetId: window.targetId,
                deadlineAt: window.deadlineAt, key: window.key, generation: window.generation,
                operationId: opId, legacySessionId: window.legacySessionId, overflow: window.overflow)
        }
    }

    func hasHoldFor(_ current: Session) -> Bool {
        if let pending = s.pendingEntryTarget, pending != current.targetId { return false }
        if s.entryHoldTarget == current.targetId { return true }
        return !s.notificationWindows.isEmpty
    }

    mutating func reconcileSessionHold(_ cause: String) {
        guard let current = s.session else { resetSuppressionIfIdle(); return }
        if current.state == .waitingEntry || current.state == .recoveryRequired {
            resetSuppressionIfIdle()
            return
        }
        if hasHoldFor(current) { return }
        switch current.state {
        case .preparing:
            if current.stage == .issued {
                s.session!.cleanupRequested = true
                diag("\(cause)_DURING_ISSUED_OPERATION")
            } else {
                endSession("\(cause)_BEFORE_DIM")
            }
        case .dimmed, .userControlled:
            cleanup(cause)
        case .bypassed:
            endSession("\(cause)_BYPASSED")
        case .restoring, .waitingEntry, .recoveryRequired:
            break
        }
    }

    mutating func maybeStartPendingNotification(_ preferredWindowId: String? = nil) {
        guard s.session == nil else { return }
        guard s.pendingEntryTarget == nil else { return }
        if let entry = s.entryHoldTarget {
            s.pendingEntryTarget = entry
            return
        }
        if s.notificationDimSuppressed {
            resetSuppressionIfIdle()
            if s.notificationDimSuppressed { return }
        }
        guard s.effectiveEnabled, noOpenOperation() else { return }
        let active = s.notificationWindows.filter { window in
            at <= window.deadlineAt && s.target(window.targetId)?.notification == true
        }
        let window = active.first(where: { $0.windowId == preferredWindowId }) ?? active.min { lhs, rhs in
            lhs.deadlineAt == rhs.deadlineAt ? lhs.windowId < rhs.windowId : lhs.deadlineAt < rhs.deadlineAt
        }
        guard let window else { return }
        openSession(.preparing, targetId: window.targetId, startedBy: .notification, notificationKey: window.key)
        s.session!.notificationWindowId = window.windowId
        s.session!.restoreDeadline = active.map(\.deadlineAt).min()
        diag("NOTIFICATION_DIM_ACCEPTED")
        beginPreparing()
    }

    mutating func resetSuppressionIfIdle() {
        if s.notificationDimSuppressed && s.entryHoldTarget == nil && s.pendingEntryTarget == nil && s.notificationWindows.isEmpty {
            s.notificationDimSuppressed = false
        }
    }

    // MARK: - Settings & capability

    mutating func settingsChanged(_ p: SettingsPatch) {
        let bad = SettingsValidation.problems(p)
        guard bad.isEmpty else { return diag("SETTINGS_REJECTED_" + bad.joined(separator: "_")) }
        var next = s.settings
        if let v = p.enabled { next.enabled = v }
        if let v = p.targetBrightness { next.targetBrightness = v }
        if let v = p.iosValidityMs { next.iosValidityMs = Int(v) }
        if let v = p.androidTemporaryManualConsent { next.androidTemporaryManualConsent = v }
        if let v = p.bannerVisibleMs { next.bannerVisibleMs = Int(v) }
        if let v = p.targets { next.targets = v.sorted { $0.id < $1.id } }
        guard next != s.settings else { return }
        let turnedOff = s.settings.enabled && !next.enabled
        next.revision = s.settings.revision + 1
        s.settings = next
        diag("SETTINGS_APPLIED")

        // Drop candidates for apps the user removed.
        let keptCandidates = s.notificationCandidates.filter { s.target($0.targetId) != nil }
        s.notificationCandidates = keptCandidates
        let notificationTargetIds = Set(s.settings.targets.filter(\.notification).map(\.id))
        s.notificationWindows.removeAll { window in
            !notificationTargetIds.contains(window.targetId)
        }
        if s.target(instagramTargetId)?.verifiedWording != true { s.iosCandidate = nil }

        if turnedOff {
            s.pendingEntryTarget = nil
            s.entryHoldTarget = nil
            s.notificationWindows.removeAll()
            s.notificationDimSuppressed = false
            clearCandidates()
            cleanup("OFF")
            return
        }
        if let pending = s.pendingEntryTarget, s.target(pending) == nil {
            s.pendingEntryTarget = nil
        }
        if let hold = s.entryHoldTarget {
            let target = s.target(hold)
            if target.map({ $0.entry || $0.notification || $0.verifiedWording }) != true {
                s.entryHoldTarget = nil
            }
        }
        guard let current = s.session else { return }
        guard let target = s.target(current.targetId) else { return cleanup("TARGET_REMOVED") }
        if !target.entry && !target.notification && !target.verifiedWording {
            cleanup("TARGET_REMOVED")
        } else {
            reconcileSessionHold("TARGET_CONFIGURATION_CHANGED")
        }
    }

    mutating func capabilityChanged(_ readiness: Readiness, _ reason: String?) {
        s.readiness = readiness
        s.readinessReason = reason
        // An entry that arrived while not ready cannot be trusted later; the user can re-enter.
        if readiness != .ready { s.pendingEntryTarget = nil }
        diag("READINESS_\(readiness.rawValue)")
        guard readiness != .ready else { return }
        s.entryHoldTarget = nil
        s.pendingEntryTarget = nil
        s.notificationWindows.removeAll()
        s.notificationDimSuppressed = false
        clearCandidates()
        // Losing foreground observation means we can no longer promise exit restoration; release what we hold now.
        // Legacy entry sessions can still exit through the watcher after an NLS disconnect (TC-AND-018).
        // Banner sessions lost their leases above; release ownership now instead of losing their timer.
        let observationLost = reason == "USAGE_ACCESS" || reason == "USAGE_QUERY_FAILED"
            || reason?.contains("MONITORING") == true || s.session?.startedBy == .notification
        if observationLost, let active = s.session, active.state == .dimmed || active.state == .userControlled {
            diag("NOT_READY_RESTORE")
            startRestore()
            return
        }
        if let session = s.session, session.state == .waitingEntry || (session.state == .preparing && session.stage != .issued) {
            endSession("NOT_READY_BEFORE_DIM")
        }
    }

    // MARK: - Dim path

    mutating func beginPreparing() {
        s.session!.state = .preparing
        s.session!.stage = .reading
        s.session!.waitingDeadline = nil
        out.append(.readBrightness(sessionId: s.session!.sessionId, purpose: .dim))
    }

    mutating func brightnessObserved(_ sid: String, _ purpose: ReadPurpose, _ obs: BrightnessReading?) {
        guard let session = s.session, session.sessionId == sid, session.stage == .reading else {
            return diag("STALE_READ_IGNORED")
        }
        switch (session.state, purpose) {
        case (.preparing, .dim):
            guard let obs, Levels.isValid(obs, s.platform) else {
                s.readiness = .degraded
                s.readinessReason = "BRIGHTNESS_READ_FAILED"
                return endSession("BRIGHTNESS_READ_FAILED")
            }
            if obs.level <= session.targetLevel {
                s.notificationDimSuppressed = true
                s.session!.state = .bypassed
                s.session!.stage = nil
                diag("BYPASSED_ALREADY_AT_OR_BELOW_TARGET")
                if s.entryHoldTarget == nil { endSession("BYPASSED_NOTIFICATION") }
                return
            }
            let autoMode = s.platform == .android && obs.mode == .auto
            if autoMode && !s.settings.androidTemporaryManualConsent {
                return endSession("AUTO_MODE_CONSENT_REQUIRED")
            }
            let op = newOp(.dim, preimage: obs,
                           patch: Patch(level: session.targetLevel, mode: autoMode ? .manual : nil), manual: false)
            s.session!.baseline = obs
            s.session!.stage = .persisting
            s.session!.opId = op
            out.append(.persistSnapshot(opId: op, sessionId: sid, baseline: obs))
        case (.restoring, .restore):
            guard let obs, Levels.isValid(obs, s.platform) else { return toRecovery("RESTORE_READ_FAILED") }
            releaseExternallyChangedFields(obs)
            let current = s.session!
            let patch = Patch(level: current.own.level ? current.baseline?.level : nil,
                              mode: current.own.mode ? current.baseline?.mode : nil)
            if patch.isEmpty { return endSession("RESTORE_SKIPPED_EXTERNAL_CHANGE") }
            let op = newOp(.restore, preimage: obs, patch: patch, manual: false)
            s.session!.stage = .persisting
            s.session!.opId = op
            out.append(.persistJournal(opId: op, sessionId: sid))
        default:
            diag("STALE_READ_IGNORED")
        }
    }

    mutating func persisted(_ opId: String, snapshot: Bool) {
        guard let session = s.session, session.opId == opId, session.stage == .persisting,
              session.state == (snapshot ? .preparing : .restoring) else {
            return diag("STALE_PERSIST_ACK")
        }
        s.session!.stage = .awaitingIssue
        out.append(.issueOperation(opId: opId))
    }

    mutating func persistFailed(_ opId: String, snapshot: Bool) {
        guard let session = s.session, session.opId == opId, session.stage == .persisting else {
            return diag("STALE_PERSIST_ACK")
        }
        if let i = opIndex(opId) { s.journal[i].phase = .cancelled }
        if snapshot {
            s.readiness = .degraded
            s.readinessReason = "SNAPSHOT_PERSIST_FAILED"
            endSession("SNAPSHOT_PERSIST_FAILED")
        } else {
            toRecovery("JOURNAL_PERSIST_FAILED")
        }
    }

    /// The validation gate right before the OS write (App Intent ValidateOperation).
    mutating func operationIssued(_ opId: String) {
        guard let i = opIndex(opId) else { return diag("UNKNOWN_OPERATION") }
        guard s.journal[i].phase == .prepared, let session = s.session, session.opId == opId,
              session.stage == .awaitingIssue else {
            if s.journal[i].phase == .prepared { s.journal[i].phase = .cancelled }
            return diag("OPERATION_VALIDATION_REJECTED")
        }
        s.journal[i].phase = .issued
        s.journal[i].issuedAt = at
        s.session!.stage = .issued
        let patch = s.journal[i].patch
        switch s.journal[i].type {
        case .dim:
            if let mode = patch.mode { out.append(.writeAutoBrightnessMode(opId: opId, mode: mode)) }
            if let level = patch.level { out.append(.writeBrightness(opId: opId, level: level)) }
        case .restore:
            if let level = patch.level { out.append(.writeBrightness(opId: opId, level: level)) }
            if let mode = patch.mode { out.append(.writeAutoBrightnessMode(opId: opId, mode: mode)) }
        }
    }

    /// The write ran, but no independent reading has confirmed it. Keep the journal open and the session
    /// optimistically dimmed; a later reading decides commit, no-effect, or user control. Never promote to
    /// COMMITTED here: the requested level is not evidence.
    mutating func operationEffectClaimed(_ opId: String) {
        guard let i = opIndex(opId) else { return diag("UNKNOWN_OPERATION") }
        guard s.journal[i].phase == .issued, s.journal[i].claimedAt == nil,
              let session = s.session, session.opId == opId else {
            return diag("EFFECT_CLAIM_REJECTED")
        }
        s.journal[i].claimedAt = at
        switch s.journal[i].type {
        case .dim:
            let patch = s.journal[i].patch
            s.session!.applied = patch
            s.session!.own = Ownership(level: patch.level != nil, mode: patch.mode != nil)
            s.session!.state = .dimmed
            if session.cleanupRequested {
                diag("DIM_CLAIMED_AFTER_CLEANUP_REQUEST")
                startRestore()
            } else {
                diag("EFFECT_CLAIMED")
            }
        case .restore:
            diag("EFFECT_CLAIMED")
        }
    }

    enum OpResult {
        case verified(BrightnessReading)
        case noEffect(BrightnessReading?)
        case indeterminate
    }

    mutating func operationResult(_ opId: String, _ result: OpResult) {
        guard let i = opIndex(opId) else { return diag("UNKNOWN_OPERATION") }
        guard s.journal[i].phase == .issued else {
            if s.journal[i].observed == nil, case .verified(let obs) = result { s.journal[i].observed = obs }
            return diag("LATE_OR_DUPLICATE_RESULT")
        }
        guard let session = s.session, session.opId == opId else {
            // A result for an operation that no longer belongs to the live session: ledger only.
            s.journal[i].phase = .indeterminate
            return diag("FOREIGN_SESSION_RESULT")
        }
        let op = s.journal[i]
        switch result {
        case .indeterminate:
            s.journal[i].phase = .indeterminate
            toRecovery("OPERATION_INDETERMINATE")
        case .noEffect(let obs):
            s.journal[i].phase = .failedNoEffect
            s.journal[i].observed = obs
            if op.type == .dim {
                endSession("DIM_FAILED_NO_EFFECT")
            } else {
                toRecovery(op.manual ? "MANUAL_RESTORE_FAILED" : "RESTORE_FAILED")
            }
        case .verified(let obs):
            guard Levels.isValid(obs, s.platform) else {
                s.journal[i].phase = .indeterminate
                return toRecovery("OPERATION_RESULT_INVALID_OBSERVATION")
            }
            s.journal[i].observed = obs
            if op.type == .dim {
                dimVerified(i, obs, session)
            } else {
                restoreVerified(i, obs, session)
            }
        }
    }

    mutating func dimVerified(_ i: Int, _ obs: BrightnessReading, _ session: Session) {
        let patch = s.journal[i].patch
        let tol = Levels.tolerance(s.platform)
        // iOS fades a write and delays rapid repeats, so the readback can land part-way (20 % on the way to 15 %,
        // iPhone 16 Pro). A reading that left the baseline toward the target is this write still arriving.
        let levelTook = patch.level.map { target in
            abs(obs.level - target) <= tol || session.baseline.map { base in
                abs(obs.level - base.level) > tol && (min(base.level, target)...max(base.level, target)).contains(obs.level)
            } == true
        } ?? false
        let modeTook = patch.mode.map { obs.mode == $0 } ?? false
        guard levelTook || modeTook else {
            s.journal[i].phase = .failedNoEffect
            return endSession("DIM_NO_EFFECT_OBSERVED")
        }
        s.journal[i].phase = .committed
        s.session!.applied = Patch(level: levelTook ? patch.level : nil, mode: modeTook ? patch.mode : nil)
        s.session!.own = Ownership(level: levelTook, mode: modeTook)
        s.session!.opId = nil
        s.session!.stage = nil
        let complete = levelTook == (patch.level != nil) && modeTook == (patch.mode != nil)
        if !complete {
            if session.startedBy == .notification {
                // A live banner must not spin through repeated dim/restore attempts after a partial write.
                s.notificationDimSuppressed = true
            }
            diag("DIM_PARTIAL")
            startRestore()
        } else if session.cleanupRequested || !hasHoldFor(session) {
            diag("DIM_APPLIED_AFTER_CLEANUP_REQUEST")
            startRestore()
        } else {
            s.session!.state = .dimmed
            if session.startedBy == .notification {
                // Kept for older adapters; active lease deadlines live on RuntimeState.
                s.session!.restoreDeadline = s.notificationWindows.map(\.deadlineAt).min()
            }
            diag("DIM_APPLIED")
        }
    }

    // MARK: - Restore path

    mutating func startRestore() {
        guard let session = s.session else { return }
        if !session.own.level && !session.own.mode {
            return endSession("RESTORE_SKIPPED_EXTERNAL_CHANGE")
        }
        s.session!.state = .restoring
        s.session!.stage = .reading
        s.session!.opId = nil
        s.session!.restoreDeadline = nil
        out.append(.readBrightness(sessionId: session.sessionId, purpose: .restore))
    }

    mutating func externalChange(_ obs: BrightnessReading) {
        guard let session = s.session, session.state == .dimmed || session.state == .userControlled,
              Levels.isValid(obs, s.platform) else { return }
        releaseExternallyChangedFields(obs)
    }

    /// Field-level ownership: a field whose current value no longer matches what we applied
    /// was changed by someone else and is never written back automatically.
    mutating func releaseExternallyChangedFields(_ obs: BrightnessReading) {
        guard var session = s.session else { return }
        if session.own.level, let applied = session.applied.level,
           Levels.userChangedLevel(obs.level, applied: applied, baseline: session.baseline?.level, s.platform) {
            session.own.level = false
            s.notificationDimSuppressed = true
            diag("OWNERSHIP_RELEASED_LEVEL")
        }
        if session.own.mode, let applied = session.applied.mode, obs.mode != applied {
            session.own.mode = false
            s.notificationDimSuppressed = true
            diag("OWNERSHIP_RELEASED_MODE")
        }
        if !session.own.level && session.state == .dimmed { session.state = .userControlled }
        s.session = session
    }

    mutating func restoreVerified(_ i: Int, _ obs: BrightnessReading, _ session: Session) {
        let op = s.journal[i]
        let tol = Levels.tolerance(s.platform)
        let dimPatch = dimPatchOf(session)
        var restored = true, stuck = false
        if let target = op.patch.level {
            if abs(obs.level - target) > tol {
                restored = false
                let applied = session.applied.level ?? dimPatch.level
                if op.manual || applied.map({ abs(obs.level - $0) <= tol }) ?? true { stuck = true }
            }
        }
        if let target = op.patch.mode, obs.mode != target {
            restored = false
            let applied = session.applied.mode ?? dimPatch.mode
            if op.manual || applied == nil || obs.mode == applied { stuck = true }
        }
        if restored {
            s.journal[i].phase = .committed
            return endSession(op.manual ? "MANUAL_RESTORE_DONE" : "RESTORED")
        }
        if stuck {
            s.journal[i].phase = .failedNoEffect
            return toRecovery(op.manual ? "MANUAL_RESTORE_NOT_CONFIRMED" : "RESTORE_NOT_EFFECTIVE")
        }
        // Every unrestored field now holds a third value: someone else changed it after our write.
        s.journal[i].phase = .committed
        s.session!.state = .userControlled
        endSession("RESTORE_SUPERSEDED_BY_EXTERNAL_CHANGE")
    }

    mutating func manualRestore(reset: Bool) {
        guard let session = s.session else {
            out.append(.showRecoveryStatus(reason: "NO_SNAPSHOT"))
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        guard [.dimmed, .userControlled, .recoveryRequired].contains(session.state) else {
            if session.stage == .issued || session.state == .restoring {
                out.append(.showRecoveryStatus(reason: "OPERATION_IN_PROGRESS"))
                return diag("MANUAL_RESTORE_BUSY")
            }
            out.append(.showRecoveryStatus(reason: "NO_SNAPSHOT"))
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        guard let baseline = session.baseline else {
            out.append(.showRecoveryStatus(reason: "NO_SNAPSHOT"))
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        // The user asked explicitly: ownership is not re-checked, but only fields we may have changed are written.
        let touched = dimPatchOf(session)
        let patch = Patch(level: (session.applied.level ?? touched.level) != nil ? baseline.level : nil,
                          mode: (session.applied.mode ?? touched.mode) != nil ? baseline.mode : nil)
        guard !patch.isEmpty else {
            out.append(.showRecoveryStatus(reason: "NO_SNAPSHOT"))
            return diag("MANUAL_RESTORE_NO_SNAPSHOT")
        }
        s.pendingEntryTarget = nil
        s.notificationWindows.removeAll()
        s.notificationDimSuppressed = s.entryHoldTarget != nil
        let op = newOp(.restore, preimage: nil, patch: patch, manual: true)
        s.session!.state = .restoring
        s.session!.stage = .persisting
        s.session!.opId = op
        s.session!.resetRequested = reset
        diag("MANUAL_RESTORE_STARTED")
        out.append(.persistJournal(opId: op, sessionId: session.sessionId))
    }

    mutating func recoveryDismissed() {
        guard s.session?.state == .recoveryRequired else { return diag("NOTHING_TO_DISMISS") }
        s.entryHoldTarget = nil
        s.pendingEntryTarget = nil
        s.notificationWindows.removeAll()
        s.notificationDimSuppressed = false
        endSession("RECOVERY_DISMISSED_BY_USER")
    }

    mutating func dataReset() {
        guard let session = s.session else { return wipe() }
        s.entryHoldTarget = nil
        s.pendingEntryTarget = nil
        s.notificationWindows.removeAll()
        s.notificationDimSuppressed = false
        switch session.state {
        case .dimmed, .userControlled:
            s.session!.resetRequested = true
            diag("RESET_WAITS_FOR_RESTORE")
            startRestore()
        case .recoveryRequired:
            manualRestore(reset: true)
        case .waitingEntry, .bypassed:
            endSession("RESET")
            wipe()
        case .preparing where session.stage != .issued:
            endSession("RESET")
            wipe()
        case .preparing, .restoring:
            out.append(.showRecoveryStatus(reason: "OPERATION_IN_PROGRESS"))
            diag("RESET_DEFERRED_OPERATION_IN_PROGRESS")
        }
    }

    mutating func wipe() {
        let keepRevision = s.settings.revision
        var fresh = RuntimeState(platform: s.platform, installationId: s.installationId, epoch: s.epoch, at: s.lastAt)
        fresh.settings.revision = keepRevision + 1
        fresh.seq = s.seq
        fresh.readinessReason = "DATA_RESET"
        s = fresh
        out.append(.wipeRuntimeData)
        diag("DATA_RESET_DONE")
    }

    // MARK: - Process & clock lifecycle

    mutating func processRestarted(_ e: Event, foreground: String?) {
        if e.installationId != s.installationId {
            // Runtime state restored from another device (backup/sync) is never used (FR-15).
            let settings = s.settings
            let seq = s.seq
            s = RuntimeState(platform: s.platform, installationId: e.installationId, epoch: e.epoch, at: e.at)
            s.settings = settings
            s.seq = seq
            s.readinessReason = "INSTALLATION_CHANGED"
            out.append(.wipeRuntimeData)
            return diag("FOREIGN_RUNTIME_DISCARDED")
        }
        if e.epoch != s.epoch {
            s.epoch = e.epoch
            s.lastAt = e.at
            s.foregroundTarget = nil
            s.foregroundObservedAt = nil
            s.pendingEntryTarget = nil
            s.entryHoldTarget = nil
            s.notificationWindows.removeAll()
            s.notificationDimSuppressed = false
            clearCandidates()
            guard let session = s.session else { return diag("REBOOT_DETECTED") }
            switch session.state {
            case .waitingEntry, .bypassed:
                endSession("REBOOT_DETECTED")
            case .preparing where session.stage != .issued:
                endSession("REBOOT_DETECTED")
            case .recoveryRequired:
                out.append(.showRecoveryStatus(reason: "PENDING_RECOVERY"))
            case .preparing, .dimmed, .userControlled, .restoring:
                markOpenOperationIndeterminate()
                toRecovery("REBOOT_WITH_OPEN_SESSION")
            }
            return
        }
        s.lastAt = max(s.lastAt, e.at)
        advanceTime()
        if let fg = foreground {
            s.foregroundTarget = fg
            s.foregroundObservedAt = e.at
            if s.entryHoldTarget != nil && s.entryHoldTarget != fg {
                s.entryHoldTarget = nil
                s.pendingEntryTarget = nil
            }
        }
        guard let session = s.session else { return diag("PROCESS_RESTARTED") }
        switch session.state {
        case .waitingEntry:
            break
        case .preparing, .restoring:
            if session.stage == .issued {
                markOpenOperationIndeterminate()
                toRecovery("PROCESS_RESTART_DURING_OPERATION")
            } else if session.state == .preparing {
                endSession("PROCESS_RESTART_BEFORE_DIM")
            } else {
                cancelPreparedOperation()
                startRestore()
            }
        case .dimmed, .userControlled:
            if let fg = foreground, fg != session.targetId {
                reconcileSessionHold("RESTART_FOREGROUND_CHANGED")
            } else if foreground == nil {
                diag("RESTART_FOREGROUND_UNKNOWN")
            }
        case .bypassed:
            if let fg = foreground, fg != session.targetId { endSession("EXIT_BYPASSED") }
        case .recoveryRequired:
            out.append(.showRecoveryStatus(reason: "PENDING_RECOVERY"))
        }
    }

    mutating func clockDiscontinuity(_ e: Event) {
        s.epoch = e.epoch
        s.lastAt = e.at
        s.pendingEntryTarget = nil
        s.entryHoldTarget = nil
        s.notificationWindows.removeAll()
        s.notificationDimSuppressed = false
        clearCandidates()
        if s.session?.state == .waitingEntry { endSession("CLOCK_DISCONTINUITY") }
        // Re-base in-flight timers on the new clock instead of comparing across epochs.
        if let opId = s.session?.opId, let i = opIndex(opId), s.journal[i].phase == .issued {
            s.journal[i].issuedAt = e.at
        }
        reconcileSessionHold("CLOCK_DISCONTINUITY")
        diag("CLOCK_DISCONTINUITY")
    }

    /**
     A second target's entry can arrive while the first session is still restoring. Once that restore ends,
     start the pending target here so the core, not each adapter, owns the transition.
     */
    mutating func maybeStartPendingEntry() {
        guard let pending = s.pendingEntryTarget else { return }
        guard s.session == nil else { return }
        guard s.foregroundTarget == pending else {
            s.pendingEntryTarget = nil
            return
        }
        // Reels alone cannot start from a queued entry: its candidate was consumed by that entry.
        let hasWindow = s.notificationWindows.contains { $0.targetId == pending }
        guard let target = s.target(pending),
              target.entry || (target.notification && (!target.verifiedWording || hasWindow)) else {
            s.pendingEntryTarget = nil
            return
        }
        guard s.effectiveEnabled, noOpenOperation() else { return }
        s.pendingEntryTarget = nil
        s.entryHoldTarget = pending
        openSession(.preparing, targetId: pending, startedBy: .entry, notificationKey: nil)
        diag("PENDING_ENTRY_STARTED")
        beginPreparing()
    }

    // MARK: - Helpers

    /// Two steps on purpose: nextId() mutates seq, and argument evaluation order must not drop it.
    mutating func openSession(_ state: SessionState, targetId: String, startedBy: SessionTrigger,
                              notificationKey: String?) {
        let created = newSession(state, targetId: targetId, startedBy: startedBy, notificationKey: notificationKey)
        s.session = created
    }

    mutating func newSession(_ state: SessionState, targetId: String, startedBy: SessionTrigger,
                             notificationKey: String?) -> Session {
        Session(sessionId: nextId("s"), state: state, configRevision: s.settings.revision,
                targetLevel: Levels.target(s.settings, s.platform), startedAt: at,
                trigger: notificationKey ?? targetId,
                baseline: nil, applied: Patch(), own: Ownership(level: false, mode: false), stage: nil,
                opId: nil, waitingDeadline: nil, cleanupRequested: false, resetRequested: false,
                targetId: targetId, startedBy: startedBy, notificationKey: notificationKey, restoreDeadline: nil)
    }

    mutating func newOp(_ type: OpType, preimage: BrightnessReading?, patch: Patch, manual: Bool) -> String {
        let id = nextId("o")
        s.journal.append(JournalEntry(opId: id, sessionId: s.session!.sessionId,
                                      configRevision: s.session!.configRevision, type: type, preimage: preimage,
                                      patch: patch, phase: .prepared, issuedAt: nil, observed: nil, manual: manual))
        if type == .dim, s.session?.notificationWindowId != nil {
            for index in s.notificationWindows.indices {
                s.notificationWindows[index].operationId = id
            }
        }
        return id
    }

    mutating func nextId(_ prefix: String) -> String {
        s.seq += 1
        return "\(prefix)\(s.seq)"
    }

    func opIndex(_ opId: String) -> Int? { s.journal.firstIndex { $0.opId == opId } }

    func noOpenOperation() -> Bool { !s.journal.contains { $0.phase.isOpen } }

    func dimPatchOf(_ session: Session) -> Patch {
        s.journal.last { $0.sessionId == session.sessionId && $0.type == .dim }?.patch ?? Patch()
    }

    mutating func clearCandidates() {
        s.iosCandidate = nil
        s.notificationCandidates.removeAll()
    }

    mutating func cancelPreparedOperation() {
        if let opId = s.session?.opId, let i = opIndex(opId), s.journal[i].phase == .prepared {
            s.journal[i].phase = .cancelled
        }
    }

    mutating func markOpenOperationIndeterminate() {
        if let opId = s.session?.opId, let i = opIndex(opId) {
            if s.journal[i].phase == .issued { s.journal[i].phase = .indeterminate }
            if s.journal[i].phase == .prepared { s.journal[i].phase = .cancelled }
        }
    }

    mutating func endSession(_ code: String) {
        guard let session = s.session else { return }
        cancelPreparedOperation()
        diag(code)
        if session.startedBy == .notification && !s.notificationWindows.isEmpty && code != "RESTORED" {
            s.notificationDimSuppressed = true
        }
        s.session = nil
        if session.resetRequested { wipe() } else { resetSuppressionIfIdle() }
    }

    mutating func toRecovery(_ code: String) {
        guard s.session != nil else { return }
        s.session!.state = .recoveryRequired
        s.session!.stage = nil
        s.session!.resetRequested = false
        diag(code)
        out.append(.showRecoveryStatus(reason: code))
    }

    mutating func diag(_ code: String) {
        out.append(.recordDiagnostic(code: code, sessionId: s.session?.sessionId))
    }

    /// Keep every open entry and the live session's entries; keep a bounded tail of closed history.
    mutating func pruneJournal() {
        let live = s.session?.sessionId
        let closedIdx = s.journal.indices.filter { !s.journal[$0].phase.isOpen && s.journal[$0].sessionId != live }
        let drop = Set(closedIdx.dropLast(tuning.closedJournalRetention))
        if !drop.isEmpty {
            s.journal = s.journal.indices.filter { !drop.contains($0) }.map { s.journal[$0] }
        }
    }
}
