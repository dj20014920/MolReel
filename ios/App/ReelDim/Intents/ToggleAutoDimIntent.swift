import AppIntents
import ReelDimCore
import ReelDimEngine
import WidgetKit

/// The widget's master switch: flip the same `enabled` setting the app uses, through the reducer.
/// Off makes every app's shortcut answer "leave it" the next time it asks; leaving an app still restores.
struct ToggleAutoDimIntent: AppIntent {
    static let title: LocalizedStringResource = "자동 밝기 낮추기"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        guard let engine = try? Engine.requireShared() else { return .result() }
        do {
            guard let state = (try? engine.store.loadState()) ?? nil,
                  state.installationId == engine.installationId else { return .result() }
            let nextEnabled = !state.settings.enabled
            _ = engine.dispatch(.settingsChanged(SettingsPatch(enabled: nextEnabled)),
                                actuator: .shortcut(observed: nil))
            if !nextEnabled {
                AppRulesFile.update { $0.clearAllPending() }
            }
        } catch {
            // Leave the ledger untouched; the next timeline read shows the real state.
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
