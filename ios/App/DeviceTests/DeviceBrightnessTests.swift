import AppIntents
import ReelDimCore
@testable import ReelDimEngine
import Security
import UIKit
import UserNotifications
import XCTest
@testable import ReelDim

/// Runs inside the ReelDim app on a real iPhone: real screen brightness, real SQLite file, real clocks.
/// Uses a throwaway store so the app's own ledger is never touched, and puts the original brightness back.
@MainActor
final class DeviceBrightnessTests: XCTestCase {
    private var original: CGFloat = 0.5
    private var storeURL: URL!

    private var screen: UIScreen {
        (UIApplication.shared.connectedScenes.first as? UIWindowScene)!.screen
    }

    override func setUp() async throws {
        original = screen.brightness
        storeURL = FileManager.default.temporaryDirectory.appendingPathComponent("device-test-\(UUID().uuidString).sqlite")
    }

    override func tearDown() async throws {
        screen.brightness = original
        let deadline = ContinuousClock.now + .seconds(3)
        while abs(screen.brightness - original) > 0.01, ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTAssertEqual(screen.brightness, original, accuracy: 0.01, "Test cleanup must restore the actual screen")
        print("DEVICE_CLEANUP expected=\(original) observed=\(screen.brightness)")
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: storeURL.path + suffix)
        }
    }

    /// The app's own actuator, including its wait for the asynchronous brightness change to land.
    private var actuator: Actuator { ScreenBrightness.actuator }

    func testMissingShortcutTokensFailClosed() async throws {
        for token: String? in [nil, ""] {
            var validate = ValidateOperationIntent()
            validate.token = token
            let validation = try await validate.perform()
            XCTAssertEqual(validation.value, -1)
            var acknowledge = AcknowledgeOperationIntent()
            acknowledge.token = token
            acknowledge.observedBrightness = Double(original)
            let result = try await acknowledge.perform()
            XCTAssertNil(result.value ?? nil)
        }
        XCTAssertEqual(screen.brightness, original, accuracy: 0.01)
    }

    func testAutomationTemplateLanguageSelectionAndAllSignedResources() throws {
        XCTAssertEqual(AutomationTemplate.notification.resourceName(language: "en"), "ReelDim-A-Notification-English")
        XCTAssertEqual(AutomationTemplate.notification.resourceName(language: "fr"), "ReelDim-A-Notification-English")
        XCTAssertEqual(AutomationTemplate.notification.resourceName(language: "ko"), "ReelDim-A-Notification")
        XCTAssertEqual(AutomationTemplate.notification.resourceName(language: "ko-KR"), "ReelDim-A-Notification")

        for language in ["en", "fr", "ko", "ko-KR"] {
            XCTAssertEqual(AutomationTemplate.entry.resourceName(language: language), "ReelDim-B-Entry")
            XCTAssertEqual(AutomationTemplate.restore.resourceName(language: language), "ReelDim-C-Restore")
        }

        let names = [AutomationTemplate.wpApps.id, AutomationTemplate.wpNotifications.id, AutomationTemplate.wpWake.id]
        XCTAssertNil(AutomationTemplate.globalNotification.url)
        for name in names {
            let url = try XCTUnwrap(Bundle.main.url(forResource: name, withExtension: "shortcut", subdirectory: "WhitePointTemplates"))
            let data = try Data(contentsOf: url)
            XCTAssertEqual(String(data: data.prefix(4), encoding: .ascii), "AEA1", name)
        }
    }

    func testCommonBFiltersBySourceAndUsesOnlyThreeSharedSlots() throws {
        let engine = try readyEngine()
        let instagram = Target(id: instagramTargetId, label: "Instagram", entry: true, notification: true)
        let x = Target(id: "com.atebits.Tweetie2", label: "X", entry: true, notification: false)
        _ = engine.dispatch(.settingsChanged(SettingsPatch(targets: [instagram, x])), actuator: .shortcut(observed: nil))
        let state = engine.currentState()
        XCTAssertEqual(TargetCatalog.targetId(named: "Instagram"), instagramTargetId)
        XCTAssertEqual(TargetCatalog.targetId(named: "com.burbn.instagram"), instagramTargetId)
        XCTAssertEqual(TargetCatalog.targetId(named: "X"), x.id)
        XCTAssertTrue(CheckNotificationTargetIntent.accepts("Instagram", state: state))
        XCTAssertFalse(CheckNotificationTargetIntent.accepts("X", state: state))
        XCTAssertFalse(CheckNotificationTargetIntent.accepts(nil, state: state))
        XCTAssertFalse(CheckNotificationTargetIntent.accepts("MolReel", state: state))
        XCTAssertFalse(CheckNotificationTargetIntent.accepts("not a configured app", state: state))
        let model = AppModel(engine: engine)
        XCTAssertEqual(model.globalSlots().map(\.id), ["wp.apps", "wp.notification", "wp.wake"])
        XCTAssertTrue(model.slots(for: instagram).isEmpty)
        XCTAssertFalse(model.globalSlots()[1].done)
        engine.recordAutomationRun(Setup.globalNotification)
        model.refresh()
        XCTAssertFalse(model.globalSlots()[1].done, "Legacy proof must not mark a new connection complete")
        engine.recordAutomationRun(WhitePointAutomation.notifications)
        model.refresh()
        XCTAssertTrue(model.globalSlots()[1].done)
        XCTAssertTrue(Setup.isSatisfied("T:\(x.id):NOTIFICATION", runs: [Setup.globalNotification: 1]))
        XCTAssertFalse(Setup.isSatisfied("T:\(x.id):APP", runs: [Setup.globalNotification: 1]))
        let url = try XCTUnwrap(AutomationTemplate.wpNotifications.url)
        XCTAssertEqual(try Data(contentsOf: url).prefix(4), Data("AEA1".utf8))
    }

    func testFastCommonBRejectsDisabledUnknownAndOffSourcesBeforeDispatch() async throws {
        let engine = try readyEngine()
        let instagram = Target(id: instagramTargetId, label: "Instagram", entry: true, notification: true)
        let x = Target(id: "com.atebits.Tweetie2", label: "X", entry: true, notification: false)
        _ = engine.dispatch(.settingsChanged(SettingsPatch(targets: [instagram, x])), actuator: .shortcut(observed: nil))
        for source: String? in ["X", "MolReel", "unknown", nil] {
            let token = try await HandleConfiguredAppIntent.run(appId: "*", rawEvent: .notification,
                currentBrightness: 0.5, frontApp: "Instagram", triggerApp: source, startedAt: Date(),
                proceedOnFirstRun: true, engine: engine)
            XCTAssertNil(token)
        }
        XCTAssertTrue(engine.currentState().notificationWindows.isEmpty)
        XCTAssertNil(try engine.store.automationRuns()[Setup.globalNotification])
        _ = engine.dispatch(.settingsChanged(SettingsPatch(enabled: false)), actuator: .shortcut(observed: nil))
        let token = try await HandleConfiguredAppIntent.run(appId: "*", rawEvent: .notification,
            currentBrightness: 0.5, frontApp: nil, triggerApp: "Instagram", startedAt: Date(),
            proceedOnFirstRun: true, engine: engine)
        XCTAssertNil(token)
        XCTAssertTrue(engine.currentState().notificationWindows.isEmpty)
    }

    func testOnlyThreeTemplatesAreShippedForTheEntireCatalog() throws {
        let directory = try XCTUnwrap(Bundle.main.resourceURL?.appendingPathComponent("WhitePointTemplates"))
        let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.filter { $0.pathExtension == "shortcut" }.count, 3)
        XCTAssertFalse(FileManager.default.fileExists(atPath: directory.deletingLastPathComponent()
            .appendingPathComponent("AutomationTemplates").path))
        for app in TargetCatalog.shared {
            XCTAssertNil(AutomationTemplate.target(bundleId: app.bundleId).url)
        }
    }

    /// Documents the platform behavior the actuator compensates for.
    func testBrightnessChangeIsAppliedAsynchronously() async throws {
        screen.brightness = 0.6
        try await Task.sleep(for: .milliseconds(400))
        screen.brightness = 0.15
        let immediate = Double(screen.brightness)
        try await Task.sleep(for: .milliseconds(400))
        let settled = Double(screen.brightness)
        print("DEVICE_ASYNC immediate=\(immediate) settled=\(settled)")
        XCTAssertEqual(settled, 0.15, accuracy: 0.01)
    }

    /// The write the app relies on, and how precisely it reads back (tolerance is 0.01).
    func testScreenBrightnessWriteReadsBack() async throws {
        for value in [0.6, 0.15, 0.6] {
            screen.brightness = CGFloat(value)
            try await Task.sleep(for: .milliseconds(300))
            let read = Double(screen.brightness)
            XCTAssertEqual(read, value, accuracy: 0.01, "wrote \(value), read \(read)")
            print("DEVICE_READBACK wrote=\(value) read=\(read)")
        }
    }

    /// Engine with the in-app actuator: dims to the target, keeps the baseline, restores on exit.
    func testEngineDimsAndRestoresOnDevice() async throws {
        screen.brightness = 0.6
        try await Task.sleep(for: .milliseconds(300))
        let engine = try Engine(storeURL: storeURL, installationId: "device-test")
        for s in Setup.allCases { engine.recordAutomationRun(s.rawValue) }
        XCTAssertEqual(engine.currentState().readiness, .ready)

        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let dimmed = engine.dispatch(.instagramEntryObserved, actuator: actuator).state
        XCTAssertEqual(dimmed.label, "DIMMED")
        XCTAssertEqual(dimmed.session?.baseline?.level ?? 0, 6000, accuracy: 100)
        XCTAssertEqual(Double(screen.brightness), 0.15, accuracy: 0.01)
        print("DEVICE_DIMMED read=\(screen.brightness) baseline=\(dimmed.session?.baseline?.level ?? -1)")

        let restored = engine.dispatch(.instagramExitObserved, actuator: actuator).state
        XCTAssertEqual(restored.label, "IDLE")
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
        XCTAssertTrue(try engine.store.diagnostics().contains { $0.code == "RESTORED" })
        print("DEVICE_RESTORED read=\(screen.brightness)")
    }

    /// The Shortcut token path on device: validate grants one write, the acknowledgment is judged by read-back.
    func testShortcutTokenFlowOnDevice() async throws {
        screen.brightness = 0.6
        try await Task.sleep(for: .milliseconds(300))
        let engine = try Engine(storeURL: storeURL, installationId: "device-test")
        for s in Setup.allCases { engine.recordAutomationRun(s.rawValue) }
        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved,
                                                  actuator: .shortcut(observed: Double(screen.brightness))).pendingOpId)
        let target = try XCTUnwrap(engine.validate(opId: token))
        XCTAssertNil(engine.validate(opId: token))
        screen.brightness = CGFloat(target)                     // what "Set Brightness" does
        try await Task.sleep(for: .milliseconds(300))
        let after = engine.acknowledge(opId: token, observed: Double(screen.brightness)).state
        XCTAssertEqual(after.label, "DIMMED")
        let restore = try XCTUnwrap(engine.dispatch(.instagramExitObserved, actuator: .shortcut(observed: Double(screen.brightness))).pendingOpId)
        ScreenBrightness.set(try XCTUnwrap(engine.validate(opId: restore)))
        XCTAssertEqual(engine.acknowledge(opId: restore, observed: Double(screen.brightness)).state.label, "IDLE")
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testManualTestAfterRebootRestoresOnlyWhenTheAppSeesItStillDim() async throws {
        ScreenBrightness.set(0.6)
        let first = try Engine(storeURL: storeURL, installationId: "device-test", bootEpoch: { "test-boot-1" })
        XCTAssertTrue(try first.beginBrightnessTest(observed: Double(screen.brightness)))
        ScreenBrightness.set(0.15)
        let second = try Engine(storeURL: storeURL, installationId: "device-test", bootEpoch: { "test-boot-2" })
        second.dispatch(.timeAdvanced, actuator: .shortcut(observed: nil))
        XCTAssertFalse(try second.restoreBrightnessTest(actuator: actuator), "A changed boot must require explicit approval")
        XCTAssertEqual(Double(screen.brightness), 0.15, accuracy: 0.01)
        XCTAssertNotNil(try second.store.testSnapshot())
        let model = AppModel(engine: second)
        model.becameActive()
        XCTAssertFalse(model.testRecoveryPending)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testManualTestPreservesExternalBrightness() async throws {
        ScreenBrightness.set(0.6)
        let engine = try Engine(storeURL: storeURL, installationId: "device-test")
        XCTAssertTrue(try engine.beginBrightnessTest(observed: Double(screen.brightness)))
        ScreenBrightness.set(0.15)
        ScreenBrightness.set(0.4) // An observed external change before the test's restore.
        XCTAssertFalse(try engine.restoreBrightnessTest(actuator: actuator))
        XCTAssertEqual(Double(screen.brightness), 0.4, accuracy: 0.01)
        XCTAssertNotNil(try engine.store.testSnapshot())
    }

    private func readyEngine() throws -> Engine {
        let engine = try Engine(storeURL: storeURL, installationId: "device-test")
        for step in Setup.allCases { engine.recordAutomationRun(step.rawValue) }
        return engine
    }

    private func dim(_ engine: Engine) {
        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        engine.dispatch(.instagramEntryObserved, actuator: actuator)
        XCTAssertEqual(engine.currentState().label, "DIMMED")
    }

    func testNotificationAndUnarmedEntryNeverWrite() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        engine.dispatch(.instagramEntryObserved, actuator: actuator)
        XCTAssertEqual(engine.currentState().label, "IDLE")
        engine.dispatch(.instagramExitObserved, actuator: actuator)
        let result = engine.dispatch(.reelCandidateObserved, actuator: actuator)
        XCTAssertTrue(result.didCommit)
        XCTAssertEqual(result.state.label, "ARMED")
        XCTAssertNil(result.state.session?.baseline)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testLowAndExactTargetBrightnessBypassWithoutWrites() throws {
        let engine = try readyEngine()
        for value in [0.1, 0.15] {
            ScreenBrightness.set(value)
            var writes = 0
            let counting = Actuator(read: { Double(self.screen.brightness) }, write: { _ in writes += 1 })
            engine.dispatch(.reelCandidateObserved, actuator: counting)
            let result = engine.dispatch(.instagramEntryObserved, actuator: counting)
            XCTAssertEqual(result.state.label, "BYPASSED")
            engine.dispatch(.instagramExitObserved, actuator: counting)
            XCTAssertEqual(writes, 0)
            XCTAssertEqual(Double(screen.brightness), value, accuracy: 0.01)
        }
    }

    func testCandidateTimeBoundariesWithInjectedClockOnDevice() throws {
        var now = 1_000
        let engine = try Engine(storeURL: storeURL, installationId: "device-test", monotonicMs: { now })
        for step in Setup.allCases { engine.recordAutomationRun(step.rawValue) }
        for delta in [0, 44_999, 45_000, 45_001] {
            ScreenBrightness.set(0.6)
            engine.dispatch(.reelCandidateObserved, actuator: actuator)
            now += delta
            let result = engine.dispatch(.instagramEntryObserved, actuator: actuator)
            XCTAssertEqual(result.state.label, delta <= 45_000 ? "DIMMED" : "IDLE", "delta=\(delta)")
            XCTAssertEqual(Double(screen.brightness), delta <= 45_000 ? 0.15 : 0.6, accuracy: 0.01)
            engine.dispatch(.instagramExitObserved, actuator: actuator)
            now += 100_000
        }
    }

    func testObservedUserChangeIsKeptOnExit() throws {
        let engine = try readyEngine()
        for value in [0.4, 0.05] {
            ScreenBrightness.set(0.6)
            dim(engine)
            ScreenBrightness.set(value)
            engine.dispatch(.instagramExitObserved, actuator: actuator)
            XCTAssertEqual(engine.currentState().label, "IDLE")
            XCTAssertEqual(Double(screen.brightness), value, accuracy: 0.01)
        }
    }

    func testDisableRestoresAndPreventsNewDimming() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        dim(engine)
        let result = engine.dispatch(.settingsChanged(SettingsPatch(enabled: false)), actuator: actuator)
        XCTAssertEqual(result.state.label, "IDLE")
        XCTAssertFalse(result.state.settings.enabled)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        engine.dispatch(.instagramEntryObserved, actuator: actuator)
        XCTAssertNil(engine.currentState().session)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testExitBeforeValidationRefusesToken() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId)
        engine.dispatch(.instagramExitObserved, actuator: actuator)
        XCTAssertNil(engine.validate(opId: token))
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testLateAcknowledgementAfterExitReturnsRestoreToken() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId)
        let value = try XCTUnwrap(engine.validate(opId: token))
        engine.dispatch(.instagramExitObserved, actuator: .shortcut(observed: 0.6))
        ScreenBrightness.set(value)
        let restore = try XCTUnwrap(engine.acknowledge(opId: token, observed: Double(screen.brightness)).pendingOpId)
        ScreenBrightness.set(try XCTUnwrap(engine.validate(opId: restore)))
        XCTAssertEqual(engine.acknowledge(opId: restore, observed: Double(screen.brightness)).state.label, "IDLE")
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testInvalidReadAndAcknowledgementNeverLoseRecovery() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        let failed = engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: .nan))
        XCTAssertNil(failed.pendingOpId)
        XCTAssertEqual(failed.state.readiness, .degraded)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
        engine.dispatch(.instagramExitObserved, actuator: actuator)
        for step in Setup.allCases { engine.recordAutomationRun(step.rawValue) }
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId)
        ScreenBrightness.set(try XCTUnwrap(engine.validate(opId: token)))
        XCTAssertEqual(engine.acknowledge(opId: token, observed: .infinity).state.label, "RECOVERY_REQUIRED")
        engine.dispatch(.manualRestoreRequested, actuator: actuator)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
        XCTAssertEqual(engine.currentState().label, "IDLE")
    }

    func testRecreatedEngineRecoversUnacknowledgedWrite() throws {
        ScreenBrightness.set(0.6)
        let first = try readyEngine()
        first.dispatch(.reelCandidateObserved, actuator: actuator)
        let token = try XCTUnwrap(first.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6)).pendingOpId)
        ScreenBrightness.set(try XCTUnwrap(first.validate(opId: token)))
        let second = try Engine(storeURL: storeURL, installationId: "device-test")
        XCTAssertEqual(second.dispatch(.instagramExitObserved, actuator: actuator).state.label, "RECOVERY_REQUIRED")
        second.dispatch(.manualRestoreRequested, actuator: actuator)
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
        XCTAssertNil(second.currentState().session)
    }

    func testRuntimeSaveFailureDoesNotWriteOrClaimCommit() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        try engine.store.exec("CREATE TRIGGER reject_runtime BEFORE INSERT ON runtime BEGIN SELECT RAISE(ABORT, 'test failure'); END")
        let result = engine.dispatch(.instagramEntryObserved, actuator: actuator)
        XCTAssertFalse(result.didCommit)
        XCTAssertNil(result.pendingOpId)
        XCTAssertEqual(result.state.label, "ARMED")
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    private func bannerEngine(milliseconds: Double) throws -> Engine {
        let engine = try readyEngine()
        _ = engine.dispatch(.settingsChanged(SettingsPatch(bannerVisibleMs: milliseconds,
                                                           targets: [Target(id: "app.test", label: "Test", notification: true)])),
                            actuator: actuator)
        engine.recordAutomationRun("T:app.test:NOTIFICATION")
        engine.reevaluateReadiness()
        return engine
    }

    /// Regression: a seven-second banner must not keep B busy and queue the next notification behind its restore.
    func testBannerReportReturnsImmediatelyAndKeepsTheBaseline() async throws {
        ScreenBrightness.set(0.6)
        let before = Double(screen.brightness)
        let engine = try bannerEngine(milliseconds: 7_000)
        let begin = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: before))
        let dim = LevelHandoff.level(for: begin.pendingOpId, engine: engine)
        XCTAssertEqual(dim, 0.15, accuracy: 0.001)
        ScreenBrightness.set(dim)

        let started = ContinuousClock.now
        let next = try await SettleBrightnessIntent.settle(engine: engine, level: dim)
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(500))
        XCTAssertEqual(next, LevelHandoff.none)
        XCTAssertEqual(engine.currentState().notificationWindows.count, 1)
        let baseline = engine.currentState().session?.baseline
        let second = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: dim))
        XCTAssertNil(second.pendingOpId, "An overlapping banner needs no second dim")
        XCTAssertEqual(second.state.notificationWindows.count, 2)
        XCTAssertEqual(second.state.session?.baseline, baseline)
        XCTAssertEqual(Double(screen.brightness), dim, accuracy: 0.01)
    }

    /// An old C run must return promptly, leave the newer banner intact, and restore only after its deadline.
    func testBannerEndWaitsForNewestDeadlineWithoutHoldingTheRun() async throws {
        defer { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [BannerEndTimer.identifier]) }
        ScreenBrightness.set(0.6)
        let before = Double(screen.brightness)
        let engine = try bannerEngine(milliseconds: 1_000)
        let begin = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: before))
        let dim = LevelHandoff.level(for: begin.pendingOpId, engine: engine)
        ScreenBrightness.set(dim)
        _ = try await SettleBrightnessIntent.settle(engine: engine, level: dim)
        try await Task.sleep(for: .milliseconds(600))
        _ = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: dim))
        try await Task.sleep(for: .milliseconds(450))

        let started = ContinuousClock.now
        let stale = try await HandleBannerEndIntent.run(currentBrightness: dim, engine: engine)
        XCTAssertNil(stale)
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(400))
        XCTAssertFalse(engine.currentState().notificationWindows.isEmpty)
        XCTAssertEqual(Double(screen.brightness), dim, accuracy: 0.01)

        try await Task.sleep(for: .milliseconds(600))
        let token = try await HandleBannerEndIntent.run(currentBrightness: dim, engine: engine)
        let restore = LevelHandoff.level(for: token, engine: engine)
        XCTAssertEqual(restore, before, accuracy: 0.02)
        ScreenBrightness.set(restore)
        let done = try await SettleBrightnessIntent.settle(engine: engine, level: restore)
        XCTAssertEqual(done, LevelHandoff.none)
        XCTAssertTrue(engine.currentState().notificationWindows.isEmpty)
    }

    func testBannerEndRespectsAUserBrightnessChange() async throws {
        ScreenBrightness.set(0.6)
        let engine = try bannerEngine(milliseconds: 1_000)
        let begin = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: 0.6))
        let dim = LevelHandoff.level(for: begin.pendingOpId, engine: engine)
        ScreenBrightness.set(dim)
        _ = try await SettleBrightnessIntent.settle(engine: engine, level: dim)
        ScreenBrightness.set(0.4)
        try await Task.sleep(for: .milliseconds(1_100))
        let token = try await HandleBannerEndIntent.run(currentBrightness: 0.4, engine: engine)
        XCTAssertNil(token)
        XCTAssertEqual(Double(screen.brightness), 0.4, accuracy: 0.01)
        XCTAssertTrue(engine.currentState().notificationWindows.isEmpty)
    }

    func testHybridCWaitFollowsNewBWithoutChangingTheLedger() async throws {
        ScreenBrightness.set(0.6)
        let before = Double(screen.brightness)
        let engine = try bannerEngine(milliseconds: 1_000)
        let first = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: before))
        let dim = LevelHandoff.level(for: first.pendingOpId, engine: engine)
        ScreenBrightness.set(dim)
        _ = try await SettleBrightnessIntent.settle(engine: engine, level: dim)
        let started = ContinuousClock.now
        async let ready = BannerEndTimer.waitForLatestDeadline(engine: engine)
        try await Task.sleep(for: .milliseconds(600))
        let second = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: dim))
        XCTAssertNil(second.pendingOpId)
        let done = try await ready
        XCTAssertTrue(done)
        XCTAssertGreaterThan(ContinuousClock.now - started, .milliseconds(1_500))
        XCTAssertEqual(engine.currentState().notificationWindows.count, 2, "Waiting itself must not consume a window or issue a restore")
        let token = try await HandleBannerEndIntent.run(currentBrightness: Double(screen.brightness), engine: engine)
        XCTAssertEqual(LevelHandoff.level(for: token, engine: engine), before, accuracy: 0.02)
    }

    func testHybridCGraceLetsADelayedBReplaceTheExpiredWindow() async throws {
        let engine = try bannerEngine(milliseconds: 1_000)
        let first = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: 0.6))
        let dim = LevelHandoff.level(for: first.pendingOpId, engine: engine)
        _ = try await SettleBrightnessIntent.settle(engine: engine, level: dim)
        let started = ContinuousClock.now
        let waiter = Task { try await BannerEndTimer.waitForLatestDeadline(engine: engine) }
        // Push reached the phone before expiry, but iOS invoked B after the first window's nominal deadline.
        try await Task.sleep(for: .milliseconds(1_300))
        let second = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: dim), shownAgoMs: 500)
        XCTAssertNil(second.pendingOpId, "Do not write a restore between the two windows")
        XCTAssertEqual(engine.currentState().session?.state, .dimmed)
        let ready = try await waiter.value
        XCTAssertTrue(ready)
        XCTAssertGreaterThan(ContinuousClock.now - started, .milliseconds(2_700))
        let restore = try await HandleBannerEndIntent.run(currentBrightness: dim, engine: engine)
        XCTAssertEqual(LevelHandoff.level(for: restore, engine: engine), 0.6, accuracy: 0.01)
    }

    func testHybridCFreshReadRespectsUserChangeDuringWait() async throws {
        ScreenBrightness.set(0.6)
        let engine = try bannerEngine(milliseconds: 1_000)
        let first = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: 0.6))
        let dim = LevelHandoff.level(for: first.pendingOpId, engine: engine)
        ScreenBrightness.set(dim)
        _ = try await SettleBrightnessIntent.settle(engine: engine, level: dim)
        async let ready = BannerEndTimer.waitForLatestDeadline(engine: engine)
        try await Task.sleep(for: .milliseconds(300))
        ScreenBrightness.set(0.4)
        let done = try await ready
        XCTAssertTrue(done)
        let token = try await HandleBannerEndIntent.run(currentBrightness: Double(screen.brightness), engine: engine)
        XCTAssertNil(token)
        XCTAssertEqual(Double(screen.brightness), 0.4, accuracy: 0.01)
    }

    func testHybridCWaitIsBoundedAndCancellationReleasesItsOwner() async throws {
        let engine = try bannerEngine(milliseconds: 7_000)
        _ = engine.beginNotificationWindow(targetId: "app.test", actuator: .shortcut(observed: 0.6))
        let started = ContinuousClock.now
        let capped = try await BannerEndTimer.waitForLatestDeadline(engine: engine, maxWaitMs: 50)
        XCTAssertFalse(capped)
        XCTAssertLessThan(ContinuousClock.now - started, .milliseconds(500))
        let waiter = Task { try await BannerEndTimer.waitForLatestDeadline(engine: engine) }
        try await Task.sleep(for: .milliseconds(20))
        waiter.cancel()
        do {
            _ = try await waiter.value
            XCTFail("Cancellation must not turn into permission to restore")
        } catch is CancellationError {}
        let again = try await BannerEndTimer.waitForLatestDeadline(engine: engine, maxWaitMs: 20)
        XCTAssertFalse(again)
        XCTAssertFalse(engine.currentState().notificationWindows.isEmpty)
    }

    func testWhitePointRestoreRequiresItsOwnRun() throws {
        let engine = try bannerEngine(milliseconds: 7_000)
        engine.recordAutomationRun(Setup.bannerEnd)
        engine.recordAutomationRun(BannerEndTimer.hybridRunKey)
        let model = AppModel(engine: engine)
        XCTAssertEqual(model.globalSlots().first(where: { $0.id == "wp.wake" })?.done, false)
        engine.recordAutomationRun(WhitePointAutomation.wake)
        model.refresh()
        XCTAssertEqual(model.globalSlots().first(where: { $0.id == "wp.wake" })?.done, true)
    }

    func testNotificationDateDoesNotRestartAStaleBanner() {
        let now = Date(timeIntervalSince1970: 1_000)
        XCTAssertEqual(notificationAgeMs(nil, now: now), 0)
        XCTAssertEqual(notificationAgeMs(now.addingTimeInterval(-1.25), now: now), 1_250)
        XCTAssertEqual(notificationAgeMs(now.addingTimeInterval(1), now: now), 0)
        XCTAssertEqual(notificationAgeMs(Date(timeIntervalSince1970: -.infinity), now: now), 86_400_000)
        XCTAssertEqual(notificationAgeMs(now.addingTimeInterval(-100_000), now: now), 86_400_000)
    }

    func testLevelGraphIgnoresUnknownWrites() async throws {
        let engine = try readyEngine()
        let stray = try await SettleBrightnessIntent.settle(engine: engine, level: 0.33)
        XCTAssertEqual(stray, LevelHandoff.none)
        let invalid = try await SettleBrightnessIntent.settle(engine: engine, level: .nan)
        XCTAssertEqual(invalid, LevelHandoff.none)
    }

    func testReentrantExitDuringRealScreenWriteDoesNotDeadlock() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        engine.dispatch(.reelCandidateObserved, actuator: actuator)
        var exited = false
        let reentrant = Actuator(read: { Double(self.screen.brightness) }, write: { value in
            ScreenBrightness.set(value)
            _ = engine.currentState()
            if !exited {
                exited = true
                engine.dispatch(.instagramExitObserved, actuator: .shortcut(observed: Double(self.screen.brightness)))
            }
        })
        XCTAssertEqual(engine.dispatch(.instagramEntryObserved, actuator: reentrant).state.label, "IDLE")
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testAppModelBrightnessTestConfirmsDimAndRestore() async throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        let model = AppModel(engine: engine)
        await model.runBrightnessTest()
        XCTAssertFalse(model.testRunning)
        XCTAssertNil(model.lastError)
        XCTAssertNil(try engine.store.testSnapshot())
        XCTAssertNotNil(try engine.store.automationRuns()[Setup.brightnessTest.rawValue])
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testLowBrightnessManualTestDoesNotClaimWriteCapability() async throws {
        ScreenBrightness.set(0.1)
        let engine = try readyEngine()
        let model = AppModel(engine: engine)
        await model.runBrightnessTest()
        XCTAssertNil(try engine.store.automationRuns()[Setup.brightnessTest.rawValue])
        XCTAssertNotNil(model.lastError)
        XCTAssertNil(try engine.store.testSnapshot())
        XCTAssertEqual(Double(screen.brightness), 0.1, accuracy: 0.01)
    }

    func testCancelledAppModelTestRestoresButDoesNotPassSetup() async throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        let model = AppModel(engine: engine)
        let task = Task { await model.runBrightnessTest() }
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertTrue(model.testRunning)
        task.cancel()
        await task.value
        XCTAssertFalse(model.testRunning)
        XCTAssertNil(try engine.store.automationRuns()[Setup.brightnessTest.rawValue])
        XCTAssertNil(try engine.store.testSnapshot())
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testPendingTestResetKeepsTheUsersBrightness() throws {
        ScreenBrightness.set(0.6)
        let engine = try readyEngine()
        XCTAssertTrue(try engine.beginBrightnessTest(observed: 0.6))
        ScreenBrightness.set(0.4)
        let model = AppModel(engine: engine)
        model.refresh()
        model.resetData()
        XCTAssertFalse(model.testRecoveryPending)
        XCTAssertNil(model.lastError)
        XCTAssertEqual(Double(screen.brightness), 0.4, accuracy: 0.01)
    }

    func testLegacyTestSnapshotNeedsExplicitApproval() throws {
        ScreenBrightness.set(0.15)
        let first = try readyEngine()
        try first.store.exec("DROP TABLE test_snapshot; CREATE TABLE test_snapshot (id INTEGER PRIMARY KEY, level INTEGER NOT NULL); INSERT INTO test_snapshot VALUES (1, 6000)")
        let migrated = try Engine(storeURL: storeURL, installationId: "device-test")
        XCTAssertNil(try migrated.store.brightnessTestSnapshot()?.epoch)
        XCTAssertFalse(try migrated.restoreBrightnessTest(actuator: actuator))
        XCTAssertEqual(Double(screen.brightness), 0.15, accuracy: 0.01)
        XCTAssertTrue(try migrated.restoreBrightnessTest(actuator: actuator, manuallyApproved: true))
        XCTAssertEqual(Double(screen.brightness), 0.6, accuracy: 0.01)
    }

    func testBrightnessUnitsAreExplicitAndRejectInvalidValues() {
        XCTAssertEqual(normalizedBrightness(1, unit: .fraction), 1)
        XCTAssertEqual(normalizedBrightness(1, unit: .percent), 0.01)
        XCTAssertEqual(normalizedBrightness(15, unit: .percent), 0.15)
        XCTAssertEqual(normalizedBrightness(100, unit: .percent), 1)
        for value in [Double.nan, .infinity, -.infinity, -1, 1.01, 60] {
            XCTAssertTrue(normalizedBrightness(value, unit: .fraction).isNaN)
        }
        XCTAssertTrue(normalizedBrightness(100.01, unit: .percent).isNaN)
    }

    func testKeychainIdentityIsStableAndDeviceOnly() throws {
        let service = "app.reeldim.device-test.\(UUID().uuidString)"
        let key: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service]
        defer { SecItemDelete(key as CFDictionary) }
        let id = try DeviceIdentity.installationId(service: service)
        for _ in 0..<20 { XCTAssertEqual(try DeviceIdentity.installationId(service: service), id) }
        var query = key
        query[kSecReturnAttributes as String] = true
        var item: CFTypeRef?
        XCTAssertEqual(SecItemCopyMatching(query as CFDictionary, &item), errSecSuccess)
        let attributes = try XCTUnwrap(item as? [String: Any])
        XCTAssertEqual(attributes[kSecAttrAccessible as String] as? String, kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly as String)
    }

    /// The runtime database must be excluded from backup (not a keychain identity test).
    func testStoreFileIsExcludedFromBackup() throws {
        let engine = try Engine(storeURL: storeURL, installationId: "device-test")
        try withExtendedLifetime(engine) {
            for suffix in ["", "-wal", "-shm"] {
                let file = URL(fileURLWithPath: storeURL.path + suffix)
                XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
                XCTAssertEqual(try file.resourceValues(forKeys: [.isExcludedFromBackupKey]).isExcludedFromBackup, true, suffix)
            }
        }
    }
}
