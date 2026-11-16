import AppIntents
import ReelDimCore
import ReelDimEngine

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
            answer = state.settings.dims(targetId: TargetCatalog.targetId(forBundleId: appId)) ? 1 : 0
        }
        automationTrace.notice("MolReelTrace dimSwitch app=\(appId, privacy: .public) answer=\(answer, privacy: .public)")
        return .result(value: answer)
    }
}
