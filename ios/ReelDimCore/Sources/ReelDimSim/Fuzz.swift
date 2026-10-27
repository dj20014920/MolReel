import ReelDimCore

/// SplitMix64 — reproduced bit-for-bit in android/core Fuzz.kt.
public struct SplitMix64 {
    var state: UInt64

    public init(seed: UInt64) { state = seed }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    public mutating func int(_ n: Int) -> Int { Int(next() % UInt64(n)) }

    public mutating func pick<T>(_ xs: [T]) -> T { xs[int(xs.count)] }
}

public func fnv1a64(_ s: String, _ seed: UInt64 = 0xCBF2_9CE4_8422_2325) -> UInt64 {
    var h = seed
    for b in s.utf8 {
        h ^= UInt64(b)
        h &*= 0x0000_0100_0000_01B3
    }
    return h
}

public func hex(_ v: UInt64) -> String {
    let s = String(v, radix: 16)
    return String(repeating: "0", count: 16 - s.count) + s
}

public struct FuzzOutcome {
    public var digest: UInt64
    public var steps: Int
    public var violations: [String]
    /// "FROM>TO" for every reducer step, for transition coverage reporting.
    public var transitions: [String]
}

/// Generates one random history and checks INV-01…INV-12 after every reducer step.
/// `notificationsOnly` drops every entry/click trigger so that INV-01 can demand zero writes.
public func fuzzHistory(seed: UInt64, steps: Int = 60, notificationsOnly: Bool = false) -> FuzzOutcome {
    var rng = SplitMix64(seed: seed)
    let platform: Platform = seed % 2 == 0 ? .ios : .android
    var state = RuntimeState(platform: platform, installationId: "device-A", epoch: "boot-1")
    state.readiness = .ready
    state.readinessReason = nil
    state.settings.androidTemporaryManualConsent = rng.int(2) == 0
    let genericTargets = [Target(id: "app.fuzz.a", entry: true, notification: true),
                          Target(id: "app.fuzz.b", entry: true, notification: true)]
    state.settings.targets = ([instagramTarget] + genericTargets).sorted { $0.id < $1.id }
    let levels = platform == .ios ? [1000, 1500, 1600, 6000, 10000] : [20, 38, 39, 153, 255]
    let device = SimDevice(level: rng.pick(levels), mode: platform == .ios ? nil : rng.pick([.auto, .manual]))
    let h = Harness(state: state, device: device)
    let monitor = InvariantMonitor()
    var transitions: [String] = []
    h.observer = { before, event, after, cmds in
        monitor.check(before, event, after, cmds)
        transitions.append("\(before.label)>\(after.label)")
    }

    let outcomes: [WriteOutcome] = [.normal, .normal, .normal, .noEffect, .silentNoEffect, .modeOnly,
                                    .externalOverride, .indeterminate, .lost, .hold, .holdBeforeIssue]
    var t = 0
    var epochN = 1
    var key = 0
    for _ in 0..<steps {
        t += rng.pick([0, 1, 250, 500, 500, 2_000, 2_000, 10_000, 10_001, 44_999, 45_000, 45_001, 60_000])
        switch rng.int(24) {
        case 0, 1, 2:
            if platform == .ios {
                if !notificationsOnly && rng.int(3) == 0 {
                    h.dispatch(.targetNotificationObserved(targetId: rng.pick(genericTargets).id), at: t)
                } else {
                    h.dispatch(.reelCandidateObserved, at: t)
                }
            } else {
                if !notificationsOnly && rng.int(4) == 0 {
                    let target = rng.pick(genericTargets)
                    let key = rng.int(4)
                    let generation = rng.pick([0, 1, -17])
                    h.dispatch(.notificationUpdated(NotificationInfo(
                        packageName: target.id, personalProfile: true, key: "g\(key)", generation: generation,
                        classification: .notRequired, isGroupSummary: false, targetId: target.id)), at: t)
                } else {
                    key = rng.int(3)
                    h.dispatch(.notificationUpdated(NotificationInfo(
                        packageName: rng.int(8) == 0 ? "com.example.other" : instagramPackage, personalProfile: true,
                        key: "k\(key)", generation: rng.pick([0, 0, 1]),
                        classification: rng.pick([.reelShare, .reelShare, .nonReel, .unknown, .groupAmbiguous]),
                        isGroupSummary: rng.int(6) == 0)), at: t)
                }
            }
        case 3, 4, 5:
            if notificationsOnly {
                h.dispatch(.timeAdvanced, at: t)
            } else if platform == .android && h.state.session?.state != .waitingEntry && rng.int(2) == 0 {
                if h.state.notificationWindows.contains(where: { $0.key != nil }) && rng.int(2) == 0 {
                    let w = rng.pick(h.state.notificationWindows.filter { $0.key != nil })
                    let generation = rng.int(4) == 0 ? (w.generation ?? 0) + 1 : (w.generation ?? 0)
                    h.dispatch(.notificationRemoved(key: w.key!, generation: generation,
                        reason: rng.pick([.click, .cancel, .cancelAll, .appCancel]), targetId: w.targetId), at: t)
                } else {
                    let candidates = h.state.androidCandidates
                    var key = "k\(rng.int(3))", generation = 0
                    if !candidates.isEmpty && rng.int(4) != 0 {
                        let c = rng.pick(candidates)
                        key = c.key
                        generation = c.generation
                    } else {
                        generation = rng.pick([0, 0, 1])
                    }
                    h.dispatch(.notificationRemoved(key: key, generation: generation,
                        reason: rng.pick([.click, .click, .click, .cancel, .cancelAll, .appCancel])), at: t)
                }
            } else {
                if rng.int(2) == 0 { h.dispatch(.targetEntryObserved(targetId: rng.pick(genericTargets).id), at: t) }
                else { h.dispatch(.instagramEntryObserved, at: t) }
            }
        case 6, 7:
            if notificationsOnly {
                h.dispatch(.timeAdvanced, at: t)
            } else {
                if rng.int(5) == 0 { h.dispatch(.screenLockObserved, at: t) }
                else if rng.int(3) == 0 { h.dispatch(.targetExitObserved(targetId: rng.pick(genericTargets).id), at: t) }
                else { h.dispatch(platform == .ios ? .instagramExitObserved : .otherAppForegroundConfirmed, at: t) }
            }
        case 8:
            h.dispatch(.timeAdvanced, at: t)
        case 9, 10:
            h.device.level = rng.pick(levels)
            if platform == .android {
                if rng.int(3) == 0 { h.device.mode = rng.pick([.auto, .manual]) }
                h.dispatch(.externalSettingChangeObserved(BrightnessReading(level: h.device.level, mode: h.device.mode)), at: t)
            }
        case 11:
            h.dispatch(.settingsChanged(SettingsPatch(enabled: rng.int(4) != 0)), at: t)
        case 12:
            let patches: [SettingsPatch] = [SettingsPatch(targetBrightness: .nan), SettingsPatch(targetBrightness: -0.1),
                                            SettingsPatch(targetBrightness: 1.5), SettingsPatch(iosValidityMs: -1),
                                            SettingsPatch(iosValidityMs: 1.5), SettingsPatch(targetBrightness: 0.2),
                                            SettingsPatch(androidTemporaryManualConsent: true)]
            h.dispatch(.settingsChanged(rng.pick(patches)), at: t)
        case 13:
            let r: Readiness = rng.pick([.ready, .ready, .ready, .ready, .degraded, .needsSetup])
            h.dispatch(.capabilityChanged(r, reason: r == .ready ? nil : "FUZZ"), at: t)
        case 14:
            let fg: String? = switch rng.int(3) {
            case 0: rng.pick(genericTargets).id
            case 1: noTarget
            default: nil
            }
            h.dispatch(.processRestarted(foregroundTarget: fg), at: t)
        case 15:
            epochN += 1
            h.epoch = "boot-\(epochN)"
            if rng.int(2) == 0 {
                t = rng.int(1_000)
                h.dispatch(.processRestarted(instagramForeground: nil), at: t)
            } else {
                h.dispatch(.clockDiscontinuity, at: t)
            }
        case 16:
            h.dispatch(rng.pick([.manualRestoreRequested, .recoveryDismissed, .dataResetRequested]), at: t)
        case 17, 18:
            if h.hasHeldOperation {
                h.release(rng.pick(outcomes.filter { $0 != .hold && $0 != .holdBeforeIssue }))
            } else {
                h.dispatch(.timeAdvanced, at: t)
            }
        case 19:
            let op = "o\(rng.int(max(h.state.seq, 1)) + 1)"
            h.dispatch(rng.pick([.operationVerified(opId: op, BrightnessReading(level: h.device.level, mode: h.device.mode)),
                                 .operationIndeterminate(opId: op), .operationIssued(opId: op)]), at: t)
        case 20:
            h.dispatchRaw(Event(.instagramEntryObserved, at: t, epoch: h.epoch, installationId: "device-B"))
        case 21:
            if !notificationsOnly && !h.state.notificationWindows.isEmpty && rng.int(3) == 0 {
                let w = rng.pick(h.state.notificationWindows)
                h.dispatch(.notificationWindowLeaseEnded(windowId: w.windowId), at: t)
            } else {
                h.dispatch(.timeAdvanced, at: t)
            }
        case 22:
            if !notificationsOnly {
                if platform == .ios {
                    h.dispatch(.targetNotificationObserved(targetId: rng.pick(genericTargets).id), at: t)
                } else {
                    let target = rng.pick(genericTargets)
                    h.dispatch(.notificationUpdated(NotificationInfo(
                        packageName: target.id, personalProfile: true, key: "b\(rng.int(3))",
                        generation: rng.pick([0, 1, -17]), classification: .notRequired,
                        isGroupSummary: false, targetId: target.id)), at: t)
                }
            } else {
                h.dispatch(.timeAdvanced, at: t)
            }
        default:
            h.policy.readFails = rng.int(10) == 0
            h.policy.snapshotPersistFails = rng.int(10) == 0
            h.policy.journalPersistFails = rng.int(10) == 0
            h.policy.dimWrite = rng.pick(outcomes)
            h.policy.restoreWrite = rng.pick(outcomes)
            h.policy.overrideLevel = rng.pick(levels)
        }
    }
    var violations = monitor.violations
    if notificationsOnly && !h.writes.isEmpty { violations.append("INV-01 writes without entry: \(h.writes)") }
    return FuzzOutcome(digest: fnv1a64(h.trace.joined(separator: "\n")), steps: h.trace.count,
                       violations: violations.map { "seed \(seed): \($0)" }, transitions: transitions)
}

final class InvariantMonitor {
    var violations: [String] = []
    private var baselines: [String: BrightnessReading] = [:]
    private var usedTriggers: Set<String> = []

    func check(_ before: RuntimeState, _ event: Event, _ after: RuntimeState, _ cmds: [Command]) {
        func fail(_ s: String) { violations.append("\(s) @ \(event.canonical)") }
        let writes = cmds.filter(\.isOsWrite)

        // INV-12: foreign-installation input never drives OS work.
        if event.installationId != before.installationId, !isLifecycle(event), cmds.contains(where: { !isDiagnostic($0) }) {
            fail("INV-12 foreign event produced commands")
        }
        // INV-10: elapsed time alone never restores or re-dims.
        let notificationDeadlineExpired = before.notificationWindows.contains {
            event.at > $0.deadlineAt || ($0.overflow && event.at >= $0.deadlineAt)
        }
        let sessionDeadlineExpired: Bool = before.session.map { session in
            (session.state == .waitingEntry && session.waitingDeadline.map { event.at > $0 } == true) ||
                (session.stage == .issued && session.opId.flatMap { id in
                    before.journal.first(where: { $0.opId == id })?.issuedAt
                }.map { event.at - $0 > Tuning().operationResultTimeoutMs } == true)
        } ?? false
        let timeDrivenSessionTransition = notificationDeadlineExpired || sessionDeadlineExpired
        if case .timeAdvanced = event.kind, !notificationDeadlineExpired,
           !writes.isEmpty || cmds.contains(where: isReadForRestore) {
            fail("INV-10 time-only event caused OS work")
        }
        // INV-03: one session (by construction) and at most one unresolved operation.
        if after.journal.filter({ $0.phase.isOpen }).count > 1 { fail("INV-03 more than one open operation") }

        for w in writes {
            guard case .writeBrightness(let opId, let level) = w,
                  let op = after.journal.first(where: { $0.opId == opId }) else { continue }
            if op.type == .dim {
                // INV-02: never request more than observed right before dimming.
                if let pre = op.preimage, level > pre.level { fail("INV-02 dim level \(level) > observed \(pre.level)") }
                // INV-07: new dimming only while ON and READY.
                if !(after.settings.enabled && after.readiness == .ready) { fail("INV-07 dim write while not enabled") }
            } else if !op.manual, let s = before.session, !s.own.level {
                // INV-09: released brightness ownership is never written back automatically.
                fail("INV-09 restore wrote a released field")
            }
        }
        if cmds.contains(where: isReadForDim), !(after.settings.enabled && after.readiness == .ready) {
            fail("INV-07 dim started while not effectively enabled")
        }

        if let s = after.session {
            // INV-04: baseline is immutable for the life of a session.
            if let b = s.baseline {
                if let old = baselines[s.sessionId], old != b { fail("INV-04 baseline changed") }
                baselines[s.sessionId] = b
            }
            // INV-05: BYPASSED never owns an operation.
            if s.state == .bypassed, after.journal.contains(where: { $0.sessionId == s.sessionId }) {
                fail("INV-05 bypassed session has operations")
            }
            // INV-06: one candidate starts at most one session.
            if before.session?.sessionId != s.sessionId {
                if usedTriggers.contains(s.trigger) && s.trigger.hasPrefix("c") { fail("INV-06 candidate reused") }
                usedTriggers.insert(s.trigger)
            }
        }

        // INV-08 / INV-11: results for operations.
        if let opId = resultOpId(event), let op = before.journal.first(where: { $0.opId == opId }) {
            if let liveBefore = before.session, op.sessionId != liveBefore.sessionId, !timeDrivenSessionTransition,
               before.session != after.session {
                fail("INV-08 foreign result changed the live session")
            }
            if op.type == .restore, let liveBefore = before.session,
               op.sessionId == liveBefore.sessionId, !timeDrivenSessionTransition, after.session == nil,
               let closed = after.journal.first(where: { $0.opId == opId }), closed.phase != .committed {
                fail("INV-11 session closed without a confirmed restore (\(closed.phase.rawValue)); " +
                     "timeDriven=\(timeDrivenSessionTransition) before={\(before.canonical)} after={\(after.canonical)}")
            }
        }
    }

    private func isLifecycle(_ e: Event) -> Bool {
        switch e.kind {
        case .processRestarted, .clockDiscontinuity: true
        default: false
        }
    }

    private func isDiagnostic(_ c: Command) -> Bool {
        if case .recordDiagnostic = c { return true }
        return false
    }

    private func isReadForRestore(_ c: Command) -> Bool {
        if case .readBrightness(_, .restore) = c { return true }
        return false
    }

    private func isReadForDim(_ c: Command) -> Bool {
        if case .readBrightness(_, .dim) = c { return true }
        return false
    }

    private func resultOpId(_ e: Event) -> String? {
        switch e.kind {
        case .operationVerified(let op, _), .operationFailedNoEffect(let op, _), .operationIndeterminate(let op): op
        default: nil
        }
    }
}
