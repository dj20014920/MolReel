import XCTest

/// Pro screens on an isolated fixture: two switched-on apps (X sorts first, so it is the free one) and a seeded
/// paid state. No App Store calls: products are absent here, which is also the "price cannot load" case.
@MainActor
final class ProUITests: XCTestCase {
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")
    private let free = "com.atebits.Tweetie2"
    private let second = "com.zhiliaoapp.musically"

    override func setUp() async throws {
        try await super.setUp()
        await MainActor.run {
            continueAfterFailure = false
            app.launchArguments = ["-AppleLanguages", "(ko)", "-AppleLocale", "ko_KR"]
            app.launchEnvironment["REELDIM_UI_TEST_STORE"] = UUID().uuidString
            app.launchEnvironment["REELDIM_UI_TEST_READY"] = "1"
            app.launchEnvironment["REELDIM_UI_TEST_TWO_APPS"] = "1"
        }
    }

    override func tearDown() async throws {
        await MainActor.run { app.terminate() }
        try await super.tearDown()
    }

    private func launch(_ pro: String) {
        app.launchEnvironment["REELDIM_UI_TEST_PRO"] = pro
        app.launch()
        XCTAssertTrue(app.navigationBars["MolReel"].waitForExistence(timeout: 10))
    }

    private func element(_ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    private func reach(_ id: String) -> XCUIElement {
        let found = element(id)
        for _ in 0..<6 where !(found.exists && found.isHittable) { app.swipeUp() }
        return found
    }

    private func capture(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testFreeKeepsOneAppAndAsksForTheRest() {
        launch("free")
        XCTAssertTrue(element("targets.locked.\(second)").waitForExistence(timeout: 5))
        XCTAssertFalse(element("targets.locked.\(free)").exists)
        XCTAssertEqual(element("targets.switch.\(free)").value as? String, "1")
        XCTAssertEqual(element("targets.switch.\(second)").value as? String, "0")
        capture("pro-free-home")

        // Adding another app is a Pro question.
        reach("targets.add").tap()
        XCTAssertTrue(element("paywall.restore").waitForExistence(timeout: 5))
        capture("pro-paywall")
        element("paywall.close").tap()

        // Switching the locked app on offers to make it the free one instead.
        element("targets.switch.\(second)").switches.firstMatch.tap()
        XCTAssertTrue(element("paywall.free").waitForExistence(timeout: 5))
        reach("paywall.free").tap()
        XCTAssertTrue(element("targets.locked.\(free)").waitForExistence(timeout: 5))
        XCTAssertEqual(element("targets.switch.\(second)").value as? String, "1")
    }

    func testTrialShowsDaysLeftAndUnlocksEverything() {
        launch("trial")
        XCTAssertTrue(reach("pro.trial").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["Pro 체험 5일 남았어요"].exists)
        XCTAssertFalse(element("targets.locked.\(second)").exists)
        XCTAssertEqual(element("targets.switch.\(second)").value as? String, "1")
        capture("pro-trial-home")
    }

    func testExpiredTrialFallsBackToOneApp() {
        launch("expired")
        XCTAssertTrue(element("targets.locked.\(second)").waitForExistence(timeout: 5))
        XCTAssertTrue(reach("pro.open").exists)
        XCTAssertTrue(app.staticTexts["Pro 체험이 끝났어요"].exists)
        // A used trial is never offered again.
        reach("pro.open").tap()
        XCTAssertTrue(element("paywall.restore").waitForExistence(timeout: 5))
        XCTAssertFalse(element("paywall.trial").exists)
        XCTAssertFalse(element("paywall.terms").exists)
    }

    func testOwnedHasNoUpsellAndHomeModeWorks() {
        launch("owned")
        XCTAssertFalse(element("targets.locked.\(second)").exists)
        XCTAssertFalse(element("pro.open").exists)
        XCTAssertFalse(element("pro.trial").exists)
        reach("pro.home").tap()
        let awayOnly = element("home.awayOnly").switches.firstMatch
        XCTAssertTrue(awayOnly.waitForExistence(timeout: 5))
        awayOnly.tap()
        XCTAssertEqual(awayOnly.value as? String, "1")
        let mute = reach("home.mute").switches.firstMatch
        mute.tap()
        XCTAssertEqual(mute.value as? String, "1")
        XCTAssertTrue(reach("home.install.leave").exists)
        XCTAssertTrue(reach("home.install.arrive").exists)
        capture("pro-home-mode")
    }

    func testHomeModeIsLockedWithoutPro() {
        launch("free")
        reach("pro.home").tap()
        let awayOnly = element("home.awayOnly").switches.firstMatch
        XCTAssertTrue(awayOnly.waitForExistence(timeout: 5))
        awayOnly.tap()
        XCTAssertTrue(element("paywall.restore").waitForExistence(timeout: 5))
        element("paywall.close").tap()
        XCTAssertEqual(element("home.awayOnly").switches.firstMatch.value as? String, "0")
    }

    /// ALL and each app's own switch are two separate things: ALL off keeps what each app was set to, and the
    /// screen says why nothing dims.
    func testAllOffKeepsEachAppsSwitchAndSaysSo() {
        launch("owned")
        let master = app.switches["home.enabled"]
        XCTAssertTrue(master.waitForExistence(timeout: 5))
        let note = element("home.enabled.note")
        XCTAssertFalse(note.exists)

        master.switches.firstMatch.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "꺼져 있어요. 켜면 앱마다 정해 둔 대로 다시 어두워져요.")
        // Both apps keep their own switch, and it can still be changed while everything is off.
        XCTAssertEqual(element("targets.switch.\(free)").value as? String, "1")
        XCTAssertEqual(element("targets.switch.\(second)").value as? String, "1")
        element("targets.switch.\(second)").switches.firstMatch.tap()
        XCTAssertEqual(element("targets.switch.\(second)").value as? String, "0")

        master.switches.firstMatch.tap()
        XCTAssertFalse(note.waitForExistence(timeout: 2))
        XCTAssertEqual(element("targets.switch.\(free)").value as? String, "1")
        XCTAssertEqual(element("targets.switch.\(second)").value as? String, "0")

        // ALL on but every app off: nothing dims either, for a different reason.
        element("targets.switch.\(free)").switches.firstMatch.tap()
        XCTAssertTrue(note.waitForExistence(timeout: 5))
        XCTAssertEqual(note.label, "켜 둔 앱이 없어요. 어둡게 할 앱을 켜 주세요.")
    }
}
