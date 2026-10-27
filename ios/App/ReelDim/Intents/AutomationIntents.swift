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
            String(localized: "되돌리기 기록을 저장하지 못했어요. 밝기를 바꾸지 말고 MolReel 앱에서 상태를 확인해 주세요.")])
    }
}

struct RecordReelCandidateIntent: AppIntent {
    static let title: LocalizedStringResource = "릴스 알림 기록"
    static let description = IntentDescription("자동화 A에서 실행합니다. 밝기는 바꾸지 않고, 방금 릴스 알림이 왔다는 사실과 시각만 기록합니다.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        let engine = try Engine.requireShared()
        guard engine.currentState().target(instagramTargetId)?.verifiedWording == true else { return .result() }
        try requireCommit(engine.dispatch(.reelCandidateObserved, actuator: .shortcut(observed: nil)))
        engine.recordAutomationRun(Setup.automationA.rawValue)
        return .result()
    }
}

struct BeginInstagramEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "Instagram을 열었을 때"
    static let description = IntentDescription("자동화 B에서 실행해요. 45초 안에 기록된 릴스 알림이 있으면 작업 번호를, 없으면 빈 값을 돌려줘요.")
    static let openAppWhenRun = false

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        guard engine.currentState().target(instagramTargetId)?.verifiedWording == true else { return .result(value: "") }
        // A generic target may be runnable before the separate legacy classifier setup is complete.
        // Never let that global readiness bypass the legacy preset's own proof requirements.
        engine.recordAutomationRun(Setup.automationB.rawValue)
        guard Setup.missing(runs: try engine.store.automationRuns()).isEmpty else { return .result(value: "") }
        let result = engine.dispatch(.instagramEntryObserved,
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)),
                                     instagramForegroundAtStart: true)
        try requireCommit(result)
        engine.recordAutomationRun(Setup.automationB.rawValue)
        return .result(value: result.pendingOpId ?? "")
    }
}

struct BeginInstagramExitIntent: AppIntent {
    static let title: LocalizedStringResource = "Instagram을 나갔을 때"
    static let description = IntentDescription("자동화 C에서 실행해요. 이 앱이 낮춘 밝기가 그대로 남아 있을 때만 되돌릴 작업 번호를 돌려줘요. 기능이 꺼져 있어도 정리는 해요.")
    static let openAppWhenRun = false

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let state = engine.currentState()
        guard state.target(instagramTargetId)?.verifiedWording == true || state.session?.startedBy == .legacyClick else {
            return .result(value: "")
        }
        let result = engine.dispatch(.instagramExitObserved,
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)),
                                     instagramForegroundAtStart: false)
        try requireCommit(result)
        engine.recordAutomationRun(Setup.automationC.rawValue)
        return .result(value: result.pendingOpId ?? "")
    }
}

struct ValidateOperationIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 바꾸기 전에 확인"
    static let description = IntentDescription("밝기를 바꾸기 직전에 실행해요. 아직 쓸 수 있는 작업이면 바꿀 밝기(0~1)를, 취소된 작업이면 -1을 돌려줘요.")
    static let openAppWhenRun = false

    @Parameter(title: "작업 번호")
    var token: String?

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        guard let token, !token.isEmpty else { return .result(value: -1) }
        let engine = try Engine.requireShared()
        return .result(value: engine.validate(token: token) ?? -1)
    }
}

struct AcknowledgeOperationIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 바꾼 결과 알려주기"
    static let description = IntentDescription("밝기를 설정한 뒤 다시 읽은 화면 밝기를 보고합니다. 설정이 실제로 적용됐는지는 이 값으로만 판단합니다.")
    static let openAppWhenRun = false

    @Parameter(title: "작업 번호")
    var token: String?

    @Parameter(title: "설정 후 화면 밝기")
    var observedBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    @Parameter(title: "변경 전 확인한 밝기")
    var validatedBrightness: Double?

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        guard let token, !token.isEmpty else { return .result(value: nil as String?) }
        let engine = try Engine.requireShared()
        if ["MOLREEL_CONNECTION_V1", "MolReel 연결 확인", "MolReel connection check"].contains(token) {
            guard normalizedBrightness(observedBrightness, unit: brightnessUnit).isFinite else { return .result(value: nil as String?) }
            engine.recordAutomationRun("CONNECTION_V1")
            return .result(value: nil as String?)
        }
        if let validatedBrightness, !validatedBrightness.isFinite || !(0...1).contains(validatedBrightness) {
            return .result(value: nil as String?)
        }
        let result = engine.acknowledge(token: token, observed: normalizedBrightness(observedBrightness, unit: brightnessUnit))
        try requireCommit(result)
        // When Instagram was left while the dim was in flight, the restore token comes back for the same Shortcut.
        return .result(value: result.pendingOpId)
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

// MARK: - Multi-target actions

/// Dynamic app picker backed by the targets stored in MolReel. The user adds an app once in the app,
/// then selects it here from the Shortcuts automation editor.
struct TargetEntity: AppEntity, Codable {
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "어둡게 할 앱" }
    static var defaultQuery: TargetEntityQuery { TargetEntityQuery() }

    var id: String
    var label: String

    var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(TargetCatalog.displayName(id: id, fallback: label))")
    }

    init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

struct TargetEntityQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [TargetEntity] {
        let all = Self.all()
        return identifiers.compactMap { id in all.first { $0.id == id } }
    }

    func suggestedEntities() async throws -> [TargetEntity] { Self.all() }

    func defaultResult() async -> TargetEntity? { nil }

    private static func all() -> [TargetEntity] {
        guard let engine = try? Engine.requireShared() else { return [] }
        return engine.currentState().settings.targets.map { TargetEntity(id: $0.id, label: $0.label) }
    }
}

struct BeginTargetEntryIntent: AppIntent {
    static let title: LocalizedStringResource = "앱을 열었어요"
    static let description = IntentDescription("앱 열림 자동화에서 실행합니다. 대상 앱에 들어가면 설정한 밝기로 낮추고, 나가면 되돌릴 준비를 합니다.")
    static let openAppWhenRun = false

    @Parameter(title: "어둡게 할 앱")
    var target: TargetEntity

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let result = engine.dispatch(.targetEntryObserved(targetId: target.id),
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)),
                                     foregroundTargetAtStart: target.id)
        try requireCommit(result)
        engine.recordAutomationRun("T:\(target.id):ENTRY")
        return .result(value: result.pendingOpId ?? "")
    }
}

struct BeginTargetExitIntent: AppIntent {
    static let title: LocalizedStringResource = "앱을 나갔어요"
    static let description = IntentDescription("앱을 닫을 때 자동화에서 써요. 이 앱이 낮춘 밝기가 남아 있으면 되돌려요.")
    static let openAppWhenRun = false

    @Parameter(title: "어둡게 할 앱")
    var target: TargetEntity

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let result = engine.dispatch(.targetExitObserved(targetId: target.id),
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)),
                                     foregroundTargetAtStart: noTarget)
        try requireCommit(result)
        engine.recordAutomationRun("T:\(target.id):EXIT")
        return .result(value: result.pendingOpId ?? "")
    }
}

struct TriggerTargetNotificationIntent: AppIntent {
    static let title: LocalizedStringResource = "알림이 왔어요"
    static let description = IntentDescription("알림 자동화에서 써요. 고른 앱의 알림이 화면에 뜨면 밝기를 낮추고, 알림이 사라질 때 되돌릴 작업 번호를 돌려줘요.")
    static let openAppWhenRun = false

    @Parameter(title: "어둡게 할 앱")
    var target: TargetEntity

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let result = engine.beginNotificationWindow(targetId: target.id,
                                     actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)))
        try requireCommit(result)
        engine.recordAutomationRun("T:\(target.id):NOTIFICATION")
        return .result(value: result.notificationWindowToken ?? "")
    }
}

struct EndNotificationWindowIntent: AppIntent {
    static let title: LocalizedStringResource = "알림이 사라진 뒤"
    static let description = IntentDescription("알림 자동화에서 알림이 보이는 시간만큼 기다린 뒤 써요. 그 알림 작업이 아직 남아 있으면 되돌릴 작업 번호를 돌려줘요.")
    static let openAppWhenRun = false

    @Parameter(title: "알림 작업 번호")
    var token: String?

    @Parameter(title: "현재 화면 밝기")
    var currentBrightness: Double

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        guard let token, !token.isEmpty else { return .result(value: nil as String?) }
        let engine = try Engine.requireShared()
        let result = engine.endNotificationWindow(
            token: token,
            actuator: .shortcut(observed: normalizedBrightness(currentBrightness, unit: brightnessUnit)))
        try requireCommit(result)
        return .result(value: result.pendingOpId)
    }
}

struct GetBannerWindowIntent: AppIntent {
    static let title: LocalizedStringResource = "배너 표시 시간"
    static let description = IntentDescription("알림 배너가 사라질 때까지 기다릴 시간(초)을 돌려줍니다. MolReel 설정에서 바꿀 수 있습니다.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult & ReturnsValue<Int> {
        let engine = try Engine.requireShared()
        let ms = engine.currentState().settings.bannerVisibleMs
        return .result(value: max(1, Int((Double(ms) / 1000.0).rounded())))
    }
}

enum ConfiguredAppEvent: String, AppEnum {
    case entry, exit, notification
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "실행할 때" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.entry: "앱을 열 때", .exit: "앱을 나갈 때", .notification: "알림이 올 때"]
    }
}

/// Setup tokens take the same Shortcuts data-sharing path as real operations, without granting a write.
enum TargetAutomationConnection {
    static func key(_ targetId: String, _ event: String) -> String { "C:\(targetId):\(event.uppercased())" }
    private static let titles = ["entry": ["앱을 열 때", "When opened"],
                                 "exit": ["앱을 나갈 때", "When leaving"],
                                 "notification": ["알림이 올 때", "On notification"]]
    static func token(_ targetId: String, _ event: String) -> String {
        guard let app = TargetCatalog.shared.first(where: { TargetCatalog.targetId(for: $0) == targetId }),
              let titles = titles[event] else { return "" }
        let title = titles[Locale.current.language.languageCode?.identifier == "ko" ? 0 : 1]
        return "\(app.displayName()) · \(title) · MolReel"
    }
    static func decode(_ token: String) -> (id: String, event: String)? {
        let suffix = " · MolReel"
        guard token.hasSuffix(suffix) else { return nil }
        let body = String(token.dropLast(suffix.count))
        guard let divider = body.range(of: " · ", options: .backwards) else { return nil }
        let name = String(body[..<divider.lowerBound])
        let title = String(body[divider.upperBound...])
        guard let event = titles.first(where: { $0.value.contains(title) })?.key else { return nil }
        let apps = TargetCatalog.shared.filter { $0.name == name || $0.nameKo == name }
        guard apps.count == 1 else { return nil }
        return (TargetCatalog.targetId(for: apps[0]), event)
    }
}

struct CompleteAutomationConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "앱 연결 확인 마치기"
    static let openAppWhenRun = false
    @Parameter(title: "연결 번호") var token: String?
    func perform() async throws -> some IntentResult {
        guard let token, let connection = TargetAutomationConnection.decode(token) else { return .result() }
        let engine = try Engine.requireShared()
        guard engine.currentState().target(connection.id) != nil else { return .result() }
        engine.recordAutomationRun(TargetAutomationConnection.key(connection.id, connection.event))
        return .result()
    }
}

/// A harmless first run lets Shortcuts request its data-sharing permissions before any real dim.
struct PrepareAutomationConnectionIntent: AppIntent {
    static let title: LocalizedStringResource = "자동화 연결 확인"
    static let openAppWhenRun = false
    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        guard normalizedBrightness(currentBrightness).isFinite else {
            throw NSError(domain: "ReelDim", code: 2, userInfo: [NSLocalizedDescriptionKey: "화면 밝기를 읽지 못했어요."])
        }
        return .result(value: Locale.current.language.languageCode?.identifier == "ko"
                       ? "MolReel 연결 확인" : "MolReel connection check")
    }
}

/// Publisher-provided automations carry their app binding. No second app picker or action assembly.
struct HandleConfiguredAppIntent: AppIntent {
    static let title: LocalizedStringResource = "선택한 앱 처리"
    static let openAppWhenRun = false
    @Parameter(title: "앱 ID") var appId: String
    @Parameter(title: "실행할 때") var event: ConfiguredAppEvent
    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        let engine = try Engine.requireShared()
        let id = appId == "com.burbn.instagram" ? instagramTargetId : appId
        let state = engine.currentState()
        let runs = try engine.store.automationRuns()
        // Cleanup remains available after a mode change or OFF.
        if event != .exit {
            guard let target = state.target(id),
                  !target.verifiedWording,
                  event == .entry ? target.entry : target.notification else { return .result(value: nil as String?) }
            guard runs["CONNECTION_V1"] != nil else { return .result(value: nil as String?) }
            if runs[TargetAutomationConnection.key(id, event.rawValue)] == nil {
                return .result(value: Optional(TargetAutomationConnection.token(id, event.rawValue)))
            }
            if event == .entry && runs[TargetAutomationConnection.key(id, "exit")] == nil {
                return .result(value: nil as String?)
            }
        } else if state.session?.targetId != id {
            guard let target = state.target(id), !target.verifiedWording, runs["CONNECTION_V1"] != nil else {
                return .result(value: nil as String?)
            }
            if runs[TargetAutomationConnection.key(id, "exit")] == nil {
                return .result(value: Optional(TargetAutomationConnection.token(id, "exit")))
            }
        }
        if event != .exit { engine.reevaluateReadiness() }
        let actuator = Actuator.shortcut(observed: normalizedBrightness(currentBrightness))
        let result: EngineResult
        switch event {
        case .entry:
            result = engine.dispatch(.targetEntryObserved(targetId: id), actuator: actuator,
                                     foregroundTargetAtStart: id)
        case .exit:
            result = engine.dispatch(.targetExitObserved(targetId: id), actuator: actuator)
        case .notification:
            result = engine.beginNotificationWindow(targetId: id, actuator: actuator)
        }
        try requireCommit(result)
        engine.recordAutomationRun("T:\(id):\(event.rawValue.uppercased())")
        return .result(value: event == .notification ? result.notificationWindowToken : result.pendingOpId)
    }
}

struct WaitForNotificationWindowIntent: AppIntent {
    static let title: LocalizedStringResource = "알림 시간 기다리기"
    static let openAppWhenRun = false
    @Parameter(title: "알림 작업 번호") var token: String?

    func perform() async throws -> some IntentResult {
        guard let token, !token.isEmpty else { return .result() }
        let engine = try Engine.requireShared()
        guard let window = engine.currentState().notificationWindows.first(where: { $0.windowId == token }) else {
            return .result()
        }
        let remaining = max(0, window.deadlineAt - SystemClock.monotonicMs())
        if remaining > 0 { try await Task.sleep(for: .milliseconds(remaining)) }
        return .result()
    }
}
