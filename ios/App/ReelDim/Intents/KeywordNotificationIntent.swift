import AppIntents
import Foundation
import ReelDimCore
import ReelDimEngine

/// Proof that an app's notification automation has reached MolReel at least once. Keyed by target id.
enum NotifyConnection {
    static func key(_ targetId: String) -> String { "N:\(targetId)" }
}

/// Legacy 2-file compatibility intent kept for any existing `Notify-*` shortcut; delegates to `DimDecider`.
/// Ignores `rawTrigger` (S9) and never logs notification text.
struct RecordKeywordNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "키워드 알림 확인"
    static let description = IntentDescription("설정한 키워드가 포함된 알림이 왔는지 기기 안에서만 확인해요.")
    static let openAppWhenRun = false

    @Parameter(title: "앱") var appId: String
    @Parameter(title: "제목") var notifTitle: String?
    @Parameter(title: "부제") var notifSubtitle: String?
    @Parameter(title: "본문") var notifBody: String?
    @Parameter(title: "알림 앱") var notifApp: String?
    @Parameter(title: "원본") var rawTrigger: String?

    func perform() async throws -> some IntentResult {
        guard let engine = try? Engine.requireShared(),
              let state = (try? engine.store.loadState()) ?? nil,
              state.installationId == engine.installationId else {
            return .result()
        }
        let targetId = TargetCatalog.targetId(forBundleId: appId)
        let now = ProFile.now
        AppRulesFile.migrateLegacyAwayOnly(settings: state.settings, nowMs: now)
        let pro = ProFile.update { p -> ProState in
            _ = p.see(now)
            return p
        }
        _ = AppRulesFile.updateStrict { rules in
            _ = DimDecider.decide(
                event: .notify,
                targetId: targetId,
                texts: [notifTitle, notifSubtitle, notifBody],
                settings: state.settings,
                pro: pro,
                rules: &rules,
                nowMs: now
            )
        }
        if state.target(targetId) != nil {
            let key = NotifyConnection.key(targetId)
            if ((try? engine.store.automationRuns()) ?? [:])[key] == nil {
                try? engine.store.recordAutomationRun(key, ok: true, wallMs: SystemClock.wallMs())
            }
        }
        automationTrace.notice("MolReelTrace keywordNotify app=\(appId, privacy: .public)")
        return .result()
    }
}
