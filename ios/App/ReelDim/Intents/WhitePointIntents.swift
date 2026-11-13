import AppIntents
import Foundation
import ReelDimCore
import ReelDimEngine
import UserNotifications

enum WhitePointRun: String, AppEnum {
    case app, notification, wake
    static var typeDisplayRepresentation: TypeDisplayRepresentation { "실행할 때" }
    static var caseDisplayRepresentations: [Self: DisplayRepresentation] {
        [.app: "앱을 열고 나갈 때", .notification: "알림이 올 때", .wake: "알림이 사라진 뒤"]
    }
}

/// One app call; never reads screen brightness or changes the user's unowned filter.
struct WhitePointIntent: AppIntent {
    static let title: LocalizedStringResource = "화면 어둡게"
    static let description = IntentDescription("화면을 어둡게 할지 정해요.")
    static let openAppWhenRun = false

    @Parameter(title: "앱 ID") var appId: String
    @Parameter(title: "실행할 때") var event: WhitePointRun
    @Parameter(title: "앞에 있는 앱") var frontApp: String?
    @Parameter(title: "자동화의 앱") var triggerApp: String?
    @Parameter(title: "알림 도착 시각") var notificationDate: Date?

    func perform() async throws -> some IntentResult & ReturnsValue<Double> {
        let engine = try Engine.requireShared()
        let frontTarget = TargetCatalog.targetId(named: frontApp?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "")
        let target: String? = switch event {
        case .app: frontTarget
        case .notification: appId == "*" ? TargetCatalog.targetId(named: triggerApp ?? "") : appId
        case .wake: nil
        }
        let policyEvent: WhitePointEvent = switch event {
        case .app: .app
        case .notification: .notification
        case .wake: .wake
        }
        if event == .wake {
            engine.recordAutomationRun(WhitePointAutomation.wake)
            guard try await WhitePointWakeTimer.waitForLatestDeadline(engine: engine) else {
                return .result(value: WhitePointPolicy.unchanged)
            }
        }
        var canHold = true
        if event == .notification {
            canHold = target != frontTarget
            if canHold { canHold = await WhitePointWakeTimer.canNotify() }
        }
        let wasEnabled = try engine.whitePointSnapshot()?.didEnable ?? false
        // The source date is diagnostic only: iOS can deliver an already-stale date.
        let sourceDate = notificationDate.map { Int64($0.timeIntervalSince1970 * 1_000) } ?? -1
        var result = try engine.evaluateWhitePoint(event: policyEvent, targetId: canHold ? target : nil)
        do {
            if let deadline = result.deadline {
                try await WhitePointWakeTimer.schedule(at: deadline, wakeEarly: event == .notification)
            } else {
                await WhitePointWakeTimer.cancel()
            }
        } catch {
            result = try engine.evaluateWhitePoint(event: .app, targetId: frontTarget, recordRun: false)
            // A failed timer never actually enabled this run's banner filter.
            if !wasEnabled, result.answer == WhitePointPolicy.turnOff { result.answer = WhitePointPolicy.unchanged }
            await WhitePointWakeTimer.cancel()
        }
        automationTrace.notice("MolReelTrace whitePoint event=\(event.rawValue, privacy: .public) answer=\(result.answer, privacy: .public) front=\(frontApp ?? "-", privacy: .public) target=\(target ?? "-", privacy: .public) sourceDate=\(sourceDate, privacy: .public)")
        return .result(value: result.answer)
    }
}

/// Wake immediately and wait for the latest deadline; the scheduled delivery is only a fallback.
@MainActor enum WhitePointWakeTimer {
    nonisolated static let identifier = "app.reeldim.whitepoint-wake"
    nonisolated static let fallbackIdentifier = "app.reeldim.whitepoint-fallback"
    private static var waiting = false
    private static var center: UNUserNotificationCenter { .current() }

    static func canNotify() async -> Bool {
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.provisional])
            status = await center.notificationSettings().authorizationStatus
        }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func schedule(at deadline: Int64, wakeEarly: Bool) async throws {
        let content = UNMutableNotificationContent()
        content.title = "MolReel"
        content.body = String(localized: "알림이 사라진 뒤")
        content.interruptionLevel = .passive
        let seconds = max(1, Double(deadline + 2_000 - SystemClock.wallMs()) / 1_000)
        try await center.add(UNNotificationRequest(
            identifier: fallbackIdentifier, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
        guard wakeEarly, !waiting else { return }
        try await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
        automationTrace.notice("MolReelTrace whitePoint wakeNow fallbackIn=\(Int(seconds * 1_000), privacy: .public)")
    }

    static func waitForLatestDeadline(engine: Engine) async throws -> Bool {
        center.removeDeliveredNotifications(withIdentifiers: [identifier, fallbackIdentifier])
        guard !waiting else { return false }
        waiting = true
        defer { waiting = false }
        let started = SystemClock.monotonicMs()
        while let deadline = try engine.whitePointSnapshot()?.holds.map(\.expiresAt).max() {
            let remaining = deadline - SystemClock.wallMs()
            if remaining <= 0 { return true }
            let budget = 12_000 - (SystemClock.monotonicMs() - started)
            guard budget > 0 else { return false }
            try await Task.sleep(for: .milliseconds(min(100, remaining, Int64(budget))))
        }
        return true
    }

    static func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [identifier, fallbackIdentifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier, fallbackIdentifier])
    }
}
