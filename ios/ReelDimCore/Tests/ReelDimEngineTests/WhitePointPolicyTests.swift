import Testing
@testable import ReelDimCore
import ReelDimEngine

/// The reduce-white-point path has no baseline and no recovery: every run answers an explicit on/off.
struct WhitePointPolicyTests {
    private func makeSettings(entry: Bool = true, notification: Bool = true, enabled: Bool = true) -> Settings {
        var settings = Settings()
        settings.enabled = enabled
        settings.bannerVisibleMs = 7_000
        settings.targets = [Target(id: "com.example.app", label: "App", entry: entry, notification: notification)]
        return settings
    }

    @Test func enteringAnEntryTargetTurnsOn() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1")
        let answer = WhitePointPolicy.decide(&snapshot, settings: makeSettings(), event: .app,
                                             targetId: "com.example.app", at: 1_000)
        #expect(answer == WhitePointPolicy.turnOn)
        #expect(snapshot.activeTarget == "com.example.app")
    }

    @Test func leavingClearsTheEntryAndBannerHold() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1")
        let settings = makeSettings()
        _ = WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                    targetId: "com.example.app", at: 1_000)
        #expect(snapshot.holds.count == 1)
        let answer = WhitePointPolicy.decide(&snapshot, settings: settings, event: .app,
                                             targetId: nil, at: 1_500)
        #expect(answer == WhitePointPolicy.turnOff)
        #expect(snapshot.activeTarget == nil)
        #expect(snapshot.holds.isEmpty)
    }

    @Test func bannerEndsWhenTheHoldExpires() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1")
        let settings = makeSettings(entry: false)
        let on = WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                         targetId: "com.example.app", at: 1_000)
        #expect(on == WhitePointPolicy.turnOn)
        let stillOn = WhitePointPolicy.decide(&snapshot, settings: settings, event: .wake,
                                              targetId: nil, at: 7_900)
        #expect(stillOn == WhitePointPolicy.turnOn)
        let off = WhitePointPolicy.decide(&snapshot, settings: settings, event: .wake,
                                          targetId: nil, at: 8_001)
        #expect(off == WhitePointPolicy.turnOff)
        #expect(snapshot.holds.isEmpty)
    }

    @Test func notificationForAnEntryOnlyTargetDoesNothing() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1")
        let answer = WhitePointPolicy.decide(&snapshot, settings: makeSettings(notification: false), event: .notification,
                                             targetId: "com.example.app", at: 1_000)
        #expect(answer == WhitePointPolicy.turnOff)
        #expect(snapshot.holds.isEmpty)
    }

    @Test func disabledClearsEverything() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1", activeTarget: "com.example.app",
                                          holds: [WhitePointHold(targetId: "com.example.app", expiresAt: 9_000)])
        let answer = WhitePointPolicy.decide(&snapshot, settings: makeSettings(enabled: false), event: .wake,
                                             targetId: nil, at: 1_000)
        #expect(answer == WhitePointPolicy.turnOff)
        #expect(snapshot.activeTarget == nil)
        #expect(snapshot.holds.isEmpty)
    }

    @Test func rebootVoidsEveryLease() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1", activeTarget: "com.example.app",
                                          holds: [WhitePointHold(targetId: "com.example.app", expiresAt: 9_000)])
        snapshot.advanceBoot("boot-2")
        #expect(snapshot.activeTarget == nil)
        #expect(snapshot.holds.isEmpty)
        #expect(snapshot.shouldEnable(settings: makeSettings()) == false)
    }

    @Test func repeatedRunsAreIdempotent() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1")
        let settings = makeSettings()
        let first = WhitePointPolicy.decide(&snapshot, settings: settings, event: .app,
                                            targetId: "com.example.app", at: 1_000)
        let second = WhitePointPolicy.decide(&snapshot, settings: settings, event: .app,
                                             targetId: "com.example.app", at: 1_100)
        #expect(first == WhitePointPolicy.turnOn)
        #expect(second == WhitePointPolicy.turnOn)
    }

    @Test func removingTheTargetTurnsOff() {
        var snapshot = WhitePointSnapshot(bootId: "boot-1", activeTarget: "com.example.app")
        var updated = makeSettings()
        updated.targets = []
        let answer = WhitePointPolicy.decide(&snapshot, settings: updated, event: .wake,
                                             targetId: nil, at: 1_000)
        #expect(answer == WhitePointPolicy.turnOff)
    }
}
