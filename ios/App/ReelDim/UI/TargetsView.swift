import ReelDimCore
import ReelDimEngine
import SwiftUI

/// One list, two switches per app. The verified Instagram preset is exclusive with the generic triggers.
/// Every target needs its own Shortcuts automations; this screen shows which ones have already reached the app.
struct TargetsView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        Form {
            Section {
                if model.state.settings.targets.isEmpty {
                    Text(String(localized: "아직 선택한 앱이 없어요."))
                        .foregroundStyle(Color.readableSecondary)
                }
                ForEach(model.state.settings.targets, id: \.id) { target in
                    TargetPolicyRows(target: target)
                }
                .onDelete { offsets in
                    let targets = model.state.settings.targets
                    for index in offsets where index < targets.count {
                        model.removeTarget(id: targets[index].id)
                    }
                }
                Button(String(localized: "앱 추가")) { adding = true }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("targets.add")
            } header: {
                Text(String(localized: "감광할 앱"))
            } footer: {
                Text(String(localized: "앱을 열거나 알림 배너가 뜨면 밝기를 낮추고, 앱을 나가거나 배너가 스스로 사라지면 되돌려요. iPhone은 앱마다 단축어 자동화를 한 번씩 연결해야 해요."))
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
                                       value: "\(model.state.settings.bannerVisibleMs / 1000)" + String(localized: "초"))
                    }
                    .accessibilityIdentifier("targets.banner")
                } footer: {
                    Text(String(localized: "알림 배너가 자동으로 사라지기까지의 시간이에요. iPhone은 알림이 사라지는 순간을 감지할 수 없어서, 알림 자동화가 이 시간만큼 기다린 뒤 스스로 복구해요."))
                }
            }

            Section {
                NavigationLink { SetupView() } label: {
                    Text(String(localized: "앱별 자동화 연결하기")).frame(minHeight: 44)
                }
                Link(destination: URL(string: "shortcuts://")!) {
                    Text(String(localized: "단축어 앱 열기")).frame(minHeight: 44)
                }
            }
        }
        .navigationTitle(String(localized: "감광할 앱"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $adding) {
            TargetCatalogSheet { apps in model.addCatalogTargets(apps) }
        }
    }
}

private struct TargetPolicyRows: View {
    @Environment(AppModel.self) private var model
    let target: Target

    private var verified: Bool { target.verifiedWording }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(target.label).font(.body.weight(.medium))
                Spacer()
                Text(target.id).font(.caption).foregroundStyle(Color.readableSecondary)
            }
            if verified {
                Toggle(String(localized: "릴스 알림 문구 기반"), isOn: binding(.verified))
                Text(String(localized: "기존 방식이에요. 확인된 릴스 공유 알림을 누른 뒤 Instagram을 열 때만 감광하고, 아래의 두 스위치와 함께 켤 수 없어요."))
                    .font(.footnote).foregroundStyle(Color.readableSecondary)
                evidenceRow(String(localized: "릴스 알림 기록"), Setup.automationA.rawValue)
                evidenceRow(String(localized: "Instagram 진입"), Setup.automationB.rawValue)
                evidenceRow(String(localized: "Instagram 이탈"), Setup.automationC.rawValue)
            } else {
                Toggle(String(localized: "앱을 열면 감광"), isOn: binding(.entry))
                Toggle(String(localized: "알림이 오면 감광"), isOn: binding(.notification))
                if target.entry {
                    evidenceRow(String(localized: "앱 열림 자동화"), "T:\(target.id):ENTRY")
                    evidenceRow(String(localized: "앱 닫힘 자동화"), "T:\(target.id):EXIT")
                }
                if target.notification {
                    evidenceRow(String(localized: "알림 자동화"), "T:\(target.id):NOTIFICATION")
                }
                if !target.entry && !target.notification {
                    Text(String(localized: "이 앱은 아직 아무 트리거도 켜지 않았어요."))
                        .font(.footnote).foregroundStyle(Color.readableSecondary)
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func evidenceRow(_ label: String, _ kind: String) -> some View {
        LabeledContent(label) {
            Text(model.runs[kind] == nil ? String(localized: "필요") : String(localized: "확인됨"))
                .foregroundStyle(model.runs[kind] == nil ? Color.readableSecondary : Color.primary)
        }
    }

    private enum Kind { case entry, notification, verified }

    private func binding(_ kind: Kind) -> Binding<Bool> {
        Binding(
            get: {
                switch kind {
                case .entry: target.entry
                case .notification: target.notification
                case .verified: target.verifiedWording
                }
            },
            set: { on in
                switch kind {
                case .entry: model.setTargetEntry(id: target.id, on: on)
                case .notification: model.setTargetNotification(id: target.id, on: on)
                case .verified: model.setTargetVerified(id: target.id, on: on)
                }
            }
        )
    }
}

private struct CatalogGroup: Identifiable {
    let id: String
    let apps: [CatalogApp]
}

struct TargetCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let onAdd: ([CatalogApp]) -> Void

    @State private var query = ""
    @State private var chosen = Set<String>()
    @State private var customId = ""
    @State private var customLabel = ""

    private var filtered: [CatalogApp] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return TargetCatalog.shared }
        return TargetCatalog.shared.filter { $0.name.lowercased().contains(q) || $0.bundleId.lowercased().contains(q) }
    }

    private var groups: [CatalogGroup] {
        ["dating", "messaging", "social"].compactMap { category in
            let apps = filtered.filter { $0.category == category }
            return apps.isEmpty ? nil : CatalogGroup(id: apps[0].categoryTitle, apps: apps)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups) { group in
                    Section(group.id) {
                        ForEach(group.apps) { app in
                            Button {
                                if chosen.contains(app.bundleId) { chosen.remove(app.bundleId) }
                                else { chosen.insert(app.bundleId) }
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(app.name)
                                        Text(app.bundleId).font(.caption).foregroundStyle(Color.readableSecondary)
                                    }
                                    Spacer()
                                    if chosen.contains(app.bundleId) {
                                        Image(systemName: "checkmark")
                                    }
                                }
                            }
                            .accessibilityIdentifier("catalog.\(app.bundleId)")
                        }
                    }
                }
                Section {
                    TextField(String(localized: "번들 ID (예: com.example.app)"), text: $customId)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField(String(localized: "표시 이름"), text: $customLabel)
                    Button(String(localized: "직접 추가")) {
                        let id = customId.trimmingCharacters(in: .whitespacesAndNewlines)
                        let label = customLabel.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !id.isEmpty, !label.isEmpty else { return }
                        onAdd([CatalogApp(bundleId: id, name: label, category: "social", verified: false)])
                        dismiss()
                    }
                    .disabled(customId.trimmingCharacters(in: .whitespaces).isEmpty || customLabel.trimmingCharacters(in: .whitespaces).isEmpty)
                } header: {
                    Text(String(localized: "직접 입력"))
                } footer: {
                    Text(String(localized: "카탈로그에 없는 앱은 번들 ID로 추가할 수 있어요. 단축어 자동화에서 같은 앱을 직접 고르면 돼요."))
                }
            }
            .searchable(text: $query, prompt: String(localized: "앱 검색"))
            .navigationTitle(String(localized: "앱 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "취소")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "선택한 앱 추가")) {
                        onAdd(TargetCatalog.shared.filter { chosen.contains($0.bundleId) })
                        dismiss()
                    }
                    .disabled(chosen.isEmpty)
                }
            }
        }
    }
}
