import ReelDimCore
import ReelDimEngine
import SwiftUI

/// Results are kept as separate outcomes — applied, not applied, not restored, possible misfire —
/// so a missed run is never shown as success (FR-16).
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let rows = model.diagnostics.compactMap { r in Outcome.describe(r.code).map { (r, $0) } }
        List {
            if rows.isEmpty {
                Text(String(localized: "아직 밝기를 바꾼 기록이 없어요. 선택한 앱을 열거나 알림 배너가 사라지면 여기에 결과가 남아요."))
                    .foregroundStyle(.secondary)
            }
            // Several outcomes can share a millisecond in the same committed transaction.
            ForEach(rows.indices, id: \.self) { index in
                let (record, outcome) = rows[index]
                VStack(alignment: .leading, spacing: 3) {
                    Text(outcome.title)
                    Text(Date(timeIntervalSince1970: Double(record.wallClockMs) / 1000)
                        .formatted(date: .abbreviated, time: .standard))
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .navigationTitle(String(localized: "최근 밝기 변화"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ShareLink(item: model.exportText) { Text(String(localized: "기록 공유")) }
        }
    }
}

struct Outcome {
    var title: String

    /// Low-level bookkeeping codes are hidden; everything a person would ask about is shown.
    static func describe(_ code: String) -> Outcome? {
        let table: [String: String] = [
            "CANDIDATE_RECORDED": String(localized: "릴스 알림 기록"),
            "ENTRY_DIM_ACCEPTED": String(localized: "앱을 열어서 어둡게 함"),
            "NOTIFICATION_DIM_ACCEPTED": String(localized: "알림 도착: 어둡게 함"),
            "BANNER_HIDDEN": String(localized: "알림이 사라져서 밝기 되돌림"),
            "NOTIFICATION_CLICK_PROMOTED": String(localized: "알림 탭: 나갈 때까지 유지"),
            "TARGET_NOT_CONFIGURED": String(localized: "동작 안 함: 선택한 대상 앱이 아님"),
            "PENDING_ENTRY_STARTED": String(localized: "앱 전환: 새 대상 어둡게 함"),
            "NOT_READY_RESTORE": String(localized: "설정이 풀려서 밝기 되돌림"),
            "DIM_APPLIED": String(localized: "어둡게 함"),
            "BYPASSED_ALREADY_AT_OR_BELOW_TARGET": String(localized: "이미 어두워서 그대로 둠"),
            "RESTORED": String(localized: "원래 밝기로 되돌림"),
            "MANUAL_RESTORE_DONE": String(localized: "직접 되돌림"),
            "RESTORE_SKIPPED_EXTERNAL_CHANGE": String(localized: "직접 바꾼 밝기를 그대로 둠"),
            "RESTORE_SUPERSEDED_BY_EXTERNAL_CHANGE": String(localized: "되돌린 직후 밝기가 바뀌어 그대로 둠"),
            "CANDIDATE_EXPIRED": String(localized: "동작 안 함: 알림 뒤 시간이 너무 지남"),
            "ENTRY_WITHOUT_CANDIDATE": String(localized: "동작 안 함: 최근 릴스 알림 없음"),
            "LATE_CANDIDATE": String(localized: "이미 Instagram을 사용 중이라 그대로 뒀어요"),
            "ENTRY_NOT_CONFIRMED": String(localized: "동작 안 함: 알림을 눌렀지만 Instagram이 열리지 않음"),
            "CLOCK_ORDER_ERROR": String(localized: "연결이 늦어져 밝기를 바꾸지 않았어요"),
            "CANDIDATE_IGNORED_NOT_READY": String(localized: "동작 안 함: 준비가 끝나지 않음"),
            "ENTRY_IGNORED_NOT_READY": String(localized: "동작 안 함: 준비가 끝나지 않음"),
            "AUTO_MODE_CONSENT_REQUIRED": String(localized: "동작 안 함: 자동 밝기 일시 해제 동의 필요"),
            "BRIGHTNESS_READ_FAILED": String(localized: "동작 안 함: 현재 밝기를 읽지 못함"),
            "SNAPSHOT_PERSIST_FAILED": String(localized: "동작 안 함: 원래 밝기를 저장하지 못함"),
            "DIM_FAILED_NO_EFFECT": String(localized: "어둡게 하지 못함"),
            "DIM_NO_EFFECT_OBSERVED": String(localized: "어둡게 하지 못함"),
            "RESTORE_FAILED": String(localized: "되돌리지 못함"),
            "RESTORE_NOT_EFFECTIVE": String(localized: "되돌리지 못함"),
            "OPERATION_INDETERMINATE": String(localized: "밝기를 되돌렸는지 확인이 필요해요"),
            "OPERATION_RESULT_TIMEOUT": String(localized: "밝기를 되돌렸는지 확인이 필요해요"),
            "PROCESS_RESTART_DURING_OPERATION": String(localized: "앱이 종료되어 결과 확인 불가"),
            "REBOOT_WITH_OPEN_SESSION": String(localized: "다시 시작한 뒤 자동으로 되돌리지 않음"),
            "RECOVERY_DISMISSED_BY_USER": String(localized: "지금 밝기를 유지하기로 함"),
            "DATA_RESET_DONE": String(localized: "설정과 기록을 지움"),
        ]
        return table[code].map(Outcome.init)
    }
}
