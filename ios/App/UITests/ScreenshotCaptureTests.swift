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
}
