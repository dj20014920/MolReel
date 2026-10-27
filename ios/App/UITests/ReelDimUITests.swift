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

    private func openPreview() {
        tap("home.settings")
        tap("settings.preview")
        XCTAssertTrue(app.navigationBars["밝기 미리 해보기"].waitForExistence(timeout: 5))
    }

    /// No confirmation of the brightness action: safe to run without flashing the display.
    func testPreviewRequiresConfirmationAndCancelDoesNotStart() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["preview.request"].exists)
        capture("home-simple-light")
        tap("home.setup")
        XCTAssertTrue(app.buttons["setup.install.C"].waitForExistence(timeout: 5))
        capture("setup-next-action")
        app.navigationBars.buttons.firstMatch.tap()
        openPreview()
        capture("preview-explanation")
        tap("preview.request")
        XCTAssertTrue(app.alerts["화면을 잠깐 어둡게 할까요?"].waitForExistence(timeout: 3))
        capture("preview-consent")
        app.alerts.buttons["취소"].tap()
        XCTAssertFalse(app.otherElements["preview.running"].exists)
        XCTAssertFalse(app.staticTexts["확인했어요. 원래 밝기로 돌아왔어요."].exists)
        XCTAssertTrue(app.buttons["preview.request"].isEnabled)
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
        XCTAssertTrue(app.buttons["settings.preview"].exists)
        XCTAssertTrue(app.sliders["settings.brightness.slider"].exists)
        XCTAssertTrue(app.steppers["settings.brightness.stepper"].exists)
        capture("settings-light")
    }

    func testFreshSetupAndBrightnessButtonOnDevice() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        tap("home.setup")
        for kind in ["C", "B", "A"] {
            if kind != "C" { tap("setup.expand.\(kind)") }
            let install = app.buttons["setup.install.\(kind)"]
            for _ in 0..<6 where !install.isHittable { app.swipeUp() }
            XCTAssertTrue(install.isHittable)
        }
        capture("setup-install-buttons")
        app.navigationBars.buttons.firstMatch.tap()
        openPreview()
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
        XCTAssertTrue(app.alerts["화면을 잠깐 어둡게 할까요?"].waitForExistence(timeout: 3))
        app.alerts.buttons["어둡게 해보기"].tap()
    }

    func testBrightnessTestSurvivesHomeAndForeground() async throws {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let original = ruler.label
        openPreview()
        startBrightnessTest()
        XCUIDevice.shared.press(.home)
        try await Task.sleep(for: .seconds(4))
        app.activate()
        XCTAssertTrue(app.buttons["preview.request"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.firstMatch.tap()
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertEqual(ruler.label, original)
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
    }

    func testKilledManualTestRestoresOnActualProcessRelaunch() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let original = ruler.label
        openPreview()
        startBrightnessTest()
        app.terminate()
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertEqual(ruler.label, original)
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
        XCTAssertTrue(app.buttons["home.setup"].exists)
    }
}
