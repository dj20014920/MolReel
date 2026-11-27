import ReelDimCore
import SwiftUI
import WidgetKit

/// "What goes in each widget tile". This is the layout every widget starts from; one widget can still be given its
/// own tiles from the home screen (touch and hold, Edit Widget).
struct WidgetLayoutView: View {
    @Environment(AppModel.self) private var model
    @State private var layout = WidgetLayoutFile.load()
    @State private var editing: Editing?

    private struct Editing: Identifiable { let id: Int }

    private var targets: [Target] { model.state.settings.targets }

    var body: some View {
        Form {
            Section {
                preview(columns: 2, id: "widget.small.slot")
                    .frame(maxWidth: 180)
                    .frame(maxWidth: .infinity)
            } header: {
                Text(String(localized: "작은 위젯"))
            } footer: {
                Text(String(localized: "작은 위젯은 앞의 네 칸을 써요."))
            }
            Section {
                preview(columns: 4, id: "widget.slot")
            } header: {
                Text(String(localized: "중간 위젯"))
            } footer: {
                Text(String(localized: "칸을 눌러 넣을 것을 골라 주세요."))
            }
            Section {
                Button(String(localized: "기본 배치로 되돌리기")) { save(WidgetLayout()) }
                    .frame(minHeight: 44)
                    .disabled(layout.isDefault)
                    .accessibilityIdentifier("widget.reset")
            } footer: {
                Text(String(localized: "위젯을 길게 눌러 ‘위젯 편집’을 고르면 그 위젯만 다르게 꾸밀 수 있어요."))
            }
        }
        .navigationTitle(String(localized: "위젯 꾸미기"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { chooser(for: $0.id) }
    }

    private func save(_ new: WidgetLayout) {
        layout = new
        WidgetLayoutFile.save(new)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: Preview

    /// The tiles as that widget size will draw them. Both sizes share the slots, so tile 1 here is tile 1 there.
    private func preview(columns: Int, id: String) -> some View {
        let items = layout.items(count: columns * 2, apps: targets.map(\.id), quiet: model.hasPro)
        return VStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<columns, id: \.self) { column in
                        let index = row * columns + column
                        Button { editing = Editing(id: index) } label: { tile(items[index], number: index + 1) }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("\(id).\(index)")
                            .accessibilityLabel(Text("칸 \(index + 1)"))
                            .accessibilityValue(Text(name(of: items[index])))
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }

    private func tile(_ item: WidgetItem, number: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        let outlined = item == .empty || item == .add
        // The shape, not the content, sets the size: every tile is the same square whatever it holds.
        return shape
            .fill(outlined ? Color.clear : Color(uiColor: .secondarySystemBackground))
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if outlined {
                    shape.strokeBorder(Color.secondary.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [3]))
                }
            }
            .overlay { content(item).padding(4) }
            .overlay(alignment: .topLeading) {
                Text(verbatim: "\(number)").font(.system(size: 9, weight: .semibold)).foregroundStyle(.secondary).padding(5)
            }
            .contentShape(shape)
    }

    @ViewBuilder
    private func content(_ item: WidgetItem) -> some View {
        switch item {
        case .all:
            Text(verbatim: "ALL").font(.system(size: 17, weight: .heavy, design: .rounded))
                .lineLimit(1).minimumScaleFactor(0.6)
        case .app(let id):
            VStack(spacing: 2) {
                artwork(id)
                Text(label(id)).font(.system(size: 10, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
        case .quiet:
            Image(systemName: model.hasPro ? "speaker.slash.fill" : "lock.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(model.hasPro ? Color.primary : Color.secondary)
        case .add:
            Image(systemName: "plus").font(.system(size: 17, weight: .bold)).foregroundStyle(.secondary)
        case .empty:
            EmptyView()
        }
    }

    @ViewBuilder
    private func artwork(_ id: String) -> some View {
        let shape = RoundedRectangle(cornerRadius: 7, style: .continuous)
        if let image = SharedStore.widgetIconURL(id).flatMap({ UIImage(contentsOfFile: $0.path) }) {
            Image(uiImage: image).resizable().scaledToFill().frame(width: 30, height: 30).clipShape(shape)
        } else {
            Text(label(id).trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init) ?? "?")
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .frame(width: 30, height: 30)
                .background(Color.secondary.opacity(0.22), in: shape)
        }
    }

    // MARK: Chooser

    private func chooser(for index: Int) -> some View {
        NavigationStack {
            List {
                Section {
                    ForEach([WidgetSlot.auto, .all, .quiet, .add, .empty], id: \.self) { choice($0, at: index) }
                }
                if !targets.isEmpty {
                    Section(String(localized: "앱")) {
                        ForEach(targets, id: \.id) { choice(.app($0.id), at: index) }
                    }
                }
            }
            .navigationTitle(Text("칸 \(index + 1)"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "닫기")) { editing = nil }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func choice(_ slot: WidgetSlot, at index: Int) -> some View {
        Button {
            var new = layout
            new.set(slot, at: index)
            save(new)
            editing = nil
        } label: {
            HStack {
                Text(name(of: slot)).foregroundStyle(Color.primary)
                Spacer()
                if layout.slots[index] == slot { Image(systemName: "checkmark").foregroundStyle(Color.lamp) }
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .accessibilityIdentifier("widget.choice.\(slot.code)")
    }

    // MARK: Names

    private func label(_ id: String) -> String {
        (targets.first { $0.id == id }?.label ?? id).replacingOccurrences(of: " 🌙", with: "")
    }

    private func name(of slot: WidgetSlot) -> String {
        if case .app(let id) = slot { return label(id) }
        return WidgetSlotChoice.name(of: slot)
    }

    private func name(of item: WidgetItem) -> String {
        switch item {
        case .all: name(of: WidgetSlot.all)
        case .app(let id): label(id)
        case .quiet: name(of: WidgetSlot.quiet)
        case .add: name(of: WidgetSlot.add)
        case .empty: name(of: WidgetSlot.empty)
        }
    }
}
