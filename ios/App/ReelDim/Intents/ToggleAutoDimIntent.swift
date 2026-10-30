import AppIntents
import ReelDimCore
import ReelDimEngine
import WidgetKit

/// The widget's only write: flip the same `enabled` setting the app uses, through the reducer.
/// Turning it off still leaves the exit/restore path available (FR-11).
struct ToggleAutoDimIntent: AppIntent {
    static let title: LocalizedStringResource = "자동 밝기 낮추기"
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        guard let engine = try? Engine.requireShared() else { return .result() }
        do {
            guard let state = (try? engine.store.loadState()) ?? nil,
                  state.installationId == engine.installationId else { return .result() }
            _ = engine.dispatch(.settingsChanged(SettingsPatch(enabled: !state.settings.enabled)),
                                actuator: .shortcut(observed: nil))
        } catch {
            // Leave the ledger untouched; the next timeline read shows the real state.
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
