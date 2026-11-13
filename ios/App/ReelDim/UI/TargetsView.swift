import Foundation
import ReelDimCore
import ReelDimEngine
import SwiftUI

/// The same per-app list as Home, kept for the widget's deep link.
struct TargetsView: View {
    @Environment(AppModel.self) private var model
    @State private var adding: Bool

    /// Deep link from the widget's plus button opens the app picker immediately.
    init(openPickerOnAppear: Bool = false) {
        _adding = State(initialValue: openPickerOnAppear)
    }

    var body: some View {
        List {
            TargetsSections(adding: $adding)
        }
        .listSectionSpacing(.compact)
        .navigationTitle(String(localized: "앱"))
        .navigationBarTitleDisplayMode(.inline)
        .targetPicker(isPresented: $adding)
    }
}

/// What dims one app. Each switch is independent and the same for every app, Instagram included.
struct TargetTriggers: Equatable {
    var notification = false
    var entry = false

    init(notification: Bool = false, entry: Bool = false) {
        self.notification = notification
        self.entry = entry
    }

    init(_ target: Target) {
        self.init(notification: target.notification, entry: target.entry)
    }

    var isEmpty: Bool { !notification && !entry }

    func applying(to target: Target) -> Target {
        var updated = target
        updated.notification = notification
        updated.entry = entry
        updated.verifiedWording = false
        return updated
    }

    /// The closed dropdown shows exactly what is on, in the same order as the menu.
    var summary: String {
        let parts = [notification ? String(localized: "알림") : nil,
                     entry ? String(localized: "앱 열 때") : nil].compactMap { $0 }
        return parts.isEmpty ? String(localized: "사용 안 함") : parts.joined(separator: " · ")
    }
}

/// One Shortcuts automation a target needs, with the app's only trustworthy signal: it has run here.
struct ShortcutSlot: Identifiable {
    let id: String
    let title: String
    let template: AutomationTemplate
    let done: Bool
}

extension AppModel {
    // One shared installation, independent of the number of selected apps.
    func slots(for target: Target) -> [ShortcutSlot] { [] }

    /// At most three publisher-authored automations, regardless of the number of targets.
    func globalSlots() -> [ShortcutSlot] {
        let targets = state.settings.targets
        var slots: [ShortcutSlot] = []
        if targets.contains(where: \.entry) {
            slots.append(ShortcutSlot(id: "wp.apps", title: String(localized: "앱을 열고 나갈 때"),
                                      template: .wpApps,
                                      done: runs[WhitePointAutomation.apps] != nil))
        }
        if targets.contains(where: \.notification) {
            slots.append(ShortcutSlot(id: "wp.notification", title: String(localized: "알림이 올 때"),
                                      template: .wpNotifications,
                                      done: runs[WhitePointAutomation.notifications] != nil))
            slots.append(ShortcutSlot(id: "wp.wake", title: String(localized: "알림이 사라진 뒤"),
                                      template: .wpWake,
                                      done: runs[WhitePointAutomation.wake] != nil))
        }
        return slots
    }
}

/// Home's app list: one compact section. Each app shows its dropdown and only the shortcuts it still needs.
struct TargetsSections: View {
    @Environment(AppModel.self) private var model
    @Binding var adding: Bool
    @State private var activeTemplate: AutomationTemplate?
    @State private var importError: String?
    @State private var pendingDelete: Target?

    private var importLocked: Bool {
        !model.canUseEngine || model.isBusy || model.testRecoveryPending || model.state.session != nil
    }

    var body: some View {
        let targets = model.state.settings.targets
        let globalSlots = model.globalSlots()
        if !globalSlots.isEmpty {
            Section {
                ForEach(globalSlots) { slot in
                    if slot.done { doneSlotRow(slot) } else { slotRow(slot) }
                }
            } header: {
                Text("처음 한 번 연결")
            } footer: {
                Text("실행 기록은 자동화가 지금 켜져 있다는 뜻은 아니에요. 새 단축어를 연결한 뒤 예전 MolReel 자동화는 꺼 주세요.")
            }
        }
        Section {
            if let importError {
                Label(importError, systemImage: "exclamationmark.triangle").font(.footnote)
            }
            ForEach(targets, id: \.id) { target in
                appRow(target)
                ForEach(model.slots(for: target).filter { !$0.done }) { slot in
                    slotRow(slot)
                }
            }
            Button { adding = true } label: {
                Label(String(localized: "앱 추가"), systemImage: "plus")
                    .font(.subheadline.weight(.medium))
            }
            .accessibilityIdentifier("targets.add")
            .disabled(model.isBusy || !model.canUseEngine || targets.count >= SettingsValidation.maxTargets)
        }
        // Presentation lives on one view; a modifier on a list fragment would be copied per row.
        .sheet(item: $activeTemplate) { template in
            if let url = template.url {
                ShortcutInstaller(url: url) { error in
                    activeTemplate = nil
                    importError = error
                }
                .presentationDetents([.medium])
            }
        }
        .confirmationDialog(
            String(localized: "이 앱을 뺄까요?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { target in
            Button(String(localized: "빼기"), role: .destructive) {
                model.removeTarget(id: target.id)
                pendingDelete = nil
            }
            Button(String(localized: "취소"), role: .cancel) { pendingDelete = nil }
        } message: { _ in
            Text(String(localized: "단축어의 자동화는 직접 꺼 주세요."))
        }
        if !globalSlots.allSatisfy(\.done)
            || targets.contains(where: { target in model.slots(for: target).contains { !$0.done } }) {
            ShortcutGuideSection()
        }
    }

    private func appRow(_ target: Target) -> some View {
        let slots = model.slots(for: target)
        let missing = slots.filter { !$0.done }.count
        let name = TargetCatalog.displayName(id: target.id, fallback: target.label)
        return HStack(spacing: 10) {
            AppIconView(url: TargetCatalog.iconURL(forTargetId: target.id), name: name, size: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text(name)
                    .font(.body.weight(.medium))
                    .lineLimit(1)
                if let status = status(target, slots: slots, missing: missing) {
                    Text(status)
                        .font(.caption)
                        .foregroundStyle(missing > 0 ? Color.lamp : Color.readableSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 6)
            TriggerMenu(target: target, doneSlots: model.globalSlots().filter(\.done),
                        onReinstall: { install($0) }, onRemove: { pendingDelete = target })
        }
    }

    /// One short line instead of a footer: what is left, or when this target last reached the app.
    /// A run is past evidence, not proof that the automation is still enabled.
    private func status(_ target: Target, slots: [ShortcutSlot], missing: Int) -> String? {
        if TargetCatalog.app(forTargetId: target.id) == nil && !TargetTriggers(target).isEmpty {
            return String(localized: "아직 연결할 수 없는 앱이에요.")
        }
        if missing > 0 { return String(localized: "단축어 \(missing)개 남음") }
        guard !TargetTriggers(target).isEmpty else { return nil }
        let keys = [target.entry ? "WP:TARGET:\(target.id):app" : nil,
                    target.notification ? "WP:TARGET:\(target.id):notification" : nil].compactMap { $0 }
        guard let last = keys.compactMap({ model.runs[$0] }).max() else { return nil }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        let relative = formatter.localizedString(for: Date(timeIntervalSince1970: Double(last) / 1_000),
                                                 relativeTo: Date())
        return String(localized: "마지막 실행 \(relative)")
    }

    private func install(_ template: AutomationTemplate) {
        guard template.url != nil else {
            importError = String(localized: "단축어 파일을 찾지 못했어요. 앱을 최신 버전으로 업데이트해 주세요.")
            return
        }
        importError = nil
        activeTemplate = template
    }

    private func doneSlotRow(_ slot: ShortcutSlot) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.footnote)
                .foregroundStyle(Color.lamp)
                .accessibilityHidden(true)
            Text(slot.title)
                .font(.subheadline)
            Spacer()
            Text(String(localized: "실행 확인"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.readableSecondary)
        }
    }

    private func slotRow(_ slot: ShortcutSlot) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "circle.dashed")
                .font(.footnote)
                .foregroundStyle(Color.readableSecondary)
                .accessibilityHidden(true)
            Text(slot.title)
                .font(.subheadline)
            Spacer()
            Button(String(localized: "추가")) { install(slot.template) }
                .font(.subheadline.weight(.semibold))
                .buttonStyle(.borderless)
                .tint(Color.lamp)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
                .disabled(importLocked)
                .accessibilityIdentifier("setup.install.\(slot.id)")
        }
    }
}

/// The per-app dropdown. It stays open while switches change so several can be set in one go.
private struct TriggerMenu: View {
    @Environment(AppModel.self) private var model
    let target: Target
    let doneSlots: [ShortcutSlot]
    let onReinstall: (AutomationTemplate) -> Void
    let onRemove: () -> Void

    var body: some View {
        let triggers = TargetTriggers(target)
        Menu {
            Toggle(String(localized: "알림이 올 때"), isOn: binding(\.notification))
            Toggle(String(localized: "앱을 열 때"), isOn: binding(\.entry))
            if !doneSlots.isEmpty {
                // Already-run shortcuts leave the list; re-importing one stays one tap away here.
                Menu(String(localized: "다시 추가")) {
                    ForEach(doneSlots) { slot in
                        Button(slot.title) { onReinstall(slot.template) }
                    }
                }
            }
            Divider()
            Button(String(localized: "앱 빼기"), systemImage: "minus.circle", role: .destructive, action: onRemove)
        } label: {
            HStack(spacing: 3) {
                Text(triggers.summary)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(triggers.isEmpty ? Color.readableSecondary : Color.primary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color(uiColor: .tertiarySystemFill)))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .menuActionDismissBehavior(.disabled)
        .disabled(model.isBusy || !model.canUseEngine)
        .accessibilityLabel(String(localized: "어둡게 할 때"))
        .accessibilityValue(triggers.summary)
        .accessibilityIdentifier("targets.mode.\(target.id)")
    }

    private func binding(_ key: WritableKeyPath<TargetTriggers, Bool>) -> Binding<Bool> {
        Binding(
            get: { TargetTriggers(target)[keyPath: key] },
            set: { on in
                var triggers = TargetTriggers(target)
                triggers[keyPath: key] = on
                model.setTriggers(id: target.id, triggers)
            })
    }
}

extension View {
    /// Catalog → triggers, full screen so the list behind never shows through.
    func targetPicker(isPresented: Binding<Bool>) -> some View {
        modifier(TargetPickerModifier(isPresented: isPresented))
    }
}

private struct TargetPickerModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        content.fullScreenCover(isPresented: $isPresented) {
            TargetSelectionFlow(existing: Set(model.state.settings.targets.map(\.id))) { apps, triggers in
                model.addCatalogTargets(apps, triggers: triggers)
            }
        }
    }
}

struct TargetSelectionFlow: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<String>
    let onApply: ([CatalogApp], TargetTriggers) -> Bool
    @State private var selectedApps: [CatalogApp]?

    var body: some View {
        if let apps = selectedApps {
            TargetTriggerSheet(apps: apps) { triggers in
                if onApply(apps, triggers) { dismiss() }
            }
        } else {
            TargetCatalogSheet(existing: existing, dismissAfterSelection: false) { apps in
                selectedApps = apps
            }
        }
    }
}

private struct TargetTriggerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let apps: [CatalogApp]
    let onApply: (TargetTriggers) -> Void
    @State private var triggers: TargetTriggers

    init(apps: [CatalogApp], onApply: @escaping (TargetTriggers) -> Void) {
        self.apps = apps
        self.onApply = onApply
        _triggers = State(initialValue: TargetTriggers(entry: true))
    }

    private var canApply: Bool { !triggers.isEmpty }

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "선택한 앱")) {
                    ForEach(apps) { app in
                        HStack(spacing: 12) {
                            AppIconView(url: app.iconURL, name: app.displayName(), size: 36)
                            Text(app.displayName())
                                .font(.body.weight(.medium))
                        }
                        .frame(minHeight: 44)
                    }
                }
                Section {
                    option(String(localized: "알림이 올 때"), detail: String(localized: "배너가 떠 있는 동안"),
                           id: "notification", isOn: $triggers.notification)
                    option(String(localized: "앱을 열 때"), detail: String(localized: "앱을 나갈 때까지"),
                           id: "entry", isOn: $triggers.entry)
                } header: {
                    Text(String(localized: "언제 어둡게 할까요?"))
                } footer: {
                    Text(String(localized: "여러 개를 함께 켤 수 있어요. 나중에 홈에서 바꿀 수 있어요."))
                }
                Section {
                    MetalActionButton(title: String(localized: "다음"),
                                      identifier: "target.mode.apply") {
                        onApply(triggers)
                    }
                    .disabled(!canApply)
                    .opacity(canApply ? 1 : 0.45)
                    .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                    .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(String(localized: "어둡게 할 때"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "취소")) { dismiss() }
                }
            }
        }
    }

    private func option(_ title: String, detail: String, id: String, isOn: Binding<Bool>) -> some View {
        Button { isOn.wrappedValue.toggle() } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium))
                    Text(detail).font(.footnote).foregroundStyle(Color.readableSecondary)
                }
                Spacer()
                Image(systemName: isOn.wrappedValue ? "checkmark.square.fill" : "square")
                    .font(.title3)
                    .foregroundStyle(isOn.wrappedValue ? Color.lamp : Color.readableSecondary)
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn.wrappedValue ? .isSelected : [])
        .accessibilityIdentifier("target.mode.\(id)")
    }
}

private struct CatalogGroup: Identifiable {
    let id: String
    let apps: [CatalogApp]
}

struct TargetCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<String>
    var dismissAfterSelection = true
    let onAdd: ([CatalogApp]) -> Void

    @State private var query = ""
    @State private var chosen = Set<String>()

    private var remaining: Int { max(0, SettingsValidation.maxTargets - existing.count) }

    private var filtered: [CatalogApp] {
        let available = TargetCatalog.shared.filter { !existing.contains(TargetCatalog.targetId(for: $0)) }
        return available.filter { $0.matches(query) }
    }

    private var groups: [CatalogGroup] {
        let popular = filtered.filter { $0.category != "dating" && $0.displayPriority != nil }.sorted { lhs, rhs in
            func tier(_ app: CatalogApp) -> Int {
                if app.category == "social" { return (app.displayPriority ?? .max) <= 5 ? 0 : 2 }
                return (app.displayPriority ?? .max) <= 4 ? 1 : 3
            }
            return tier(lhs) == tier(rhs) ? TargetCatalog.precedes(lhs, rhs) : tier(lhs) < tier(rhs)
        }
        let popularIds = Set(popular.map(\.id))
        let remaining = TargetCatalog.categories.compactMap { category in
            let apps = filtered.filter { $0.category == category && !popularIds.contains($0.id) }.sorted(by: TargetCatalog.precedes)
            return apps.isEmpty ? nil : CatalogGroup(id: apps[0].categoryTitle, apps: apps)
        }
        return (popular.isEmpty ? [] : [CatalogGroup(id: String(localized: "인기 앱"), apps: popular)]) + remaining
    }

    var body: some View {
        NavigationStack {
            List {
                if remaining == 0 || chosen.count == remaining {
                    Text(String(localized: "앱은 최대 20개까지 선택할 수 있어요."))
                        .font(.footnote).foregroundStyle(Color.readableSecondary)
                }
                ForEach(groups) { group in
                    Section(group.id) {
                        ForEach(group.apps) { app in
                            Button {
                                if chosen.contains(app.bundleId) { chosen.remove(app.bundleId) }
                                else { chosen.insert(app.bundleId) }
                            } label: {
                                HStack(spacing: 12) {
                                    AppIconView(url: app.iconURL, name: app.displayName(), size: 36)
                                    Text(app.displayName())
                                    Spacer()
                                    if chosen.contains(app.bundleId) {
                                        Image(systemName: "checkmark")
                                    }
                                }
                                .frame(minHeight: 44)
                            }
                            .disabled(!chosen.contains(app.bundleId) && chosen.count >= remaining)
                            .accessibilityIdentifier("catalog.\(app.bundleId)")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(String(localized: "앱 검색"), text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("catalog.search")
                }
                .padding(12)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(uiColor: .systemGroupedBackground))
            }
            .navigationTitle(String(localized: "앱 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "취소")) { dismiss() }
                        .accessibilityIdentifier("catalog.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "다음")) {
                        onAdd(TargetCatalog.shared.filter { chosen.contains($0.bundleId) && !existing.contains(TargetCatalog.targetId(for: $0)) })
                        if dismissAfterSelection { dismiss() }
                    }
                    .disabled(chosen.isEmpty)
                    .accessibilityIdentifier("catalog.next")
                }
            }
        }
    }
}
