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
        for _ in 0..<6 where !button.isHittable { app.swipeDown() }
        XCTAssertTrue(button.isHittable, id)
        button.tap()
    }

    /// The app list lives on Home. The empty state uses the single picker card; with a target
    /// already present it is the inline "앱 추가" row.
    private func openAppPicker() {
        if app.buttons["app.picker"].exists {
            tap("app.picker")
        } else {
            tap("targets.add")
        }
    }

    /// Instagram is set up like every other app: its open and leave shortcuts, no Reels shortcut or brightness check.
    func testFreshInstagramUsesTheOpenAndLeaveShortcuts() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["연결만 하면 끝나요"].exists)
        XCTAssertFalse(app.buttons["home.setup"].exists)
        for id in ["setup.install.com.burbn.instagram.App"] {
            let install = app.buttons[id]
            XCTAssertTrue(install.waitForExistence(timeout: 5), id)
            for _ in 0..<6 where !install.isHittable { app.swipeUp() }
            XCTAssertTrue(install.isHittable, id)
        }
        XCTAssertFalse(app.buttons["setup.install.A"].exists)
        XCTAssertFalse(app.buttons["preview.request"].exists)
        capture("home-default-instagram")
    }

    // Appearance-changing device checks are intentionally excluded from this suite.
    // Ask the user before running a large-text or forced-dark preview on their phone.

    /// READY here is an isolated layout fixture, not evidence of installed automations.
    func testReadyFixtureHomeAndSettingsLayout() {
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["준비됐어요"].exists)
        XCTAssertTrue(app.switches.firstMatch.exists)
        XCTAssertTrue(app.sliders["settings.brightness.slider"].exists)
        XCTAssertTrue(app.steppers["settings.brightness.stepper"].exists)
        XCTAssertFalse(app.buttons["preview.request"].exists)
        capture("home-ready-fixture-light")
        tap("home.settings")
        XCTAssertTrue(app.buttons["settings.setup"].exists)
        capture("settings-light")
    }

    func testChooseAppThenTriggersKeepsSelectionAndCancelDoesNotSave() {
        app.launch()
        openAppPicker()
        XCTAssertTrue(app.buttons["catalog.com.iwilab.KakaoTalk"].isHittable)
        let search = app.textFields["catalog.search"]
        search.tap()
        search.typeText("쓰레드")
        XCTAssertFalse(app.buttons["catalog.com.iwilab.KakaoTalk"].exists)
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        XCTAssertTrue(app.staticTexts["스레드"].exists)
        XCTAssertTrue(app.buttons["target.mode.notification"].exists)
        XCTAssertTrue(app.buttons["target.mode.entry"].isSelected)
        XCTAssertFalse(app.buttons["target.mode.reels"].exists)
        app.buttons["취소"].tap()
        XCTAssertFalse(app.descendants(matching: .any)["targets.mode.com.burbn.barcelona"].exists)
        openAppPicker()
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        tap("target.mode.notification")
        tap("target.mode.entry")
        tap("target.mode.apply")
        XCTAssertTrue(app.buttons["setup.install.com.burbn.barcelona.Notification"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setup.install.com.burbn.barcelona.App"].exists)
        capture("app-then-notification-connection")
    }

    func testNothingSelectedCannotBeApplied() {
        app.launch()
        openAppPicker()
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        tap("target.mode.entry")
        XCTAssertFalse(app.buttons["target.mode.apply"].isEnabled)
    }

    func testEntryShowsOpenAndLeaveShortcuts() {
        app.launch()
        openAppPicker()
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        tap("target.mode.apply")
        // One shortcut covers opening and leaving.
        let both = app.buttons["setup.install.com.burbn.barcelona.App"]
        XCTAssertTrue(both.waitForExistence(timeout: 5))
        XCTAssertTrue(both.isEnabled)
        XCTAssertFalse(app.buttons["setup.install.com.burbn.barcelona.Exit"].exists)
        capture("app-then-entry-connection")
    }

    func testNotificationAndEntryTogetherAddThreeShortcuts() {
        app.launch()
        openAppPicker()
        tap("catalog.com.burbn.barcelona")
        tap("catalog.next")
        tap("target.mode.notification")
        capture("trigger-sheet-two-on")
        tap("target.mode.apply")
        for id in [
            "setup.install.com.burbn.barcelona.Notification",
            "setup.install.com.burbn.barcelona.App",
        ] {
            let install = app.buttons[id]
            for _ in 0..<6 where !install.isHittable { app.swipeUp() }
            XCTAssertTrue(install.waitForExistence(timeout: 5), id)
            XCTAssertTrue(install.isEnabled, id)
        }
        capture("both-connection")
    }

    /// Instagram starts with "when opened" like every app; its dropdown adds the banner trigger on top.
    func testInstagramWhenOpenedCombinesWithNotificationFromTheDropdown() {
        app.launchEnvironment["REELDIM_UI_TEST_EMPTY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["app.picker"].waitForExistence(timeout: 5))
        tap("app.picker")
        tap("catalog.com.burbn.instagram")
        tap("catalog.next")
        XCTAssertTrue(app.buttons["target.mode.entry"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["target.mode.entry"].isSelected)
        XCTAssertFalse(app.buttons["target.mode.reels"].exists)
        tap("target.mode.apply")
        XCTAssertTrue(app.buttons["setup.install.com.burbn.instagram.App"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setup.install.com.burbn.instagram.Notification"].exists)
        XCTAssertFalse(app.staticTexts["연결만 하면 끝나요"].exists)
        XCTAssertFalse(app.staticTexts["준비됐어요"].exists)
        capture("instagram-entry-home")

        let menu = app.buttons["targets.mode.com.instagram.android"]
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        menu.tap()
        let notification = app.descendants(matching: .any)["알림이 올 때"].firstMatch
        XCTAssertTrue(notification.waitForExistence(timeout: 3))
        notification.tap()
        capture("instagram-trigger-menu")
        if app.buttons["앱 빼기"].exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.08)).tap() }
        XCTAssertTrue(app.buttons["setup.install.com.burbn.instagram.Notification"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["setup.install.A"].exists)
        XCTAssertEqual(menu.value as? String, "알림 · 앱 열 때")
        capture("instagram-entry-plus-notification")
    }

    func testInterruptedCheckIsSettledWithoutAskingTheUser() {
        app.launchEnvironment["REELDIM_UI_TEST_RECOVERY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        if app.alerts.firstMatch.waitForExistence(timeout: 2) { app.alerts.buttons["닫기"].tap() }
        XCTAssertFalse(app.staticTexts["밝기를 골라 주세요"].exists)
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
        capture("recovery-settled")
    }
}
