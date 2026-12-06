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

/// With the display off, Shortcuts reads brightness as exactly 0: a locked iPhone 12 Pro read 0 at a banner's
/// end while MolReel had set 0.15 (2026-10-31). Taken at face value it looked like the user's own change and the
/// saved level was dropped. It is no reading: a restore waits in recovery for the next real one.
func shortcutBrightness(_ value: Double) -> Double { value == 0 ? .nan : normalizedBrightness(value) }

/// Missing dates preserve older imports; stale dates must not open a fresh seven-second lease.
func notificationAgeMs(_ date: Date?, now: Date = Date()) -> Int {
    guard let date else { return 0 }
    let age = now.timeIntervalSince(date) * 1000
    guard age.isFinite else { return 86_400_000 }
    return Int(min(86_400_000, max(0, age)))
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
    static let isDiscoverable = false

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
    static let isDiscoverable = false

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
    static let isDiscoverable = false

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
    static let isDiscoverable = false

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
    static let isDiscoverable = false

    @Parameter(title: "작업 번호")
    var token: String?

    @Parameter(title: "설정 후 화면 밝기")
    var observedBrightness: Double?

    @Parameter(title: "밝기 단위", default: .fraction)
    var brightnessUnit: BrightnessInputUnit

    /// The level this run asked "Set Brightness" to write. It is a claim, never an observation.
    @Parameter(title: "쓴 밝기(확인 전)")
    var claimedBrightness: Double?

    /// Older imported shortcuts used this field for the requested level. Kept for compatibility; same claim rule.
    @Parameter(title: "변경 전 확인한 밝기")
    var validatedBrightness: Double?

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        guard let token, !token.isEmpty else { return .result(value: nil as String?) }
        let engine = try Engine.requireShared()
        func acknowledge(_ observed: Double) throws -> EngineResult {
            let result = engine.acknowledge(token: token, observed: observed)
            automationTrace.notice("MolReelTrace ack token=\(token, privacy: .public) observed=\(observed, privacy: .public) state=\(result.state.label, privacy: .public) next=\(result.pendingOpId ?? "-", privacy: .public)")
            try requireCommit(result)
            return result
        }
        if let observedBrightness {
            return .result(value: try acknowledge(normalizedBrightness(observedBrightness, unit: brightnessUnit)).pendingOpId)
        }
        if let claimed = claimedBrightness ?? validatedBrightness {
            let value = normalizedBrightness(claimed, unit: brightnessUnit)
            guard value.isFinite, (0...1).contains(value) else { return .result(value: nil as String?) }
            let result = engine.claim(token: token, claimed: value)
            automationTrace.notice("MolReelTrace claim token=\(token, privacy: .public) level=\(value, privacy: .public) state=\(result.state.label, privacy: .public)")
            try requireCommit(result)
            return .result(value: result.pendingOpId)
        }
        var observed = await screenBrightness()
        // A delayed write gets up to 1.5 s to land before the read-back is judged (Engine.writePending).
        for _ in 0..<15 where engine.writePending(token: token, observed: observed) {
            try? await Task.sleep(for: .milliseconds(100))
            observed = await screenBrightness()
        }
        // When Instagram was left while the dim was in flight, the restore token comes back for the same Shortcut.
        return .result(value: try acknowledge(observed).pendingOpId)
    }
}

struct GetAutomationStatusIntent: AppIntent {
    static let title: LocalizedStringResource = "MolReel 상태 가져오기"
    static let description = IntentDescription("이 앱이 마지막으로 기록한 상태를 돌려줍니다. 단축어 앱의 자동화 설정 자체를 확인한 결과는 아닙니다.")
    static let openAppWhenRun = false
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        let engine = try Engine.requireShared()
        let savedState = try engine.store.loadState()
        let s = savedState ?? RuntimeState(platform: .ios,
                                           installationId: engine.installationId,
                                           epoch: SystemClock.bootEpoch())
        return .result(value: "\(s.label) \(s.readiness.rawValue) \(s.readinessReason ?? "")")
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
    /// Evidence must not depend on display names: today's catalog names are unique, but a future chart
    /// collision (or a hand-msg bundled duplicate) would skip the connection forever ("단축어 1개 남음").
    static func token(_ targetId: String, _ event: String) -> String {
        guard let app = TargetCatalog.shared.first(where: { TargetCatalog.targetId(for: $0) == targetId }),
              let titles = titles[event] else { return "" }
        let title = titles[Locale.current.language.languageCode?.identifier == "ko" ? 0 : 1]
        return "\(app.bundleId)|\(event.uppercased())|\(app.displayName()) · \(title) · MolReel"
    }
    static func decode(_ token: String) -> (id: String, event: String)? {
        // Only the first two bars are separators: an app name can contain one itself.
        let pieces = token.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false)
        if pieces.count == 3, titles[pieces[1].lowercased()] != nil {
            guard let app = TargetCatalog.shared.first(where: { $0.bundleId == pieces[0] }) else { return nil }
            return (TargetCatalog.targetId(for: app), pieces[1].lowercased())
        }
        // Automations imported before the bundle-id format keep the legacy name-based token.
        return legacyDecode(token)
    }

    private static func legacyDecode(_ token: String) -> (id: String, event: String)? {
        let suffix = " · MolReel"
        guard token.hasSuffix(suffix), token.range(of: "|", options: .literal) == nil else { return nil }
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
    static let isDiscoverable = false
    @Parameter(title: "연결 번호") var token: String?
    func perform() async throws -> some IntentResult {
        guard let token, let connection = TargetAutomationConnection.decode(token) else { return .result() }
        let engine = try Engine.requireShared()
        guard engine.currentState().target(connection.id) != nil else { return .result() }
        engine.recordAutomationRun(TargetAutomationConnection.key(connection.id, connection.event))
        return .result()
    }
}

/// The common notification graph filters BEFORE Shortcuts reads brightness, so unselected apps cost no read/write.
struct CheckNotificationTargetIntent: AppIntent {
    static let title: LocalizedStringResource = "알림 대상 확인"
    static let openAppWhenRun = false
    static let isDiscoverable = false
    @Parameter(title: "자동화의 앱") var triggerApp: String?

    static func accepts(_ name: String?, state: RuntimeState) -> Bool {
        guard state.effectiveEnabled, let name, let id = TargetCatalog.targetId(named: name) else { return false }
        return state.target(id)?.notification == true
    }

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        let accepted = Self.accepts(triggerApp, state: try Engine.requireShared().currentState())
        automationTrace.notice("MolReelTrace commonB source=\(triggerApp ?? "-", privacy: .public) accepted=\(accepted, privacy: .public)")
        return .result(value: accepted ? 1 : -1)
    }
}

/// Publisher-provided automations carry their app binding or forward the native trigger's source app.
struct HandleConfiguredAppIntent: AppIntent {
    static let title: LocalizedStringResource = "선택한 앱 처리"
    static let openAppWhenRun = false
    static let isDiscoverable = false
    @Parameter(title: "앱 ID") var appId: String
    @Parameter(title: "실행할 때") var event: ConfiguredAppEvent
    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double?
    @Parameter(title: "앞에 있는 앱") var frontApp: String?
    @Parameter(title: "자동화의 앱") var triggerApp: String?
    @Parameter(title: "단축어 시작 시각") var startedAt: Date?
    /// Passed (false) by banner shortcuts generated before 2026-11-03 and ignored: a banner dim no longer depends
    /// on it. The level graph (`BeginBrightnessIntent`) does not carry it.
    @Parameter(title: "배너 종료 알림도 받음") var handlesBannerEnd: Bool?

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        .result(value: try await Self.run(appId: appId, rawEvent: event, currentBrightness: currentBrightness,
                                          frontApp: frontApp, triggerApp: triggerApp, startedAt: startedAt,
                                          proceedOnFirstRun: false))
    }

    /// The decision shared by the older token graph (`perform`) and the level graph (`BeginBrightnessIntent`).
    /// `proceedOnFirstRun`: the level graph has no connection-proof step, so the first run records the proof
    /// itself and carries on instead of waiting for a second call to finish it.
    static func run(appId: String, rawEvent: ConfiguredAppEvent, currentBrightness: Double?, frontApp: String?,
                    triggerApp: String?, startedAt: Date?, proceedOnFirstRun: Bool,
                    engine suppliedEngine: Engine? = nil) async throws -> String? {
        let engine = try suppliedEngine ?? Engine.requireShared()
        let state = engine.currentState()
        // The experimental one-call B has no separate preflight. Keep the same fail-closed gate here.
        if appId == "*", rawEvent == .notification,
           !CheckNotificationTargetIntent.accepts(triggerApp, state: state) {
            automationTrace.notice("MolReelTrace skip app=* reason=NOTIFICATION_SOURCE_REJECTED")
            return nil
        }
        let runs = try engine.store.automationRuns()
        let front = frontApp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trigger = triggerApp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        // Notifications must identify their SOURCE, never the foreground app as a fallback.
        let globalTrigger = appId == "*"
        let globalKey = rawEvent == .notification ? Setup.globalNotification : Setup.globalEntry
        let resolved: String?
        if globalTrigger {
            resolved = TargetCatalog.targetId(named: rawEvent == .notification ? trigger : (!trigger.isEmpty ? trigger : front))
        } else {
            resolved = appId == "com.burbn.instagram" ? instagramTargetId : appId
        }
        guard let id = resolved else {
            automationTrace.notice("MolReelTrace skip app=* reason=UNKNOWN_FOREGROUND trigger=\(trigger, privacy: .public) front=\(front, privacy: .public)")
            return nil as String?
        }
        // The same input is the app for both directions, so "Get Current App" decides:
        // that app in front → opened; another app or the home screen (nothing) → left (iPhone 16 Pro,
        // 2026-10-29). A wrong call can only miss a dim or repeat an exit, never dim the home screen.
        let connection = rawEvent.rawValue
        let event: ConfiguredAppEvent
        if rawEvent == .app {
            let own = !trigger.isEmpty ? trigger : front
            event = !own.isEmpty && front == own ? .entry : .exit
        } else {
            event = rawEvent
        }
        let current = if let currentBrightness { shortcutBrightness(currentBrightness) } else { await screenBrightness() }
        let actuator = Actuator.shortcut(observed: current)
        automationTrace.notice("MolReelTrace begin app=\(id, privacy: .public) event=\(event.rawValue, privacy: .public) via=\(connection, privacy: .public) front=\(frontApp ?? "-", privacy: .public) brightness=\(current, privacy: .public) fromShortcut=\(currentBrightness != nil, privacy: .public) session=\(state.label, privacy: .public) foreground=\(state.foregroundTarget ?? "-", privacy: .public) readiness=\(state.readiness.rawValue, privacy: .public)")
        func skip(_ reason: String, _ value: String? = nil) -> String? {
            automationTrace.notice("MolReelTrace skip app=\(id, privacy: .public) event=\(event.rawValue, privacy: .public) reason=\(reason, privacy: .public)")
            return value
        }
        // An older two-app banner shortcut also receives MolReel's quiet end notification, not a target banner.
        if !proceedOnFirstRun, event == .notification, await BannerEndTimer.quietNotificationJustDelivered() {
            return skip("OWN_QUIET_NOTIFICATION")
        }
        // Per-app open/leave shortcuts of older builds are not supported (the global automation replaces them); only
        // their leave direction still restores. New banner graphs select only their target app; only older
        // two-app triggers need the quiet-notification guard above.
        if !globalTrigger, rawEvent != .notification, event != .exit {
            return skip("LEGACY_SHORTCUT")
        }
        // Cleanup remains available after a mode change or OFF.
        if event != .exit {
            // Instagram's Reels trigger reuses its per-app open/leave shortcuts; the core checks the Reels candidate.
            guard let target = state.target(id),
                  event == .entry ? target.entry || target.verifiedWording : target.notification else {
                return skip("TRIGGER_OFF")
            }
            // Shortcuts from older builds dim through this path. They follow the same paid & mode rules as the new ones.
            if event == .entry {
                let nowMs = ProFile.now
                let rules = AppRulesFile.load()
                let pro = ProFile.load()
                let mode = rules.mode(for: id)
                if mode == .keyword
                    || !pro.allowsTarget(state.settings, targetId: id, proOnlyIds: rules.proOnlyTargetIds, at: nowMs)
                    || ((mode == .away || pro.awayOnly) && pro.place == .home) {
                    return skip("PRO_RULE")
                }
            }
            if globalTrigger {
                if runs[globalKey] == nil {
                    engine.recordAutomationRun(globalKey)
                    if !proceedOnFirstRun { return skip("FIRST_RUN_CONNECTION", globalKey) }
                }
            } else if runs[TargetAutomationConnection.key(id, connection)] == nil {
                if !proceedOnFirstRun { return skip("FIRST_RUN_CONNECTION", TargetAutomationConnection.token(id, connection)) }
                engine.recordAutomationRun(TargetAutomationConnection.key(id, connection))
            }
            // Without MolReel's own notifications nothing would ever bring a banner dim back.
            if event == .notification {
                guard await BannerEndTimer.canNotify() else { return skip("NOTIFICATIONS_DENIED") }
            }
        } else if state.session?.targetId != id {
            guard state.target(id) != nil else {
                return skip("TARGET_REMOVED")
            }
            let exitConnection = connection == "app" ? connection : "exit"
            if globalTrigger {
                if runs[Setup.globalEntry] == nil {
                    engine.recordAutomationRun(Setup.globalEntry)
                    if !proceedOnFirstRun { return skip("FIRST_RUN_CONNECTION", Setup.globalEntry) }
                }
            } else if runs[TargetAutomationConnection.key(id, exitConnection)] == nil {
                if !proceedOnFirstRun { return skip("FIRST_RUN_CONNECTION", TargetAutomationConnection.token(id, exitConnection)) }
                engine.recordAutomationRun(TargetAutomationConnection.key(id, exitConnection))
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
            let shownAgo = notificationAgeMs(startedAt)
            result = engine.beginNotificationWindow(targetId: id, actuator: actuator, shownAgoMs: shownAgo)
        case .app:
            preconditionFailure("resolved to entry or exit above")
        }
        automationTrace.notice("MolReelTrace dispatched app=\(id, privacy: .public) event=\(event.rawValue, privacy: .public) state=\(result.state.label, privacy: .public) op=\(result.pendingOpId ?? "-", privacy: .public) window=\(result.notificationWindowToken ?? "-", privacy: .public)")
        try requireCommit(result)
        if event == .notification, let latest = result.state.notificationWindows.map(\.deadlineAt).max() {
            // Return promptly so the next banner can extend the lease before C restores it.
            try await BannerEndTimer.schedule(deadline: latest, now: SystemClock.monotonicMs(),
                                               wakeEarly: runs[BannerEndTimer.hybridRunKey] != nil)
        }
        if globalTrigger { engine.recordAutomationRun(globalKey) }
        engine.recordAutomationRun("T:\(id):\(connection.uppercased())")
        // A banner that finds an unconfirmed earlier write restores it instead of dimming (Engine.recoveryResolution),
        // so the token to write may be that restore's operation rather than a new window.
        return event == .notification ? result.pendingOpId ?? result.notificationWindowToken : result.pendingOpId
    }
}

/// One global automation receives MolReel's own quiet end-of-banner notification. It ends every lease whose
/// deadline has passed and returns the restore operation for the shared write step.
struct HandleBannerEndIntent: AppIntent {
    static let title: LocalizedStringResource = "알림이 끝날 때 처리"
    static let openAppWhenRun = false
    static let isDiscoverable = false
    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double?

    func perform() async throws -> some IntentResult & ReturnsValue<String?> {
        .result(value: try await Self.run(currentBrightness: currentBrightness))
    }

    static func run(currentBrightness: Double?, engine: Engine? = nil) async throws -> String? {
        let engine = try engine ?? Engine.requireShared()
        let state = engine.currentState()
        guard let deadline = state.notificationWindows.map(\.deadlineAt).max() else {
            return nil as String?
        }
        engine.recordAutomationRun(Setup.bannerEnd)
        // A previously delivered timer may belong to an older banner. The final check never waits.
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [BannerEndTimer.identifier])
        if SystemClock.monotonicMs() < deadline {
            try await BannerEndTimer.schedule(deadline: deadline, now: SystemClock.monotonicMs())
            return nil as String?
        }
        let observed = if let currentBrightness { shortcutBrightness(currentBrightness) } else { await screenBrightness() }
        let result = engine.endNotificationWindows(through: deadline, actuator: .shortcut(observed: observed))
        try requireCommit(result)
        return result.pendingOpId
    }
}

// MARK: - Level graph
// The shortcut hands brightness levels back and forth instead of operation tokens:
//   read brightness → BeginBrightness (level) → Set Brightness → SettleBrightness (next level) → Set Brightness → SettleBrightness
// Optional notification delivery date; no extra validation action or result strings. Journal and claim guards stay.

enum LevelHandoff {
    /// "Nothing to write". The shortcut's number test is "is greater than or equal to 0" (WFCondition 3, the only
    /// numeric test its generated graphs use), so 0 would pass and write brightness 0: the answer must be below 0.
    static let none = -1.0

    /// The level the shortcut may write for this operation, or `none` when it must not write. The durable
    /// validation gate (`Engine.validate`) runs here, right before the write.
    static func level(for token: String?, engine: Engine? = try? Engine.requireShared()) -> Double {
        guard let token, !token.isEmpty, let engine else { return none }
        let level = engine.validate(token: token) ?? none
        automationTrace.notice("MolReelTrace level token=\(token, privacy: .public) level=\(level, privacy: .public)")
        return level.isFinite && level > 0 ? level : none
    }
}

struct BeginBrightnessIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 처리"
    static let description = IntentDescription("앱을 열거나 나갈 때, 또는 알림이 올 때 실행해요. 지금 바꿀 밝기(0~1)를 돌려주고, 바꾸지 않아도 되면 -1을 돌려줘요.")
    static let openAppWhenRun = false
    static let isDiscoverable = false

    @Parameter(title: "앱 ID") var appId: String
    @Parameter(title: "실행할 때") var event: ConfiguredAppEvent
    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double?
    @Parameter(title: "앞에 있는 앱") var frontApp: String?
    @Parameter(title: "자동화의 앱") var triggerApp: String?
    @Parameter(title: "알림 도착 시각") var notificationDate: Date?

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        automationTrace.notice("MolReelTrace notificationDate epoch=\(notificationDate?.timeIntervalSince1970 ?? -1, privacy: .public) ageMs=\(notificationDate.map { notificationAgeMs($0) } ?? -1, privacy: .public)")
        let token = try await HandleConfiguredAppIntent.run(
            appId: appId, rawEvent: event, currentBrightness: currentBrightness, frontApp: frontApp,
            triggerApp: triggerApp, startedAt: event == .notification ? notificationDate : nil, proceedOnFirstRun: true)
        return .result(value: LevelHandoff.level(for: token))
    }
}

/// Only C waits. Its next action reads the real brightness afresh before deciding whether to restore.
struct WaitForBannerRestoreIntent: AppIntent {
    static let title: LocalizedStringResource = "배너 복구 시각 기다리기"
    static let description = IntentDescription("공통 알림 복구 자동화에서만 실행해요. 최신 알림의 마감까지 기다린 뒤 현재 밝기를 새로 읽어요.")
    static let openAppWhenRun = false
    static let isDiscoverable = false

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        let engine = try Engine.requireShared()
        engine.recordAutomationRun(BannerEndTimer.hybridRunKey)
        return .result(value: try await BannerEndTimer.waitForLatestDeadline(engine: engine) ? 0 : -1)
    }
}

struct EndBannerBrightnessIntent: AppIntent {
    static let title: LocalizedStringResource = "알림이 끝났을 때 밝기 처리"
    static let description = IntentDescription("MolReel의 종료 알림을 받았을 때 실행해요. 되돌릴 밝기(0~1)를 돌려주고, 할 일이 없으면 -1을 돌려줘요.")
    static let openAppWhenRun = false
    static let isDiscoverable = false

    @Parameter(title: "현재 화면 밝기") var currentBrightness: Double?

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        let token = try await HandleBannerEndIntent.run(currentBrightness: currentBrightness)
        return .result(value: LevelHandoff.level(for: token))
    }
}

struct SettleBrightnessIntent: AppIntent {
    static let title: LocalizedStringResource = "밝기 설정 마치기"
    static let description = IntentDescription("밝기를 설정한 직후 실행해요. 쓴 밝기를 기록하고 바로 끝나요. 이어서 되돌릴 밝기가 있으면 0~1, 없으면 -1을 돌려줘요.")
    static let openAppWhenRun = false
    static let isDiscoverable = false

    @Parameter(title: "쓴 밝기") var level: Double

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        .result(value: try await Self.settle(engine: try Engine.requireShared(), level: level))
    }

    /// Reports the write without holding the automation; C handles the banner deadline.
    static func settle(engine: Engine, level: Double) async throws -> Double {
        guard level.isFinite, (0...1).contains(level) else { return LevelHandoff.none }
        // One session at a time per device (FR-22): the write this level belongs to is the session's current
        // operation; an orphaned unreported operation is only the fallback.
        let state = engine.currentState()
        let target = Int((level * 10_000).rounded())
        let tolerance = Levels.tolerance(.ios)
        func matches(_ op: JournalEntry) -> Bool {
            op.phase == .issued && op.claimedAt == nil && abs((op.patch.level ?? -1) - target) <= tolerance
        }
        guard let op = state.journal.first(where: { $0.opId == state.session?.opId && matches($0) })
                ?? state.journal.last(where: matches) else { return LevelHandoff.none }
        let result = engine.claim(token: op.opId, claimed: level)
        automationTrace.notice("MolReelTrace settle op=\(op.opId, privacy: .public) level=\(level, privacy: .public) state=\(result.state.label, privacy: .public) next=\(result.pendingOpId ?? "-", privacy: .public)")
        try requireCommit(result)
        await BannerEndTimer.cancelIfFinished(engine: engine)
        return LevelHandoff.level(for: result.pendingOpId, engine: engine)
    }
}

/// B never waits. A separate C run waits, then reads brightness in Shortcuts before the final deadline guard.
/// A later scheduled notification remains the fallback if the waiting run is cancelled or killed.
@MainActor
enum BannerEndTimer {
    nonisolated static let identifier = "app.reeldim.banner-end"
    nonisolated static let wakeIdentifier = "app.reeldim.banner-wake"
    nonisolated static let hybridRunKey = "BANNER_WAIT_V1"
    nonisolated static let identifiers = [identifier, wakeIdentifier]
    // shortcut: a 1s grace lets an already-arrived push reach B; longer OS delays can still race restoration.
    nonisolated static let restoreGraceMs = 1_000
    private static var waiting = false
    private static var center: UNUserNotificationCenter { .current() }

    /// Quiet delivery needs no prompt: provisional notifications go straight to Notification Center.
    static func canNotify() async -> Bool {
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.provisional])
            status = await center.notificationSettings().authorizationStatus
        }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func schedule(deadline: Int, now: Int, wakeEarly: Bool = false) async throws {
        let content = UNMutableNotificationContent()
        content.title = "MolReel"
        // This requests a restore check (the early wake precedes restoration); it is not a success receipt.
        content.body = String(localized: "알림이 사라진 뒤")
        content.interruptionLevel = .passive
        // An older imported C has no wait-before-read stage: preserve its single deadline notification.
        let seconds = max(1, Double(deadline - now + (wakeEarly ? 1_500 : 0)) / 1000)
        try await center.add(UNNotificationRequest(identifier: identifier, content: content,
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
        automationTrace.notice("MolReelTrace bannerEnd hybrid=\(wakeEarly, privacy: .public) fireIn=\(Int(seconds * 1000), privacy: .public)")
        guard wakeEarly, !waiting else { return }
        guard !(await center.pendingNotificationRequests()).contains(where: { $0.identifier == wakeIdentifier }) else { return }
        try await center.add(UNNotificationRequest(identifier: wakeIdentifier, content: content,
                                                   trigger: UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)))
        automationTrace.notice("MolReelTrace bannerWake armed")
    }

    /// No actuator or state transition here. The subsequent Shortcuts read must observe any user change during C.
    static func waitForLatestDeadline(engine: Engine, maxWaitMs: Int = 12_000) async throws -> Bool {
        guard !waiting else { return false }
        waiting = true
        defer { waiting = false }
        let started = SystemClock.monotonicMs()
        automationTrace.notice("MolReelTrace bannerWait start")
        while let bannerDeadline = engine.currentState().notificationWindows.map(\.deadlineAt).max() {
            let deadline = bannerDeadline + restoreGraceMs
            let now = SystemClock.monotonicMs()
            if now >= deadline {
                automationTrace.notice("MolReelTrace bannerWait ready elapsed=\(now - started, privacy: .public)")
                return true
            }
            guard now - started < maxWaitMs else { return false }
            try await Task.sleep(for: .milliseconds(min(100, deadline - now, maxWaitMs - (now - started))))
        }
        return false
    }

    static func cancelIfFinished(engine: Engine) {
        guard engine.currentState().notificationWindows.isEmpty else { return }
        center.removePendingNotificationRequests(withIdentifiers: identifiers)
        center.removeDeliveredNotifications(withIdentifiers: identifiers)
    }

    /// True when a MolReel quiet notification arrived moments ago: a run started by it is not an app's banner.
    static func quietNotificationJustDelivered() async -> Bool {
        await center.deliveredNotifications().contains {
            identifiers.contains($0.request.identifier) && Date().timeIntervalSince($0.date) < 5
        }
    }
}
