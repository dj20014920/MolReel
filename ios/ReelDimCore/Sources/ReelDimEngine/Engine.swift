import Darwin
import Foundation
import ReelDimCore

/// How the caller can touch the screen.
/// - In the app UI we read and write the screen directly.
/// - Inside a Shortcut, "Get Device Details" supplies the value and the built-in "Set Brightness" does the write,
///   so the engine stops at the validation gate and hands back an operation token (01 §6.1, §6.6).
public struct Actuator {
    public var read: () -> Double?
    public var write: ((Double) -> Void)?

    public init(read: @escaping () -> Double?, write: ((Double) -> Void)?) {
        self.read = read
        self.write = write
    }

    public static func shortcut(observed: Double?) -> Actuator { Actuator(read: { observed }, write: nil) }
}

public struct EngineResult {
    public var state: RuntimeState
    /// Set when an operation passed persistence and waits for the Shortcut to write.
    public var pendingOpId: String?
    /// Exact banner lease token for notification automations; Validate/Acknowledge can resolve it to its dim op.
    public var notificationWindowToken: String? = nil
    public var didCommit = false
}

public enum Level {
    public static func from(_ fraction: Double) -> Int { Int((min(max(fraction, 0), 1) * 10_000).rounded()) }
    public static func fraction(_ level: Int) -> Double { Double(level) / 10_000 }

    public static func reading(_ fraction: Double?) -> BrightnessReading? {
        guard let fraction, fraction.isFinite, (0...1).contains(fraction) else { return nil }
        return BrightnessReading(level: from(fraction))
    }
}

/// Runs reducer steps inside one store transaction and performs OS writes only after commit,
/// so the snapshot and the ISSUED journal phase are durable before brightness changes (FR-06).
public final class Engine: @unchecked Sendable {
    public let store: Store
    public let installationId: String
    private let monotonicMs: () -> Int
    private let bootEpoch: () -> String
    private let wallMs: () -> Int64
    // The foreground actuator pumps the run loop; a same-thread UI callback may read/dispatch while a write settles.
    private let lock = NSRecursiveLock()
    private var announcedProcessStart = false

    public init(storeURL: URL, installationId: String,
                environmentId: String? = nil,
                monotonicMs: @escaping () -> Int = SystemClock.monotonicMs,
                bootEpoch: @escaping () -> String = SystemClock.bootEpoch,
                wallMs: @escaping () -> Int64 = SystemClock.wallMs) throws {
        store = try Store(url: storeURL, installationId: installationId)
        self.installationId = installationId
        self.monotonicMs = monotonicMs
        self.bootEpoch = bootEpoch
        self.wallMs = wallMs
        try reconcileEnvironment(environmentId?.isEmpty == true ? nil : environmentId)
    }

    /// App store updates usually change only the build number. That is not a new automation
    /// environment: the same intents, permissions, and Shortcuts filters are still in place.
    private func normalizedEnvironment(_ signature: String) -> String {
        signature.split(separator: "|", omittingEmptySubsequences: false).map { component -> String in
            guard component.hasPrefix("app=") else { return String(component) }
            let value = component.dropFirst(4)
            guard let open = value.firstIndex(of: "("), value.hasSuffix(")") else { return String(component) }
            return "app=" + value[..<open]
        }.joined(separator: "|")
    }

    /// Verifies environment-scoped setup proof in the same transaction that invalidates it.
    /// It only reduces readiness; initialization never executes reducer OS-write commands.
    private func reconcileEnvironment(_ environmentId: String?) throws {
        try store.transaction {
            let previous = try store.environmentSignature()
            let changed: Bool
            if previous.exists {
                // A nil signature after a known environment is unverifiable. Keep invalidating
                // while unverifiable so proof recorded in that state cannot become trusted later.
                let previousNormalized = previous.value.map { normalizedEnvironment($0) }
                let currentNormalized = environmentId.map { normalizedEnvironment($0) }
                changed = previousNormalized != currentNormalized || environmentId == nil
            } else {
                // Standalone callers with the default nil retain their existing test behavior.
                // A newly supplied signature cannot trust legacy proof without a prior signature.
                changed = environmentId != nil
            }
            guard changed else { return }

            try store.clearAutomationRuns(for: installationId)
            var state = try store.loadState() ?? fresh()
            let foreignLedger = state.installationId != installationId
            if foreignLedger {
                let restart = Event(.processRestarted(instagramForeground: nil), at: monotonicMs(),
                                    epoch: bootEpoch(), installationId: installationId)
                let (restarted, commands) = reduce(state, restart)
                try persistInitializationCommands(commands, foreignLedger: true)
                state = restarted
            }

            let reason = (previous.value == nil || environmentId == nil)
                ? "ENVIRONMENT_UNVERIFIED" : "ENVIRONMENT_CHANGED"
            let event = Event(.capabilityChanged(.needsSetup, reason: reason), at: state.lastAt,
                              epoch: state.epoch, installationId: installationId)
            let (updated, commands) = reduce(state, event)
            try persistInitializationCommands(commands, foreignLedger: foreignLedger)
            try store.saveState(updated)
            try store.setEnvironmentSignature(environmentId)
        }
    }

    private func persistInitializationCommands(_ commands: [Command], foreignLedger: Bool) throws {
        for command in commands {
            switch command {
            case .recordDiagnostic(let code, let sessionId):
                try store.appendDiagnostic(DiagnosticRecord(code: code, sessionId: sessionId, wallClockMs: wallMs()))
            case .wipeRuntimeData:
                try store.clearDiagnostics()
                try store.clearAutomationRuns()
                if foreignLedger { try store.setTestSnapshot(nil) }
            case .showRecoveryStatus:
                break
            default:
                // Construction has no actuator and must never perform or defer a brightness action.
                throw Store.StoreError.unexpectedInitializationCommand
            }
        }
    }

    /// Read and prune diagnostics using this engine's injected wall clock (FR-14, TC-SYS-004).
    public func diagnostics() throws -> [DiagnosticRecord] {
        lock.lock()
        defer { lock.unlock() }
        return try store.diagnostics(nowMs: wallMs())
    }

    public func currentState() -> RuntimeState {
        lock.lock()
        defer { lock.unlock() }
        return (try? store.loadState()) ?? fresh()
    }

    @discardableResult
    public func dispatch(_ kind: EventKind, actuator: Actuator, foregroundTargetAtStart: String? = nil) -> EngineResult {
        lock.lock()
        defer { lock.unlock() }
        return dispatchLocked(kind, actuator: actuator, foregroundAtStart: foregroundTargetAtStart)
    }

    /// v1 compatibility for existing app tests and callers.
    @discardableResult
    public func dispatch(_ kind: EventKind, actuator: Actuator, instagramForegroundAtStart: Bool?) -> EngineResult {
        dispatch(kind, actuator: actuator,
                 foregroundTargetAtStart: instagramForegroundAtStart.map { $0 ? instagramTargetId : noTarget })
    }

    private func dispatchLocked(_ kind: EventKind, actuator: Actuator, foregroundAtStart: String?) -> EngineResult {
        var next = kind
        while true {
            let (result, writes) = step(next, actuator: actuator, foregroundAtStart: foregroundAtStart)
            guard let write = actuator.write, let first = writes.first else { return result }
            // The snapshot and the ISSUED phase are committed; only now does the screen change.
            write(Level.fraction(first.level))
            next = verification(opId: first.opId, observed: actuator.read())
        }
    }

    /// One store transaction: reduce the event and every follow-up the engine can answer itself.
    /// OS writes are returned, never performed here, so nothing changes on screen before COMMIT (FR-06).
    private func step(_ kind: EventKind, actuator: Actuator, foregroundAtStart: String?) -> (EngineResult, [(opId: String, level: Int)]) {
        var result = EngineResult(state: fresh(), pendingOpId: nil)
        var writes: [(opId: String, level: Int)] = []
        do {
            try store.transaction {
                var state = try store.loadState() ?? fresh()
                let foreignLedger = state.installationId != installationId
                var queue: [EventKind] = announcedProcessStart ? [] : [.processRestarted(foregroundTarget: foregroundAtStart)]
                var testSnapshot = try store.brightnessTestSnapshot()
                if let owner = testSnapshot?.installationId, owner != installationId {
                    // A test baseline from another installation is never a local restore target.
                    try store.setTestSnapshot(nil)
                    testSnapshot = nil
                }
                if testSnapshot != nil {
                    queue.append(.capabilityChanged(.needsSetup, reason: Setup.brightnessTest.rawValue))
                }
                queue.append(kind)
                while !queue.isEmpty {
                    let (reduced, commands) = reduce(state, makeEvent(queue.removeFirst()))
                    state = reduced
                    for command in commands {
                        switch command {
                        case .readBrightness(let sid, let purpose):
                            let obs = Level.reading(actuator.read())
                            queue.append(.brightnessObserved(sessionId: sid, purpose: purpose, obs))
                        case .persistSnapshot(let op, _, _):
                            queue.append(.snapshotPersisted(opId: op))
                        case .persistJournal(let op, _):
                            queue.append(.journalPersisted(opId: op))
                        case .issueOperation(let op):
                            if actuator.write != nil {
                                queue.append(.operationIssued(opId: op))
                            } else {
                                result.pendingOpId = op
                            }
                        case .writeBrightness(let op, let level):
                            writes.append((op, level))
                        case .writeAutoBrightnessMode:
                            break // iOS leaves the system auto-brightness switch alone (03: LEAVE_SYSTEM_SETTING_UNCHANGED).
                        case .recordDiagnostic(let code, let sid):
                            try store.appendDiagnostic(DiagnosticRecord(code: code, sessionId: sid, wallClockMs: wallMs()))
                        case .wipeRuntimeData:
                            try store.clearDiagnostics()
                            try store.clearAutomationRuns()
                            if foreignLedger { try store.setTestSnapshot(nil) }
                        case .showRecoveryStatus:
                            break // The UI derives the recovery banner from the persisted state.
                        }
                    }
                }
                try store.saveState(state)
                result.state = state
            }
            announcedProcessStart = true
            result.didCommit = true
        } catch {
            // Nothing was committed, so no write may follow.
            return (EngineResult(state: (try? store.loadState()) ?? fresh(), pendingOpId: nil), [])
        }
        return (result, writes)
    }

    /// Validation gate for a Shortcut: returns the brightness to set, or nil when the operation must not run.
    /// Only the write command emitted by this committed transaction grants permission, including across processes.
    public func validate(opId: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        let (_, writes) = step(.operationIssued(opId: opId), actuator: .shortcut(observed: nil), foregroundAtStart: nil)
        return writes.first(where: { $0.opId == opId }).map { Level.fraction($0.level) }
    }

    /// Starts one independent notification lease and returns its exact End token.
    @discardableResult
    public func beginNotificationWindow(targetId: String, actuator: Actuator) -> EngineResult {
        lock.lock()
        defer { lock.unlock() }
        let before = (try? store.loadState()) ?? fresh()
        var result = dispatchLocked(.targetNotificationObserved(targetId: targetId), actuator: actuator,
                                    foregroundAtStart: nil)
        let previous = Set(before.notificationWindows.map(\.windowId))
        result.notificationWindowToken = result.state.notificationWindows.first {
            $0.targetId == targetId && !previous.contains($0.windowId) && !$0.overflow
        }?.windowId ?? result.state.notificationWindows.first {
            $0.targetId == targetId && $0.overflow
        }?.windowId
        return result
    }

    /// Resolves a window token (or a legacy op/session token) at the same durable validation gate.
    public func validate(token: String) -> Double? {
        lock.lock()
        defer { lock.unlock() }
        guard let opId = operationId(for: token, state: (try? store.loadState()) ?? fresh()) else { return nil }
        let (_, writes) = step(.operationIssued(opId: opId), actuator: .shortcut(observed: nil), foregroundAtStart: nil)
        return writes.first(where: { $0.opId == opId }).map { Level.fraction($0.level) }
    }

    /// An exact window token ends only its own lease. Legacy operation/session tokens keep their old behavior.
    public func endNotificationWindow(token: String, actuator: Actuator) -> EngineResult {
        lock.lock()
        defer { lock.unlock() }
        let state = (try? store.loadState()) ?? fresh()
        if let window = state.notificationWindows.first(where: {
            $0.windowId == token || $0.operationId == token || $0.legacySessionId == token
        }) {
            return dispatchLocked(.notificationWindowLeaseEnded(windowId: window.windowId), actuator: actuator,
                                  foregroundAtStart: nil)
        }
        let sessionId = state.journal.first { $0.opId == token }?.sessionId
            ?? (state.session?.sessionId == token ? token : nil)
        guard let sessionId else { return EngineResult(state: state, pendingOpId: nil, didCommit: true) }
        return dispatchLocked(.notificationWindowEnded(sessionId: sessionId), actuator: actuator, foregroundAtStart: nil)
    }

    /// A Shortcut's report accepts the exact window token as well as legacy operation tokens.
    @discardableResult
    public func acknowledge(token: String, observed: Double) -> EngineResult {
        lock.lock()
        defer { lock.unlock() }
        let state = (try? store.loadState()) ?? fresh()
        guard let opId = operationId(for: token, state: state) else {
            return EngineResult(state: state, pendingOpId: nil, didCommit: true)
        }
        return dispatchLocked(verification(opId: opId, observed: observed),
                              actuator: .shortcut(observed: observed), foregroundAtStart: nil)
    }

    private func operationId(for token: String, state: RuntimeState) -> String? {
        if let window = state.notificationWindows.first(where: { $0.windowId == token }) {
            return window.operationId
        }
        if let op = state.journal.first(where: { $0.opId == token }) { return op.opId }
        if let window = state.notificationWindows.first(where: { $0.legacySessionId == token }) {
            return window.operationId
        }
        if let session = state.session, session.sessionId == token {
            return state.journal.last { $0.sessionId == session.sessionId && $0.type == .dim }?.opId
        }
        return nil
    }

    /// A Shortcut's report after "Set Brightness". iOS applies brightness asynchronously, so a read-back that still
    /// shows the pre-write value cannot tell "did nothing" from "not applied yet"; it is reported as unknown
    /// (→ RECOVERY_REQUIRED), never as no effect, so a late-landing write is never left without a ledger.
    @discardableResult
    public func acknowledge(opId: String, observed: Double) -> EngineResult {
        lock.lock()
        defer { lock.unlock() }
        return dispatchLocked(verification(opId: opId, observed: observed),
                              actuator: .shortcut(observed: observed), foregroundAtStart: nil)
    }

    private func verification(opId: String, observed: Double?) -> EventKind {
        guard let reading = Level.reading(observed) else { return .operationIndeterminate(opId: opId) }
        let op = (try? store.loadState())?.journal.first { $0.opId == opId }
        let tol = Levels.tolerance(.ios)
        let unchanged = op?.preimage.map { abs($0.level - reading.level) <= tol } ?? false
        let tookEffect = op?.patch.level.map { abs($0 - reading.level) <= tol } ?? false
        return unchanged && !tookEffect
            ? .operationIndeterminate(opId: opId)
            : .operationVerified(opId: opId, reading)
    }

    /// Keep the explicit brightness test separate from automatic sessions, but equally durable.
    public func beginBrightnessTest(observed: Double) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let reading = Level.reading(observed) else { return false }
        return try store.transaction {
            let state = try store.loadState() ?? fresh()
            var existingTest = try store.brightnessTestSnapshot()
            if let owner = existingTest?.installationId, owner != installationId {
                try store.setTestSnapshot(nil)
                existingTest = nil
            }
            guard state.installationId == installationId, state.session == nil,
                  existingTest == nil else { return false }
            try store.saveState(state)
            try store.setTestSnapshot(reading.level, installationId: installationId, epoch: bootEpoch(),
                                      targetLevel: min(reading.level, Levels.target(state.settings, .ios)))
            try store.recordAutomationRun(Setup.brightnessTest.rawValue, ok: false, wallMs: wallMs())
            return true
        }
    }

    /// Never erase an interrupted test's baseline until a fresh read confirms restoration.
    public func restoreBrightnessTest(actuator: Actuator, manuallyApproved: Bool = false) throws -> Bool {
        lock.lock()
        defer { lock.unlock() }
        let (snapshot, foreign): (BrightnessTestSnapshot?, Bool) = try store.transaction {
            guard let snapshot = try store.brightnessTestSnapshot() else { return (nil, false) }
            if let owner = snapshot.installationId, owner != installationId {
                try store.setTestSnapshot(nil)
                return (snapshot, true)
            }
            return (snapshot, false)
        }
        if foreign { return false }
        guard let snapshot else { return true }
        guard snapshot.installationId == installationId else { return false }
        guard (0...10_000).contains(snapshot.level), let write = actuator.write else { return false }
        let current = Level.reading(actuator.read())
        if !manuallyApproved {
            guard snapshot.epoch == bootEpoch(), let target = snapshot.targetLevel,
                  let current,
                  abs(current.level - target) <= Levels.tolerance(.ios) ||
                    abs(current.level - snapshot.level) <= Levels.tolerance(.ios) else { return false }
        }
        // Reopening after an already completed restore must not reassert the brightness slider.
        if current.map({ abs($0.level - snapshot.level) > Levels.tolerance(.ios) }) ?? true {
            write(Level.fraction(snapshot.level))
        }
        guard let observed = Level.reading(actuator.read()),
              abs(observed.level - snapshot.level) <= Levels.tolerance(.ios) else { return false }
        try store.setTestSnapshot(nil)
        return true
    }

    /// Only an explicit user choice may discard a same-device unresolved test without restoring it.
    public func dismissBrightnessTest() throws {
        lock.lock()
        defer { lock.unlock() }
        try store.setTestSnapshot(nil)
    }

    public func recordAutomationRun(_ name: String) {
        lock.lock()
        try? store.recordAutomationRun(name, ok: true, wallMs: wallMs())
        lock.unlock()
        reevaluateReadiness()
    }

    /// iOS cannot inspect Shortcuts automations, so READY means: each automation has reached the app at least once
    /// on this installation and the in-app brightness test passed (01 §3.1 — "최근 검증 상태").
    public func reevaluateReadiness() {
        let targets = currentState().settings.targets
        // Generic automations verify every brightness write themselves. Their first real trigger must
        // be allowed to run; historical evidence cannot prove whether an OS automation is enabled.
        let hasGeneric = targets.contains { !$0.verifiedWording && ($0.entry || $0.notification) }
        var missing = hasGeneric ? [] : Setup.missing(runs: (try? store.automationRuns()) ?? [:], targets: targets)
        if targets.isEmpty, !missing.contains("TARGETS") { missing.insert("TARGETS", at: 0) }
        if (try? store.testSnapshot()) != nil, !missing.contains(Setup.brightnessTest.rawValue) {
            missing.append(Setup.brightnessTest.rawValue)
        }
        let readiness: Readiness = missing.isEmpty ? .ready : .needsSetup
        let reason = missing.isEmpty ? nil : missing.joined(separator: ",")
        let state = currentState()
        if state.readiness != readiness || state.readinessReason != reason {
            dispatch(.capabilityChanged(readiness, reason: reason), actuator: .shortcut(observed: nil))
        }
    }

    private func fresh() -> RuntimeState {
        RuntimeState(platform: .ios, installationId: installationId, epoch: bootEpoch(), at: monotonicMs())
    }

    private func makeEvent(_ kind: EventKind) -> Event {
        Event(kind, at: monotonicMs(), epoch: bootEpoch(), installationId: installationId)
    }
}

/// The four things that must have happened before automatic dimming is offered as working.
public enum Setup: String, CaseIterable, Sendable {
    case automationA = "A"
    case automationB = "B"
    case automationC = "C"
    case brightnessTest = "TEST"

    public static func missing(runs: [String: Int64]) -> [Setup] { allCases.filter { runs[$0.rawValue] == nil } }

    /// Per-target evidence keys. Instagram keeps the legacy A/B/C proof; generic targets prove their own
    /// entry/exit (and notification) automations reached the app on this installation.
    public static func requiredKeys(for targets: [Target]) -> [String] {
        var keys: [String] = []
        for target in targets {
            if target.verifiedWording {
                if target.id == instagramTargetId {
                    keys += [automationA.rawValue, automationB.rawValue, automationC.rawValue]
                }
            } else {
                if target.entry { keys += ["T:\(target.id):ENTRY", "T:\(target.id):EXIT"] }
                if target.notification { keys += ["T:\(target.id):NOTIFICATION"] }
            }
        }
        keys.append(brightnessTest.rawValue)
        var seen = Set<String>()
        return keys.filter { seen.insert($0).inserted }
    }

    public static func missing(runs: [String: Int64], targets: [Target]) -> [String] {
        requiredKeys(for: targets).filter { runs[$0] == nil }
    }
}

/// Clock inputs for the reducer (01 §4.2).
public enum SystemClock {
    // A process cannot survive a reboot. Never let failed boot queries in different processes share a sentinel.
    private static let unverifiedEpoch = "process-\(UUID().uuidString)"

    /// CLOCK_MONOTONIC on Darwin keeps counting while the device sleeps and is comparable across processes.
    public static func monotonicMs() -> Int { Int(clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1_000_000) }

    /// The boot session: a reboot changes it, which voids candidates and blocks stale snapshots.
    public static func bootEpoch() -> String {
        var tv = timeval()
        var size = MemoryLayout<timeval>.size
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &tv, &size, nil, 0) == 0 else { return unverifiedEpoch }
        return "boot-\(tv.tv_sec)"
    }

    public static func wallMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}
