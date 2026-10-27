import XCTest

@MainActor
final class ReelDimUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")

    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            continueAfterFailure = false
            app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
            app.launchEnvironment["REELDIM_UI_TEST_STORE"] = UUID().uuidString
        }
    }

    override func tearDown() async throws {
        await MainActor.run { app.terminate() }
        try await super.tearDown()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func tap(_ id: String) {
        let button = app.buttons[id]
        for _ in 0..<6 where !button.isHittable { app.swipeUp() }
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    /// A fresh store opens the app picker before the Instagram checklist. Dismiss it for tests
    /// that only need the setup rows behind it.
    private func dismissFirstRunAppPickerIfNeeded() {
        guard app.textFields["catalog.search"].waitForExistence(timeout: 3) else { return }
        app.buttons["catalog.cancel"].tap()
        XCTAssertFalse(app.textFields["catalog.search"].exists)
    }

    private func openSetup() {
        tap("home.setup")
        dismissFirstRunAppPickerIfNeeded()
        XCTAssertTrue(app.navigationBars["연결"].waitForExistence(timeout: 5))
    }

    /// Opening Setup never changes brightness; the explicit Setup button is the only entry point.
    func testBrightnessPreviewStartsOnlyFromTheSetupButton() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["preview.request"].exists)
        capture("home-simple-light")
        openSetup()
        XCTAssertTrue(app.buttons["setup.install.B"].waitForExistence(timeout: 5))
        capture("setup-next-action")
        capture("preview-explanation")
        let preview = app.buttons["preview.request"]
        for _ in 0..<6 where !preview.isHittable { app.swipeUp() }
        XCTAssertTrue(preview.isHittable)
        XCTAssertTrue(preview.isEnabled)
        XCTAssertTrue(app.staticTexts["3초 동안 어두워졌다 돌아와요."].exists)
    }

    // Appearance-changing device checks are intentionally excluded from this suite.
    // Ask the user before running a large-text or forced-dark preview on their phone.

    /// READY here is an isolated layout fixture, not evidence of installed automations.
    func testConfiguredHomeAndSettingsLayout() {
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["고른 앱을 기다리고 있어요"].exists)
        XCTAssertTrue(app.switches.firstMatch.exists)
        XCTAssertFalse(app.buttons["home.setup"].exists)
        XCTAssertFalse(app.buttons["preview.request"].exists)
        capture("home-configured-light")
        tap("home.settings")
        XCTAssertTrue(app.sliders["settings.brightness.slider"].exists)
        XCTAssertTrue(app.steppers["settings.brightness.stepper"].exists)
        capture("settings-light")
    }

    func testFreshSetupAndBrightnessButtonOnDevice() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        tap("home.setup")
        dismissFirstRunAppPickerIfNeeded()
        for id in ["setup.install.B", "setup.install.A"] {
            let install = app.buttons[id]
            for _ in 0..<6 where !install.isHittable { app.swipeUp() }
            XCTAssertTrue(install.isHittable, id)
        }
        capture("setup-install-buttons")
        startBrightnessTest()
        XCTAssertTrue(app.staticTexts["확인했어요. 원래 밝기로 돌아왔어요."].waitForExistence(timeout: 12))
        capture("brightness-preview-complete")
    }

    func testChooseAppThenModeKeepsSelectionAndCancelDoesNotSave() {
        app.launch()
        tap("home.targets")
        tap("targets.add")
        XCTAssertTrue(app.buttons["catalog.com.iwilab.KakaoTalk"].isHittable)
        let search = app.textFields["catalog.search"]
        search.tap()
        search.typeText("쓰레드")
        XCTAssertFalse(app.buttons["catalog.com.iwilab.KakaoTalk"].exists)
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        XCTAssertTrue(app.staticTexts["스레드"].exists)
        XCTAssertTrue(app.buttons["target.mode.notification"].exists)
        XCTAssertTrue(app.buttons["target.mode.entry"].exists)
        XCTAssertTrue(app.staticTexts["다음 화면에서 필요한 단축어를 하나씩 추가해요."].exists)
        app.buttons["취소"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["targets.mode.com.burbn.barcelona"].exists)
        tap("targets.add")
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        tap("target.mode.notification")
        tap("target.mode.apply")
        XCTAssertTrue(app.buttons["setup.install.com.burbn.barcelona.Notification"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setup.install.com.burbn.barcelona.Entry"].exists)
        capture("app-then-notification-connection")
    }

    func testEntryModeShowsOpenAndLeaveShortcutsBehindTheHelper() {
        app.launch()
        tap("home.targets")
        tap("targets.add")
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        tap("target.mode.entry")
        tap("target.mode.apply")
        let helper = app.buttons["setup.install.common"]
        XCTAssertTrue(helper.waitForExistence(timeout: 5))
        let entry = app.buttons["setup.install.com.burbn.barcelona.Entry"]
        let exit = app.buttons["setup.install.com.burbn.barcelona.Exit"]
        XCTAssertTrue(entry.exists)
        XCTAssertTrue(exit.exists)
        XCTAssertFalse(entry.isEnabled)
        XCTAssertFalse(exit.isEnabled)
        XCTAssertTrue(app.staticTexts["‘MolReel 단축어’를 먼저 추가하고 ▶로 한 번 실행해야 열려요."].exists)
        capture("app-then-entry-connection")
    }

    func testRecoveryExposesSavedValueAndKeepCurrentChoice() {
        app.launchEnvironment["REELDIM_UI_TEST_RECOVERY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        if app.alerts.firstMatch.waitForExistence(timeout: 2) { app.alerts.buttons["닫기"].tap() }
        XCTAssertTrue(app.buttons["recovery.restore"].exists)
        XCTAssertTrue(app.buttons["recovery.keep"].exists)
        capture("recovery-choice")
        tap("recovery.keep")
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
    }

    private var ruler: XCUIElement {
        app.descendants(matching: .any).matching(identifier: "home.brightness").firstMatch
    }

    private func startBrightnessTest() {
        tap("preview.request")
    }

    func testBrightnessTestSurvivesHomeAndForeground() async throws {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let original = ruler.label
        openSetup()
        startBrightnessTest()
        XCUIDevice.shared.press(.home)
        try await Task.sleep(for: .seconds(4))
        app.activate()
        XCTAssertTrue(app.navigationBars["연결"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(ruler.label, original)
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
    }

    func testKilledManualTestRestoresOnActualProcessRelaunch() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let original = ruler.label
        openSetup()
        startBrightnessTest()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertEqual(ruler.label, original)
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
        XCTAssertTrue(app.buttons["home.setup"].exists)
    }
}
