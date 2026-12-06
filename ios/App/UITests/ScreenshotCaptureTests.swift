import XCTest

/// Marketing captures of the real app UI, with an isolated, configured layout fixture.
/// These do not exercise brightness writes or prove live automation integration.
@MainActor
final class ScreenshotCaptureTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = false
        app.launchEnvironment["REELDIM_UI_TEST_STORE"] = UUID().uuidString
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
    }

    override func tearDown() async throws {
        app.terminate()
        try await super.tearDown()
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func captureScreens(language: String, locale: String) {
        // App-local language only. Never force text size, theme, or display brightness.
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        capture("molreel-\(language)-home")
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["settings.privacy"].firstMatch.waitForExistence(timeout: 5))
        capture("molreel-\(language)-settings")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        // A fresh list is empty and shows the picker card instead of the inline add row.
        let add = app.buttons["app.picker"].waitForExistence(timeout: 5) ? app.buttons["app.picker"] : app.buttons["targets.add"]
        XCTAssertTrue(add.exists)
        add.tap()
        XCTAssertTrue(app.textFields["catalog.search"].waitForExistence(timeout: 5))
        capture("molreel-\(language)-setup")
    }

    func testEnglishStoreScreenshots() {
        captureScreens(language: "en", locale: "en_US")
    }

    func testKoreanStoreScreenshots() {
        captureScreens(language: "ko", locale: "ko_KR")
    }

    /// 1.1.0 store shots of the first-run flow, light or dark, one language per call.
    private func captureFlow(language: String, locale: String, dark: Bool) {
        let tag = "\(language)-\(dark ? "dark" : "light")"
        app.launchEnvironment["REELDIM_UI_TEST_DARK"] = dark ? "1" : "0"
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
        app.launch()
        XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 10))
        capture("flow-\(tag)-home")
        let picker = app.buttons["app.picker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 5))
        picker.tap()
        XCTAssertTrue(app.textFields["catalog.search"].waitForExistence(timeout: 5))
        sleep(8) // app icons load over the network; wait so the picture shows icons, not initials
        capture("flow-\(tag)-picker")
        let instagram = app.buttons["catalog.com.burbn.instagram"]
        XCTAssertTrue(instagram.waitForExistence(timeout: 5))
        instagram.tap()
        let next = app.buttons["mode.next"]
        XCTAssertTrue(next.waitForExistence(timeout: 5))
        next.tap()
        XCTAssertTrue(app.descendants(matching: .any)["launcher.guideHint"].waitForExistence(timeout: 5))
        capture("flow-\(tag)-guide")
    }

    func testFlowKoLight() { captureFlow(language: "ko", locale: "ko_KR", dark: false) }
    func testFlowKoDark() { captureFlow(language: "ko", locale: "ko_KR", dark: true) }
    func testFlowEnLight() { captureFlow(language: "en", locale: "en_US", dark: false) }
    func testFlowEnDark() { captureFlow(language: "en", locale: "en_US", dark: true) }
}
