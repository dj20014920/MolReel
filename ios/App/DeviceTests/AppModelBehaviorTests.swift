import XCTest
import ReelDimCore
import ReelDimEngine
@testable import ReelDim

/// These checks use a fake actuator: they never change the user's screen brightness.
@MainActor
final class AppModelBehaviorTests: XCTestCase {
    private var url: URL!
    private var engine: Engine!
    private var level = 0.6
    private var writes: [Double] = []

    override func setUp() async throws {
        url = FileManager.default.temporaryDirectory.appendingPathComponent("app-model-\(UUID().uuidString).sqlite")
        engine = try Engine(storeURL: url, installationId: "app-model-test")
        for step in Setup.allCases { engine.recordAutomationRun(step.rawValue) }
        level = 0.6
        writes = []
    }

    override func tearDown() async throws {
        engine = nil
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(atPath: url.path + suffix)
        }
    }

    private func model() -> AppModel {
        AppModel(engine: engine, actuator: Actuator(
            read: { [unowned self] in level },
            write: { [unowned self] in writes.append($0); level = $0 }))
    }

    func testOrdinaryLaunchAndRepeatedActivationNeverWrite() {
        let model = model()
        for _ in 0..<20 { model.becameActive(); model.refresh() }
        XCTAssertTrue(writes.isEmpty)
        XCTAssertFalse(model.testRunning)
        XCTAssertFalse(model.isBusy)
        XCTAssertNil(model.testMessage)
    }

    func testAlreadyRestoredPreviewDoesNotWriteOnLaunch() throws {
        XCTAssertTrue(try engine.beginBrightnessTest(observed: level))
        let model = model()
        model.becameActive()
        model.becameActive()
        XCTAssertTrue(writes.isEmpty)
        XCTAssertNil(try engine.store.testSnapshot())
        XCTAssertFalse(model.testRunning)
    }

    func testInterruptedPreviewRestoresOnlyOnceOnLaunch() throws {
        XCTAssertTrue(try engine.beginBrightnessTest(observed: level))
        level = 0.15
        let model = model()
        model.becameActive()
        model.becameActive()
        XCTAssertEqual(writes, [0.6])
        XCTAssertFalse(model.testRunning)
        XCTAssertNil(try engine.store.testSnapshot())
    }

    func testPreviewIsOneCycleDespiteDoubleTapAndActivation() async throws {
        let model = model()
        let first = Task { await model.runBrightnessTest() }
        try await Task.sleep(for: .milliseconds(50))
        XCTAssertTrue(model.testRunning)
        model.becameActive()
        await model.runBrightnessTest()
        model.setTarget(percent: 70)
        model.setEnabled(false)
        XCTAssertEqual(writes, [0.15])
        await first.value
        model.becameActive()
        XCTAssertEqual(writes, [0.15, 0.6])
        XCTAssertEqual(model.state.settings.targetBrightness, 0.15)
        XCTAssertTrue(model.state.settings.enabled)
        XCTAssertNotNil(model.testMessage)
        XCTAssertNil(model.lastError)
        XCTAssertFalse(model.isBusy)
    }

    func testTargetControlsShareStoredValueWithoutChangingScreen() throws {
        let model = model()
        let revision = model.state.settings.revision
        for invalidOrUnchanged in [0, 101, -1, 15] { model.setTarget(percent: invalidOrUnchanged) }
        XCTAssertEqual(model.state.settings.revision, revision)
        for percent in [1, 100, 48, 47, 48] {
            model.setTarget(percent: percent)
            XCTAssertEqual(model.state.settings.targetBrightness, Double(percent) / 100)
        }
        let savedRevision = model.state.settings.revision
        model.setTarget(percent: 48)
        XCTAssertEqual(model.state.settings.revision, savedRevision)
        let reopened = try Engine(storeURL: url, installationId: "app-model-test")
        XCTAssertEqual(reopened.currentState().settings.targetBrightness, 0.48)
        XCTAssertTrue(writes.isEmpty)
    }

    func testEngineProviderRetriesInitializationFailureWithoutLosingJournal() throws {
        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let pending = engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: 0.6))
        XCTAssertTrue(pending.didCommit)
        let savedState = try XCTUnwrap(engine.store.loadState())
        XCTAssertFalse(savedState.journal.isEmpty)

        var attempts = 0
        let provider = LazyEngineProvider {
            attempts += 1
            if attempts == 1 { throw EngineInitializationError.keychainUnlockRequired }
            return try Engine(storeURL: self.url, installationId: "app-model-test")
        }

        XCTAssertThrowsError(try provider.get())
        XCTAssertEqual(attempts, 1)
        let reopened = try provider.get()
        XCTAssertEqual(try reopened.store.loadState(), savedState)
        XCTAssertFalse(try XCTUnwrap(reopened.store.loadState()).journal.isEmpty)
        let cached = try provider.get()
        XCTAssertTrue(cached === reopened)
        XCTAssertEqual(attempts, 2)
    }

    func testAppModelInitializationFailureBlocksActionsUntilRetrySucceeds() async throws {
        var shouldFail = true
        let model = AppModel(actuator: Actuator(
            read: { [unowned self] in level },
            write: { [unowned self] in writes.append($0); level = $0 })) {
                if shouldFail { throw EngineInitializationError.keychainUnlockRequired }
                return self.engine!
            }
        let before = try engine.store.loadState()

        XCTAssertFalse(model.canUseEngine)
        XCTAssertNotNil(model.persistenceError)
        model.setEnabled(false)
        model.setTarget(percent: 45)
        await model.runBrightnessTest()
        XCTAssertTrue(writes.isEmpty)
        XCTAssertEqual(try engine.store.loadState(), before)

        shouldFail = false
        model.retryEngine()
        XCTAssertTrue(model.canUseEngine)
        XCTAssertNil(model.persistenceError)
        XCTAssertEqual(model.state, try XCTUnwrap(before))
        XCTAssertTrue(writes.isEmpty)
    }

    func testUnopenableSQLiteStoreBlocksActionsAndPreservesExistingFiles() async throws {
        let unopenableURL = FileManager.default.temporaryDirectory.appendingPathComponent("app-model-unopenable-\(UUID().uuidString).sqlite")
        try FileManager.default.createDirectory(at: unopenableURL, withIntermediateDirectories: false)
        let markerURL = unopenableURL.appendingPathComponent("existing-journal-marker")
        let originalBytes = Data("existing recovery journal".utf8)
        try originalBytes.write(to: markerURL)
        defer { try? FileManager.default.removeItem(at: unopenableURL) }

        let model = AppModel(actuator: Actuator(
            read: { [unowned self] in level },
            write: { [unowned self] in writes.append($0); level = $0 })) {
                try Engine(storeURL: unopenableURL, installationId: "app-model-test")
            }

        XCTAssertFalse(model.canUseEngine)
        XCTAssertNotNil(model.persistenceError)
        model.setEnabled(false)
        model.setTarget(percent: 45)
        await model.runBrightnessTest()
        XCTAssertTrue(writes.isEmpty)
        XCTAssertEqual(try Data(contentsOf: markerURL), originalBytes)

        model.retryEngine()
        XCTAssertFalse(model.canUseEngine)
        XCTAssertEqual(try Data(contentsOf: markerURL), originalBytes)
    }

    func testInvalidOrUnavailableScreenReadIsNotDisplayedAsBrightness() {
        var observed: Double? = 0.6
        let model = AppModel(engine: engine, actuator: Actuator(read: { observed }, write: nil))
        XCTAssertEqual(model.screenBrightness, 0.6)
        for invalid: Double? in [nil, .nan, .infinity, -.infinity, -0.01, 1.01] {
            observed = invalid
            model.refresh()
            XCTAssertNil(model.screenBrightness, "Unavailable or invalid readings must not appear as current brightness")
        }
        observed = 0.4
        model.refresh()
        XCTAssertEqual(model.screenBrightness, 0.4)
    }

    func testOpeningAppRestoresAnUnconfirmedDimWithoutAsking() throws {
        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: level)).pendingOpId)
        _ = try XCTUnwrap(engine.validate(opId: token))
        level = 0.15
        engine.acknowledge(opId: token, observed: .nan)
        XCTAssertEqual(engine.currentState().session?.state, .recoveryRequired)
        let model = model()
        model.becameActive()
        XCTAssertNil(model.lastError)
        XCTAssertNil(model.state.session)
        XCTAssertEqual(level, 0.6)
    }

    /// A restore that does not take is neither an error nor final: the next open tries again.
    func testARestoreThatDoesNotTakeIsRetriedOnTheNextOpen() throws {
        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: level)).pendingOpId)
        _ = try XCTUnwrap(engine.validate(opId: token))
        level = 0.15
        engine.acknowledge(opId: token, observed: .nan)
        let stuck = AppModel(engine: engine, actuator: Actuator(
            read: { [unowned self] in level }, write: { [unowned self] value in writes.append(value) }))
        stuck.becameActive()
        XCTAssertEqual(level, 0.15)
        XCTAssertNotNil(stuck.state.session, "Kept, so the next open can put the brightness back")
        let model = model()
        model.becameActive()
        XCTAssertNil(model.state.session)
        XCTAssertEqual(level, 0.6)
    }

    func testInterruptedPreviewKeepsTheUsersBrightnessWithoutAsking() throws {
        XCTAssertTrue(try engine.beginBrightnessTest(observed: level))
        level = 0.4
        let model = model()
        model.becameActive()
        XCTAssertFalse(model.testRecoveryPending)
        XCTAssertNil(model.lastError)
        XCTAssertEqual(level, 0.4)
        XCTAssertTrue(writes.isEmpty)
    }

    func testResetClearsSelectedApps() throws {
        let model = model()
        model.resetData()
        XCTAssertTrue(model.state.settings.targets.isEmpty)
        XCTAssertTrue(model.runs.isEmpty)
    }

    func testResetPreservesUnrestoredSessionAndExplainsNextStep() throws {
        engine.dispatch(.settingsChanged(SettingsPatch(targetBrightness: 0.2)), actuator: .shortcut(observed: nil))
        engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil))
        let token = try XCTUnwrap(engine.dispatch(.instagramEntryObserved, actuator: .shortcut(observed: level)).pendingOpId)
        _ = try XCTUnwrap(engine.validate(opId: token))
        level = 0.2
        engine.acknowledge(opId: token, observed: level)
        let model = AppModel(engine: engine, actuator: Actuator(read: { [unowned self] in level }, write: { _ in }))
        model.resetData()
        XCTAssertEqual(model.state.session?.state, .recoveryRequired)
        XCTAssertEqual(model.recoveryPercent, 60)
        XCTAssertEqual(model.state.settings.targetBrightness, 0.2)
        XCTAssertNotNil(model.lastError)
        XCTAssertEqual(level, 0.2)
    }

    func testAutomationEnvironmentRecordsStableBuildContextWithoutInstallationIdentity() throws {
        let signature = try AutomationEnvironment.current()
        XCTAssertEqual(signature, try AutomationEnvironment.current())
        let os = ProcessInfo.processInfo.operatingSystemVersion
        XCTAssertTrue(signature.hasPrefix("ios=\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)("))
        XCTAssertTrue(signature.contains("|app="))
        XCTAssertTrue(signature.contains("|adapter=2|shortcuts=1"))
        XCTAssertFalse(signature.contains(engine.installationId))
        XCTAssertTrue(model().exportText.contains("currentEnvironment=\(signature)"))
    }

    func testReadinessStatusesAreDistinctFromEnabledIntent() {
        var state = engine.currentState()
        let readyTitle = StatusText.title(state)
        state.readiness = .degraded
        XCTAssertNotEqual(StatusText.title(state), readyTitle)
        let degradedTitle = StatusText.title(state)
        state.readiness = .unsupported
        XCTAssertNotEqual(StatusText.title(state), degradedTitle)
        state.readiness = .needsSetup
        XCTAssertNotEqual(StatusText.title(state), degradedTitle)
    }

    func testCancelledBeforeStartingDoesNotFlash() async {
        let model = model()
        let task = Task { await model.runBrightnessTest() }
        task.cancel()
        await task.value
        XCTAssertTrue(writes.isEmpty)
    }

    func testAlreadyLowPreviewDoesNotWrite() async throws {
        level = 0.1
        let model = model()
        await model.runBrightnessTest()
        XCTAssertTrue(writes.isEmpty)
        XCTAssertNotNil(model.lastError)
        XCTAssertNil(try engine.store.testSnapshot())
        XCTAssertNil(try engine.store.automationRuns()[Setup.brightnessTest.rawValue])
    }

    func testUserChangeDuringPreviewIsNotOverwritten() async throws {
        let model = model()
        let task = Task { await model.runBrightnessTest() }
        try await Task.sleep(for: .milliseconds(50))
        level = 0.4
        task.cancel()
        await task.value
        model.becameActive()
        XCTAssertEqual(writes, [0.15])
        XCTAssertEqual(level, 0.4)
        XCTAssertFalse(model.testRecoveryPending, "The user's own brightness is kept without asking")
        XCTAssertNil(try engine.store.testSnapshot())
    }

    func testCatalogSupportsKoreanEnglishAndCommonSearchNames() throws {
        let threads = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.barcelona" })
        XCTAssertEqual(threads.displayName(language: "ko"), "스레드")
        XCTAssertEqual(threads.displayName(language: "en"), "Threads")
        for query in ["스레드", "쓰레드", "THREADS", "  Threads  "] {
            XCTAssertTrue(threads.matches(query), query)
        }
        XCTAssertFalse(threads.matches("카카오톡"))
        XCTAssertEqual(TargetCatalog.categories, ["social", "messaging", "dating"])
        let social = TargetCatalog.shared.filter { $0.category == "social" }.sorted(by: TargetCatalog.precedes)
        let messaging = TargetCatalog.shared.filter { $0.category == "messaging" }.sorted(by: TargetCatalog.precedes)
        XCTAssertEqual(Array(social.prefix(5)).map(\.bundleId), [
            "com.burbn.instagram", "com.burbn.barcelona", "com.zhiliaoapp.musically",
            "com.atebits.Tweetie2", "com.facebook.Facebook",
        ])
        XCTAssertEqual(messaging.first?.bundleId, "com.iwilab.KakaoTalk")
        let instagram = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.instagram" })
        XCTAssertEqual(instagram.displayName(language: "ko"), "인스타그램")
        XCTAssertEqual(TargetCatalog.targetId(for: instagram), instagramTargetId)
        XCTAssertEqual(TargetCatalog.displayName(id: "custom.app", fallback: "내 앱"), "내 앱")
    }

    func testNewInstagramUsesTheChosenModeInsteadOfTheLegacyPreset() throws {
        let model = model()
        XCTAssertTrue(model.setTargets([]))
        let app = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.instagram" })
        let revision = model.state.settings.revision
        XCTAssertTrue(model.addCatalogTargets([app], triggers: TargetTriggers(entry: true)))
        let target = try XCTUnwrap(model.state.settings.targets.first)
        XCTAssertEqual(target.id, instagramTargetId)
        XCTAssertTrue(target.entry)
        XCTAssertFalse(target.notification)
        XCTAssertFalse(target.verifiedWording)
        XCTAssertEqual(model.state.settings.revision, revision + 1)
        XCTAssertEqual(try engine.store.loadState()?.settings.targets, [target])
        XCTAssertTrue(writes.isEmpty)
    }

    /// A row shows "connected" only after its own shortcut reached MolReel, and asks again when that shortcut is made again.
    func testLauncherConnectionIsRememberedAndForgottenWhenMadeAgain() throws {
        let model = model()
        XCTAssertTrue(model.setTargets([]))
        let threads = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.barcelona" })
        let id = TargetCatalog.targetId(for: threads)
        XCTAssertTrue(model.addLauncherTarget(threads, name: "스레드 🌙"))
        let target = try XCTUnwrap(model.state.settings.targets.first { $0.id == id })
        XCTAssertFalse(model.launcherConnected(target))

        try engine.store.recordAutomationRun(LauncherConnection.key(id), ok: true, wallMs: 1)
        model.refresh()
        XCTAssertTrue(model.launcherConnected(target))

        XCTAssertTrue(model.addLauncherTarget(threads, name: "스레드 🌙"))
        XCTAssertFalse(model.launcherConnected(target))

        try engine.store.recordAutomationRun(LauncherConnection.key(id), ok: true, wallMs: 1)
        model.refresh()
        model.removeTarget(id: id)
        XCTAssertNil(try engine.store.automationRuns()[LauncherConnection.key(id)])
    }

    /// Setups from before per-app shortcuts keep working, so their rows must not ask for a new icon.
    func testGlobalAutomationEvidenceCountsAsConnected() throws {
        let model = model()
        XCTAssertTrue(model.setTargets([]))
        let threads = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.barcelona" })
        XCTAssertTrue(model.addLauncherTarget(threads, name: "스레드"))
        let target = try XCTUnwrap(model.state.settings.targets.first)
        XCTAssertFalse(model.launcherConnected(target))
        engine.recordAutomationRun(Setup.globalEntry)
        model.refresh()
        XCTAssertTrue(model.launcherConnected(target))
    }

    /// One app's proof is dropped by exact id: an id that is the start of another id must not take it along.
    func testForgettingOneLauncherConnectionKeepsAnAppWhoseIdStartsWithIt() throws {
        let model = model()
        let short = "com.dearu.bubble.stars", long = "com.dearu.bubble.starship"
        for id in [short, long] { try engine.store.recordAutomationRun(LauncherConnection.key(id), ok: true, wallMs: 1) }
        model.forgetLauncherConnection(targetId: short)
        let keys = Set(try engine.store.automationRuns().keys)
        XCTAssertFalse(keys.contains(LauncherConnection.key(short)))
        XCTAssertTrue(keys.contains(LauncherConnection.key(long)))
        try engine.forgetAutomationRuns(targetId: short)
        XCTAssertTrue(try engine.store.automationRuns().keys.contains(LauncherConnection.key(long)))
    }

    /// Removed, shortcuts deleted, added again: the add rows must come back instead of looking connected.
    func testAppAddedAgainAsksForItsShortcutsAgain() throws {
        let model = model()
        XCTAssertTrue(model.setTargets([]))
        let threads = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.barcelona" })
        let instagram = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.instagram" })
        for name in ["T:com.burbn.barcelona:ENTRY", "C:com.burbn.barcelona:EXIT", "B", "C", "T:other.app:ENTRY"] {
            engine.recordAutomationRun(name)
        }
        XCTAssertTrue(model.addCatalogTargets([threads, instagram], triggers: TargetTriggers(entry: true)))
        XCTAssertEqual(Set(try engine.store.automationRuns().keys).subtracting(["TEST"]), ["T:other.app:ENTRY"])
    }

    /// Reels and banner dimming are gone: rows without their own shortcut leave, the others keep only "when opened".
    func testOpeningAppRetiresReelsAndNotificationDimming() throws {
        let model = model()
        let other = Target(id: "custom.other", label: "다른 앱", entry: true)
        XCTAssertTrue(model.setTargets([
            Target(id: instagramTargetId, label: "Instagram", entry: true, notification: true, verifiedWording: true),
            Target(id: "custom.banner", label: "알림만", notification: true),
            other]))
        model.becameActive()
        XCTAssertEqual(model.state.target(instagramTargetId), Target(id: instagramTargetId, label: "Instagram", entry: true))
        XCTAssertNil(model.state.target("custom.banner"))
        XCTAssertEqual(model.state.target(other.id), other)
        XCTAssertEqual(try engine.store.loadState()?.settings.targets, model.state.settings.targets)
        XCTAssertTrue(writes.isEmpty)
    }

    /// A switched-off app keeps its row (and its shortcut) through opening MolReel, and switches back on.
    func testASwitchedOffAppStaysAndSwitchesBackOn() throws {
        let model = model()
        let off = Target(id: "custom.off", label: "꺼둔 앱")
        let on = Target(id: "custom.on", label: "켠 앱", entry: true)
        XCTAssertTrue(model.setTargets([off, on]))
        model.becameActive()
        XCTAssertEqual(model.state.target(off.id), off)
        model.setTargetOn(id: off.id, on: true)
        XCTAssertEqual(model.state.target(off.id)?.entry, true)
        model.setTargetOn(id: off.id, on: false)
        XCTAssertEqual(model.state.target(off.id), off)
        XCTAssertEqual(model.state.target(on.id), on)
        XCTAssertEqual(try engine.store.loadState()?.settings.targets, model.state.settings.targets)
    }

    func testAnEmptyOrOverLimitAppSelectionDoesNotCommit() throws {
        let model = model()
        let before = model.state.settings
        XCTAssertFalse(model.addCatalogTargets([], triggers: TargetTriggers(entry: true)))
        XCTAssertEqual(model.state.settings, before)
        let full = (0..<SettingsValidation.maxTargets).map { Target(id: "custom.\($0)", label: "앱 \($0)", entry: true) }
        XCTAssertTrue(model.setTargets(full))
        let revision = model.state.settings.revision
        let app = try XCTUnwrap(TargetCatalog.shared.first { $0.bundleId == "com.burbn.barcelona" })
        XCTAssertFalse(model.addCatalogTargets([app], triggers: TargetTriggers(entry: true)))
        XCTAssertEqual(model.state.settings.revision, revision)
        XCTAssertEqual(Set(model.state.settings.targets.map(\.id)), Set(full.map(\.id)))
        XCTAssertNotNil(model.lastError)
        XCTAssertTrue(writes.isEmpty)
    }

    func testCatalogConnectionChecksUseReadableNamesAndRoundTripEveryApp() throws {
        for app in TargetCatalog.shared {
            let id = TargetCatalog.targetId(for: app)
            for event in ["entry", "exit", "notification"] {
                let token = TargetAutomationConnection.token(id, event)
                XCTAssertFalse(token.contains("com.instagram.android"))
                let decoded = try XCTUnwrap(TargetAutomationConnection.decode(token), token)
                XCTAssertEqual(decoded.id, id)
                XCTAssertEqual(decoded.event, event)
            }
        }
    }

    func testAnOperationOrMalformedTextCannotBeMarkedAsAConnectionCheck() {
        for value in ["", "o1", "w2", "random token",
                      "인스타그램 · unknown · MolReel", "unknown app · When opened · MolReel"] {
            XCTAssertNil(TargetAutomationConnection.decode(value), value)
        }
    }

}
