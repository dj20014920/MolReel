import AppIntents
import ReelDimCore
import ReelDimEngine
import WidgetKit

/// Per-app switch in the widget: the app's shortcut asks MolReel before dimming, and the answer follows
/// `entry`. The row stays when switched off, so the app list and its shortcut are kept.
struct ToggleWidgetTargetIntent: AppIntent {
    static let title: LocalizedStringResource = "자동 밝기 낮추기"
    static let openAppWhenRun = false
    /// The raw target id is a widget implementation detail; keep it out of the Shortcuts action list.
    static let isDiscoverable = false

    @Parameter(title: "앱")
    var targetId: String

    init() {}

    init(targetId: String) {
        self.targetId = targetId
    }

    func perform() async throws -> some IntentResult {
        guard let engine = try? Engine.requireShared() else { return .result() }
        do {
            guard let state = try engine.store.loadState(),
                  state.installationId == engine.installationId else { return .result() }
            var targets = state.settings.targets
            guard let index = targets.firstIndex(where: { $0.id == targetId }) else { return .result() }
            let turningOff = targets[index].entry
            if turningOff {
                targets[index].entry = false
                targets[index].notification = false
                targets[index].verifiedWording = false
            } else {
                // Every app has one behavior: dim when opened. Banner dimming no longer exists.
                targets[index].entry = true
                targets[index].notification = false
            }
            _ = engine.dispatch(.settingsChanged(SettingsPatch(targets: targets)),
                                actuator: .shortcut(observed: nil))
            if turningOff {
                AppRulesFile.update { $0.clearPending(targetId: targetId) }
            }
            engine.reevaluateReadiness()
        } catch {
            // Leave the ledger untouched; the next timeline read shows the real state.
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
