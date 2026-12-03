import AppIntents
import ReelDimCore
import ReelDimEngine

/// Proof that an app's own shortcut has reached MolReel at least once. Keyed by target id, never by bundle id
/// (Instagram's differ), and kept in the existing setup-evidence table so no schema changes.
enum LauncherConnection {
    static func key(_ targetId: String) -> String { "L:\(targetId)" }
}

/// The one question an app's shortcut asks MolReel before turning the filter on: 1 = dim, 0 = leave it.
/// It never reads or writes brightness. An unreadable store answers 1 so the core feature keeps working.
struct DimSwitchIntent: AppIntent {
    static let title: LocalizedStringResource = "화면 어둡게"
    static let description = IntentDescription("화면을 어둡게 할지 정해요.")
    static let openAppWhenRun = false

    @Parameter(title: "앱") var appId: String

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        var answer = 1.0
        if let engine = try? Engine.requireShared(),
           let state = (try? engine.store.loadState()) ?? nil,
           state.installationId == engine.installationId {
            let targetId = TargetCatalog.targetId(forBundleId: appId)
            // The paid rule lives here and nowhere else: whatever switched an app on (the list, the widget),
            // an app beyond the free one answers "leave it" until Pro is active.
            let now = ProFile.now
            answer = ProFile.update { pro in
                _ = pro.see(now)
                return pro.dims(state.settings, targetId: targetId, at: now)
            } ? 1 : 0
            // Written once, only for an app in the list, and never allowed to change the answer. The store call alone
            // is used: it skips the readiness re-evaluation that the engine's own recorder would run before dimming.
            let key = LauncherConnection.key(targetId)
            if state.target(targetId) != nil, ((try? engine.store.automationRuns()) ?? [:])[key] == nil {
                try? engine.store.recordAutomationRun(key, ok: true, wallMs: SystemClock.wallMs())
            }
        }
        automationTrace.notice("MolReelTrace dimSwitch app=\(appId, privacy: .public) answer=\(answer, privacy: .public)")
        // Here and not in a later task: once the shortcut has its answer the app is suspended within moments.
        if GuideNotice.owed { await GuideNotice.notifyIfInBackground() }
        return .result(value: answer)
    }
}
