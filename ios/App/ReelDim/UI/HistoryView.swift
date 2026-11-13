import ReelDimCore
import ReelDimEngine
import SwiftUI

/// Last received runs, not an unobservable claim that iOS applied the filter.
struct HistoryView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let names = [WhitePointAutomation.apps: String(localized: "앱을 열고 나갈 때"),
                     WhitePointAutomation.notifications: String(localized: "알림이 올 때"),
                     WhitePointAutomation.wake: String(localized: "알림이 사라진 뒤")]
        let rows = model.runs.compactMap { key, date in names[key].map { ($0, date) } }
            .sorted { $0.1 > $1.1 }
        List {
            if rows.isEmpty {
                Text(String(localized: "기록이 아직 없어요."))
                    .foregroundStyle(.secondary)
            }
            ForEach(rows.indices, id: \.self) { index in
                let (title, date) = rows[index]
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                    Text(Date(timeIntervalSince1970: Double(date) / 1000)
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
