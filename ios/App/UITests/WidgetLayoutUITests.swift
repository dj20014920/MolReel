import XCTest

/// The app's "what goes in each widget tile" screen, on the two-app fixture (X, then TikTok).
@MainActor
final class WidgetLayoutUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")

    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            continueAfterFailure = false
            app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
            app.launchEnvironment["REELDIM_UI_TEST_STORE"] = UUID().uuidString
            app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
            app.launchEnvironment["REELDIM_UI_TEST_TWO_APPS"] = "1"
            app.launchEnvironment["REELDIM_UI_TEST_PRO"] = "free"
        }
    }

    override func tearDown() async throws {
        await MainActor.run { app.terminate() }
        try await super.tearDown()
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func openScreen() {
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let settings = element("home.settings")
        for _ in 0..<6 where !(settings.exists && settings.isHittable) { app.swipeUp() }
        settings.tap()
        let row = element("settings.widget")
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        row.tap()
        XCTAssertTrue(element("widget.slot.0").waitForExistence(timeout: 5))
    }

    private func value(_ id: String) -> String { element(id).value as? String ?? "" }

    func testChosenTileIsKeptAndResetBringsTheDefaultBack() {
        app.launch()
        openScreen()

        // Left alone: ALL, the apps in order, then "+".
        XCTAssertEqual(value("widget.slot.0"), "전체 켜고 끄기")
        XCTAssertEqual(value("widget.slot.1"), "X")
        XCTAssertEqual(value("widget.slot.2"), "TikTok")
        XCTAssertEqual(value("widget.slot.3"), "앱 추가")
        XCTAssertEqual(value("widget.small.slot.1"), "X")
        XCTAssertFalse(element("widget.reset").isEnabled)

        // Empty tile 2: the apps move along, in both sizes.
        element("widget.slot.1").tap()
        let empty = element("widget.choice.empty")
        XCTAssertTrue(empty.waitForExistence(timeout: 5))
        empty.tap()
        XCTAssertEqual(value("widget.slot.1"), "비워 두기")
        XCTAssertEqual(value("widget.slot.2"), "X")
        XCTAssertEqual(value("widget.small.slot.1"), "비워 두기")

        // Put TikTok first by hand: ALL is not lost, it takes the next free tile.
        element("widget.slot.0").tap()
        let tiktok = element("widget.choice.app:com.zhiliaoapp.musically")
        // The apps come after the fixed choices, below the fold of the half-height sheet.
        XCTAssertTrue(element("widget.choice.auto").waitForExistence(timeout: 5))
        for _ in 0..<4 where !(tiktok.exists && tiktok.isHittable) { app.swipeUp() }
        XCTAssertTrue(tiktok.waitForExistence(timeout: 5))
        tiktok.tap()
        XCTAssertEqual(value("widget.slot.0"), "TikTok")
        XCTAssertEqual(value("widget.slot.2"), "전체 켜고 끄기")
        XCTAssertEqual(value("widget.slot.3"), "X")

        // The layout survives a relaunch.
        app.terminate()
        app.launch()
        openScreen()
        XCTAssertEqual(value("widget.slot.0"), "TikTok")
        XCTAssertEqual(value("widget.slot.1"), "비워 두기")

        let reset = element("widget.reset")
        for _ in 0..<4 where !(reset.exists && reset.isHittable) { app.swipeUp() }
        reset.tap()
        XCTAssertEqual(value("widget.slot.0"), "전체 켜고 끄기")
        XCTAssertEqual(value("widget.slot.1"), "X")
    }
}
