import AppIntents
import ReelDimCore
import WidgetKit

/// The "going out" shortcut hands over the current media volume and gets back the volume to set:
/// 0 when the user asked for quiet outside, -1 to leave it alone. MolReel never changes the volume itself.
struct LeaveHomeIntent: AppIntent {
    static let title: LocalizedStringResource = "외출할 때"
    static let description = IntentDescription("외출한 것을 MolReel에 알려요.")
    static let openAppWhenRun = false

    @Parameter(title: "지금 음량") var volume: Double

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        let now = ProFile.now
        let answer = ProFile.update { $0.leaveHome(volume: volume, at: now) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(value: answer)
    }
}

/// The "arrived home" shortcut gets back the volume from before leaving, or -1 when there is nothing to put back.
struct ArriveHomeIntent: AppIntent {
    static let title: LocalizedStringResource = "집에 올 때"
    static let description = IntentDescription("집에 온 것을 MolReel에 알려요.")
    static let openAppWhenRun = false

    @Parameter(title: "지금 음량") var volume: Double

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        let now = ProFile.now
        let answer = ProFile.update { $0.arriveHome(volume: volume, at: now) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(value: answer)
    }
}

/// Second question of the "going out" shortcut: which phone mode to switch on. 0 = none, 1 = silent mode,
/// 2 = Do Not Disturb (`LeaveMode.code`). The shortcut does the switching; an app cannot.
struct LeavePhoneModeIntent: AppIntent {
    static let title: LocalizedStringResource = "외출할 때 휴대폰 모드"
    static let description = IntentDescription("외출할 때 어떤 모드로 바꿀지 알려 줘요.")
    static let openAppWhenRun = false

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        let now = ProFile.now
        let answer = ProFile.update { $0.leavePhoneMode(at: now) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(value: answer)
    }
}

/// Second question of the "arrived home" shortcut: which phone mode to switch back off, same codes.
struct ArrivePhoneModeIntent: AppIntent {
    static let title: LocalizedStringResource = "집에 올 때 휴대폰 모드"
    static let description = IntentDescription("집에 왔을 때 어떤 모드를 되돌릴지 알려 줘요.")
    static let openAppWhenRun = false

    func perform() async -> some IntentResult & ReturnsValue<Double> {
        let now = ProFile.now
        let answer = ProFile.update { $0.arrivePhoneMode(at: now) }
        WidgetCenter.shared.reloadAllTimelines()
        return .result(value: answer)
    }
}
