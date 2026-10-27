import ReelDimCore
import ReelDimEngine
import SwiftUI

/// Choose apps, then choose when they dim. System connection stays separate from stored preferences.
struct TargetsView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false
    @State private var pendingDelete: IndexSet?
    @State private var connectionRequested = false
    @State private var showConnection = false

    var body: some View {
        Form {
            if !model.canUseEngine {
                Section {
                    Label(String(localized: "저장된 되돌리기 기록을 열 수 없어요"), systemImage: "exclamationmark.triangle")
                    Text(model.persistenceError ?? "")
                }
            }
            Section {
                if model.state.settings.targets.isEmpty {
                    Text(String(localized: "아직 선택한 앱이 없어요."))
                        .foregroundStyle(Color.readableSecondary)
                }
                ForEach(model.state.settings.targets, id: \.id) { target in
                    TargetPolicyRows(target: target)
                }
                .onDelete { pendingDelete = $0 }
                Button(String(localized: "앱 추가")) { adding = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("targets.add")
                    .disabled(model.isBusy || !model.canUseEngine)
            } header: {
                Text(String(localized: "어둡게 할 앱 목록"))
            } footer: {
                Text(String(localized: "앱을 고르고, 언제 밝기를 낮출지 선택하세요. iPhone에서는 단축어의 시스템 연결이 한 번 필요해요."))
            }

            if model.state.settings.targets.contains(where: { $0.notification }) {
                Section {
                    Stepper(
                        value: Binding(
                            get: { model.state.settings.bannerVisibleMs / 1000 },
                            set: { model.setBannerVisible(ms: $0 * 1000) }
                        ),
                        in: 1...8
                    ) {
                        LabeledContent(String(localized: "배너가 보이는 시간"),
                                       value: String(localized: "\(model.state.settings.bannerVisibleMs / 1000)초"))
                    }
                    .accessibilityIdentifier("targets.banner")
                } footer: {
                    Text(String(localized: "알림이 오고 나서 정한 시간이 지나면 밝기를 되돌려요. 알림이 사라지는 순간을 직접 알아보지는 못해요."))
                }
            }

            Section {
                NavigationLink { SetupView() } label: {
                    Text(String(localized: "iPhone 설정 마치기")).frame(minHeight: 44)
                }
                Link(destination: URL(string: "shortcuts://")!) {
                    Text(String(localized: "단축어 앱 열기")).frame(minHeight: 44)
                }
            }
        }
        .navigationTitle(String(localized: "어둡게 할 앱 목록"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding, onDismiss: {
            if connectionRequested { showConnection = true; connectionRequested = false }
        }) {
            TargetSelectionFlow(existing: Set(model.state.settings.targets.map(\.id))) { apps, mode in
                guard model.addCatalogTargets(apps, mode: mode) else { return false }
                connectionRequested = true
                return true
            }
        }
        .navigationDestination(isPresented: $showConnection) { SetupView() }
        .confirmationDialog(
            String(localized: "선택한 앱을 목록에서 뺄까요?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible
        ) {
            Button(String(localized: "빼기"), role: .destructive) {
                if let offsets = pendingDelete {
                    let targets = model.state.settings.targets
                    for index in offsets where index < targets.count {
                        model.removeTarget(id: targets[index].id)
                    }
                }
                pendingDelete = nil
            }
            Button(String(localized: "취소"), role: .cancel) { pendingDelete = nil }
        } message: {
            Text(String(localized: "단축어 앱의 자동화는 따로 지워야 해요."))
        }
    }
}

enum TargetMode: String, CaseIterable, Identifiable {
    case notification, entry, both, legacy, paused
    var id: String { rawValue }

    init(_ target: Target) {
        if target.verifiedWording { self = .legacy }
        else if target.entry && target.notification { self = .both }
        else if target.entry { self = .entry }
        else if target.notification { self = .notification }
        else { self = .paused }
    }

    var title: String {
        switch self {
        case .notification: String(localized: "알림이 올 때")
        case .entry: String(localized: "앱을 열 때")
        case .both: String(localized: "둘 다")
        case .legacy: String(localized: "기존 릴스 방식")
        case .paused: String(localized: "사용 안 함")
        }
    }

    var detail: String {
        switch self {
        case .notification: String(localized: "알림이 오면 잠시 낮추고, 설정한 시간 뒤 되돌려요.")
        case .entry: String(localized: "앱을 열면 낮추고, 나오면 되돌려요.")
        case .both: String(localized: "앱을 열 때와 알림이 올 때 모두 낮춰요.")
        case .legacy: String(localized: "릴스 공유 알림 뒤 인스타그램에 들어갈 때 낮춰요.")
        case .paused: String(localized: "이 앱의 자동 밝기를 잠시 꺼요.")
        }
    }

    func applying(to target: Target) -> Target {
        var updated = target
        updated.entry = self == .entry || self == .both
        updated.notification = self == .notification || self == .both
        updated.verifiedWording = self == .legacy
        return updated
    }
}

private struct TargetPolicyRows: View {
    @Environment(AppModel.self) private var model
    let target: Target

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(TargetCatalog.displayName(id: target.id, fallback: target.label))
                .font(.body.weight(.medium))
            Picker(String(localized: "어둡게 할 때"), selection: Binding(
                get: { TargetMode(target) },
                set: { model.setTargetMode(id: target.id, mode: $0) }
            )) {
                ForEach(TargetMode.allCases.filter { $0 != .legacy || target.id == instagramTargetId }) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            .accessibilityIdentifier("targets.mode.\(target.id)")
            .disabled(model.isBusy || !model.canUseEngine)
            Text(TargetMode(target).detail)
                .font(.footnote).foregroundStyle(Color.readableSecondary)
        }
        .padding(.vertical, 4)
    }
}

private struct TargetSelectionFlow: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<String>
    let onApply: ([CatalogApp], TargetMode) -> Bool
    @State private var selectedApps: [CatalogApp]?

    var body: some View {
        if let apps = selectedApps {
            TargetModeSheet(apps: apps) { mode in
                if onApply(apps, mode) { dismiss() }
            }
        } else {
            TargetCatalogSheet(existing: existing, dismissAfterSelection: false) { apps in
                selectedApps = apps
            }
        }
    }
}

private struct TargetModeSheet: View {
    @Environment(\.dismiss) private var dismiss
    let apps: [CatalogApp]
    let onApply: (TargetMode) -> Void
    @State private var mode = TargetMode.entry

    var body: some View {
        NavigationStack {
            List {
                Section(String(localized: "선택한 앱")) {
                    Text(apps.map { $0.displayName() }.joined(separator: ", "))
                        .font(.headline)
                }
                Section(String(localized: "언제 어둡게 할까요?")) {
                    ForEach([TargetMode.notification, .entry, .both]) { option in
                        Button { mode = option } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(option.title).font(.body.weight(.medium))
                                    Text(option.detail).font(.footnote).foregroundStyle(Color.readableSecondary)
                                }
                                Spacer()
                                Image(systemName: mode == option ? "checkmark.circle.fill" : "circle")
                            }
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(mode == option ? .isSelected : [])
                        .accessibilityIdentifier("target.mode.\(option.rawValue)")
                    }
                }
                Section {
                    Button(String(localized: "설정하기")) { onApply(mode) }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("target.mode.apply")
                } footer: {
                    Text(String(localized: "다음 화면에서 필요한 iPhone 시스템 연결을 마쳐 주세요."))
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
                                HStack {
                                    Text(app.displayName())
                                    Spacer()
                                    if chosen.contains(app.bundleId) {
                                        Image(systemName: "checkmark")
                                    }
                                }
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
