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
    var wall: Int64 = 1_000_000

    func engine(installation: String = "device-A", environmentId: String? = nil) throws -> Engine {
        try Engine(storeURL: url, installationId: installation,
                   environmentId: environmentId,
                   monotonicMs: { [unowned self] in now }, bootEpoch: { [unowned self] in epoch }, wallMs: { [unowned self] in wall })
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

private enum RuntimeBlobTestError: Error { case open, prepare, step }

private func runtimeBlob(_ url: URL) throws -> Data {
    var db: OpaquePointer?
    guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
        if let db { sqlite3_close(db) }
        throw RuntimeBlobTestError.open
    }
    defer { sqlite3_close(db) }
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT body FROM runtime WHERE id = 1", -1, &statement, nil) == SQLITE_OK else {
        throw RuntimeBlobTestError.prepare
    }
    defer { sqlite3_finalize(statement) }
    guard sqlite3_step(statement) == SQLITE_ROW,
          let bytes = sqlite3_column_blob(statement, 0) else { throw RuntimeBlobTestError.step }
    return Data(bytes: bytes, count: Int(sqlite3_column_bytes(statement, 0)))
}

private func replaceRuntimeBlob(_ data: Data, in url: URL) throws {
    var db: OpaquePointer?
    guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
        if let db { sqlite3_close(db) }
        throw RuntimeBlobTestError.open
    }
    defer { sqlite3_close(db) }
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, "UPDATE runtime SET body = ? WHERE id = 1", -1, &statement, nil) == SQLITE_OK else {
        throw RuntimeBlobTestError.prepare
    }
    defer { sqlite3_finalize(statement) }
    let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    let bindResult = data.withUnsafeBytes {
        sqlite3_bind_blob(statement, 1, $0.baseAddress, Int32(data.count), transient)
    }
    guard bindResult == SQLITE_OK, sqlite3_step(statement) == SQLITE_DONE else { throw RuntimeBlobTestError.step }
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

    /// New Reels setups use Instagram's per-app open/leave shortcuts instead of the original B/C.
    @Test func reelsReadinessAcceptsInstagramPerAppOpenAndLeave() throws {
        let rig = Rig()
        let e = try rig.engine()
        e.recordAutomationRun(Setup.automationA.rawValue)
        e.recordAutomationRun("C:\(instagramTargetId):ENTRY")
        e.recordAutomationRun("C:\(instagramTargetId):EXIT")
        #expect(e.currentState().readinessReason == "TEST")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        #expect(e.currentState().readiness == .ready)
        let runs = ["B": Int64(1), "C": 1]
        #expect(Setup.isSatisfied("T:\(instagramTargetId):ENTRY", runs: runs))
        #expect(Setup.isSatisfied("T:\(instagramTargetId):EXIT", runs: runs))
        #expect(!Setup.isSatisfied("T:other.app:ENTRY", runs: runs))
        #expect(Setup.isSatisfied("T:other.app:ENTRY", runs: ["C:other.app:ENTRY": 1]))
    }

    /// One "opened or closed" automation proves both directions; an older Entry and Exit pair counts as it.
    @Test func oneAppAutomationCoversOpeningAndLeaving() {
        for runs in [["T:other.app:APP": Int64(1)], ["C:other.app:APP": 1]] {
            #expect(Setup.isSatisfied("T:other.app:ENTRY", runs: runs))
            #expect(Setup.isSatisfied("T:other.app:EXIT", runs: runs))
            #expect(Setup.isSatisfied("T:other.app:APP", runs: runs))
        }
        #expect(Setup.isSatisfied("T:other.app:APP", runs: ["T:other.app:ENTRY": 1, "C:other.app:EXIT": 1]))
        #expect(!Setup.isSatisfied("T:other.app:APP", runs: ["T:other.app:ENTRY": 1]))
        #expect(!Setup.isSatisfied("T:other.app:EXIT", runs: ["T:another.app:APP": 1]))
    }

    @Test func commonNotificationProofCoversNewTargetsButNeverAppEntry() {
        let runs = [Setup.globalNotification: Int64(1)]
        for id in [instagramTargetId, "com.atebits.Tweetie2", "new.catalog.app"] {
            #expect(Setup.isSatisfied("T:\(id):NOTIFICATION", runs: runs))
            #expect(!Setup.isSatisfied("T:\(id):ENTRY", runs: runs))
            #expect(!Setup.isSatisfied("T:\(id):APP", runs: runs))
        }
        #expect(!Setup.isSatisfied(Setup.globalNotification, runs: ["T:old.app:NOTIFICATION": 1]))
    }

    @Test func setupEvidenceMigratesOnlyWhenTheSavedRuntimeIdentifiesThisInstallation() throws {
        let rig = Rig()
        let original = try rig.engine(installation: "device-A")
        rig.ready(original)
        try original.store.exec("DROP TABLE automation_runs; CREATE TABLE automation_runs (name TEXT PRIMARY KEY, wall_ms INTEGER NOT NULL, ok INTEGER NOT NULL); INSERT INTO automation_runs VALUES ('A', 1, 1), ('B', 2, 1), ('C', 3, 1), ('TEST', 4, 1);")

        let migratedSameInstall = try rig.engine(installation: "device-A")
        #expect(try migratedSameInstall.store.automationRuns().count == Setup.allCases.count)

        // Simulate a partial backup containing setup/test ledgers but no runtime identity row.
        #expect(try migratedSameInstall.beginBrightnessTest(observed: 0.6))
        try migratedSameInstall.store.exec("UPDATE automation_runs SET installation = NULL; DELETE FROM runtime;")
        let restoredElsewhere = try rig.engine(installation: "device-B")
        #expect(try restoredElsewhere.store.automationRuns().isEmpty)
        #expect(try restoredElsewhere.store.brightnessTestSnapshot()?.installationId == "device-A")

        _ = restoredElsewhere.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil))
        restoredElsewhere.reevaluateReadiness()
        #expect(restoredElsewhere.currentState().readiness == .needsSetup)
        #expect(try restoredElsewhere.store.brightnessTestSnapshot().map(\.level) == nil)
        #expect(try restoredElsewhere.beginBrightnessTest(observed: 0.6), "A foreign test ledger must not block a local setup test")
    }

    @Test func environmentSignaturePreservesProofWhenSameAndInvalidatesOnChange() throws {
        let rig = Rig()
        let first = try rig.engine(environmentId: "ios-18.0|app-1|adapter-a")
        rig.ready(first)
        first.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        #expect(first.currentState().hasCandidate)

        let same = try rig.engine(environmentId: "ios-18.0|app-1|adapter-a")
        #expect(same.currentState().readiness == .ready)
        #expect(try same.store.automationRuns().count == Setup.allCases.count)
        #expect(same.currentState().hasCandidate, "Unchanged environment must not clear valid setup or runtime state")

        let changed = try rig.engine(environmentId: "ios-18.1|app-1|adapter-a")
        #expect(changed.currentState().readiness == .needsSetup)
        #expect(changed.currentState().readinessReason == "ENVIRONMENT_CHANGED")
        #expect(!changed.currentState().hasCandidate)
        #expect(try changed.store.automationRuns().isEmpty)

        rig.ready(changed)
        let sameAfterNewProof = try rig.engine(environmentId: "ios-18.1|app-1|adapter-a")
        #expect(sameAfterNewProof.currentState().readiness == .ready)
        #expect(try sameAfterNewProof.store.automationRuns().count == Setup.allCases.count)
    }

    @Test func buildOnlyAppUpdateKeepsSetupProof() throws {
        let rig = Rig()
        let first = try rig.engine(environmentId: "ios=27.0(24A446)|app=1.0.1(8)|adapter=2|shortcuts=1")
        rig.ready(first)

        let updated = try rig.engine(environmentId: "ios=27.0(24A446)|app=1.0.1(9)|adapter=2|shortcuts=1")
        #expect(updated.currentState().readiness == .ready)
        #expect(try updated.store.automationRuns().count == Setup.allCases.count)
    }

    @Test func signatureWithoutBuildSuffixPreservesBuildProof() throws {
        let rig = Rig()
        let first = try rig.engine(environmentId: "ios=27.0(24A446)|app=1.0.1(9)|adapter=2|shortcuts=1")
        rig.ready(first)

        let updated = try rig.engine(environmentId: "ios=27.0(24A446)|app=1.0.1|adapter=2|shortcuts=1")
        #expect(updated.currentState().readiness == .ready)
        #expect(try updated.store.automationRuns().count == Setup.allCases.count)
    }

    @Test func appVersionUpdateRequiresSetupAgain() throws {
        let rig = Rig()
        let first = try rig.engine(environmentId: "ios=27.0(24A446)|app=1.0.1(9)|adapter=2|shortcuts=1")
        rig.ready(first)

        let updated = try rig.engine(environmentId: "ios=27.0(24A446)|app=1.0.2(1)|adapter=2|shortcuts=1")
        #expect(updated.currentState().readiness == .needsSetup)
        #expect(updated.currentState().readinessReason == "ENVIRONMENT_CHANGED")
        #expect(try updated.store.automationRuns().isEmpty)
    }

    @Test func missingOrUnverifiableEnvironmentInvalidatesLegacySetupProof() throws {
        let rig = Rig()
        let legacy = try rig.engine()
        rig.ready(legacy)

        let firstKnown = try rig.engine(environmentId: "ios-18|app-1|adapter-a")
        #expect(firstKnown.currentState().readiness == .needsSetup)
        #expect(firstKnown.currentState().readinessReason == "ENVIRONMENT_UNVERIFIED")
        #expect(try firstKnown.store.automationRuns().isEmpty)

        rig.ready(firstKnown)
        let unverifiable = try rig.engine(environmentId: nil)
        #expect(unverifiable.currentState().readiness == .needsSetup)
        #expect(unverifiable.currentState().readinessReason == "ENVIRONMENT_UNVERIFIED")
        #expect(try unverifiable.store.automationRuns().isEmpty)
    }

    @Test func environmentChangeKeepsActiveRecoveryAndManualTestBaseline() throws {
        let rig = Rig()
        let initial = try rig.engine(environmentId: "environment-a")
        rig.ready(initial)
        initial.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let op = try #require(initial.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: rig.screen)).pendingOpId)
        #expect(initial.validate(opId: op) != nil)
        let recovery = initial.acknowledge(opId: op, observed: rig.screen).state
        #expect(recovery.session?.state == .recoveryRequired)
        let session = try #require(recovery.session)
        let journal = recovery.journal
        let settings = recovery.settings

        let changed = try rig.engine(environmentId: "environment-b")
        let after = changed.currentState()
        #expect(after.readiness == .needsSetup)
        #expect(after.session == session)
        #expect(after.journal == journal)
        #expect(after.settings == settings)
        #expect(after.session?.baseline?.level == 6_000)

        // A pending manual preview is a recovery baseline, not a setup proof; preserve it.
        let otherRig = Rig()
        let beforePreview = try otherRig.engine(environmentId: "environment-a")
        #expect(try beforePreview.beginBrightnessTest(observed: 0.6))
        let baseline = try #require(try beforePreview.store.brightnessTestSnapshot())
        let afterChange = try otherRig.engine(environmentId: "environment-b")
        #expect(try afterChange.store.brightnessTestSnapshot()?.level == baseline.level)
        #expect(afterChange.currentState().readiness == .needsSetup)
    }

    @Test func failedEnvironmentStateSaveThrowsAndRollsBackProofInvalidation() throws {
        let rig = Rig()
        let original = try rig.engine(environmentId: "environment-a")
        rig.ready(original)
        let originalState = original.currentState()
        try original.store.exec("CREATE TRIGGER fail_environment_state BEFORE INSERT ON runtime BEGIN SELECT RAISE(ABORT, 'test save failure'); END;")

        #expect(throws: (any Error).self) { _ = try rig.engine(environmentId: "environment-b") }
        #expect(try original.store.environmentSignature().value == "environment-a")
        #expect(try original.store.automationRuns().count == Setup.allCases.count)
        #expect(original.currentState() == originalState)
    }

    @Test func failedEnvironmentSignatureWriteRollsBackStateAndSetupProof() throws {
        let rig = Rig()
        let original = try rig.engine(environmentId: "environment-a")
        rig.ready(original)
        let originalState = original.currentState()
        try original.store.exec("CREATE TRIGGER fail_environment_signature BEFORE INSERT ON environment_signatures BEGIN SELECT RAISE(ABORT, 'test signature failure'); END;")

        #expect(throws: (any Error).self) { _ = try rig.engine(environmentId: "environment-b") }
        #expect(try original.store.environmentSignature().value == "environment-a")
        #expect(try original.store.automationRuns().count == Setup.allCases.count)
        #expect(original.currentState() == originalState)
    }

    @Test func diagnosticClearPreservesSetupButDataResetInvalidatesIt() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        #expect(try e.store.automationRuns().count == Setup.allCases.count)

        try e.store.clearDiagnostics()
        #expect(try e.store.automationRuns().count == Setup.allCases.count)

        _ = e.dispatch(.dataResetRequested, actuator: .shortcut(observed: nil))
        #expect(try e.store.automationRuns().isEmpty)
        #expect(e.currentState().readiness == .needsSetup)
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
        #expect(try e.diagnostics().contains { $0.code == "RESTORED" })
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

    @Test func schemaTwoActiveNotificationSessionMigratesOneLegacyWindow() throws {
        let rig = Rig()
        let e = try rig.engine()
        rig.ready(e)
        var state = e.currentState()
        state.settings.targets = [Target(id: "app.chat", notification: true)]
        state.session = Session(sessionId: "old-notification", state: .dimmed,
                                configRevision: state.settings.revision, targetLevel: 1_500, startedAt: 10,
                                trigger: "hashed-key", baseline: BrightnessReading(level: 6_000),
                                applied: Patch(level: 1_500), own: Ownership(level: true, mode: false),
                                stage: nil, opId: nil, waitingDeadline: nil, cleanupRequested: false,
                                resetRequested: false, targetId: "app.chat", startedBy: .notification,
                                notificationKey: "hashed-key", restoreDeadline: 9_000)
        try e.store.saveState(state)

        var body = try #require(JSONSerialization.jsonObject(with: runtimeBlob(rig.url)) as? [String: Any])
        body.removeValue(forKey: "notificationWindows")
        body.removeValue(forKey: "entryHoldTarget")
        body.removeValue(forKey: "notificationDimSuppressed")
        var oldSession = try #require(body["session"] as? [String: Any])
        oldSession.removeValue(forKey: "notificationWindowId")
        body["session"] = oldSession
        try replaceRuntimeBlob(JSONSerialization.data(withJSONObject: body), in: rig.url)
        try e.store.exec("UPDATE runtime SET schema = 2")

        let migrated = try #require(try e.store.loadState())
        #expect(migrated.notificationWindows.count == 1)
        #expect(migrated.notificationWindows[0].windowId == "legacy:old-notification")
        #expect(migrated.notificationWindows[0].legacySessionId == "old-notification")
        #expect(migrated.session?.notificationWindowId == "legacy:old-notification")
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
            try e.store.appendDiagnostic(DiagnosticRecord(code: "E\(i)", sessionId: nil, wallClockMs: rig.wall))
        }
        let rows = try e.diagnostics()
        #expect(rows.count == 200)
        #expect(rows.last?.code == "E50")
    }

    @Test func diagnosticsExpireOnReadWithoutAnotherAppendAndNeverPruneRecovery() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil))
        try e.store.clearDiagnostics()
        let expiredAt = rig.wall - DiagnosticLog.maxAgeMs - 1
        let boundaryAt = rig.wall - DiagnosticLog.maxAgeMs
        try e.store.appendDiagnostic(DiagnosticRecord(code: "EXPIRED", sessionId: nil, wallClockMs: expiredAt))
        try e.store.appendDiagnostic(DiagnosticRecord(code: "BOUNDARY", sessionId: nil, wallClockMs: boundaryAt))

        var state = try #require(try e.store.loadState())
        let session = Session(sessionId: "recovery", state: .recoveryRequired, configRevision: state.settings.revision,
                              targetLevel: 1_500, startedAt: 10, trigger: "test", baseline: BrightnessReading(level: 6_000),
                              applied: Patch(level: 1_500), own: Ownership(level: true, mode: false), stage: nil,
                              opId: "restore-op", waitingDeadline: nil, cleanupRequested: false, resetRequested: false)
        state.session = session
        state.journal.append(JournalEntry(opId: "restore-op", sessionId: "recovery", configRevision: state.settings.revision,
                                          type: .restore, preimage: BrightnessReading(level: 1_500), patch: Patch(level: 6_000),
                                          phase: .indeterminate, issuedAt: 20, observed: nil, manual: false))
        try e.store.saveState(state)

        let rows = try e.diagnostics()
        #expect(rows.map(\.code) == ["BOUNDARY"])
        #expect(try e.store.diagnostics(nowMs: rig.wall).map(\.code) == ["BOUNDARY"])
        let saved = try #require(try e.store.loadState())
        #expect(saved.session == session)
        #expect(saved.journal.last?.opId == "restore-op")
        #expect(saved.journal.last?.phase == .indeterminate)
    }

    @Test func diagnosticsReadSerializesWithDispatchOnSharedEngine() throws {
        let rig = Rig()
        let e = try rig.engine()
        let failures = GrantCounter()

        DispatchQueue.concurrentPerform(iterations: 128) { index in
            if index.isMultiple(of: 2) {
                if !e.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil)).didCommit {
                    failures.increment()
                }
            } else {
                do { _ = try e.diagnostics() }
                catch { failures.increment() }
            }
        }

        #expect(failures.value == 0)
    }

    @Test func failedStoreInitializationClosesDatabaseHandleOnce() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reeldim-invalid-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("invalid.sqlite")
        try Data("not a sqlite database".utf8).write(to: url)

        #expect(throws: (any Error).self) { _ = try Store(url: url) }
        try FileManager.default.removeItem(at: url)
        let reopened = try Store(url: url)
        #expect(try reopened.loadState() == nil)
    }

    @Test func persistedSettingsCorruptionFailsClosedAndPreservesRuntimeBytesAndBaseline() throws {
        let rig = Rig()
        let e = try rig.engine()
        var valid = RuntimeState(platform: .ios, installationId: "device-A", epoch: "boot-1", at: 12)
        valid.readiness = .ready
        valid.session = Session(sessionId: "saved-recovery", state: .recoveryRequired, configRevision: 1,
                                targetLevel: 1_500, startedAt: 10, trigger: "test", baseline: BrightnessReading(level: 6_000),
                                applied: Patch(level: 1_500), own: Ownership(level: true, mode: false), stage: nil,
                                opId: "saved-op", waitingDeadline: nil, cleanupRequested: false, resetRequested: false)
        valid.journal = [JournalEntry(opId: "saved-op", sessionId: "saved-recovery", configRevision: 1,
                                      type: .restore, preimage: BrightnessReading(level: 1_500), patch: Patch(level: 6_000),
                                      phase: .indeterminate, issuedAt: 11, observed: nil, manual: false)]
        try e.store.saveState(valid)
        let validBytes = try runtimeBlob(rig.url)
        let writes = GrantCounter()

        let corruptions: [(String, Any)] = [
            ("targetBrightness", 1.01),
            ("targetBrightness", Double.greatestFiniteMagnitude),
            ("iosValidityMs", 45_000.5),
            ("iosValidityMs", 300_001),
            ("bannerVisibleMs", 0),
            ("bannerVisibleMs", 8_001),
            ("revision", 0),
            ("targets", [["id": "dup", "label": "A", "entry": true], ["id": "dup", "label": "B", "entry": true]]),
            ("targets", [["id": "com.example", "label": "A", "verifiedWording": true]]),
        ]
        for (key, value) in corruptions {
            var root = try #require(JSONSerialization.jsonObject(with: validBytes) as? [String: Any])
            var settings = try #require(root["settings"] as? [String: Any])
            settings[key] = value
            root["settings"] = settings
            let corrupted = try JSONSerialization.data(withJSONObject: root, options: [.sortedKeys])
            try replaceRuntimeBlob(corrupted, in: rig.url)
            let persistedBytes = try runtimeBlob(rig.url)

            #expect(throws: (any Error).self) { _ = try e.store.loadState() }
            #expect(try runtimeBlob(rig.url) == persistedBytes)
            let raw = try #require(JSONSerialization.jsonObject(with: persistedBytes) as? [String: Any])
            let rawSession = try #require(raw["session"] as? [String: Any])
            let rawBaseline = try #require(rawSession["baseline"] as? [String: Any])
            let rawJournal = try #require(raw["journal"] as? [[String: Any]])
            #expect((rawBaseline["level"] as? NSNumber)?.intValue == 6_000)
            #expect(rawJournal.last?["phase"] as? String == "INDETERMINATE")

            let result = e.dispatch(.instagramEntryObserved,
                                    actuator: Actuator(read: { 0.6 }, write: { _ in writes.increment() }))
            #expect(!result.didCommit)
            #expect(writes.value == 0)
            #expect(e.currentState().settings.targetBrightness == 0.15)
        }
    }

    @Test func firstGenericTriggerDoesNotRequireManualBrightnessTestOrPastRuns() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(targets: [Target(id: "app.test", label: "Test", entry: true)])),
                       actuator: .shortcut(observed: rig.screen))
        e.reevaluateReadiness()
        #expect(try e.store.automationRuns().isEmpty)
        #expect(e.currentState().readiness == .ready)
        let state = rig.runShortcut(e, .targetEntryObserved(targetId: "app.test"))
        #expect(state.session?.state == .dimmed)
        #expect(abs(rig.screen - 0.15) < 0.01)
        _ = rig.runShortcut(e, .targetExitObserved(targetId: "app.test"))
        #expect(e.currentState().session == nil)
        #expect(abs(rig.screen - 0.6) < 0.01)
    }

    @Test func interruptedManualTestStillBlocksGenericFirstTrigger() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(targets: [Target(id: "app.test", label: "Test", entry: true)])),
                       actuator: .shortcut(observed: rig.screen))
        #expect(try e.beginBrightnessTest(observed: rig.screen))
        e.reevaluateReadiness()
        #expect(e.currentState().readiness == .needsSetup)
        let state = rig.runShortcut(e, .targetEntryObserved(targetId: "app.test"))
        #expect(state.session == nil)
        #expect(rig.screen == 0.6)
    }

    /// The Shortcut returns the dim operation token; the window-end action must still resolve it to its session.
    @Test func notificationWindowEndResolvesTheOperationToken() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        #expect(e.currentState().readiness == .ready)

        let dim = e.dispatch(.targetNotificationObserved(targetId: "app.test"),
                             actuator: .shortcut(observed: rig.screen))
        let dimToken = try #require(dim.pendingOpId)
        if let target = e.validate(opId: dimToken) { rig.screen = target }
        _ = e.acknowledge(opId: dimToken, observed: rig.screen)
        #expect(e.currentState().session?.state == .dimmed)

        let restore = e.endNotificationWindow(token: dimToken, actuator: .shortcut(observed: rig.screen))
        let restoreToken = try #require(restore.pendingOpId)
        if let target = e.validate(opId: restoreToken) { rig.screen = target }
        let result = e.acknowledge(opId: restoreToken, observed: rig.screen)
        #expect(result.state.session == nil)
        #expect(abs(rig.screen - 0.6) < 0.01)
    }

    @Test func overlappingNotificationWindowsEndIndependently() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        #expect(e.currentState().readiness == .ready)

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
        let firstToken = try #require(first.notificationWindowToken)
        let firstDimOp = try #require(first.pendingOpId)
        let dim = try #require(e.validate(token: firstToken))
        rig.screen = dim
        _ = e.acknowledge(token: firstToken, observed: rig.screen)
        #expect(e.currentState().session?.state == .dimmed)

        rig.now += 100
        let second = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
        let secondToken = try #require(second.notificationWindowToken)
        #expect(secondToken != firstToken)
        #expect(second.pendingOpId == nil)
        #expect(e.validate(token: secondToken) == nil)
        #expect(e.currentState().notificationWindows.count == 2)

        _ = e.endNotificationWindow(token: firstToken, actuator: .shortcut(observed: rig.screen))
        #expect(e.currentState().session?.state == .dimmed)
        #expect(e.currentState().notificationWindows.map(\.windowId) == [secondToken])
        _ = e.endNotificationWindow(token: firstToken, actuator: .shortcut(observed: rig.screen))
        #expect(e.currentState().session?.state == .dimmed, "A duplicate End for the first token must not end the second lease")

        let restore = e.endNotificationWindow(token: secondToken, actuator: .shortcut(observed: rig.screen))
        let restoreOp = try #require(restore.pendingOpId)
        #expect(e.validate(opId: restoreOp) == 0.6)
        rig.screen = 0.6
        _ = e.acknowledge(opId: restoreOp, observed: rig.screen)
        #expect(e.currentState().session == nil)
        #expect(e.currentState().notificationWindows.isEmpty)
        #expect(firstDimOp == first.state.journal.last(where: { $0.type == .dim })?.opId)
    }

    /// The requested level is a claim, not an observation: the journal stays ISSUED and the next read commits it.
    @Test func claimAloneDoesNotCommitAndTheNextReadDoes() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let banner = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(banner.notificationWindowToken)
        let dim = try #require(e.validate(token: token))
        rig.screen = dim
        _ = e.claim(token: token, claimed: dim)

        let claimed = try #require(e.currentState().journal.last { $0.type == .dim })
        #expect(claimed.phase == .issued)
        #expect(claimed.effectClaimed)
        #expect(claimed.observed == nil)
        #expect(e.currentState().session?.state == .dimmed)

        // The next run's own reading is the evidence.
        _ = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: dim))
        let committed = try #require(e.currentState().journal.last { $0.type == .dim })
        #expect(committed.phase == .committed)
        #expect(committed.observed?.level == 1_500)
        #expect(!committed.effectClaimed)
    }

    /// A claim followed by a reading still at the baseline is not success; it waits in recovery for a real reading.
    @Test func claimThenBaselineReadGoesToRecoveryInsteadOfSuccess() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let banner = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(banner.notificationWindowToken)
        let dim = try #require(e.validate(token: token))
        rig.screen = dim
        _ = e.claim(token: token, claimed: dim)
        rig.screen = baseline

        _ = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: baseline))
        let op = try #require(e.currentState().journal.last { $0.type == .dim })
        #expect(op.phase == .indeterminate)
        #expect(e.currentState().session?.state == .recoveryRequired)
    }

    /// A claimed timeout must not turn into a recovery while no independent reading exists.
    @Test func claimIsNotTimedOutIntoRecovery() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", entry: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:APP")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()

        let entry = e.dispatch(.targetEntryObserved(targetId: "app.test"),
                               actuator: .shortcut(observed: rig.screen),
                               foregroundTargetAtStart: "app.test")
        let dim = try #require(entry.pendingOpId)
        let level = try #require(e.validate(opId: dim))
        rig.screen = level
        _ = e.claim(token: dim, claimed: level)

        rig.now += 50_000
        _ = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil))
        #expect(e.currentState().session?.state == .dimmed)
        #expect(e.currentState().journal.last { $0.type == .dim }?.effectClaimed == true)
    }

    /// A claimed restore is confirmed by the next independent read, not by the executor's success.
    @Test func claimedRestoreIsConfirmedByTheNextRead() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let banner = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(banner.notificationWindowToken)
        let dim = try #require(e.validate(token: token))
        rig.screen = dim
        _ = e.acknowledge(token: token, observed: dim)
        #expect(e.currentState().session?.state == .dimmed)

        let end = e.endNotificationWindow(token: token, actuator: .shortcut(observed: dim))
        let restore = try #require(end.pendingOpId)
        let level = try #require(e.validate(opId: restore))
        rig.screen = level
        _ = e.claim(token: restore, claimed: level)
        let claimed = try #require(e.currentState().journal.last { $0.type == .restore })
        #expect(claimed.effectClaimed)
        #expect(e.currentState().session?.state == .restoring)

        _ = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: level))
        #expect(e.currentState().session == nil)
        #expect(e.currentState().journal.last { $0.type == .restore }?.phase == .committed)
    }

    /// MolReel's end-of-banner timer restores once, after the newest banner, even when it fires a little early.
    @Test func bannerTimerRestoresOnceAfterTheNewestBanner() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            bannerVisibleMs: 7_000, targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        #expect(Setup.requiredKeys(for: e.currentState().settings.targets)
                == [Setup.bannerEnd, "T:app.test:NOTIFICATION", Setup.brightnessTest.rawValue])
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let firstToken = try #require(first.notificationWindowToken)
        let firstDeadline = try #require(e.currentState().notificationWindows.first?.deadlineAt)
        let dim = try #require(e.validate(token: firstToken))
        rig.screen = dim
        _ = e.acknowledge(token: firstToken, observed: dim)
        #expect(e.currentState().session?.state == .dimmed)

        rig.now += 3_000
        let second = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: dim))
        #expect(second.pendingOpId == nil, "A later banner keeps the same dim")
        let latest = try #require(e.currentState().notificationWindows.map(\.deadlineAt).max())

        // A timer from before the second banner must not end the second banner's window.
        let stale = e.endNotificationWindows(through: firstDeadline, actuator: .shortcut(observed: dim))
        #expect(stale.pendingOpId == nil)
        #expect(e.currentState().session?.state == .dimmed)

        rig.now = latest - 2_000  // The timer fires early on purpose.
        let end = e.endNotificationWindows(through: latest, actuator: .shortcut(observed: dim))
        let restore = try #require(end.pendingOpId)
        let level = try #require(e.validate(token: restore))
        #expect(abs(level - baseline) < 0.01)
        rig.screen = level
        _ = e.acknowledge(token: restore, observed: level)
        #expect(e.currentState().session == nil)
    }

    /// iPhone 12 Pro, 2026-10-31: locked, the display was off at the banner's end and the shortcut read no brightness.
    /// That must keep the saved level for the next real reading, not count as the user's own change.
    @Test func bannerEndWithoutAReadingKeepsTheSavedLevel() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            bannerVisibleMs: 7_000, targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let banner = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(banner.notificationWindowToken)
        let dim = try #require(e.validate(token: token))
        rig.screen = dim
        _ = e.acknowledge(token: token, observed: dim)
        let deadline = try #require(e.currentState().notificationWindows.map(\.deadlineAt).max())

        rig.now = deadline
        let end = e.endNotificationWindows(through: deadline, actuator: .shortcut(observed: nil))
        #expect(end.pendingOpId == nil)
        #expect(end.state.session?.state == .recoveryRequired)
        #expect(end.state.session?.baseline?.level == 6_000)

        // Unlocked, still at MolReel's level: the next reading puts the saved level back.
        rig.now += 60_000
        _ = e.dispatch(.otherAppForegroundConfirmed, actuator: rig.screenActuator, foregroundTargetAtStart: noTarget)
        let settled = e.dispatch(.timeAdvanced, actuator: rig.screenActuator)
        #expect(settled.state.session == nil)
        #expect(abs(rig.screen - baseline) < 0.01)
    }

    /// Real iPhone 16 Pro: a banner dim read back unchanged, parked in RECOVERY_REQUIRED, and blocked every later dim.
    @Test func laterReadingAtTheBaselineSettlesADimThatNeverLanded() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(first.notificationWindowToken)
        let dim = try #require(e.validate(token: token))
        #expect(abs(dim - baseline) > 0.05)
        _ = e.acknowledge(token: token, observed: baseline)
        #expect(e.currentState().session?.state == .recoveryRequired)

        rig.now += 3_000
        _ = e.endNotificationWindow(token: token, actuator: .shortcut(observed: baseline))
        #expect(e.currentState().session == nil)

        rig.now += 1_000
        let next = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        #expect(next.pendingOpId != nil, "The next banner dims again")
    }

    /// The write landed after the read-back: the next shortcut sees the dim and restores without asking anyone.
    /// iPhone 12 Pro, 2026-10-30: the Shortcut stopped at a sharing prompt after Set Brightness, the app was entered and
    /// left, and MolReel opened 65 s later. Its launch event is the one that times the write out; its fresh foreground
    /// reading must then restore in-app (AppModel.becameActive), never drop the saved level with the screen still dim.
    @Test func appLaunchThatTimesOutAStuckDimRestoresInApp() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", entry: true, notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun("T:app.test:APP")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let banner = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(banner.notificationWindowToken)
        rig.screen = try #require(e.validate(token: token))
        rig.now += 2_000
        _ = e.dispatch(.targetEntryObserved(targetId: "app.test"), actuator: .shortcut(observed: rig.screen),
                       foregroundTargetAtStart: "app.test")
        rig.now += 2_000
        _ = e.dispatch(.targetExitObserved(targetId: "app.test"), actuator: .shortcut(observed: rig.screen))

        rig.now += 65_000
        let opened = e.dispatch(.otherAppForegroundConfirmed, actuator: rig.screenActuator, foregroundTargetAtStart: noTarget)
        #expect(opened.state.session?.state == .recoveryRequired)
        #expect(opened.state.session?.baseline?.level == 6_000)
        let settled = e.dispatch(.timeAdvanced, actuator: rig.screenActuator)
        #expect(settled.state.session == nil)
        #expect(abs(rig.screen - baseline) < 0.01)
    }

    /// iPhone 12 Pro, 2026-10-30: banner tapped, app left 2 s later. The exit itself must restore; the tapped banner's
    /// timer may not hold the dim after the app is gone.
    @Test func leavingAnAppOpenedFromItsBannerRestoresBeforeTheBannerTime() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", entry: true, notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun("T:app.test:APP")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let banner = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(banner.notificationWindowToken)
        rig.screen = try #require(e.validate(token: token))
        _ = e.acknowledge(token: token, observed: rig.screen)
        rig.now += 3_000
        let entered = e.dispatch(.targetEntryObserved(targetId: "app.test"), actuator: .shortcut(observed: rig.screen),
                                 foregroundTargetAtStart: "app.test")
        #expect(entered.state.notificationWindows.isEmpty)
        rig.now += 2_000
        let left = e.dispatch(.targetExitObserved(targetId: "app.test"), actuator: .shortcut(observed: rig.screen))
        let restore = try #require(left.pendingOpId)
        rig.screen = try #require(e.validate(opId: restore))
        _ = e.acknowledge(opId: restore, observed: rig.screen)
        #expect(e.currentState().session == nil)
        #expect(abs(rig.screen - baseline) < 0.01)
    }

    @Test func laterReadingStillDimRestoresWithoutAsking() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(first.notificationWindowToken)
        let dim = try #require(e.validate(token: token))
        _ = e.acknowledge(token: token, observed: baseline)
        #expect(e.currentState().session?.state == .recoveryRequired)

        rig.now += 3_000
        let restore = try #require(e.dispatch(.timeAdvanced, actuator: .shortcut(observed: dim)).pendingOpId)
        let back = try #require(e.validate(opId: restore))
        #expect(abs(back - baseline) < 0.01)
        _ = e.acknowledge(opId: restore, observed: back)
        #expect(e.currentState().session == nil)

        rig.now += 1_000
        let next = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        #expect(next.pendingOpId != nil, "The next banner dims again")
    }

    /// iPhone 16 Pro, 2026-10-29: after several quick writes Shortcuts lands the next one seconds late, so the
    /// read-back must wait while it still shows the old level, and only then.
    @Test func writePendingOnlyWhileTheReadingStillShowsTheOldLevel() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let token = try #require(e.beginNotificationWindow(targetId: "app.test",
                                                           actuator: .shortcut(observed: baseline)).notificationWindowToken)
        #expect(!e.writePending(token: token, observed: baseline), "Not issued yet: nothing to wait for")
        let dim = try #require(e.validate(token: token))
        #expect(e.writePending(token: token, observed: baseline))
        #expect(!e.writePending(token: token, observed: dim))
        #expect(!e.writePending(token: token, observed: (baseline + dim) / 2), "Part-way is already moving")
        _ = e.acknowledge(token: token, observed: dim)
        #expect(!e.writePending(token: token, observed: baseline), "Settled operations never wait")
    }

    /// The user moved the slider meanwhile: their brightness stays and dimming is not blocked.
    @Test func laterReadingAtAThirdLevelKeepsItWithoutAsking() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()
        let baseline = rig.screen

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: baseline))
        let token = try #require(first.notificationWindowToken)
        _ = try #require(e.validate(token: token))
        _ = e.acknowledge(token: token, observed: .nan)
        #expect(e.currentState().session?.state == .recoveryRequired)

        rig.now += 3_000
        let settled = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: 0.9))
        #expect(settled.pendingOpId == nil, "Nothing is written over the user's own level")
        #expect(e.currentState().session == nil)
    }

    @Test func laterWindowTokenCanValidateTheSingleOpenDimOperation() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
        let firstToken = try #require(first.notificationWindowToken)
        #expect(first.pendingOpId != nil)
        #expect(e.currentState().session?.stage == .awaitingIssue)

        rig.now += 1
        let second = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
        let secondToken = try #require(second.notificationWindowToken)
        #expect(second.pendingOpId == nil)
        let dim = try #require(e.validate(token: secondToken))
        rig.screen = dim
        _ = e.acknowledge(token: secondToken, observed: rig.screen)
        #expect(e.currentState().session?.state == .dimmed)

        _ = e.endNotificationWindow(token: firstToken, actuator: .shortcut(observed: rig.screen))
        #expect(e.currentState().session?.state == .dimmed)
        #expect(e.currentState().notificationWindows.map(\.windowId) == [secondToken])
    }

    @Test func overflowTokenCanValidateDimButCannotEndAggregateLeaseEarly() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            bannerVisibleMs: 1_000, targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()

        var overflowToken: String?
        for index in 0...maxNotificationWindows {
            let result = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
            if index == maxNotificationWindows { overflowToken = result.notificationWindowToken }
            rig.now += 1
        }
        let token = try #require(overflowToken)
        #expect(token == "overflow:app.test")
        #expect(e.currentState().notificationWindows.count == maxNotificationWindows + 1)
        let dim = try #require(e.validate(token: token))
        rig.screen = dim
        _ = e.acknowledge(token: token, observed: rig.screen)
        #expect(e.currentState().session?.state == .dimmed)

        _ = e.endNotificationWindow(token: token, actuator: .shortcut(observed: rig.screen))
        #expect(e.currentState().notificationWindows.contains(where: { $0.windowId == token }))

        rig.now = 4_128
        let expiry = e.dispatch(.timeAdvanced, actuator: .shortcut(observed: rig.screen))
        #expect(e.currentState().notificationWindows.isEmpty)
        if let restoreOp = expiry.pendingOpId, let restore = e.validate(opId: restoreOp) {
            rig.screen = restore
            _ = e.acknowledge(opId: restoreOp, observed: rig.screen)
        }
        #expect(e.currentState().session == nil)
        #expect(abs(rig.screen - 0.6) < 0.01)
    }

    @Test func notificationDuringPreparedRestoreCancelsOnlyThatRestore() throws {
        let rig = Rig()
        let e = try rig.engine()
        _ = e.dispatch(.settingsChanged(SettingsPatch(
            targets: [Target(id: "app.test", label: "Test", notification: true)])),
            actuator: rig.screenActuator)
        e.recordAutomationRun("T:app.test:NOTIFICATION")
        e.recordAutomationRun(Setup.brightnessTest.rawValue)
        e.reevaluateReadiness()

        let first = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
        let firstToken = try #require(first.notificationWindowToken)
        let dim = try #require(e.validate(token: firstToken))
        rig.screen = dim
        _ = e.acknowledge(token: firstToken, observed: rig.screen)

        let restore = e.endNotificationWindow(token: firstToken, actuator: .shortcut(observed: rig.screen))
        let staleRestoreOp = try #require(restore.pendingOpId)
        #expect(e.currentState().session?.state == .restoring)
        #expect(e.currentState().journal.first(where: { $0.opId == staleRestoreOp })?.phase == .prepared)

        rig.now += 1
        let second = e.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: rig.screen))
        let secondToken = try #require(second.notificationWindowToken)
        #expect(e.currentState().session?.state == .dimmed)
        #expect(e.currentState().journal.first(where: { $0.opId == staleRestoreOp })?.phase == .cancelled)
        #expect(e.validate(opId: staleRestoreOp) == nil)
        #expect(abs(rig.screen - 0.15) < 0.01)

        let finalRestore = e.endNotificationWindow(token: secondToken, actuator: .shortcut(observed: rig.screen))
        let finalRestoreOp = try #require(finalRestore.pendingOpId)
        if let value = e.validate(opId: finalRestoreOp) { rig.screen = value }
        _ = e.acknowledge(opId: finalRestoreOp, observed: rig.screen)
        #expect(e.currentState().session == nil)
        #expect(abs(rig.screen - 0.6) < 0.01)
    }
}
