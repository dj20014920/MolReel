import AppIntents
import ReelDimCore
import WidgetKit

/// The widget's "quiet when I go out" switch. It only flips the setting; the chosen mode stays as it is.
/// Without Pro it changes nothing: the tile opens the app's Pro screen instead of running this.
struct ToggleLeaveQuietIntent: AppIntent {
    static let title: LocalizedStringResource = "외출할 때 조용히"
    static let openAppWhenRun = false
    static let isDiscoverable = false

    func perform() async -> some IntentResult {
        let now = ProFile.now
        ProFile.update { pro in
            guard pro.hasPro(at: now) else { return }
            pro.muteOnLeave.toggle()
        }
        WidgetCenter.shared.reloadAllTimelines()
        return .result()
    }
}
