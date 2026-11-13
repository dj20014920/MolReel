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

/// One app call, one explicit on/off answer. Never reads or writes the screen brightness.
struct WhitePointIntent: AppIntent {
    static let title: LocalizedStringResource = "화이트 포인트 처리"
    static let description = IntentDescription("지금 화면을 어둡게 할지 정해요. 켜기는 1, 끄기는 -1을 돌려줘요.")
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
        // Never dim for a notification if iOS cannot deliver its restore check.
        var canHold = true
        if event == .notification {
            canHold = target != frontTarget
            if canHold { canHold = await WhitePointWakeTimer.canNotify() }
        }
        let timestamp = notificationDate.map { Int64($0.timeIntervalSince1970 * 1_000) }
        var result = try engine.evaluateWhitePoint(event: policyEvent, targetId: canHold ? target : nil,
                                                   notificationAt: timestamp)
        do {
            if let deadline = result.deadline {
                try await WhitePointWakeTimer.schedule(at: deadline)
            } else {
                WhitePointWakeTimer.cancel()
            }
        } catch {
            // A failed restore timer must not leave a banner filter on indefinitely.
            result = try engine.evaluateWhitePoint(event: .app, targetId: frontTarget, recordRun: false)
            WhitePointWakeTimer.cancel()
        }
        automationTrace.notice("MolReelTrace whitePoint event=\(event.rawValue, privacy: .public) answer=\(result.answer, privacy: .public) front=\(frontApp ?? "-", privacy: .public) target=\(target ?? "-", privacy: .public)")
        return .result(value: result.answer)
    }
}

/// One quiet notification asks the restore shortcut to reevaluate the latest deadline.
enum WhitePointWakeTimer {
    nonisolated static let identifier = "app.reeldim.whitepoint-wake"
    private static var center: UNUserNotificationCenter { .current() }

    static func canNotify() async -> Bool {
        var status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.provisional])
            status = await center.notificationSettings().authorizationStatus
        }
        return status == .authorized || status == .provisional || status == .ephemeral
    }

    static func schedule(at deadline: Int64) async throws {
        let content = UNMutableNotificationContent()
        content.title = "MolReel"
        content.body = String(localized: "화면을 원래대로 돌려요")
        content.interruptionLevel = .passive
        let seconds = max(1, Double(deadline - SystemClock.wallMs()) / 1_000)
        try await center.add(UNNotificationRequest(
            identifier: identifier, content: content,
            trigger: UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)))
        automationTrace.notice("MolReelTrace whitePoint wakeIn=\(Int(seconds * 1_000), privacy: .public)")
    }

    static func cancel() {
        center.removePendingNotificationRequests(withIdentifiers: [identifier])
        center.removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}
