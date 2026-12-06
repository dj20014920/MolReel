import AppIntents
import Foundation
import ReelDimCore
import ReelDimEngine

enum UnifiedLauncherConnection {
    static func key(_ targetId: String) -> String { "U:\(targetId)" }
}

/// Unified entry point for all per-app unified shortcuts: returns 0 (no-op), 1 (dim), or 2 (undim).
/// Notification text is inspected strictly on-device and is never saved, logged, or uploaded.
struct DecideDimIntent: AppIntent {
    static let title: LocalizedStringResource = "화면 어둡게 판단"
    static let description = IntentDescription("앱 열기·닫기·알림에 따라 화면을 어둡게 할지 정해요.")
    static let openAppWhenRun = false

    @Parameter(title: "앱") var appId: String
    @Parameter(title: "이벤트") var event: String
    @Parameter(title: "제목") var notifTitle: String?
    @Parameter(title: "부제") var notifSubtitle: String?
    @Parameter(title: "본문") var notifBody: String?

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        let dimEvent = DimEvent(rawValue: event) ?? .open
        guard let engine = try? Engine.requireShared(),
              let state = (try? engine.store.loadState()) ?? nil,
              state.installationId == engine.installationId else {
            return .result(value: DimAction.none.rawValue)
        }

        let targetId = TargetCatalog.targetId(forBundleId: appId)
        let now = ProFile.now
        AppRulesFile.migrateLegacyAwayOnly(settings: state.settings, nowMs: now)
        let pro = ProFile.update { p -> ProState in
            _ = p.see(now)
            return p
        }

        let texts: [String?] = [notifTitle, notifSubtitle, notifBody]
        let outcome = AppRulesFile.updateStrict { rules in
            DimDecider.decide(
                event: dimEvent,
                targetId: targetId,
                texts: texts,
                settings: state.settings,
                pro: pro,
                rules: &rules,
                nowMs: now
            )
        }
        let action: DimAction = (try? outcome.get()) ?? .none

        // Only real automation triggers prove automation connection; manual icon runs do not (S11).
        if state.target(targetId) != nil {
            let unifiedKey = UnifiedLauncherConnection.key(targetId)
            if dimEvent == .open || dimEvent == .close || dimEvent == .notify,
               ((try? engine.store.automationRuns()) ?? [:])[unifiedKey] == nil {
                try? engine.store.recordAutomationRun(unifiedKey, ok: true, wallMs: SystemClock.wallMs())
            }
            switch dimEvent {
            case .open, .close:
                let key = LauncherConnection.key(targetId)
                if ((try? engine.store.automationRuns()) ?? [:])[key] == nil {
                    try? engine.store.recordAutomationRun(key, ok: true, wallMs: SystemClock.wallMs())
                }
            case .notify:
                let key = NotifyConnection.key(targetId)
                if ((try? engine.store.automationRuns()) ?? [:])[key] == nil {
                    try? engine.store.recordAutomationRun(key, ok: true, wallMs: SystemClock.wallMs())
                }
            case .icon, .legacyOpen:
                break
            }
        }

        automationTrace.notice("MolReelTrace decideDim app=\(appId, privacy: .public) event=\(event, privacy: .public) action=\(action.rawValue, privacy: .public)")
        if dimEvent != .notify && GuideNotice.owed {
            await GuideNotice.notifyIfInBackground()
        }
        return .result(value: action.rawValue)
    }
}
