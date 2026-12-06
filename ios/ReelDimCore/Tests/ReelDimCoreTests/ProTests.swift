import Foundation
import Testing
@testable import ReelDimCore

private let day = 86_400_000
private let t0 = 1_800_000_000_000

private func settings(_ ids: [String], enabled: Bool = true) -> Settings {
    var s = Settings()
    s.enabled = enabled
    s.targets = ids.map { Target(id: $0, entry: true) }
    return s
}

@Suite struct ProEntitlement {
    @Test func freeKeepsOnlyOneApp() {
        let pro = ProState()
        let s = settings(["a", "b", "c"])
        #expect(pro.dims(s, targetId: "a", at: t0))
        #expect(!pro.dims(s, targetId: "b", at: t0))
        #expect(pro.locked(s, targetId: "b", at: t0))
        #expect(!pro.locked(s, targetId: "a", at: t0))
    }

    /// The lock must not depend on whether a waiting app happens to be switched on: every app but the free one needs Pro.
    @Test func withoutProEveryAppButTheFreeOneIsGatedWhetherOnOrOff() {
        let pro = ProState()
        var s = settings(["a", "b", "c"])
        s.targets[2].entry = false
        #expect(!pro.gated(s, targetId: "a", at: t0))
        #expect(pro.gated(s, targetId: "b", at: t0))
        #expect(pro.gated(s, targetId: "c", at: t0))
        // Nothing switched on: the free place is open, so nothing is gated.
        for index in s.targets.indices { s.targets[index].entry = false }
        #expect(!pro.gated(s, targetId: "c", at: t0))
        // With Pro nothing is gated.
        var owned = ProState()
        owned.owned = true
        #expect(!owned.gated(settings(["a", "b"]), targetId: "b", at: t0))
    }

    @Test func freeAppCanBeChosenAndFallsBackWhenSwitchedOff() {
        var pro = ProState()
        pro.freeTargetId = "b"
        var s = settings(["a", "b"])
        #expect(pro.dims(s, targetId: "b", at: t0))
        #expect(!pro.dims(s, targetId: "a", at: t0))
        s.targets[1].entry = false
        #expect(pro.dims(s, targetId: "a", at: t0))
    }

    /// The widget back door: whatever switches on a second app, the answer stays "leave it".
    @Test func switchingOnMoreAppsNeverUnlocksThem() {
        let pro = ProState()
        let s = settings((0..<20).map { "app\($0)" })
        #expect(s.targets.filter { pro.dims(s, targetId: $0.id, at: t0) }.count == 1)
    }

    @Test func trialUnlocksForSevenDaysThenFallsBack() {
        var pro = ProState()
        pro.trialStartedAt = t0
        let s = settings(["a", "b"])
        #expect(pro.dims(s, targetId: "b", at: t0))
        #expect(pro.trialDaysLeft(at: t0) == 7)
        #expect(pro.trialDaysLeft(at: t0 + 6 * day + 1) == 1)
        #expect(pro.dims(s, targetId: "b", at: t0 + 7 * day - 1))
        #expect(!pro.dims(s, targetId: "b", at: t0 + 7 * day))
        #expect(pro.trialDaysLeft(at: t0 + 7 * day) == nil)
        #expect(pro.dims(s, targetId: "a", at: t0 + 30 * day))
    }

    @Test func settingTheClockBackDoesNotReopenTheTrial() {
        var pro = ProState()
        pro.trialStartedAt = t0
        do { let r = pro.see(t0 + 8 * day); #expect(r) }
        #expect(!pro.hasPro(at: t0 + day))
        #expect(pro.trialDaysLeft(at: t0 + day) == nil)
    }

    @Test func purchaseOutlivesTheTrial() {
        var pro = ProState()
        pro.trialStartedAt = t0
        pro.owned = true
        #expect(pro.hasPro(at: t0 + 400 * day))
        #expect(pro.trialDaysLeft(at: t0) == nil)
    }

    @Test func masterAndAppSwitchesStillWin() {
        var pro = ProState()
        pro.owned = true
        #expect(!pro.dims(settings(["a"], enabled: false), targetId: "a", at: t0))
        #expect(!pro.dims(settings(["a"]), targetId: "zz", at: t0))
    }

    @Test func oldFilesDecodeWithDefaults() throws {
        let pro = try JSONDecoder().decode(ProState.self, from: Data(#"{"owned":true,"place":"mars"}"#.utf8))
        #expect(pro.owned && pro.place == .unknown && pro.restoreOnArrive && !pro.muteOnLeave)
    }

    @Test func proOnlyAppsAreLockedWithoutProAndSkippedForFreeSlot() {
        var pro = ProState()
        pro.freeTargetId = "awayApp"
        let s = settings(["awayApp", "keywordApp", "openApp", "secondOpenApp"])
        let proOnly: Set<String> = ["awayApp", "keywordApp"]
        #expect(pro.freeTarget(in: s, excluding: proOnly) == "openApp")
        #expect(!pro.allowsTarget(s, targetId: "awayApp", proOnlyIds: proOnly, at: t0))
        #expect(!pro.allowsTarget(s, targetId: "keywordApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.allowsTarget(s, targetId: "openApp", proOnlyIds: proOnly, at: t0))
        #expect(!pro.allowsTarget(s, targetId: "secondOpenApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.locked(s, targetId: "awayApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.locked(s, targetId: "keywordApp", proOnlyIds: proOnly, at: t0))
        #expect(!pro.locked(s, targetId: "openApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.locked(s, targetId: "secondOpenApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.gated(s, targetId: "awayApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.gated(s, targetId: "keywordApp", proOnlyIds: proOnly, at: t0))
        #expect(!pro.gated(s, targetId: "openApp", proOnlyIds: proOnly, at: t0))
        #expect(pro.gated(s, targetId: "secondOpenApp", proOnlyIds: proOnly, at: t0))

        // If every enabled app is Pro-only, there is no free target slot.
        let onlyProApps = settings(["awayApp", "keywordApp"])
        #expect(pro.freeTarget(in: onlyProApps, excluding: proOnly) == nil)
        #expect(pro.gated(onlyProApps, targetId: "keywordApp", proOnlyIds: proOnly, at: t0))
    }
}

@Suite struct HomeMode {
    private func pro(awayOnly: Bool = false, mute: Bool = false) -> ProState {
        var p = ProState()
        p.owned = true
        p.awayOnly = awayOnly
        p.muteOnLeave = mute
        return p
    }

    @Test func awayOnlyLeavesTheScreenAloneAtHomeOnly() {
        var p = pro(awayOnly: true)
        let s = settings(["a"])
        #expect(p.dims(s, targetId: "a", at: t0))  // unknown place dims
        p.place = .home
        #expect(!p.dims(s, targetId: "a", at: t0))
        p.place = .away
        #expect(p.dims(s, targetId: "a", at: t0))
    }

    @Test func awayOnlyNeedsPro() {
        var p = ProState()
        p.awayOnly = true
        p.place = .home
        #expect(p.dims(settings(["a"]), targetId: "a", at: t0))
    }

    @Test func leavingMutesAndArrivingRestores() {
        var p = pro(mute: true)
        do { let r = p.leaveHome(volume: 0.6, at: t0); #expect(r == 0) }
        #expect(p.place == .away && p.savedVolume == 0.6 && p.lastEvent == .leftMuted)
        do { let r = p.arriveHome(volume: 0, at: t0 + 1); #expect(r == 0.6) }
        #expect(p.place == .home && p.savedVolume == nil && p.lastEvent == .arrivedRestored)
    }

    @Test func repeatedLeaveKeepsTheFirstVolume() {
        var p = pro(mute: true)
        _ = p.leaveHome(volume: 0.6, at: t0)
        do { let r = p.leaveHome(volume: 0, at: t0 + 1); #expect(r == -1) }
        #expect(p.savedVolume == 0.6)
        do { let r = p.arriveHome(volume: 0, at: t0 + 2); #expect(r == 0.6) }
        do { let r = p.arriveHome(volume: 0.6, at: t0 + 3); #expect(r == -1) }
    }

    @Test func volumeRaisedOutsideIsLeftAlone() {
        var p = pro(mute: true)
        _ = p.leaveHome(volume: 0.6, at: t0)
        do { let r = p.arriveHome(volume: 0.3, at: t0 + 1); #expect(r == -1) }
        #expect(p.savedVolume == nil && p.lastEvent == .arrived)
    }

    @Test func muteOffOnlyRecordsThePlace() {
        var p = pro()
        do { let r = p.leaveHome(volume: 0.6, at: t0); #expect(r == -1) }
        #expect(p.place == .away && p.savedVolume == nil && p.lastEvent == .left)
        do { let r = p.arriveHome(volume: 0.6, at: t0 + 1); #expect(r == -1) }
    }

    @Test func alreadySilentIsNotTouchedOrRemembered() {
        var p = pro(mute: true)
        do { let r = p.leaveHome(volume: 0, at: t0); #expect(r == -1) }
        #expect(p.savedVolume == nil)
    }

    @Test func restoreOffForgetsTheVolume() {
        var p = pro(mute: true)
        p.restoreOnArrive = false
        _ = p.leaveHome(volume: 0.6, at: t0)
        do { let r = p.arriveHome(volume: 0, at: t0 + 1); #expect(r == -1) }
        #expect(p.savedVolume == nil)
    }

    @Test func withoutProLeavingDoesNotMuteButArrivingStillGivesTheVolumeBack() {
        var p = ProState()
        p.muteOnLeave = true
        do { let r = p.leaveHome(volume: 0.6, at: t0); #expect(r == -1) }
        p.trialStartedAt = t0
        _ = p.leaveHome(volume: 0.6, at: t0 + 1)
        do { let r = p.arriveHome(volume: 0, at: t0 + 8 * day); #expect(r == 0.6) }
    }
}

@Suite struct LeaveModes {
    private func pro(_ mode: LeaveMode, on: Bool = true) -> ProState {
        var p = ProState()
        p.owned = true
        p.muteOnLeave = on
        p.leaveMode = mode
        return p
    }

    @Test func mediaModeNeverTouchesThePhoneMode() {
        var p = pro(.media)
        do { let r = p.leaveHome(volume: 0.5, at: t0); #expect(r == 0) }
        do { let r = p.leavePhoneMode(at: t0); #expect(r == 0) }
        #expect(p.appliedMode == nil)
        do { let r = p.arrivePhoneMode(at: t0 + 1); #expect(r == 0) }
    }

    @Test(arguments: [LeaveMode.silent, .dnd])
    func aPhoneModeIsSwitchedOnThenTheSameOneOff(_ mode: LeaveMode) {
        var p = pro(mode)
        do { let r = p.leaveHome(volume: 0.5, at: t0); #expect(r == 0) }  // media sound goes off in every mode
        do { let r = p.leavePhoneMode(at: t0); #expect(r == mode.code) }
        #expect(p.appliedMode == mode)
        // The user changes the setting while out: arriving still undoes what was actually switched on.
        p.leaveMode = .media
        do { let r = p.arrivePhoneMode(at: t0 + 1); #expect(r == mode.code) }
        do { let r = p.arrivePhoneMode(at: t0 + 2); #expect(r == 0) }
    }

    @Test func switchedOffOrWithoutProNothingIsAsked() {
        var off = pro(.dnd, on: false)
        do { let r = off.leavePhoneMode(at: t0); #expect(r == 0) }
        var free = ProState()
        free.muteOnLeave = true
        free.leaveMode = .silent
        do { let r = free.leavePhoneMode(at: t0); #expect(r == 0) }
    }

    @Test func restoreOffLeavesThePhoneModeOn() {
        var p = pro(.silent)
        p.restoreOnArrive = false
        _ = p.leavePhoneMode(at: t0)
        do { let r = p.arrivePhoneMode(at: t0 + 1); #expect(r == 0) }
        #expect(p.appliedMode == nil)
    }

    /// A trial that ended while out must not strand the phone in silent mode.
    @Test func arrivingAfterProEndedStillSwitchesTheModeOff() {
        var p = ProState()
        p.trialStartedAt = t0
        p.muteOnLeave = true
        p.leaveMode = .dnd
        _ = p.leavePhoneMode(at: t0 + 1)
        do { let r = p.arrivePhoneMode(at: t0 + 8 * 86_400_000); #expect(r == LeaveMode.dnd.code) }
    }

    @Test func olderFilesDefaultToMediaOnly() throws {
        let p = try JSONDecoder().decode(ProState.self, from: Data(#"{"muteOnLeave":true,"leaveMode":"loud"}"#.utf8))
        #expect(p.muteOnLeave && p.leaveMode == .media && p.appliedMode == nil)
    }
}

