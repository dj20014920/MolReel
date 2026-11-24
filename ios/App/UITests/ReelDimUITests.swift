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

    /// A list-row switch only flips when its trailing knob is hit, not its label.
    private func flip(_ toggle: XCUIElement, to value: String) {
        toggle.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
        let flipped = NSPredicate(format: "value == %@", value)
        wait(for: [XCTNSPredicateExpectation(predicate: flipped, object: toggle)], timeout: 5)
        XCTAssertEqual(toggle.value as? String, value)
    }

    /// The app list lives on Home. The empty state uses the single picker card; with a target
    /// already present it is the inline "앱 추가" row.
    private func openAppPicker() {
        if app.buttons["targets.add"].exists {
            tap("targets.add")
        } else {
            scrollUntilExists(app.buttons["app.picker"])
            tap("app.picker")
        }
    }

    /// Back on Home after the guide, the list may still be scrolled down from finding the picker.
    private func scrollUpUntilExists(_ element: XCUIElement) {
        for _ in 0..<10 where !element.exists { app.swipeDown() }
    }

    /// A long list (the strength card below the picker, or several apps) may not build a row until it is scrolled near.
    private func scrollUntilExists(_ element: XCUIElement) {
        for _ in 0..<10 where !element.exists { app.swipeUp() }
    }

    /// The shortcut import sheet opens from LauncherNameView when 만들기 is tapped.
    /// It is not ours to drive: close it, then wait until the whole flow dismisses to Home.
    /// Home still exists behind a fullScreenCover, so the icon screen is the thing to watch.
    private func closeShareSheetIfPresent() {
        let iconScreen = app.navigationBars["아이콘 만들기"]
        for _ in 0..<4 where iconScreen.exists {
            sleep(2)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
            sleep(1)
        }
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: iconScreen)
        wait(for: [gone], timeout: 8)
        XCTAssertFalse(iconScreen.exists)
    }

    /// A fresh store starts with no app: every app, Instagram included, gets its shortcut through the add flow.
    func testFreshHomeStartsEmptyWithThePicker() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        scrollUntilExists(app.buttons["app.picker"])
        XCTAssertTrue(app.buttons["app.picker"].exists)
        XCTAssertFalse(app.buttons["targets.menu.com.instagram.android"].exists)
        XCTAssertFalse(app.switches.firstMatch.exists)
        capture("home-fresh-empty")
    }

    // Appearance-changing device checks are intentionally excluded from this suite.
    // Ask the user before running a large-text or forced-dark preview on their phone.

    /// READY here is an isolated layout fixture, not evidence of installed automations.
    func testReadyFixtureHomeAndSettingsLayout() {
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.staticTexts["준비됐어요"].exists)
        capture("home-ready-fixture-light")
        tap("home.settings")
        XCTAssertTrue(app.descendants(matching: .any)["settings.privacy"].firstMatch.waitForExistence(timeout: 5))
        capture("settings-light")
    }

    /// Pick an app, name the shortcut, create it, close the guide: the app is on Home with its icon option.
    func testPickNameCreateShowsGuideThenTheAppOnHome() {
        app.launch()
        openAppPicker()
        XCTAssertTrue(app.buttons["catalog.com.iwilab.KakaoTalk"].isHittable)
        let search = app.textFields["catalog.search"]
        search.tap()
        search.typeText("쓰레드")
        XCTAssertFalse(app.buttons["catalog.com.iwilab.KakaoTalk"].exists)
        // Choosing the app goes straight to the icon screen; going back saves nothing.
        tap("catalog.com.burbn.barcelona")
        XCTAssertTrue(app.descendants(matching: .any)["launcher.guideHint"].waitForExistence(timeout: 5))
        scrollUntilExists(app.buttons["launcher.create"])
        // Guide steps are now shown inline on this screen, above the create button.
        capture("launcher-name")
        app.buttons["뒤로"].tap()
        tap("catalog.cancel")
        XCTAssertFalse(app.descendants(matching: .any)["targets.menu.com.burbn.barcelona"].exists)

        openAppPicker()
        tap("catalog.com.burbn.barcelona")
        XCTAssertTrue(app.descendants(matching: .any)["launcher.guideHint"].waitForExistence(timeout: 5))
        tap("launcher.create")
        closeShareSheetIfPresent()
        // After the installer sheet closes the flow dismisses automatically; app is now in the list.
        capture("launcher-added")

        let menu = app.buttons["targets.menu.com.burbn.barcelona"]
        scrollUpUntilExists(menu)
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["스레드"].exists)
        menu.tap()
        XCTAssertTrue(app.buttons["홈 화면 아이콘 만들기"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["다시 추가"].exists)
        XCTAssertTrue(app.buttons["앱 빼기"].exists)
        capture("launcher-app-menu")
    }

    /// Instagram is added like any other app: the same menu and switches, no shared shortcuts to add.
    func testInstagramHasTheSameMenuAsEveryOtherApp() {
        app.launchEnvironment["REELDIM_UI_TEST_EMPTY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        scrollUntilExists(app.buttons["app.picker"])
        XCTAssertTrue(app.buttons["app.picker"].exists)
        XCTAssertFalse(app.switches.firstMatch.exists)
        tap("app.picker")
        tap("catalog.com.burbn.instagram")
        XCTAssertTrue(app.descendants(matching: .any)["launcher.guideHint"].waitForExistence(timeout: 5))
        tap("launcher.create")
        closeShareSheetIfPresent()
        // Flow dismisses automatically after installer closes; app is added to the list.

        let menu = app.buttons["targets.menu.com.instagram.android"]
        scrollUpUntilExists(menu)
        XCTAssertTrue(menu.waitForExistence(timeout: 5))
        XCTAssertEqual(menu.label, "더 보기")
        // Master and per-app switches: switching an app off keeps its row.
        let master = app.switches["home.enabled"]
        XCTAssertTrue(master.waitForExistence(timeout: 5))
        XCTAssertEqual(master.value as? String, "1")
        flip(master, to: "0")
        flip(master, to: "1")
        let rowSwitch = app.switches["targets.switch.com.instagram.android"]
        XCTAssertTrue(rowSwitch.exists)
        XCTAssertEqual(rowSwitch.value as? String, "1")
        flip(rowSwitch, to: "0")
        XCTAssertTrue(menu.exists)
        flip(rowSwitch, to: "1")
        menu.tap()
        XCTAssertTrue(app.buttons["홈 화면 아이콘 만들기"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons["다시 추가"].exists)
        XCTAssertTrue(app.buttons["앱 빼기"].exists)
        XCTAssertFalse(app.descendants(matching: .any)["알림이 올 때"].exists)
        capture("instagram-app-menu")
    }

    func testInterruptedCheckIsSettledWithoutAskingTheUser() {
        app.launchEnvironment["REELDIM_UI_TEST_RECOVERY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        if app.alerts.firstMatch.waitForExistence(timeout: 2) { app.alerts.buttons["닫기"].tap() }
        XCTAssertFalse(app.staticTexts["복구가 필요해요"].exists)
        XCTAssertFalse(app.buttons["recovery.keep"].exists)
        capture("recovery-settled")
    }
}
