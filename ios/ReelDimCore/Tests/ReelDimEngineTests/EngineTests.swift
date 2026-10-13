import Foundation
import SQLite3
import Testing
import ReelDimCore
@testable import ReelDimEngine

/// Engine + real SQLite file. A new Engine on the same file stands in for a new process.
final class Rig: @unchecked Sendable {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("reeldim-\(UUID().uuidString).sqlite")
    var now = 1_000
    var epoch = "boot-1"
    var screen = 0.6

    func engine(installation: String = "device-A") throws -> Engine {
        try Engine(storeURL: url, installationId: installation,
                   monotonicMs: { [unowned self] in now }, bootEpoch: { [unowned self] in epoch }, wallMs: { 1_000_000 })
    }

    /// The in-app actuator (foreground screen access).
    var screenActuator: Actuator {
        Actuator(read: { [unowned self] in screen }, write: { [unowned self] in screen = $0 })
    }

    /// Plays automation B or C the way the Shortcut does: report, validate, set, re-read, acknowledge.
    func runShortcut(_ e: Engine, _ kind: EventKind) -> RuntimeState {
        var token = e.dispatch(kind, actuator: .shortcut(observed: screen)).pendingOpId ?? ""
        while !token.isEmpty, let target = e.validate(opId: token) {
            screen = target
            token = e.acknowledge(opId: token, observed: screen).pendingOpId ?? ""
        }
        return e.currentState()
    }

    func ready(_ e: Engine) {
        for s in Setup.allCases { e.recordAutomationRun(s.rawValue) }
    }
}

private final class GrantCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var count = 0
    func increment() { lock.lock(); defer { lock.unlock() }; count += 1 }
    var value: Int { lock.lock(); defer { lock.unlock() }; return count }
}

@Suite struct EngineIntegration {
    @Test func readinessNeedsEverySetupStep() throws {
        let rig = Rig()
        let e = try rig.engine()
        e.recordAutomationRun(Setup.automationA.rawValue)
        #expect(e.currentState().readiness == .needsSetup)
        #expect(e.currentState().readinessReason == "B,C,TEST")
        rig.ready(e)
        #expect(e.currentState().readiness == .ready)
    }

    @Test func shortcutDimAndRestore() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        rig.now += 10_000
        var s = rig.runShortcut(e, .instagramEntryObserved)
        #expect(s.label == "DIMMED")
        #expect(rig.screen == 0.15)
        #expect(s.session?.baseline?.level == 6000)
        rig.now += 60_000
        s = rig.runShortcut(e, .instagramExitObserved)
        #expect(s.label == "IDLE")
        #expect(rig.screen == 0.6)
        #expect(try e.store.diagnostics().contains { $0.code == "RESTORED" })
    }

    /// Notification alone never writes, and an expired candidate never dims (FR-01, FR-03).
    @Test func noTokenWithoutFreshCandidate() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        rig.now += 45_001
        #expect(e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId == nil)
        #expect(rig.screen == 0.6)
    }

    /// The session survives a new process; C in the new process restores (01 §7.2 same boot).
    @Test func restoreAfterProcessRestart() throws {
        let rig = Rig()
        let first = try rig.engine()
        rig.ready(first)
        first.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        _ = rig.runShortcut(first, .instagramEntryObserved)
        let second = try rig.engine()
        let s = rig.runShortcut(second, .instagramExitObserved)
        #expect(s.label == "IDLE")
        #expect(rig.screen == 0.6)
    }

    /// TC-REC-007: written but never acknowledged, then the process is gone → RECOVERY_REQUIRED, baseline kept.
    @Test func writeWithoutAckBecomesRecovery() throws {
        let rig = Rig()
        let first = try rig.engine()
        rig.ready(first)
        first.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = first.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId!
        rig.screen = first.validate(opId: token)!
        let second = try rig.engine()
        let s = second.dispatch(.instagramExitObserved, actuator: .shortcut(observed: rig.screen)).state
        #expect(s.label == "RECOVERY_REQUIRED")
        #expect(s.session?.baseline?.level == 6000)
        // The user restores from the app.
        let restored = second.dispatch(.manualRestoreRequested, actuator: rig.screenActuator).state
        #expect(restored.label == "IDLE")
        #expect(rig.screen == 0.6)
    }

    /// TC-REC-008: a token validated after the exit is refused, so the Shortcut never sets the brightness.
    @Test func staleTokenIsRefused() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId!
        e.dispatch(.instagramExitObserved, actuator: .shortcut(observed: 0.6))
        #expect(e.validate(opId: token) == nil)
        #expect(e.validate(opId: "o999") == nil)
        #expect(e.currentState().label == "IDLE")
    }

    /// A token grants exactly one write: validating it again returns nothing.
    @Test func tokenGrantsOneWrite() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId!
        #expect(e.validate(opId: token) == 0.15)
        #expect(e.validate(opId: token) == nil)
        #expect(e.currentState().journal.last?.phase == .issued)
    }

    /// TC-REC-021: a reboot never re-applies the old number automatically.
    @Test func rebootLeavesRecoveryToTheUser() throws {
        let rig = Rig()
        let first = try rig.engine()
        rig.ready(first)
        first.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        _ = rig.runShortcut(first, .instagramEntryObserved)
        rig.epoch = "boot-2"
        rig.now = 50
        let second = try rig.engine()
        let s = rig.runShortcut(second, .instagramExitObserved)
        #expect(s.label == "RECOVERY_REQUIRED")
        #expect(rig.screen == 0.15)
    }

    /// TC-SYS-006 / FR-10: an unreadable ledger blocks new dimming instead of starting fresh.
    @Test func unknownLedgerSchemaBlocksDimming() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        try e.store.exec("UPDATE runtime SET schema = 99")
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        #expect(e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId == nil)
        #expect(rig.screen == 0.6)
    }

    /// TC-IOS-018 at the store level: a ledger copied from another installation is discarded.
    @Test func foreignLedgerIsDiscarded() throws {
        let rig = Rig()
        let a = try rig.engine(installation: "device-A")
        rig.ready(a)
        a.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        _ = rig.runShortcut(a, .instagramEntryObserved)
        let b = try rig.engine(installation: "device-B")
        let s = rig.runShortcut(b, .instagramExitObserved)
        #expect(s.session == nil)
        #expect(s.installationId == "device-B")
        #expect(rig.screen == 0.15, "device A's baseline must not be written on device B")
    }

    /// A read-back still showing the pre-write value is "not known", not "no effect" (iOS applies brightness
    /// asynchronously; observed on an iPhone 12 Pro, iOS 27.0.1).
    @Test func staleReadBackIsNotTreatedAsNoEffect() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId!
        #expect(e.validate(opId: token) == 0.15)
        let s = e.acknowledge(opId: token, observed: 0.6).state
        #expect(s.label == "RECOVERY_REQUIRED")
        #expect(s.session?.baseline?.level == 6000)
    }

    @Test func concurrentEnginesGrantOneWrite() throws {
        let rig = Rig()
        let owner = try rig.engine()
        rig.ready(owner)
        // Announce every process before creating the operation; restart recovery is a separate contract.
        let engines = try (0..<16).map { _ in try rig.engine() }
        for engine in engines { engine.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil)) }
        owner.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = try #require(owner.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId)
        let grants = GrantCounter()
        DispatchQueue.concurrentPerform(iterations: engines.count) { i in
            _ = engines[i].validate(opId: token).map { _ in grants.increment() }
        }
        #expect(grants.value == 1)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, -0.01, 1.01])
    func invalidBrightnessNeverCreatesToken(_ value: Double) throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let result = e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: value))
        #expect(result.pendingOpId == nil)
        #expect(result.state.session == nil)
        #expect(result.state.readiness == .degraded)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, -0.01, 1.01])
    func invalidAcknowledgementKeepsRecoveryLedger(_ value: Double) throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = try #require(e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId)
        #expect(e.validate(opId: token) == 0.15)
        let result = e.acknowledge(opId: token, observed: value)
        #expect(result.state.label == "RECOVERY_REQUIRED")
        #expect(result.state.session?.baseline?.level == 6000)
    }

    @Test func delayedAppWriteKeepsRecoveryLedger() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        // The OS accepts the write but has not reflected it when the actuator's wait ends.
        let actuator = Actuator(read: { 0.6 }, write: { _ in })
        let result = e.dispatch(.instagramEntryObserved, actuator: actuator)
        #expect(result.state.label == "RECOVERY_REQUIRED")
        #expect(result.state.session?.baseline?.level == 6000)
    }

    @Test func failedQueryIsNotAnEmptyLedger() throws {
        let rig = Rig()
        let store = try Store(url: rig.url)
        // The query prepares successfully but stepping it fails, like a runtime SQLite read error.
        try store.exec("DROP TABLE runtime; CREATE VIEW runtime AS SELECT 1 AS id, 1 AS schema, json('invalid') AS body")
        #expect(throws: (any Error).self) { try store.loadState() }
    }

    @Test func brightnessTestBlocksAutomaticDimmingAndResetKeepsItsBaseline() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        #expect(try e.beginBrightnessTest(observed: 0.6))
        #expect(try !e.beginBrightnessTest(observed: 0.15))
        #expect(try e.store.automationRuns()[Setup.brightnessTest.rawValue] == nil)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        #expect(e.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId == nil)
        e.dispatch(.dataResetRequested, actuator: .shortcut(observed: nil))
        #expect(try e.store.testSnapshot() == 6000)
    }

    @Test func alreadyRestoredBrightnessTestDoesNotWriteAgain() throws {
        let rig = Rig()
        let e = try rig.engine()
        #expect(try e.beginBrightnessTest(observed: rig.screen))
        var writes = 0
        let actuator = Actuator(read: { rig.screen }, write: { rig.screen = $0; writes += 1 })
        #expect(try e.restoreBrightnessTest(actuator: actuator))
        #expect(try e.restoreBrightnessTest(actuator: actuator))
        #expect(writes == 0)
        #expect(try e.store.testSnapshot() == nil)
    }

    @Test func failedTestRestoreRetainsBaselineUntilReadBackConfirms() throws {
        let rig = Rig()
        let e = try rig.engine()
        #expect(try e.beginBrightnessTest(observed: 0.6))
        rig.screen = 0.15
        let noEffect = Actuator(read: { 0.15 }, write: { _ in })
        #expect(try !e.restoreBrightnessTest(actuator: noEffect))
        #expect(try e.store.testSnapshot() == 6000)
        #expect(try e.restoreBrightnessTest(actuator: rig.screenActuator))
        #expect(rig.screen == 0.6)
        #expect(try e.store.testSnapshot() == nil)
    }

    @Test func foreignBrightnessTestIsNeverRestored() throws {
        let rig = Rig()
        let first = try rig.engine()
        #expect(try first.beginBrightnessTest(observed: 0.6))
        rig.screen = 0.15
        let foreign = try rig.engine(installation: "device-B")
        #expect(try !foreign.restoreBrightnessTest(actuator: rig.screenActuator))
        #expect(rig.screen == 0.15)
        #expect(try foreign.store.testSnapshot() == nil)
    }

    @Test func brightnessTestCannotOverlapAutomaticSession() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        _ = rig.runShortcut(e, .instagramEntryObserved)
        #expect(try !e.beginBrightnessTest(observed: 0.15))
        #expect(try e.store.testSnapshot() == nil)
        #expect(e.currentState().session?.baseline?.level == 6000)
    }

    @Test func manualTestRebootRequiresApprovalEvenAfterRuntimeEpochUpdates() throws {
        let rig = Rig()
        let first = try rig.engine()
        #expect(try first.beginBrightnessTest(observed: 0.6))
        rig.screen = 0.15
        rig.epoch = "boot-2"
        let second = try rig.engine()
        second.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil))
        #expect(try !second.restoreBrightnessTest(actuator: rig.screenActuator))
        #expect(rig.screen == 0.15)
        #expect(try second.store.testSnapshot() == 6000)
        #expect(try second.restoreBrightnessTest(actuator: rig.screenActuator, manuallyApproved: true))
        #expect(rig.screen == 0.6)
    }

    @Test func manualTestExternalChangeNeedsUserChoice() throws {
        let rig = Rig()
        let e = try rig.engine()
        #expect(try e.beginBrightnessTest(observed: 0.6))
        rig.screen = 0.4
        #expect(try !e.restoreBrightnessTest(actuator: rig.screenActuator))
        #expect(rig.screen == 0.4)
        try e.dismissBrightnessTest()
        #expect(try e.store.testSnapshot() == nil)
        #expect(rig.screen == 0.4)
    }

    @Test func legacyTestSnapshotMigratesWithoutInventingBootEvidence() throws {
        let rig = Rig()
        let first = try rig.engine()
        rig.ready(first)
        try first.store.exec("DROP TABLE test_snapshot; CREATE TABLE test_snapshot (id INTEGER PRIMARY KEY, level INTEGER NOT NULL); INSERT INTO test_snapshot VALUES (1, 6000)")
        let second = try rig.engine()
        rig.screen = 0.15
        let snapshot = try #require(try second.store.brightnessTestSnapshot())
        #expect(snapshot.installationId == "device-A")
        #expect(snapshot.epoch == nil)
        #expect(try !second.restoreBrightnessTest(actuator: rig.screenActuator))
        #expect(rig.screen == 0.15)
        #expect(try second.restoreBrightnessTest(actuator: rig.screenActuator, manuallyApproved: true))
        #expect(rig.screen == 0.6)
    }

    @Test func reentrantExitWhileActuatorSettlesRestoresSafely() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        e.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        var exited = false
        let actuator = Actuator(read: { rig.screen }, write: { value in
            rig.screen = value
            _ = e.currentState() // UIKit's run loop may run this UI callback during a synchronous write.
            if !exited {
                exited = true
                e.dispatch(.instagramExitObserved, actuator: .shortcut(observed: value))
            }
        })
        let result = e.dispatch(.instagramEntryObserved, actuator: actuator)
        #expect(result.state.label == "IDLE")
        #expect(rig.screen == 0.6)
    }

    /// TC-SYS-004 against SQLite: 200 records kept.
    @Test func diagnosticRetention() throws {
        let rig = Rig()
        let e = try rig.engine()
        for i in 0..<250 {
            try e.store.appendDiagnostic(DiagnosticRecord(code: "E\(i)", sessionId: nil, wallClockMs: 1_000_000))
        }
        let rows = try e.store.diagnostics()
        #expect(rows.count == 200)
        #expect(rows.last?.code == "E50")
    }
}
