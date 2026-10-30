import ReelDimCore
import ReelDimEngine
import SwiftUI
import UIKit
import WidgetKit

@main
struct ReelDimWidgetBundle: WidgetBundle {
    var body: some Widget { AutoDimWidget() }
}

struct WidgetTarget: Hashable {
    let id: String
    let label: String
    let isOn: Bool
}

struct AutoDimEntry: TimelineEntry {
    let date: Date
    let enabled: Bool
    let ready: Bool
    let needsRecovery: Bool
    let available: Bool
    let targets: [WidgetTarget]

    static let placeholder = AutoDimEntry(date: .now, enabled: false, ready: false,
                                          needsRecovery: false, available: true, targets: [])
    static let unavailable = AutoDimEntry(date: .now, enabled: false, ready: false,
                                          needsRecovery: false, available: false, targets: [])
}

struct AutoDimProvider: TimelineProvider {
    func placeholder(in context: Context) -> AutoDimEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping (AutoDimEntry) -> Void) {
        completion(context.isPreview ? .placeholder : Self.current())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<AutoDimEntry>) -> Void) {
        // The app and both toggle intents reload timelines; this is only a stale-state fallback.
        completion(Timeline(entries: [Self.current()], policy: .after(Date().addingTimeInterval(30 * 60))))
    }

    private static func current() -> AutoDimEntry {
        guard let engine = try? Engine.requireShared() else { return .unavailable }
        guard let state = (try? engine.store.loadState()) ?? nil,
              state.installationId == engine.installationId else { return .unavailable }
        let targets = state.settings.targets.prefix(3).map {
            WidgetTarget(id: $0.id, label: $0.label, isOn: $0.isActive)
        }
        return AutoDimEntry(date: .now,
                            enabled: state.settings.enabled,
                            ready: state.readiness == .ready && state.session?.state != .recoveryRequired,
                            needsRecovery: state.session?.state == .recoveryRequired,
                            available: true,
                            targets: Array(targets))
    }
}

struct AutoDimWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AutoDimWidget", provider: AutoDimProvider()) { entry in
            AutoDimWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
        }
        .configurationDisplayName(Text("자동 밝기 낮추기"))
        .description(Text("이 앱의 자동 화면 어둡게를 잠시 꺼요."))
        .supportedFamilies([.systemSmall])
    }
}

private enum WidgetCell {
    case master
    case target(WidgetTarget)
    case add
}

private struct AutoDimWidgetView: View {
    let entry: AutoDimEntry
    private let addURL = URL(string: "molreel://targets/add")!

    private var cells: [WidgetCell] {
        var result: [WidgetCell] = [.master]
        result += entry.targets.prefix(3).map { .target($0) }
        while result.count < 4 { result.append(.add) }
        return result
    }

    var body: some View {
        VStack(spacing: 4) {
            HStack(spacing: 4) {
                cellView(cells[0])
                cellView(cells[1])
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 4) {
                cellView(cells[2])
                cellView(cells[3])
            }
            .frame(maxHeight: .infinity)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(2)
    }

    @ViewBuilder
    private func cellView(_ cell: WidgetCell) -> some View {
        switch cell {
        case .master:
            Toggle(isOn: entry.enabled, intent: ToggleAutoDimIntent()) {
                VStack(alignment: .center, spacing: 0) {
                    Text(verbatim: "ALL")
                        .font(.caption.weight(.bold))
                    Text(status)
                        .font(.system(size: 8))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity, alignment: .center)
            }
            .toggleStyle(WidgetCellToggleStyle())
            .disabled(!entry.available)
            .accessibilityLabel(Text("자동 밝기 낮추기"))

        case .target(let target):
            Toggle(isOn: target.isOn, intent: ToggleWidgetTargetIntent(targetId: target.id)) {
                Text(target.label)
                    .font(.caption2.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .toggleStyle(WidgetCellToggleStyle())
            .disabled(!entry.available)
            .opacity(entry.enabled ? 1 : 0.55)
            .accessibilityLabel(Text(target.label))

        case .add:
            Link(destination: addURL) {
                VStack(spacing: 1) {
                    Image(systemName: "plus")
                        .font(.system(size: 11, weight: .bold))
                    Text("앱 추가")
                        .font(.system(size: 8))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(.secondary)
                .background(
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.secondary.opacity(0.25),
                                      style: StrokeStyle(lineWidth: 1, dash: [3]))
                )
            }
            .accessibilityLabel(Text("앱 추가"))
        }
    }

    private var status: LocalizedStringKey {
        if !entry.available { return "앱 고르기" }
        if entry.targets.isEmpty { return "앱 추가" }
        if entry.needsRecovery { return "밝기를 골라 주세요" }
        if !entry.enabled { return "꺼져 있어요" }
        return entry.ready ? "준비됐어요" : "확인 전"
    }
}

private struct WidgetCellToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .padding(.horizontal, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: 8)
                    .fill(configuration.isOn ? Color.orange.opacity(0.24) : Color.secondary.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 8)
                    .stroke(configuration.isOn ? Color.orange.opacity(0.85) : Color.secondary.opacity(0.16),
                            lineWidth: 1)
            )
            .foregroundStyle(configuration.isOn ? Color.primary : Color.secondary)
    }
}
