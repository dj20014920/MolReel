import Foundation
@testable import ReelDim
import ReelDimCore
@testable import ReelDimEngine
import UIKit
import UserNotifications
import XCTest

/// Manual timing experiment on the owner's iPhone, skipped unless the runner gets `TEST_RUNNER_REELDIM_LIVE_QUIET=1`.
/// Posts MolReel notifications (the banner shortcut is also bound to MolReel) and samples the real screen
/// brightness every 10 ms, so the shortcut's dim, the timer's restore and any delay iOS adds show up in ms.
/// Nothing but brightness polling runs meanwhile; SpringBoard is not queried.
@MainActor
final class LiveQuietNotificationProbeTests: XCTestCase {
    func testQuietNotificationTriggersAutomation() async throws {
        let env = ProcessInfo.processInfo.environment
        guard env["REELDIM_LIVE_QUIET"] == "1" else { throw XCTSkip("Quiet notification probe runs only on request.") }
        let engine = try Engine.requireShared()
        if engine.currentState().session?.state == .recoveryRequired {
            _ = engine.dispatch(.recoveryDismissed, actuator: .shortcut(observed: nil))
            engine.reevaluateReadiness()
        }
        let screen = try XCTUnwrap((UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen)
        screen.brightness = CGFloat(Double(env["REELDIM_LIVE_QUIET_START"] ?? "") ?? 0.5)
        let center = UNUserNotificationCenter.current()
        let delay = Double(env["REELDIM_LIVE_QUIET_DELAY"] ?? "") ?? 3
        let count = Int(env["REELDIM_LIVE_QUIET_COUNT"] ?? "") ?? 1
        let spacing = Double(env["REELDIM_LIVE_QUIET_SPACING"] ?? "") ?? 20
        let startMono = SystemClock.monotonicMs()
        var fires: [Int] = []
        for index in 0..<count {
            let content = UNMutableNotificationContent()
            content.title = "MolReel"
            content.body = "MolReel timing probe \(index + 1)"
            content.interruptionLevel = env["REELDIM_LIVE_QUIET_LEVEL"] == "active" ? .active : .passive
            let at = delay + Double(index) * spacing
            try await center.add(UNNotificationRequest(identifier: "molreel.quiet.probe.\(index)", content: content,
                                                       trigger: UNTimeIntervalNotificationTrigger(timeInterval: at, repeats: false)))
            fires.append(startMono + Int(at * 1000))
        }
        // A big ms counter lets a screen recording line up the banner frames with the brightness log.
        let clock = UILabel(frame: CGRect(x: 16, y: 360, width: 360, height: 90))
        clock.font = .monospacedDigitSystemFont(ofSize: 64, weight: .heavy)
        clock.backgroundColor = .black
        clock.textColor = .white
        clock.textAlignment = .center
        let window = try XCTUnwrap((UIApplication.shared.connectedScenes.first as? UIWindowScene)?.keyWindow)
        window.addSubview(clock)
        defer { clock.removeFromSuperview() }
        var last = screen.brightness
        print("QUIET scheduled count=\(count) b=\(last) settings.bannerMs=\(engine.currentState().settings.bannerVisibleMs)")
        let seconds = Double(env["REELDIM_LIVE_QUIET_SECONDS"] ?? "") ?? 20
        // COUNT=0 only listens, so real banners from another app can be timed.
        let end = (fires.last ?? startMono) + Int(seconds * 1000)
        while SystemClock.monotonicMs() < end {
            let now = screen.brightness
            clock.text = String(SystemClock.monotonicMs() - startMono)
            if abs(now - last) > 0.002 {
                print(String(format: "QUIET %+6dms b=%.3f", SystemClock.monotonicMs() - startMono, now))
                last = now
            }
            try await Task.sleep(for: .milliseconds(10))
        }
        print("QUIET fires=\(fires.map { $0 - startMono })")
        let state = engine.currentState()
        for entry in state.journal.suffix(max(2 * count, 6)) {
            print("QUIET op \(entry.opId) \(entry.type) \(entry.phase) issued=\((entry.issuedAt ?? startMono) - startMono)ms")
        }
        center.removeDeliveredNotifications(withIdentifiers: (0..<count).map { "molreel.quiet.probe.\($0)" })
    }
}
