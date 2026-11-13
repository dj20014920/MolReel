import Foundation
import os
import UIKit
import XCTest
@testable import ReelDim

/// Opt-in hardware probe, not a product actuator. A background read-back is NOT proof of a screen write;
/// compare the requested levels to the USB backboardd log while MolReel remains in the background.
@MainActor
final class LiveBackgroundBrightnessProbeTests: XCTestCase {
    func testBackgroundUIKitSetter() async throws {
        guard ProcessInfo.processInfo.environment["REELDIM_BACKGROUND_WRITE_PROBE"] == "1" else {
            throw XCTSkip("Background setter probe runs only on request.")
        }
        let screen = try XCTUnwrap((UIApplication.shared.connectedScenes.first as? UIWindowScene)?.screen)
        let original = screen.brightness
        let log = Logger(subsystem: "app.reeldim.ios", category: "native-probe")
        defer { screen.brightness = original }
        log.notice("HybridNativeProbe ready original=\(original, privacy: .public)")
        print("HYBRID_NATIVE_READY: put MolReel on the Home Screen within 45 seconds")
        let timeout = ContinuousClock.now + .seconds(45)
        while UIApplication.shared.applicationState != .background, ContinuousClock.now < timeout {
            try await Task.sleep(for: .milliseconds(100))
        }
        XCTAssertEqual(UIApplication.shared.applicationState, .background)
        guard UIApplication.shared.applicationState == .background else { return }
        // XCTest keeps this process running, as perform() would while executing. This tests the setter only,
        // not whether a detached task would survive after perform() returns.
        let backgroundTask = UIApplication.shared.beginBackgroundTask(withName: "HybridNativeProbe") {
            log.notice("HybridNativeProbe background assertion expired")
        }
        defer {
            if backgroundTask != .invalid { UIApplication.shared.endBackgroundTask(backgroundTask) }
        }
        log.notice("HybridNativeProbe background validTask=\(backgroundTask != .invalid, privacy: .public)")
        screen.brightness = 0.35
        log.notice("HybridNativeProbe requested=0.35 sceneActive=\(ScreenBrightness.screen != nil, privacy: .public)")
        try await Task.sleep(for: .seconds(1))
        log.notice("HybridNativeProbe selfRead=\(screen.brightness, privacy: .public) (not independent)")
        screen.brightness = original
        log.notice("HybridNativeProbe restoreRequested=\(original, privacy: .public)")
        try await Task.sleep(for: .seconds(1))
    }
}
