import AppIntents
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
    /// Switched on but waiting for Pro: the tile opens the app instead of toggling.
    let locked: Bool
    /// App artwork the app saved for the widget; nil until the app has been opened once.
    let icon: UIImage?
}

struct AutoDimEntry: TimelineEntry {
    let date: Date
    let enabled: Bool
    let available: Bool
    let targets: [WidgetTarget]
    /// Days left in the Pro trial, shown under ALL so the end is never a surprise.
    var trialDaysLeft: Int?
    /// Shown only while home mode is in use.
    var place: Place?
    /// The "quiet when I go out" switch: nil without Pro (no tile), else on or off.
    var quiet: Bool?
    var quietMode = LeaveMode.media
    /// What goes in each tile: the app's layout with this widget's own choices on top.
    var layout = WidgetLayout()

    static let placeholder = AutoDimEntry(date: .now, enabled: false, available: true, targets: [])
    static let unavailable = AutoDimEntry(date: .now, enabled: false, available: false, targets: [])
}

struct AutoDimProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> AutoDimEntry { .placeholder }

    func snapshot(for configuration: WidgetSlotsIntent, in context: Context) async -> AutoDimEntry {
        context.isPreview ? .placeholder : Self.current(configuration)
    }

    func timeline(for configuration: WidgetSlotsIntent, in context: Context) async -> Timeline<AutoDimEntry> {
        // The app and the toggle intents reload timelines; this is only a stale-state fallback.
        var entries = [Self.current(configuration)]
        // The trial ends on its own; show the locks at that moment, not half an hour later.
        if let start = ProFile.load().trialStartedAt {
            let end = Date(timeIntervalSince1970: Double(start + ProState.trialMs) / 1000)
            if end > .now, end < Date().addingTimeInterval(30 * 60) { entries.append(Self.current(configuration, at: end)) }
        }
        return Timeline(entries: entries, policy: .after(Date().addingTimeInterval(30 * 60)))
    }

    private static func current(_ configuration: WidgetSlotsIntent, at date: Date = .now) -> AutoDimEntry {
        guard let engine = try? Engine.requireShared() else { return .unavailable }
        guard let state = (try? engine.store.loadState()) ?? nil,
              state.installationId == engine.installationId else { return .unavailable }
        let now = Int(date.timeIntervalSince1970 * 1000)
        AppRulesFile.migrateLegacyAwayOnly(settings: state.settings, nowMs: now)
        let pro = ProFile.load()
        let rules = AppRulesFile.load()
        let proOnlyIds = rules.proOnlyTargetIds
        let targets = state.settings.targets.map {
            let locked = pro.gated(state.settings, targetId: $0.id, proOnlyIds: proOnlyIds, at: now)
            return WidgetTarget(id: $0.id, label: $0.label, isOn: $0.entry && !locked, locked: locked,
                                icon: SharedStore.widgetIconURL($0.id).flatMap { UIImage(contentsOfFile: $0.path) })
        }
        let homeMode = pro.hasPro(at: now) && (pro.muteOnLeave || rules.hasAnyAwayApp || pro.place != .unknown)
        return AutoDimEntry(date: date, enabled: state.settings.enabled, available: true, targets: Array(targets),
                            trialDaysLeft: pro.trialDaysLeft(at: now), place: homeMode ? pro.place : nil,
                            quiet: pro.hasPro(at: now) ? pro.muteOnLeave : nil, quietMode: pro.leaveMode,
                            layout: WidgetLayoutFile.load().overlaid(by: configuration.overrides))
    }
}

struct AutoDimWidget: Widget {
    var body: some WidgetConfiguration {
        // Same kind as the widget that could not be edited, so the ones already on a home screen stay.
        AppIntentConfiguration(kind: "AutoDimWidget", intent: WidgetSlotsIntent.self, provider: AutoDimProvider()) { entry in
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
    /// "Quiet when I go out", on or off. nil = chosen for the tile but waiting for Pro.
    case quiet(Bool?)
    case empty
}

private struct AutoDimWidgetView: View {
    let entry: AutoDimEntry
    @Environment(\.widgetFamily) private var family
    private let addURL = URL(string: "molreel://targets/add")!
    private let proURL = URL(string: "molreel://pro")!

    /// Two rows; only the number of columns changes with the widget size.
    private var columns: Int { family == .systemMedium ? 4 : 2 }

    /// The user's layout decides; left alone it is ALL, the apps in order, "+", and with Pro the going-out switch last.
    private var cells: [WidgetCell] {
        let targets = Dictionary(entry.targets.map { ($0.id, $0) }) { first, _ in first }
        return entry.layout.items(count: columns * 2, apps: entry.targets.map(\.id), quiet: entry.quiet != nil).map {
            switch $0 {
            case .all: .master
            case .app(let id): targets[id].map { .target($0) } ?? .add
            case .quiet: .quiet(entry.quiet)
            case .add: .add
            case .empty: .empty
            }
        }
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
                VStack(spacing: 2) {
                    Text(verbatim: "ALL")
                        .font(.system(size: 22, weight: .heavy, design: .rounded))
                        .foregroundStyle(entry.enabled ? Color.primary : Color.secondary.opacity(0.6))
                    if let days = entry.trialDaysLeft {
                        Text("체험 \(days)일")
                            .font(.system(size: 10, weight: .semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .foregroundStyle(.secondary)
                    } else if let place = entry.place, place != .unknown {
                        Image(systemName: place == .home ? "house.fill" : "figure.walk")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .accessibilityLabel(place == .home ? Text("지금 집") : Text("지금 밖"))
                    }
                }
            }
            .toggleStyle(WidgetTileToggleStyle())
            .disabled(!entry.available)
            .accessibilityLabel(Text("자동으로 어둡게"))

        case .target(let target) where target.locked:
            // Waiting for Pro: a switch here would look broken, so the tile opens the app's Pro screen.
            Link(destination: proURL) {
                VStack(spacing: 3) {
                    artwork(target).grayscale(1).opacity(0.5)
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold))
                                .padding(3).background(.thinMaterial, in: Circle())
                        }
                    Text(verbatim: "Pro")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: WidgetTile.corner, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground)))
            }
            // Every app tile fades while ALL is off, a locked one too.
            .opacity(entry.enabled ? 1 : 0.22)
            .accessibilityLabel(Text(target.label))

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

        case .quiet(nil):
            // Chosen for this tile without Pro: like a locked app, it opens the app's Pro screen.
            Link(destination: proURL) {
                VStack(spacing: 4) {
                    Image(systemName: quietSymbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color.secondary.opacity(0.6))
                        .overlay(alignment: .bottomTrailing) {
                            Image(systemName: "lock.fill").font(.system(size: 11, weight: .bold))
                                .padding(3).background(.thinMaterial, in: Circle()).offset(x: 12, y: 8)
                        }
                    Text(verbatim: "Pro")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: WidgetTile.corner, style: .continuous)
                    .fill(Color(uiColor: .secondarySystemBackground)))
            }
            .accessibilityLabel(Text("외출할 때 조용히"))

        case .empty:
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .accessibilityHidden(true)

        case .quiet(let on?):
            Toggle(isOn: on, intent: ToggleLeaveQuietIntent()) {
                VStack(spacing: 4) {
                    Image(systemName: quietSymbol)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(on ? Color.primary : Color.secondary.opacity(0.6))
                    Text("외출")
                        .font(.system(size: 10, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(on ? Color.primary : Color.secondary)
                }
            }
            .toggleStyle(WidgetTileToggleStyle())
            .disabled(!entry.available)
            .accessibilityLabel(Text("외출할 때 조용히"))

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

    /// The chosen quiet mode, so the tile says what will happen without words.
    private var quietSymbol: String {
        switch entry.quietMode {
        case .media: "speaker.slash.fill"
        case .silent: "bell.slash.fill"
        case .dnd: "moon.fill"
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
