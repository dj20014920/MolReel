import UIKit
import XCTest

/// Manual live check on the owner's iPhone. Skipped unless the runner gets
/// `TEST_RUNNER_REELDIM_LIVE_PROBE=1`. It goes to the Home Screen, then logs every real screen
/// brightness change while a real notification is sent from another account.
/// - `TEST_RUNNER_REELDIM_LIVE_TURN_ON=알림이 올 때,릴스 알림` turns those Instagram rows on in the real app.
/// - `TEST_RUNNER_REELDIM_LIVE_LEVEL_DELTA=-10` moves the dim level by that many steps first, so a dim is
///   visible when the screen already sits at the dim level, and moves it back at the end.
/// - `TEST_RUNNER_REELDIM_LIVE_TAP=1` taps the banner (`REELDIM_LIVE_TAP_AFTER` seconds after it shows), then
///   leaves Instagram 15 seconds later.
/// - `TEST_RUNNER_REELDIM_LIVE_MARKER` is the banner text to look for (default "몰릴").
/// Banner appear/disappear times are logged next to brightness. It never writes screen brightness itself,
/// except for tapping the app's own recovery button when an earlier run left one waiting.
@MainActor
final class LiveNotificationProbeTests: XCTestCase {
    private let env = ProcessInfo.processInfo.environment
    private let app = XCUIApplication(bundleIdentifier: "app.reeldim.ios")
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    override func setUp() async throws {
        try await super.setUp()
        guard env["REELDIM_LIVE_PROBE"] == "1" else { throw XCTSkip("Live probe runs only on request.") }
    }

    private var brightness: CGFloat { UIScreen.main.brightness }

    /// Turns the named trigger rows on in the real app's Instagram dropdown (the owner's store, not a fixture).
    private func turnOn(_ labels: [String]) {
        let menu = app.buttons["targets.mode.com.instagram.android"]
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        print("PROBE triggers before='\(menu.value as? String ?? "")'")
        for label in labels {
            menu.tap()
            let row = app.descendants(matching: .any)[label].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 3), label)
            if (row.value as? String) != "1" { row.tap() }
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap()
        }
        print("PROBE triggers after='\(menu.value as? String ?? "")'")
    }

    private func moveDimLevel(by delta: Int) {
        let stepper = app.steppers["settings.brightness.stepper"]
        for _ in 0..<6 where !stepper.isHittable { app.swipeUp() }
        let button = stepper.buttons.element(boundBy: delta < 0 ? 0 : 1)
        for _ in 0..<abs(delta) { button.tap() }
        print("PROBE dim level now '\(stepper.value as? String ?? "")'")
    }

    func testLogBrightnessWhileNotificationArrives() async throws {
        let seconds = Double(env["REELDIM_LIVE_SECONDS"] ?? "") ?? 150
        let tap = env["REELDIM_LIVE_TAP"] == "1"
        let delta = Int(env["REELDIM_LIVE_LEVEL_DELTA"] ?? "") ?? 0
        app.launch()
        // A previous run may have left the owner's screen waiting for a recovery choice; put their level back.
        if app.buttons["recovery.restore"].waitForExistence(timeout: 3) {
            app.buttons["recovery.restore"].tap()
            print("PROBE recovery restored")
        }
        if let labels = env["REELDIM_LIVE_TURN_ON"], !labels.isEmpty {
            turnOn(labels.components(separatedBy: ","))
        }
        if delta != 0 { moveDimLevel(by: delta) }
        XCUIDevice.shared.press(.home)
        let start = ContinuousClock.now
        func elapsed() -> String {
            let d = ContinuousClock.now - start
            return String(format: "%.1f", Double(d.components.seconds) + Double(d.components.attoseconds) / 1e18)
        }
        var last = brightness
        print("PROBE start b=\(last)")
        var tapped = false
        var bannerShown = false
        var nextBannerCheck = ContinuousClock.now
        let tapDelay = Double(env["REELDIM_LIVE_TAP_AFTER"] ?? "") ?? 0
        var bannerSeenAt: ContinuousClock.Instant?
        // The banner carries the sent text; the springboard identifier differs between iOS releases.
        let marker = env["REELDIM_LIVE_MARKER"] ?? "몰릴"
        let shortLook = springboard.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", marker)).firstMatch
        while ContinuousClock.now - start < .seconds(seconds) {
            let now = brightness
            if abs(now - last) > 0.004 {
                print("PROBE t=\(elapsed()) b=\(now)")
                last = now
            }
            let shown = shortLook.exists
            if shown, bannerSeenAt == nil { bannerSeenAt = ContinuousClock.now }
            if shown != bannerShown {
                print("PROBE t=\(elapsed()) banner \(shown ? "on '\(shortLook.label)'" : "off")")
                bannerShown = shown
            }
            if tap, !tapped, ContinuousClock.now >= nextBannerCheck,
               let seen = bannerSeenAt, ContinuousClock.now - seen >= .seconds(tapDelay) {
                nextBannerCheck = ContinuousClock.now + .seconds(1)
                let banner = shortLook
                if banner.exists, banner.isHittable {
                    print("PROBE t=\(elapsed()) tap banner '\(banner.label)'")
                    banner.tap()
                    tapped = true
                    try await Task.sleep(for: .seconds(15))
                    print("PROBE t=\(elapsed()) after-open b=\(brightness)")
                    XCUIDevice.shared.press(.home)
                    print("PROBE t=\(elapsed()) left Instagram")
                }
            }
            try await Task.sleep(for: .milliseconds(100))
        }
        print("PROBE end b=\(brightness)")
        if delta != 0 {
            app.activate()
            moveDimLevel(by: -delta)
            XCUIDevice.shared.press(.home)
        }
    }
}
