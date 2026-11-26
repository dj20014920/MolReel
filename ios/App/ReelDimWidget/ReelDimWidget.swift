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
    /// App artwork the app saved for the widget; nil until the app has been opened once.
    let icon: UIImage?
}

struct AutoDimEntry: TimelineEntry {
    let date: Date
    let enabled: Bool
    let available: Bool
    let targets: [WidgetTarget]

    static let placeholder = AutoDimEntry(date: .now, enabled: false, available: true, targets: [])
    static let unavailable = AutoDimEntry(date: .now, enabled: false, available: false, targets: [])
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
        let targets = state.settings.targets.prefix(7).map {
            WidgetTarget(id: $0.id, label: $0.label, isOn: $0.entry,
                         icon: SharedStore.widgetIconURL($0.id).flatMap { UIImage(contentsOfFile: $0.path) })
        }
        return AutoDimEntry(date: .now, enabled: state.settings.enabled, available: true, targets: Array(targets))
    }
}

struct AutoDimWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "AutoDimWidget", provider: AutoDimProvider()) { entry in
            AutoDimWidgetView(entry: entry)
                .containerBackground(for: .widget) { Color(uiColor: .systemBackground) }
        }
        .configurationDisplayName(Text("자동으로 어둡게"))
        .description(Text("앱별로 껐다 켤 수 있어요."))
        .supportedFamilies([.systemSmall, .systemMedium])
        .contentMarginsDisabled()
    }
}

private enum WidgetCell {
    case master
    case target(WidgetTarget)
    case add
}

private struct AutoDimWidgetView: View {
    let entry: AutoDimEntry
    @Environment(\.widgetFamily) private var family
    private let addURL = URL(string: "molreel://targets/add")!

    /// Two rows; only the number of columns changes with the widget size.
    private var columns: Int { family == .systemMedium ? 4 : 2 }

    private var cells: [WidgetCell] {
        var result: [WidgetCell] = [.master]
        result += entry.targets.prefix(columns * 2 - 1).map { .target($0) }
        while result.count < columns * 2 { result.append(.add) }
        return result
    }

    var body: some View {
        let cells = cells
        VStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<columns, id: \.self) { column in
                        cellView(cells[row * columns + column])
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(8)
    }

    @ViewBuilder
    private func cellView(_ cell: WidgetCell) -> some View {
        switch cell {
        case .master:
            Toggle(isOn: entry.enabled, intent: ToggleAutoDimIntent()) {
                Text(verbatim: "ALL")
                    .font(.system(size: 22, weight: .heavy, design: .rounded))
                    .foregroundStyle(entry.enabled ? Color.primary : Color.secondary.opacity(0.6))
            }
            .toggleStyle(WidgetTileToggleStyle())
            .disabled(!entry.available)
            .accessibilityLabel(Text("자동으로 어둡게"))

        case .target(let target):
            Toggle(isOn: target.isOn, intent: ToggleWidgetTargetIntent(targetId: target.id)) {
                VStack(spacing: 3) {
                    artwork(target)
                        .grayscale(target.isOn ? 0 : 1)
                        .opacity(target.isOn ? 1 : 0.5)
                    // The home screen icon's name carries a " 🌙" marker; the tile is too small for it.
                    Text(target.label.replacingOccurrences(of: " 🌙", with: ""))
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(target.isOn ? Color.primary : Color.secondary)
                        .padding(.horizontal, 3)
                }
            }
            .toggleStyle(WidgetTileToggleStyle())
            .disabled(!entry.available)
            .opacity(entry.enabled ? 1 : 0.22)
            .accessibilityLabel(Text(target.label))

        case .add:
            Link(destination: addURL) {
                VStack(spacing: 4) {
                    Image(systemName: "plus")
                        .font(.system(size: 18, weight: .bold))
                    Text("앱 추가")
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .foregroundStyle(.secondary)
                .background(
                    RoundedRectangle(cornerRadius: WidgetTile.corner, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.25),
                                      style: StrokeStyle(lineWidth: 1, dash: [3]))
                )
            }
            .accessibilityLabel(Text("앱 추가"))
        }
    }

    /// The app's own artwork, or its first letter until the app has saved the artwork.
    @ViewBuilder
    private func artwork(_ target: WidgetTarget) -> some View {
        let shape = RoundedRectangle(cornerRadius: WidgetTile.artwork * 0.23, style: .continuous)
        Group {
            if let icon = target.icon {
                Image(uiImage: icon)
                    .resizable()
                    .widgetAccentedRenderingMode(.fullColor)
                    .scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.22)
                    Text(target.label.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init) ?? "?")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                }
            }
        }
        .frame(width: WidgetTile.artwork, height: WidgetTile.artwork)
        .clipShape(shape)
        .overlay(shape.strokeBorder(Color.primary.opacity(0.08)))
    }
}

private enum WidgetTile {
    static let artwork: CGFloat = 40
    static let corner: CGFloat = 16
}

/// A tile that is only its content: the artwork goes gray when the switch is off.
private struct WidgetTileToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(
                RoundedRectangle(cornerRadius: WidgetTile.corner, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground))
            )
    }
}
