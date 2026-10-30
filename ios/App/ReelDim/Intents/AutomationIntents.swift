import AppIntents
import Foundation
import ReelDimCore
import ReelDimEngine
import UIKit
import UserNotifications
import os

/// Step timings for every automation run, readable live with `idevicesyslog -m MolReelTrace` over USB.
/// They show when Shortcuts actually reached MolReel and why a run did or did not dim.
let automationTrace = Logger(subsystem: "app.reeldim.ios", category: "automation")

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
/// Shortcuts' "Get Device Details" is rate-limited after 5 quick runs: 1, 2, 4, 8, 16, then 30 s per run
/// (iPhone 16 Pro, 2026-10-29), so each run reads it once, at its start. MolReel's own reading is no substitute:
/// in the background it stays at the value from MolReel's last time in front (0.2312 while the screen was at
/// 0.15, iPhone 12 Pro, 2026-10-30). It is only the fallback for shortcuts that pass no reading.
@MainActor func screenBrightness() -> Double { Double(UIScreen.main.brightness) }

func normalizedBrightness(_ value: Double, unit: BrightnessInputUnit = .fraction) -> Double {
    let maximum = unit == .fraction ? 1.0 : 100.0
    guard value.isFinite, (0...maximum).contains(value) else { return .nan }
    return unit == .fraction ? value : value / 100
}

private func requireCommit(_ result: EngineResult) throws {
    guard result.didCommit else {
        throw NSError(domain: "ReelDim", code: 1, userInfo: [NSLocalizedDescriptionKey:
            String(localized: "기록을 저장하지 못했어요. MolReel 앱에서 확인해 주세요.")])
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
        // The original B also serves Instagram's "when opened" and banner-tap triggers.
        guard let instagram = engine.currentState().target(instagramTargetId),
              instagram.verifiedWording || instagram.entry || instagram.notification else { return .result(value: "") }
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
        // Leaving is always cleanup, whichever Instagram trigger started the session.
        guard state.target(instagramTargetId) != nil || state.session?.targetId == instagramTargetId else {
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
        let level = engine.validate(token: token) ?? -1
        automationTrace.notice("MolReelTrace validate token=\(token, privacy: .public) level=\(level, privacy: .public)")
        return .result(value: level)
    }
}

struct AcknowledgeOperationIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 바꾼 결과 알려주기"
    static let description = IntentDescription("밝기를 설정한 뒤 다시 읽은 화면 밝기를 보고합니다. 설정이 실제로 적용됐는지는 이 값으로만 판단합니다.")
    static let openAppWhenRun = false

    @Parameter(title: "작업 번호")
    var token: String?

    @Parameter(title: "설정 후 화면 밝기")
    var observedBrightness: Double?

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    @Parameter(title: "변경 전 확인한 밝기")
    var validatedBrightness: Double?

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        guard let token, !token.isEmpty else { return .result(value: nil as String?) }
        let engine = try Engine.requireShared()
        if let validatedBrightness, !validatedBrightness.isFinite || !(0...1).contains(validatedBrightness) {
            return .result(value: nil as String?)
        }
        var observed: Double
        if let observedBrightness {
            observed = normalizedBrightness(observedBrightness, unit: brightnessUnit)
        } else if let validatedBrightness {
            // Set Brightness just ran with this level; the next run's own reading catches any later change.
            observed = validatedBrightness
        } else {
            observed = await screenBrightness()
            // A delayed write gets up to 1.5 s to land before the read-back is judged (Engine.writePending).
            for _ in 0..<15 where engine.writePending(token: token, observed: observed) {
                try? await Task.sleep(for: .milliseconds(100))
                observed = await screenBrightness()
            }
        }
        let result = engine.acknowledge(token: token, observed: observed)
        automationTrace.notice("MolReelTrace ack token=\(token, privacy: .public) observed=\(observed, privacy: .public) state=\(result.state.label, privacy: .public) next=\(result.pendingOpId ?? "-", privacy: .public)")
        try requireCommit(result)
        // When Instagram was left while the dim was in flight, the restore token comes back for the same Shortcut.
        return .result(value: result.pendingOpId)
    }
}

struct GetAutomationStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "MolReel 상태 가져오기"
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
    case entry, exit, notification, app
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "실행할 때" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.entry: "앱을 열 때", .exit: "앱을 나갈 때", .notification: "알림이 올 때", .app: "앱을 열고 나갈 때"]
    }
}

/// Setup tokens take the same Shortcuts data-sharing path as real operations, without granting a write.
enum TargetAutomationConnection {
    static func key(_ targetId: String, _ event: String) -> String { "C:\(targetId):\(event.uppercased())" }
    private static let titles = ["entry": ["앱을 열 때", "When opened"],
                                 "exit": ["앱을 나갈 때", "When leaving"],
                                 "notification": ["알림이 올 때", "On notification"],
                                 "app": ["앱을 열고 나갈 때", "When opened or left"]]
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

/// Publisher-provided automations carry their app binding. No second app picker or action assembly.
struct HandleConfiguredAppIntent: AppIntent {
    static let title: LocalizedStringResource = "선택한 앱 처리"
    static let openAppWhenRun = false
    @Parameter(title: "앱 ID") var appId: String
    @Parameter(title: "실행할 때") var event: ConfiguredAppEvent
    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double?
    @Parameter(title: "앞에 있는 앱") var frontApp: String?
    @Parameter(title: "자동화의 앱") var triggerApp: String?
    @Parameter(title: "단축어 시작 시각") var startedAt: Date?

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        let engine = try Engine.requireShared()
        let id = appId == "com.burbn.instagram" ? instagramTargetId : appId
        // One "opened or closed" automation per app. Its input is the same app both ways, so "Get Current App"
        // decides: that app in front → opened; another app or the home screen (nothing) → left (iPhone 16 Pro,
        // 2026-10-29). A wrong call can only miss a dim or repeat an exit, never dim the home screen.
        let connection = self.event.rawValue
        let event: ConfiguredAppEvent
        if self.event == .app {
            let front = frontApp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let own = triggerApp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            event = !own.isEmpty && front == own ? .entry : .exit
        } else {
            event = self.event
        }
        let state = engine.currentState()
        let runs = try engine.store.automationRuns()
        let current = if let currentBrightness { normalizedBrightness(currentBrightness) } else { await screenBrightness() }
        let actuator = Actuator.shortcut(observed: current)
        automationTrace.notice("MolReelTrace begin app=\(id, privacy: .public) event=\(event.rawValue, privacy: .public) via=\(connection, privacy: .public) front=\(frontApp ?? "-", privacy: .public) brightness=\(current, privacy: .public) fromShortcut=\(currentBrightness != nil, privacy: .public) session=\(state.label, privacy: .public) foreground=\(state.foregroundTarget ?? "-", privacy: .public) readiness=\(state.readiness.rawValue, privacy: .public)")
        func skip(_ reason: String, _ value: String? = nil) -> String? {
            automationTrace.notice("MolReelTrace skip app=\(id, privacy: .public) event=\(event.rawValue, privacy: .public) reason=\(reason, privacy: .public)")
            return value
        }
        // The same banner shortcut also runs for MolReel's own quiet end-of-banner notification. That run
        // restores, even if the trigger was turned off meanwhile; the other apps' copies of it do nothing.
        if event == .notification {
            switch await BannerEndTimer.classifyRun(notificationShortcuts: state.settings.targets.filter(\.notification).count) {
            case .end(let through):
                // Woken too early: come back later rather than hold this shortcut (and the next banner) asleep.
                guard try await BannerEndTimer.waitForExit(of: through) else {
                    try await BannerEndTimer.schedule(deadline: through, now: SystemClock.monotonicMs())
                    return .result(value: skip("BANNER_END_EARLY"))
                }
                // The run's own reading predates the wait by the banner's last moments; MolReel's is older still.
                let observed = currentBrightness != nil ? current : await screenBrightness()
                let result = engine.endNotificationWindows(through: through, actuator: .shortcut(observed: observed))
                try requireCommit(result)
                return .result(value: result.pendingOpId)
            case .duplicate:
                return .result(value: skip("DUPLICATE_BANNER_RUN"))
            case .banner:
                break
            }
        }
        // Cleanup remains available after a mode change or OFF.
        if event != .exit {
            // Instagram's Reels trigger reuses its per-app open/leave shortcuts; the core checks the Reels candidate.
            guard let target = state.target(id),
                  event == .entry ? target.entry || target.verifiedWording : target.notification else {
                return .result(value: skip("TRIGGER_OFF"))
            }
            if runs[TargetAutomationConnection.key(id, connection)] == nil {
                return .result(value: skip("FIRST_RUN_CONNECTION", TargetAutomationConnection.token(id, connection)))
            }
            // Never dim before a leave shortcut (per-app, or Instagram's original C) has proven it can restore.
            if event == .entry && !Setup.isSatisfied("T:\(id):EXIT", runs: runs) {
                return .result(value: skip("EXIT_SHORTCUT_NOT_PROVEN"))
            }
            // Without MolReel's own notifications nothing would ever bring a banner dim back.
            if event == .notification {
                guard await BannerEndTimer.canNotify() else { return .result(value: skip("NOTIFICATIONS_DENIED")) }
            }
        } else if state.session?.targetId != id {
            guard state.target(id) != nil else {
                return .result(value: skip("TARGET_REMOVED"))
            }
            let exitConnection = connection == "app" ? connection : "exit"
            if runs[TargetAutomationConnection.key(id, exitConnection)] == nil {
                return .result(value: skip("FIRST_RUN_CONNECTION", TargetAutomationConnection.token(id, exitConnection)))
            }
        }
        if event != .exit { engine.reevaluateReadiness() }
        let result: EngineResult
        switch event {
        case .entry:
            result = engine.dispatch(.targetEntryObserved(targetId: id), actuator: actuator,
                                     foregroundTargetAtStart: id)
        case .exit:
            result = engine.dispatch(.targetExitObserved(targetId: id), actuator: actuator)
        case .notification:
            // The banner shortcut starts with the banner; MolReel itself can start 1.1 s later (cold launch,
            // iPhone 12 Pro, 2026-10-30), and the banner time must not count from there.
            let shownAgo = startedAt.map { Int(Date().timeIntervalSince($0) * 1000) } ?? 0
            result = engine.beginNotificationWindow(targetId: id, actuator: actuator, shownAgoMs: shownAgo)
        case .app:
            preconditionFailure("resolved to entry or exit above")
        }
        automationTrace.notice("MolReelTrace dispatched app=\(id, privacy: .public) event=\(event.rawValue, privacy: .public) state=\(result.state.label, privacy: .public) op=\(result.pendingOpId ?? "-", privacy: .public) window=\(result.notificationWindowToken ?? "-", privacy: .public)")
        try requireCommit(result)
        if event == .notification, let latest = result.state.notificationWindows.map(\.deadlineAt).max() {
            try await BannerEndTimer.schedule(deadline: latest, now: SystemClock.monotonicMs())
        }
        engine.recordAutomationRun("T:\(id):\(connection.uppercased())")
        // A banner that finds an unconfirmed earlier write restores it instead of dimming (Engine.recoveryResolution),
        // so the token to write may be that restore's operation rather than a new window.
        return .result(value: event == .notification ? result.notificationWindowToken ?? result.pendingOpId : result.pendingOpId)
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

/// iOS runs one copy of an automation at a time, so a banner shortcut that waited for the banner to go
/// would hold the next banner in a queue and the screen would brighten in between (seen on iPhone 16 Pro).
/// Instead MolReel posts itself a quiet notification at the newest banner's deadline. The same shortcut is
/// bound to MolReel's notifications too, so it runs once more then and restores. A newer banner replaces the
/// pending one, so only the last banner's deadline brings the screen back.
enum BannerEndTimer {
    static let identifier = "app.reeldim.banner-end"
    /// A fired quiet notification reached the shortcut 1.2 s later, sometimes 3.4 s (iPhone 16 Pro, 2026-10-28),
    /// 0.5–1.0 s (iPhone 12 Pro, 2026-10-30). Waking early and sleeping in the app takes that spread out of the
    /// restore time, but a banner arriving while this run sleeps reached MolReel only after it (once never): a fixed
    /// 3 s lead slept 2.2 s and the screen brightened mid-banner (12 Pro, 2026-10-30). The lead follows the measured
    /// lag, and the sleep is capped (`maxSleepMs`).
    static func wakeLeadMs(lastLagMs: Int?) -> Int { min(3_000, max(600, (lastLagMs ?? 900) + 300)) }
    /// The banner shortcut starts −0.15…+0.35 s around an Instagram banner's appearance, the banner starts leaving
    /// 7.20–7.23 s after it appeared, and the write lands ~0.17 s after this intent returns (iPhone 12 Pro, three
    /// screen-recorded banners, 2026-10-29). With the default 7 s banner time this lands the write ~7.05 s after the
    /// shortcut started, within ~0.3 s of the banner's ~0.08 s exit.
    static let restoreLeadMs = 150
    private static let deadlineKey = "bannerEnd.deadline"
    private static let duplicatesKey = "bannerEnd.duplicates"
    private static let firedAtKey = "bannerEnd.firedAt"
    private static let plannedFireKey = "bannerEnd.plannedFire"
    private static let lagKey = "bannerEnd.lag"
    private static var center: UNUserNotificationCenter { .current() }
    private static var defaults: UserDefaults { .standard }

    enum Run: Equatable {
        case banner
        case end(through: Int)
        /// Another app's banner shortcut woken by the same MolReel notification.
        case duplicate
    }

    /// Quiet delivery needs no prompt: provisional notifications go straight to Notification Center.
    static func canNotify() async -> Bool {
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.provisional])
            status = await center.notificationSettings().authorizationStatus
        }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func schedule(deadline: Int, now: Int) async throws {
        let content = UNMutableNotificationContent()
        content.title = "MolReel"
        content.body = String(localized: "화면 밝기를 되돌렸어요.")
        content.interruptionLevel = .passive
        let lead = wakeLeadMs(lastLagMs: defaults.object(forKey: lagKey) as? Int)
        let seconds = max(1, Double(deadline - now - lead) / 1000)
        try await center.add(UNNotificationRequest(identifier: identifier, content: content,
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
        defaults.set(deadline, forKey: deadlineKey)
        defaults.set(now + Int(seconds * 1000), forKey: plannedFireKey)
        automationTrace.notice("MolReelTrace bannerEnd lead=\(lead, privacy: .public) fireIn=\(Int(seconds * 1000), privacy: .public)")
    }

    /// The longest this run sleeps for the deadline. iOS holds this app's next banner run (or drops it) while it
    /// sleeps: a 2.2 s sleep let a second banner's run start only after the restore, so the screen went
    /// 15%→60%→15% (iPhone 12 Pro, 2026-10-30).
    static let maxSleepMs = 600

    /// Sleeps up to `maxSleepMs` until just before the deadline; false when the deadline is further away than that.
    static func waitForExit(of deadline: Int) async throws -> Bool {
        let remaining = deadline - restoreLeadMs - SystemClock.monotonicMs()
        guard remaining <= maxSleepMs else { return false }
        if remaining > 0 { try await Task.sleep(for: .milliseconds(remaining)) }
        return true
    }

    /// The timer has fired when one was scheduled and it is no longer pending. Delivery to Notification Center
    /// is not required: a notification that arrives while MolReel is open is not kept there.
    static func classifyRun(notificationShortcuts: Int) async -> Run {
        let now = SystemClock.monotonicMs()
        if let deadline = defaults.object(forKey: deadlineKey) as? Int {
            let pending = await center.pendingNotificationRequests().contains { $0.identifier == identifier }
            if !pending {
                defaults.removeObject(forKey: deadlineKey)
                defaults.set(max(0, notificationShortcuts - 1), forKey: duplicatesKey)
                defaults.set(now, forKey: firedAtKey)
                if let planned = defaults.object(forKey: plannedFireKey) as? Int {
                    // Half-weight average: one slow delivery moves the next lead but does not set it.
                    let lag = min(5_000, max(0, now - planned))
                    let previous = defaults.object(forKey: lagKey) as? Int
                    defaults.set(previous.map { ($0 + lag) / 2 } ?? lag, forKey: lagKey)
                    defaults.removeObject(forKey: plannedFireKey)
                }
                center.removeDeliveredNotifications(withIdentifiers: [identifier])
                return .end(through: deadline)
            }
        }
        let duplicates = defaults.integer(forKey: duplicatesKey)
        if duplicates > 0, let firedAt = defaults.object(forKey: firedAtKey) as? Int, now - firedAt < 10_000 {
            defaults.set(duplicates - 1, forKey: duplicatesKey)
            return .duplicate
        }
        defaults.removeObject(forKey: duplicatesKey)
        return .banner
    }
}
