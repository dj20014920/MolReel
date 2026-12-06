import AppIntents
import ReelDimCore
import ReelDimEngine

/// Proof that an app's own shortcut automation has reached MolReel at least once. Keyed by target id, never by bundle id
/// (Instagram's differ), and kept in the existing setup-evidence table so no schema changes.
enum LauncherConnection {
    static func key(_ targetId: String) -> String { "L:\(targetId)" }
}

/// Legacy v1.3.1 shortcut entrypoint kept compatible: delegates to `DimDecider` with `.legacyOpen`.
/// Never touches `activeDimmedTargetId` because legacy launchers turn White Point off unconditionally on exit.
struct DimSwitchIntent: AppIntent {
    static let title: LocalizedStringResource = "화면 어둡게"
    static let description = IntentDescription("화면을 어둡게 할지 정해요.")
    static let openAppWhenRun = false

    @Parameter(title: "앱") var appId: String

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        var answer = 0.0
        if let engine = try? Engine.requireShared(),
           let state = (try? engine.store.loadState()) ?? nil,
           state.installationId == engine.installationId {
            let targetId = TargetCatalog.targetId(forBundleId: appId)
            let now = ProFile.now
            AppRulesFile.migrateLegacyAwayOnly(settings: state.settings, nowMs: now)
            let pro = ProFile.update { pro -> ProState in
                _ = pro.see(now)
                return pro
            }
            let outcome = AppRulesFile.updateStrict { rules in
                DimDecider.decide(
                    event: .legacyOpen,
                    targetId: targetId,
                    settings: state.settings,
                    pro: pro,
                    rules: &rules,
                    nowMs: now
                )
            }
            answer = ((try? outcome.get()) == .dim) ? 1.0 : 0.0

            let key = LauncherConnection.key(targetId)
            if state.target(targetId) != nil, ((try? engine.store.automationRuns()) ?? [:])[key] == nil {
                try? engine.store.recordAutomationRun(key, ok: true, wallMs: SystemClock.wallMs())
            }
        }
        automationTrace.notice("MolReelTrace dimSwitch app=\(appId, privacy: .public) answer=\(answer, privacy: .public)")
        if GuideNotice.owed { await GuideNotice.notifyIfInBackground() }
        return .result(value: answer)
    }
}
