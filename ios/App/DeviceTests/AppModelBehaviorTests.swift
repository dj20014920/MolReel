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
        XCTAssertTrue(model.testRecoveryPending)
        XCTAssertEqual(try engine.store.testSnapshot(), 6000)
    }
}
