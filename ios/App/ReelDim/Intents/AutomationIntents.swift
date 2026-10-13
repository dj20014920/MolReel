import AppIntents
import Foundation
import ReelDimCore
import ReelDimEngine

// App-defined actions called from Shortcuts automations A/B/C (01 §6.6, shortcuts/README.md).
// None of them opens the app: bringing ReelDim to the front would itself look like leaving Instagram.

enum BrightnessInputUnit: String, AppEnum {
    case fraction, percent
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "밝기 단위" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.fraction: "0–1", .percent: "0–100 (%)"]
    }
}

/// Never guess units: 1 means either 100% or 1%, depending on the explicitly selected unit.
func normalizedBrightness(_ value: Double, unit: BrightnessInputUnit = .fraction) -> Double {
    let maximum = unit == .fraction ? 1.0 : 100.0
    guard value.isFinite, (0...maximum).contains(value) else { return .nan }
    return unit == .fraction ? value : value / 100
}

private func requireCommit(_ result: EngineResult) throws {
    guard result.didCommit else {
        throw NSError(domain: "ReelDim", code: 1, userInfo: [NSLocalizedDescriptionKey:
            String(localized: "복구 기록을 저장하지 못했습니다. 밝기를 변경하지 말고 ReelDim 앱에서 상태를 확인하세요.")])
    }
}

struct RecordReelCandidateIntent: AppIntent {
    static let title: LocalizedStringResource = "릴스 알림 기록"
    static let description = IntentDescription("자동화 A에서 실행합니다. 밝기는 바꾸지 않고, 방금 릴스 알림이 왔다는 사실과 시각만 기록합니다.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        let engine = try Engine.requireShared()
        try requireCommit(engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil)))
        engine.recordAutomationRun(Setup.automationA.rawValue)
        return .result()
    }
}

struct BeginInstagramEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "Instagram 진입 처리"
    static let description = IntentDescription("자동화 B에서 실행합니다. 45초 안에 기록된 릴스 알림이 있으면 작업 토큰을, 없으면 빈 값을 돌려줍니다.")
    static let openAppWhenRun = false

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let result = engine.dispatch(.instagramEntryObserved,
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)),
                                     instagramForegroundAtStart: true)
        try requireCommit(result)
        engine.recordAutomationRun(Setup.automationB.rawValue)
        return .result(value: result.pendingOpId ?? "")
    }
}

struct BeginInstagramExitIntent: AppIntent {
    static let title: LocalizedStringResource = "Instagram 이탈 처리"
    static let description = IntentDescription("자동화 C에서 실행합니다. 이 앱이 낮춘 밝기가 그대로 남아 있을 때만 복구 작업 토큰을 돌려줍니다. 기능이 꺼져 있어도 정리는 합니다.")
    static let openAppWhenRun = false

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let result = engine.dispatch(.instagramExitObserved,
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)),
                                     instagramForegroundAtStart: false)
        try requireCommit(result)
        engine.recordAutomationRun(Setup.automationC.rawValue)
        return .result(value: result.pendingOpId ?? "")
    }
}

struct ValidateOperationIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 변경 확인"
    static let description = IntentDescription("밝기를 설정하기 직전에 실행합니다. 아직 유효한 작업이면 설정할 밝기(0~1)를, 취소된 작업이면 -1을 돌려줍니다.")
    static let openAppWhenRun = false

    @Parameter(title: "작업 토큰")
    var token: String?

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        guard let token, !token.isEmpty else { return .result(value: -1) }
        let engine = try Engine.requireShared()
        return .result(value: engine.validate(opId: token) ?? -1)
    }
}

struct AcknowledgeOperationIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 변경 결과 보고"
    static let description = IntentDescription("밝기를 설정한 뒤 다시 읽은 화면 밝기를 보고합니다. 설정이 실제로 적용됐는지는 이 값으로만 판단합니다.")
    static let openAppWhenRun = false

    @Parameter(title: "작업 토큰")
    var token: String?

    @Parameter(title: "설정 후 화면 밝기")
    var observedBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard let token, !token.isEmpty else { return .result(value: "") }
        let engine = try Engine.requireShared()
        let result = engine.acknowledge(opId: token, observed: normalizedBrightness(observedBrightness, unit: brightnessUnit))
        try requireCommit(result)
        // When Instagram was left while the dim was in flight, the restore token comes back for the same Shortcut.
        return .result(value: result.pendingOpId ?? "")
    }
}

struct GetAutomationStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "ReelDim 상태 가져오기"
    static let description = IntentDescription("이 앱이 마지막으로 기록한 상태를 돌려줍니다. 단축어 앱의 자동화 설정 자체를 확인한 결과는 아닙니다.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let savedState = try engine.store.loadState()
        let s = savedState ?? RuntimeState(platform: .ios,
                                           installationId: engine.installationId,
                                           epoch: SystemClock.bootEpoch())
        return .result(value: "\(s.label) \(s.readiness.rawValue) \(s.readinessReason ?? "")")
    }
}
