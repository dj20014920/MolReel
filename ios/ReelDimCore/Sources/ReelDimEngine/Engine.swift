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
                monotonicMs: @escaping () -> Int = SystemClock.monotonicMs,
                bootEpoch: @escaping () -> String = SystemClock.bootEpoch,
                wallMs: @escaping () -> Int64 = SystemClock.wallMs) throws {
        store = try Store(url: storeURL)
        self.installationId = installationId
        self.monotonicMs = monotonicMs
        self.bootEpoch = bootEpoch
        self.wallMs = wallMs
    }

    public func currentState() -> RuntimeState {
        lock.lock()
        defer { lock.unlock() }
        return (try? store.loadState()) ?? fresh()
    }

    @discardableResult
    public func dispatch(_ kind: EventKind, actuator: Actuator, instagramForegroundAtStart: Bool? = nil) -> EngineResult {
        lock.lock()
        defer { lock.unlock() }
        return dispatchLocked(kind, actuator: actuator, foregroundAtStart: instagramForegroundAtStart)
    }

    private func dispatchLocked(_ kind: EventKind, actuator: Actuator, foregroundAtStart: Bool?) -> EngineResult {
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
    private func step(_ kind: EventKind, actuator: Actuator, foregroundAtStart: Bool?) -> (EngineResult, [(opId: String, level: Int)]) {
        var result = EngineResult(state: fresh(), pendingOpId: nil)
        var writes: [(opId: String, level: Int)] = []
        do {
            try store.transaction {
                var state = try store.loadState() ?? fresh()
                let foreignLedger = state.installationId != installationId
                var queue: [EventKind] = announcedProcessStart ? [] : [.processRestarted(instagramForeground: foregroundAtStart)]
                if try store.testSnapshot() != nil {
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
            guard state.installationId == installationId, state.session == nil,
                  try store.testSnapshot() == nil else { return false }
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
        guard let snapshot = try store.brightnessTestSnapshot() else { return true }
        guard snapshot.installationId == installationId else {
            if snapshot.installationId != nil { try store.setTestSnapshot(nil) }
            return false
        }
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
        var missing = Setup.missing(runs: (try? store.automationRuns()) ?? [:])
        if (try? store.testSnapshot()) != nil, !missing.contains(.brightnessTest) { missing.append(.brightnessTest) }
        let readiness: Readiness = missing.isEmpty ? .ready : .needsSetup
        let reason = missing.isEmpty ? nil : missing.map(\.rawValue).joined(separator: ",")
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
