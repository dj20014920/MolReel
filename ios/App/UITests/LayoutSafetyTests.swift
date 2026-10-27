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

    func testFreshSetupAndImportControlAreReachable() {
        app.launch()
        let setup = app.buttons["home.setup"]
        XCTAssertTrue(setup.waitForExistence(timeout: 10))
        reveal(setup)
        XCTAssertGreaterThanOrEqual(setup.frame.height, 44)
        capture("layout-fresh-home")
        setup.tap()
        if app.textFields["catalog.search"].waitForExistence(timeout: 3) {
            app.buttons["catalog.cancel"].tap()
        }
        let install = app.buttons["setup.install.B"]
        XCTAssertTrue(install.waitForExistence(timeout: 5))
        reveal(install)
        XCTAssertGreaterThanOrEqual(install.frame.height, 44)
        capture("layout-fresh-setup")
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
            settings.tap()
            let preview = app.buttons["settings.preview"]
            reveal(preview)
            preview.tap()
            let request = app.buttons["preview.request"]
            reveal(request)
            XCTAssertTrue(request.isEnabled, language)
            capture("layout-\(language)-large-preview")
            app.terminate()
        }
    }

    func testSettingsLinksAndPreviewConsentAreReachable() {
        app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
        app.launch()
        let settings = app.buttons["home.settings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        reveal(settings)
        settings.tap()
        let slider = app.sliders["settings.brightness.slider"]
        XCTAssertTrue(slider.waitForExistence(timeout: 5))
        reveal(slider)
        // UIKit exposes a 31pt slider AX frame inside our 44pt SwiftUI row.
        // Do not mistake its native intrinsic frame for clipped content.
        XCTAssertGreaterThanOrEqual(slider.frame.width, 44)
        let preview = app.buttons["settings.preview"]
        reveal(preview)
        preview.tap()
        let request = app.buttons["preview.request"]
        XCTAssertTrue(request.waitForExistence(timeout: 5))
        reveal(request)
        XCTAssertTrue(request.isEnabled)
        request.tap()
        let consentShown = app.alerts.firstMatch.waitForExistence(timeout: 5)
        if !consentShown {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "preview-missing-consent-tree"
            tree.lifetime = .keepAlways
            add(tree)
            capture("preview-missing-consent-screen")
        }
        XCTAssertTrue(consentShown)
        XCTAssertTrue(app.alerts.buttons["Try Dimming"].waitForExistence(timeout: 5))
        capture("layout-preview-consent")
        app.alerts.buttons["Cancel"].tap()
        XCTAssertFalse(app.otherElements["preview.running"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let privacy = app.descendants(matching: .any)["settings.privacy"].firstMatch
        reveal(privacy)
        XCTAssertGreaterThanOrEqual(privacy.frame.height, 44)
        let support = app.descendants(matching: .any)["settings.support"].firstMatch
        reveal(support)
        capture("layout-settings-policy-links")
    }
}
