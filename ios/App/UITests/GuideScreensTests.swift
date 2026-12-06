import XCTest

/// Visual check of the first-run guide in every app language: the Home card with the Settings pictures,
/// and the icon-making screen with the Shortcuts pictures. Attachments only; no brightness is touched.
@MainActor
final class GuideScreensTests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")
    private let languages: [(String, String)] = [
        ("ko", "ko_KR"), ("en", "en_US"), ("ja", "ja_JP"), ("zh-Hans", "zh_CN"), ("zh-Hant", "zh_TW"),
        ("es", "es_ES"), ("pt-BR", "pt_BR"), ("fr", "fr_FR"), ("de", "de_DE"), ("it", "it_IT"),
        ("ru", "ru_RU"), ("id", "id_ID"), ("hi", "hi_IN"), ("ar", "ar_SA"), ("vi", "vi_VN"),
        ("th", "th_TH"), ("tr", "tr_TR"),
    ]

    override func setUp() async throws {
        try await super.setUp()
        continueAfterFailure = true
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func scrollAndCapture(_ prefix: String, frames: Int) {
        capture("\(prefix)-0")
        for i in 1..<frames {
            app.swipeUp(velocity: .slow)
            capture("\(prefix)-\(i)")
        }
    }

    func testGuideScreensInEveryLanguage() {
        for (language, locale) in languages {
            app.terminate()
            app.launchEnvironment["REELDIM_UI_TEST_STORE"] = UUID().uuidString
            app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", locale]
            app.launch()
            XCTAssertTrue(app.navigationBars.firstMatch.waitForExistence(timeout: 10), language)
            scrollAndCapture("home-\(language)", frames: 4)

            let picker = app.buttons["app.picker"]
            // The picker is the first card and the captures above scrolled the list down: go all the way back to the top,
            // because a card half under the navigation bar already counts as hittable and the tap would miss it.
            for _ in 0..<4 { app.swipeDown() }
            guard picker.isHittable else { XCTFail("picker not reachable in \(language)"); continue }
            picker.tap()
            let instagram = app.buttons["catalog.com.burbn.instagram"]
            XCTAssertTrue(instagram.waitForExistence(timeout: 5), language)
            instagram.tap()
            let next = app.buttons["mode.next"]
            XCTAssertTrue(next.waitForExistence(timeout: 5), language)
            next.tap()
            XCTAssertTrue(app.descendants(matching: .any)["launcher.guideHint"].waitForExistence(timeout: 5), language)
            // The guide and its pictures sit above the create button: capture them before leaving this screen.
            scrollAndCapture("guide-\(language)", frames: 9)

            // 만들기 opens the shortcut import sheet. Close it; the whole flow then dismisses to Home.
            let create = app.buttons["launcher.create"]
            for _ in 0..<14 where !create.isHittable { app.swipeUp() }
            XCTAssertTrue(create.isHittable, language)
            create.tap()
            sleep(4)
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.12)).tap()
            sleep(1)
        }
    }
}
