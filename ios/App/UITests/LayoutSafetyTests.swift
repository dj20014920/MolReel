import XCTest

/// Layout-only checks. Never import automations or approve a brightness change.
@MainActor
final class LayoutSafetyTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")

    override func setUp() async throws {
        try await super.setUp()
        #if !targetEnvironment(simulator)
        throw XCTSkip("Run layout audits on an owned simulator, not a user's device.")
        #endif
        continueAfterFailure = false
        app.launchEnvironment["REELDIM_UI_TEST_STORE"] = UUID().uuidString
        app.launchArguments = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    override func tearDown() async throws {
        app.terminate()
        try await super.tearDown()
    }

    private func reveal(_ element: XCUIElement) {
        for _ in 0..<6 {
            if element.exists && element.isHittable { return }
            app.swipeUp()
        }
        XCTAssertTrue(element.exists && element.isHittable, "Unreachable control: \(element.identifier)")
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    private func dismissAppPickerIfNeeded() {
        guard app.textFields["catalog.search"].waitForExistence(timeout: 2) else { return }
        app.buttons["catalog.cancel"].tap()
    }

    func testFreshHomeControlsAreReachable() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let picker = app.buttons["app.picker"]
        // The picker comes first, so it must be usable without any scrolling.
        XCTAssertTrue(picker.isHittable)
        reveal(picker)
        XCTAssertGreaterThanOrEqual(picker.frame.height, 44)
        capture("layout-fresh-home")
    }

    /// The inline guide is long, so the create button is reached by scrolling; nothing is clipped.
    func testIconGuideAndCreateAreReachable() {
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let picker = app.buttons["app.picker"]
        XCTAssertTrue(picker.isHittable)
        picker.tap()
        let threads = app.buttons["catalog.com.burbn.barcelona"]
        XCTAssertTrue(threads.waitForExistence(timeout: 5))
        threads.tap()
        XCTAssertTrue(app.descendants(matching: .any)["launcher.guideHint"].waitForExistence(timeout: 5))
        capture("layout-icon-guide-top")
        let create = app.buttons["launcher.create"]
        for _ in 0..<14 where !create.isHittable { app.swipeUp() }
        XCTAssertTrue(create.isHittable)
        capture("layout-icon-guide-create")
    }

    func testLargeTextRTLAndLongTranslationsKeepControlsReachable() {
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
        for (language, locale) in [("ar", "ar_SA"), ("de", "de_DE"), ("hi", "hi_IN"), ("th", "th_TH"), ("ja", "ja_JP")] {
            app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale,
                                   "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
            app.launch()
            XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10), language)
            let settings = app.buttons["home.settings"]
            reveal(settings)
            capture("layout-\(language)-large-home")
            // A fresh list is empty and shows the picker card instead of the inline add row.
            // The picker is the first card; at the largest text size it may still need a scroll.
            let picker = app.buttons["app.picker"]
            for _ in 0..<6 where !picker.exists { app.swipeUp() }
            let add = picker.exists ? picker : app.buttons["targets.add"]
            reveal(add)
            XCTAssertTrue(add.isEnabled, language)
            add.tap()
            XCTAssertTrue(app.textFields["catalog.search"].waitForExistence(timeout: 5), language)
            capture("layout-\(language)-large-picker")
            dismissAppPickerIfNeeded()
            app.terminate()
        }
    }

    func testSettingsLinksAreReachable() {
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
        let settings = app.buttons["home.settings"]
        reveal(settings)
        settings.tap()
        let privacy = app.descendants(matching: .any)["settings.privacy"].firstMatch
        reveal(privacy)
        XCTAssertGreaterThanOrEqual(privacy.frame.height, 44)
        let support = app.descendants(matching: .any)["settings.support"].firstMatch
        reveal(support)
        capture("layout-settings-policy-links")
    }
}
