import AppIntents
import ReelDimCore
import ReelDimEngine
import WidgetKit

/// Per-app switch in the widget. It uses the app's existing "사용 안 함" state (all triggers off),
/// so the engine, setup proof, and Android target mode keep their single meaning.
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
            if targets[index].isActive {
                targets[index].entry = false
                targets[index].notification = false
                targets[index].verifiedWording = false
            } else {
                // Off forgets which triggers were on; turn back on every one whose shortcut has run here,
                // so off → on does not silently drop the banner trigger.
                let runs = try engine.store.automationRuns()
                let notification = Setup.isSatisfied("T:\(targetId):NOTIFICATION", runs: runs)
                targets[index].notification = notification
                targets[index].entry = Setup.isSatisfied("T:\(targetId):ENTRY", runs: runs) || !notification
            }
            _ = engine.dispatch(.settingsChanged(SettingsPatch(targets: targets)),
                                actuator: .shortcut(observed: nil))
            engine.reevaluateReadiness()
        } catch {
            // Leave the ledger untouched; the next timeline read shows the real state.
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
