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
                Text(String(localized: "기록이 아직 없어요."))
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
        .navigationTitle(String(localized: "최근 기록"))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ShareLink(item: model.exportText) { Text(String(localized: "공유")) }
        }
    }
}

struct Outcome {
    var title: String

    /// Low-level bookkeeping codes are hidden; everything a person would ask about is shown.
    static func describe(_ code: String) -> Outcome? {
        let table: [String: String] = [
            "CANDIDATE_RECORDED": String(localized: "알림을 받았어요"),
            "ENTRY_DIM_ACCEPTED": String(localized: "어둡게 했어요"),
            "NOTIFICATION_DIM_ACCEPTED": String(localized: "어둡게 했어요"),
            "PENDING_ENTRY_STARTED": String(localized: "어둡게 했어요"),
            "DIM_APPLIED": String(localized: "어둡게 했어요"),
            "BANNER_HIDDEN": String(localized: "되돌렸어요"),
            "NOT_READY_RESTORE": String(localized: "되돌렸어요"),
            "RESTORED": String(localized: "되돌렸어요"),
            "MANUAL_RESTORE_DONE": String(localized: "되돌렸어요"),
            "BYPASSED_ALREADY_AT_OR_BELOW_TARGET": String(localized: "그대로 뒀어요"),
            "RESTORE_SKIPPED_EXTERNAL_CHANGE": String(localized: "그대로 뒀어요"),
            "RESTORE_SUPERSEDED_BY_EXTERNAL_CHANGE": String(localized: "그대로 뒀어요"),
            "LATE_CANDIDATE": String(localized: "그대로 뒀어요"),
            "NOTIFICATION_CLICK_PROMOTED": String(localized: "그대로 뒀어요"),
            "TARGET_NOT_CONFIGURED": String(localized: "하지 않았어요"),
            "CANDIDATE_EXPIRED": String(localized: "최근 릴스 알림이 있을 때만 밝기를 낮춥니다."),
            "ENTRY_WITHOUT_CANDIDATE": String(localized: "최근 릴스 알림이 있을 때만 밝기를 낮춥니다."),
            "ENTRY_NOT_CONFIRMED": String(localized: "하지 않았어요"),
            "CANDIDATE_IGNORED_NOT_READY": String(localized: "준비가 끝나지 않아 아직 동작하지 않습니다. 준비 상태에서 남은 단계를 확인하세요."),
            "ENTRY_IGNORED_NOT_READY": String(localized: "준비가 끝나지 않아 아직 동작하지 않습니다. 준비 상태에서 남은 단계를 확인하세요."),
            "AUTO_MODE_CONSENT_REQUIRED": String(localized: "하지 않았어요"),
            "CLOCK_ORDER_ERROR": String(localized: "하지 않았어요"),
            "DIM_FAILED_NO_EFFECT": String(localized: "실패했어요"),
            "DIM_NO_EFFECT_OBSERVED": String(localized: "실패했어요"),
            "RESTORE_FAILED": String(localized: "실패했어요"),
            "RESTORE_NOT_EFFECTIVE": String(localized: "실패했어요"),
            "BRIGHTNESS_READ_FAILED": String(localized: "실패했어요"),
            "SNAPSHOT_PERSIST_FAILED": String(localized: "실패했어요"),
            "OPERATION_INDETERMINATE": String(localized: "확인이 필요해요"),
            "OPERATION_RESULT_TIMEOUT": String(localized: "확인이 필요해요"),
            "PROCESS_RESTART_DURING_OPERATION": String(localized: "확인이 필요해요"),
            "REBOOT_WITH_OPEN_SESSION": String(localized: "확인이 필요해요"),
            "RECOVERY_DISMISSED_BY_USER": String(localized: "그대로 뒀어요"),
            "DATA_RESET_DONE": String(localized: "모두 지웠어요"),
        ]
        return table[code].map(Outcome.init)
    }
}
