import Foundation
import Testing
@testable import ReelDimCore

private let t0 = 1_800_000_000_000

private func makeSettings(_ ids: [String], enabled: Bool = true) -> Settings {
    var s = Settings()
    s.enabled = enabled
    s.targets = ids.map { Target(id: $0, entry: true) }
    return s
}

private func proOwned(place: Place = .unknown) -> ProState {
    var p = ProState()
    p.owned = true
    p.place = place
    return p
}

@Suite struct DimDeciderTests {
    @Test func openModeDimsAndUndimsAndProtectsManualWhitePoint() {
        let s = makeSettings(["a"])
        let p = proOwned()
        var rules = AppRulesState()

        // Closing before MolReel dimmed does not touch the user's manual White Point.
        let unprimedClose = DimDecider.decide(event: .close, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0)
        #expect(unprimedClose == .none)

        let opened = DimDecider.decide(event: .open, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 1_000)
        #expect(opened == .dim)
        #expect(rules.activeDimmedTargetId == "a")

        let closed = DimDecider.decide(event: .close, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 2_000)
        #expect(closed == .undim)
        #expect(rules.activeDimmedTargetId == nil)

        // Second close does nothing.
        let secondClose = DimDecider.decide(event: .close, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 3_000)
        #expect(secondClose == .none)
    }

    @Test func keywordUnlimitedTimeConsumesOnce() {
        let s = makeSettings(["x"])
        let p = proOwned(place: .away)
        var rules = AppRulesState(modes: ["x": .keyword], keywordsByTarget: ["x": ["제이", "cdj_studio999"]])

        // No candidate yet -> stays bright.
        let miss = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0)
        #expect(miss == .none)

        // Notification arrives.
        let notified = DimDecider.decide(
            event: .notify,
            targetId: "x",
            texts: ["제이", "오늘 저녁 어때?"],
            settings: s,
            pro: p,
            rules: &rules,
            nowMs: t0 + 1_000
        )
        #expect(notified == .none)
        #expect(rules.candidates.contains("x"))

        // 6 hours later, opening dims once and consumes candidate.
        let sixHours = 6 * 3_600_000
        let firstOpen = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + sixHours)
        #expect(firstOpen == .dim)
        #expect(!rules.candidates.contains("x"))

        let closed = DimDecider.decide(event: .close, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + sixHours + 5_000)
        #expect(closed == .undim)

        // Reopening later without a new notification stays bright.
        let secondOpen = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + sixHours + 8_000)
        #expect(secondOpen == .none)
    }

    @Test func emptyKeywordsFailClosedAndDeletingOneKeywordClearsCandidateWhileAddingPreservesIt() {
        let s = makeSettings(["x"])
        let p = proOwned(place: .away)
        var rules = AppRulesState(modes: ["x": .keyword])

        // Empty keywords cannot arm.
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["hello"], settings: s, pro: p, rules: &rules, nowMs: t0)
        #expect(rules.candidates.isEmpty)

        // Add two keywords and match Alice.
        rules.setKeywords(targetId: "x", keywords: ["Alice", "Bob"])
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["Alice sent a message"], settings: s, pro: p, rules: &rules, nowMs: t0 + 100)
        #expect(rules.candidates.contains("x"))

        // Adding Charlie keeps pending candidate.
        rules.addKeyword(targetId: "x", raw: "Charlie")
        #expect(rules.candidates.contains("x"))

        // Deleting Alice (while Bob and Charlie remain) clears pending candidate (P5).
        rules.removeKeyword(targetId: "x", raw: "Alice")
        #expect(!rules.candidates.contains("x"))

        let openAfterDelete = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 500)
        #expect(openAfterDelete == .none)
    }

    @Test func keywordAtHomeIgnoredAndConsumedForProOnlyAndBlockedWithoutPro() {
        let s = makeSettings(["x"])
        let proAway = proOwned(place: .away)
        let proHome = proOwned(place: .home)
        var rules = AppRulesState(modes: ["x": .keyword], keywordsByTarget: ["x": ["제이"]])

        // Notification arrives while away, user comes home, opens X at home -> ignored AND consumed (A1).
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: proAway, rules: &rules, nowMs: t0)
        #expect(rules.candidates.contains("x"))

        let openAtHome = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: proHome, rules: &rules, nowMs: t0 + 1_000)
        #expect(openAtHome == .none)
        #expect(!rules.candidates.contains("x"))

        // Going back outside doesn't ghost-dim from the already-consumed notification.
        let openLaterAway = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: proAway, rules: &rules, nowMs: t0 + 2_000)
        #expect(openLaterAway == .none)

        // Notification arrives at home, NOT opened at home, then user leaves home -> dims outside!
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: proHome, rules: &rules, nowMs: t0 + 3_000)
        #expect(rules.candidates.contains("x"))
        let openAfterLeaving = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: proAway, rules: &rules, nowMs: t0 + 4_000)
        #expect(openAfterLeaving == .dim)

        // Without Pro, keyword mode does NOT arm or dim even as the only app, and any stale candidate is cleared.
        _ = DimDecider.decide(event: .close, targetId: "x", settings: s, pro: proAway, rules: &rules, nowMs: t0 + 5_000)
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: proAway, rules: &rules, nowMs: t0 + 5_500)
        #expect(rules.candidates.contains("x"))
        var expired = ProState()
        expired.place = .away
        let openAfterExpiry = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: expired, rules: &rules, nowMs: t0 + 6_000)
        #expect(openAfterExpiry == .none)
        #expect(!rules.candidates.contains("x"))

        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: expired, rules: &rules, nowMs: t0 + 7_000)
        #expect(!rules.candidates.contains("x"))
        let openFree = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: expired, rules: &rules, nowMs: t0 + 8_000)
        #expect(openFree == .none)
    }

    @Test func notificationWhileForegroundStillRecordsNextOpen() {
        let s = makeSettings(["x"])
        let p = proOwned(place: .away)
        var rules = AppRulesState(modes: ["x": .keyword], keywordsByTarget: ["x": ["제이"]])

        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: p, rules: &rules, nowMs: t0)
        let firstOpen = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 1_000)
        #expect(firstOpen == .dim)

        // Another notification arrives while X is already open -> recorded for the next open (A2 policy).
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: p, rules: &rules, nowMs: t0 + 2_000)
        #expect(rules.candidates.contains("x"))
        _ = DimDecider.decide(event: .close, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 3_000)
        let nextOpen = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 10_000)
        #expect(nextOpen == .dim)
    }

    @Test func notifyIgnoredWhenMasterOrAppOffOrLocked() {
        var s = makeSettings(["onlyKw", "secondKw"])
        let free = ProState()
        var rules = AppRulesState(
            modes: ["onlyKw": .keyword, "secondKw": .keyword],
            keywordsByTarget: ["onlyKw": ["제이"], "secondKw": ["제이"]]
        )

        // Free user has every keyword app locked (even when first/only).
        _ = DimDecider.decide(event: .notify, targetId: "onlyKw", texts: ["제이"], settings: s, pro: free, rules: &rules, nowMs: t0)
        #expect(!rules.candidates.contains("onlyKw"))
        _ = DimDecider.decide(event: .notify, targetId: "secondKw", texts: ["제이"], settings: s, pro: free, rules: &rules, nowMs: t0 + 1)
        #expect(!rules.candidates.contains("secondKw"))

        let pro = proOwned(place: .away)
        // Master OFF ignores notifications even with Pro.
        s.enabled = false
        _ = DimDecider.decide(event: .notify, targetId: "onlyKw", texts: ["제이"], settings: s, pro: pro, rules: &rules, nowMs: t0 + 2)
        #expect(!rules.candidates.contains("onlyKw"))

        // App OFF ignores notifications even with Pro.
        s.enabled = true
        s.targets[0].entry = false
        _ = DimDecider.decide(event: .notify, targetId: "onlyKw", texts: ["제이"], settings: s, pro: pro, rules: &rules, nowMs: t0 + 3)
        #expect(!rules.candidates.contains("onlyKw"))
    }

    @Test func iconTapGraceConsumedByOpenAndClearedByClose() {
        let s = makeSettings(["x"])
        let p = proOwned(place: .away)
        var rules = AppRulesState(modes: ["x": .keyword], keywordsByTarget: ["x": ["제이"]])

        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: p, rules: &rules, nowMs: t0)
        let iconOpen = DimDecider.decide(event: .icon, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 1_000)
        #expect(iconOpen == .dim)
        #expect(!rules.candidates.contains("x"))
        #expect(rules.iconGrace != nil)

        // System open trigger fires 1s later -> allowed once and consumes grace.
        let systemOpen = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 2_000)
        #expect(systemOpen == .dim)
        #expect(rules.iconGrace == nil)

        // Close at t+3s, reopen at t+5s -> stays bright (A7).
        let closed = DimDecider.decide(event: .close, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 3_000)
        #expect(closed == .undim)
        let quickReopen = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 5_000)
        #expect(quickReopen == .none)

        // Even if system open never fired after icon, close clears grace immediately.
        _ = DimDecider.decide(event: .notify, targetId: "x", texts: ["제이"], settings: s, pro: p, rules: &rules, nowMs: t0 + 10_000)
        _ = DimDecider.decide(event: .icon, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 11_000)
        _ = DimDecider.decide(event: .close, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 13_000)
        let reopenWithoutNotification = DimDecider.decide(event: .open, targetId: "x", settings: s, pro: p, rules: &rules, nowMs: t0 + 15_000)
        #expect(reopenWithoutNotification == .none)
    }

    @Test func awayAndKeywordNeedProWhileOpenKeepsFreeSlotAndCloseStillUndims() {
        let s = makeSettings(["kwApp", "awayApp", "openApp"])
        var rules = AppRulesState(
            modes: ["kwApp": .keyword, "awayApp": .away],
            keywordsByTarget: ["kwApp": ["제이"]]
        )

        // Pro dim inside keyword app, then Pro expires before closing -> close MUST still undim.
        _ = DimDecider.decide(event: .notify, targetId: "kwApp", texts: ["제이"], settings: s, pro: proOwned(place: .away), rules: &rules, nowMs: t0)
        #expect(DimDecider.decide(event: .open, targetId: "kwApp", settings: s, pro: proOwned(place: .away), rules: &rules, nowMs: t0 + 1) == .dim)

        let free = ProState()
        #expect(DimDecider.decide(event: .close, targetId: "kwApp", settings: s, pro: free, rules: &rules, nowMs: t0 + 2) == .undim)
        #expect(rules.activeDimmedTargetId == nil)

        // Expired Pro locks both keyword and away apps and gives the 1 free slot to openApp.
        _ = DimDecider.decide(event: .notify, targetId: "kwApp", texts: ["제이"], settings: s, pro: free, rules: &rules, nowMs: t0 + 3)
        #expect(DimDecider.decide(event: .open, targetId: "kwApp", settings: s, pro: free, rules: &rules, nowMs: t0 + 4) == .none)
        #expect(DimDecider.decide(event: .open, targetId: "awayApp", settings: s, pro: free, rules: &rules, nowMs: t0 + 5) == .none)
        #expect(DimDecider.decide(event: .open, targetId: "openApp", settings: s, pro: free, rules: &rules, nowMs: t0 + 6) == .dim)
    }

    @Test func awayModeNeedsProAndSkipsHome() {
        let s = makeSettings(["awayApp", "openApp"])
        var rules = AppRulesState(modes: ["awayApp": .away])

        // Pro with unknown/away dims; home does not.
        #expect(DimDecider.decide(event: .open, targetId: "awayApp", settings: s, pro: proOwned(place: .unknown), rules: &rules, nowMs: t0) == .dim)
        #expect(DimDecider.decide(event: .close, targetId: "awayApp", settings: s, pro: proOwned(place: .unknown), rules: &rules, nowMs: t0 + 1) == .undim)
        #expect(DimDecider.decide(event: .open, targetId: "awayApp", settings: s, pro: proOwned(place: .home), rules: &rules, nowMs: t0 + 2) == .none)
        #expect(DimDecider.decide(event: .open, targetId: "awayApp", settings: s, pro: proOwned(place: .away), rules: &rules, nowMs: t0 + 3) == .dim)

        // Expired Pro locks AWAY app and lets openApp keep the 1 free slot (A3).
        let free = ProState()
        #expect(DimDecider.decide(event: .open, targetId: "awayApp", settings: s, pro: free, rules: &rules, nowMs: t0 + 4) == .none)
        #expect(DimDecider.decide(event: .open, targetId: "openApp", settings: s, pro: free, rules: &rules, nowMs: t0 + 5) == .dim)
    }

    @Test func closeAlwaysUndimsDimmedAppEvenAfterArrivingHomeExpiringOrDisabling() {
        var s = makeSettings(["awayApp"])
        var rules = AppRulesState(modes: ["awayApp": .away])
        let opened = DimDecider.decide(event: .open, targetId: "awayApp", settings: s, pro: proOwned(place: .away), rules: &rules, nowMs: t0)
        #expect(opened == .dim)

        // User arrives home, Pro expires, master turns OFF, and app is removed before closing awayApp.
        s.enabled = false
        s.targets = []
        let freeHome = ProState()
        let closed = DimDecider.decide(event: .close, targetId: "awayApp", settings: s, pro: freeHome, rules: &rules, nowMs: t0 + 1_000)
        #expect(closed == .undim)
        #expect(rules.activeDimmedTargetId == nil)
    }

    @Test func directSwitchBetweenDimmedAndNonDimmedAppPreservesCleanup() {
        let s = makeSettings(["a", "b"])
        let p = proOwned(place: .away)
        var rules = AppRulesState(modes: ["b": .keyword], keywordsByTarget: ["b": ["제이"]])

        // Dim inside a, then open non-dimmed b -> b answers .none without overwriting activeDimmedTargetId.
        #expect(DimDecider.decide(event: .open, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0) == .dim)
        #expect(DimDecider.decide(event: .open, targetId: "b", settings: s, pro: p, rules: &rules, nowMs: t0 + 10) == .none)
        #expect(rules.activeDimmedTargetId == "a")
        // Late close of a STILL undims!
        #expect(DimDecider.decide(event: .close, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 20) == .undim)

        // Now dim inside a, then switch to dimmed b -> activeDimmedTargetId moves to b, so late close of a returns .none!
        #expect(DimDecider.decide(event: .open, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 30) == .dim)
        _ = DimDecider.decide(event: .notify, targetId: "b", texts: ["제이"], settings: s, pro: p, rules: &rules, nowMs: t0 + 35)
        #expect(DimDecider.decide(event: .open, targetId: "b", settings: s, pro: p, rules: &rules, nowMs: t0 + 40) == .dim)
        #expect(rules.activeDimmedTargetId == "b")
        #expect(DimDecider.decide(event: .close, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 50) == .none)
        #expect(DimDecider.decide(event: .close, targetId: "b", settings: s, pro: p, rules: &rules, nowMs: t0 + 60) == .undim)
    }

    @Test func legacyOpenDoesNotSetActiveDimmedTargetId() {
        let s = makeSettings(["a"])
        let p = proOwned()
        var rules = AppRulesState()

        #expect(DimDecider.decide(event: .legacyOpen, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0) == .dim)
        #expect(rules.activeDimmedTargetId == nil)
    }

    @Test func migrateAwayOnlyTransfersOnlyActiveProUsers() {
        var s = makeSettings(["a", "b"])
        s.targets[1].entry = false

        var pro = proOwned()
        pro.awayOnly = true
        var rules = AppRulesState()
        let migratedPro = rules.migrateAwayOnly(pro: &pro, settings: s, nowMs: t0)
        #expect(migratedPro)
        #expect(!pro.awayOnly)
        #expect(rules.mode(for: "a") == .away)
        #expect(rules.mode(for: "b") == .away)

        var expired = ProState()
        expired.awayOnly = true
        var freeRules = AppRulesState()
        let migratedFree = freeRules.migrateAwayOnly(pro: &expired, settings: s, nowMs: t0)
        #expect(migratedFree)
        #expect(!expired.awayOnly)
        #expect(freeRules.mode(for: "a") == .open)
        #expect(freeRules.mode(for: "b") == .open)
    }

    @Test func settingSameKeywordModePreservesPendingCandidateOnAddition() {
        let s = makeSettings(["a"])
        let p = proOwned(place: .away)
        var rules = AppRulesState()
        rules.setMode(targetId: "a", mode: .keyword)
        rules.setKeywords(targetId: "a", keywords: ["Alice"])

        #expect(DimDecider.decide(event: .notify, targetId: "a", texts: ["Alice"], settings: s, pro: p, rules: &rules, nowMs: t0) == .none)
        #expect(rules.candidates.contains("a"))

        // Saving pure keyword addition re-applies .keyword mode before updating keywords; candidate must remain.
        rules.setMode(targetId: "a", mode: .keyword)
        rules.setKeywords(targetId: "a", keywords: ["Alice", "Bob"])
        #expect(rules.candidates.contains("a"))
        #expect(DimDecider.decide(event: .open, targetId: "a", settings: s, pro: p, rules: &rules, nowMs: t0 + 1_000) == .dim)
    }
}
