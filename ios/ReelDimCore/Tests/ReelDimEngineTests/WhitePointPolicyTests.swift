import Testing
@testable import ReelDimCore
import ReelDimEngine

struct WhitePointPolicyTests {
    private let app = "com.example.app"

    private func settings(enabled: Bool = true) -> Settings {
        var value = Settings()
        value.enabled = enabled
        value.bannerVisibleMs = 7_000
        value.targets = [Target(id: app, label: "App", entry: true, notification: true)]
        return value
    }

    @Test("1. 고른 앱(앱 열 때 켜짐)이 앞에 있음 → 켬")
    func selectedAppInFront() {
        var state = WhitePointSnapshot(bootId: "boot")
        #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .app, targetId: app, at: 1_000) == 1)
        #expect(state.didEnable)
    }

    @Test("2. 고른 앱에서 나감, 우리가 켰음 → 끔")
    func leaveOwnedApp() {
        var state = WhitePointSnapshot(bootId: "boot", activeTarget: app, didEnable: true)
        #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .app, targetId: nil, at: 1_000) == 0)
        #expect(!state.didEnable)
    }

    @Test("3. 고르지 않은 앱을 열거나 나감, 우리가 켠 적 없음 → 건드리지 않음")
    func unrelatedAppIsUntouched() {
        var state = WhitePointSnapshot(bootId: "boot")
        for target in ["other", nil] {
            #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .app, targetId: target, at: 1_000) == -1)
        }
    }

    @Test("4. 전체 스위치 꺼짐, 우리가 켠 적 없음 → 건드리지 않음")
    func disabledUnownedIsUntouched() {
        var state = WhitePointSnapshot(bootId: "boot")
        #expect(WhitePointPolicy.decide(&state, settings: settings(enabled: false), event: .app, targetId: app, at: 1_000) == -1)
    }

    @Test("5. 전체 스위치 꺼짐, 우리가 켠 채로 남아 있음 → 끔(한 번만)")
    func disabledOwnedTurnsOffOnce() {
        var state = WhitePointSnapshot(bootId: "boot", activeTarget: app, didEnable: true)
        #expect(WhitePointPolicy.decide(&state, settings: settings(enabled: false), event: .app, targetId: app, at: 1_000) == 0)
        #expect(WhitePointPolicy.decide(&state, settings: settings(enabled: false), event: .app, targetId: app, at: 1_100) == -1)
    }

    @Test("6. 알림 유지 중, 고르지 않은 앱으로 이동 → 끔")
    func leaveDuringBanner() {
        var state = WhitePointSnapshot(bootId: "boot")
        _ = WhitePointPolicy.decide(&state, settings: settings(), event: .notification, targetId: app, at: 1_000)
        #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .app, targetId: "other", at: 1_500) == 0)
        #expect(state.holds.isEmpty)
    }

    @Test("7. 알림 유지 중, 고른 앱 안에 있음 → 켬 유지")
    func enterDuringBanner() {
        var state = WhitePointSnapshot(bootId: "boot")
        _ = WhitePointPolicy.decide(&state, settings: settings(), event: .notification, targetId: app, at: 1_000)
        #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .app, targetId: app, at: 1_500) == 1)
        #expect(state.didEnable)
    }

    @Test("8. 알림 유지가 끝남, 고른 앱 안에 있음 → 건드리지 않음")
    func bannerEndsInsideSelectedApp() {
        var state = WhitePointSnapshot(bootId: "boot")
        _ = WhitePointPolicy.decide(&state, settings: settings(), event: .notification, targetId: app, at: 1_000)
        _ = WhitePointPolicy.decide(&state, settings: settings(), event: .app, targetId: app, at: 1_500)
        #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .wake, targetId: nil, at: 7_201) == -1)
        #expect(state.didEnable)
        #expect(state.activeTarget == app)
    }

    @Test("9. 알림 유지가 끝남, 고른 앱 밖 → 끔")
    func bannerEndsOutsideSelectedApp() {
        var state = WhitePointSnapshot(bootId: "boot")
        _ = WhitePointPolicy.decide(&state, settings: settings(), event: .notification, targetId: app, at: 1_000)
        #expect(WhitePointPolicy.decide(&state, settings: settings(), event: .wake, targetId: nil, at: 7_201) == 0)
        #expect(!state.didEnable)
        #expect(state.holds.isEmpty)
    }
}
