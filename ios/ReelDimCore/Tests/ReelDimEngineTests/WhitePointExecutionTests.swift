import Foundation
import Testing
import ReelDimCore
@testable import ReelDimEngine

struct WhitePointExecutionTests {
    @Test func answersAndProofCommitWithoutBrightnessLedger() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
        let engine = try Engine(storeURL: url, installationId: "local", bootEpoch: { "boot" }, wallMs: { 10_000 })
        var state = RuntimeState(platform: .ios, installationId: "local", epoch: "boot")
        state.settings.targets = [Target(id: "app", label: "App", entry: true, notification: true)]
        try engine.store.saveState(state)
        let on = try engine.evaluateWhitePoint(event: .app, targetId: "app")
        #expect(on.answer == 1)
        #expect(on.deadline == nil)
        #expect(try engine.store.loadState() == state)
        #expect(try engine.store.automationRuns()[WhitePointAutomation.apps] == 10_000)
        #expect(try engine.store.automationRuns()[WhitePointAutomation.wake] == nil)
        let oldEntry = engine.dispatch(.targetEntryObserved(targetId: "app"), actuator: .shortcut(observed: 0.6))
        let oldBanner = engine.beginNotificationWindow(targetId: "app", actuator: .shortcut(observed: 0.6))
        #expect(oldEntry.pendingOpId == nil)
        #expect(oldBanner.pendingOpId == nil)
        #expect(oldBanner.notificationWindowToken == nil)
        #expect(try engine.store.loadState()?.journal.isEmpty == true)
        let off = try engine.evaluateWhitePoint(event: .app, targetId: nil)
        #expect(off.answer == -1)
    }

    @Test func missingSettingsNeverSeedsDefaultTargetsOrProof() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".sqlite")
        defer { for suffix in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: url.path + suffix) } }
        let engine = try Engine(storeURL: url, installationId: "local")
        #expect(throws: (any Error).self) { try engine.evaluateWhitePoint(event: .app, targetId: instagramTargetId) }
        #expect(try engine.store.loadWhitePoint() == nil)
        #expect(try engine.store.automationRuns().isEmpty)
    }

    @Test func delayedAndReplayedBannersDoNotExtendTheirActualLifetime() {
        var settings = Settings()
        settings.targets = [Target(id: "app", label: "App", entry: false, notification: true)]
        var snapshot = WhitePointSnapshot(bootId: "boot")
        #expect(WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                      targetId: "app", at: 4_000, notificationAt: 1_000) == 1)
        #expect(snapshot.holds.first?.expiresAt == 8_000)
        _ = WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                   targetId: "app", at: 6_000, notificationAt: 1_000)
        #expect(snapshot.holds.first?.expiresAt == 8_000)
        #expect(WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                      targetId: "app", at: 9_000, notificationAt: 1_000) == -1)
        #expect(snapshot.holds.isEmpty)
    }

    @Test func anOlderBannerCannotShortenTheNewestDeadline() {
        var settings = Settings()
        settings.targets = [Target(id: "app", label: "App", entry: false, notification: true)]
        var snapshot = WhitePointSnapshot(bootId: "boot")
        _ = WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                   targetId: "app", at: 5_000, notificationAt: 5_000)
        _ = WhitePointPolicy.decide(&snapshot, settings: settings, event: .notification,
                                   targetId: "app", at: 6_000, notificationAt: 1_000)
        #expect(snapshot.holds.first?.expiresAt == 12_000)
    }
}
