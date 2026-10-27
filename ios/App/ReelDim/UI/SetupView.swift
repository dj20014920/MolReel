import ReelDimCore
import ReelDimEngine
import SwiftUI

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedTemplate: AutomationTemplate?
    @State private var importError: String?

    /// The legacy Instagram preset keeps its tested A/B/C workflows; generic targets use the multi-target actions.
    private var hasLegacy: Bool {
        model.state.settings.targets.contains { $0.verifiedWording && $0.id == instagramTargetId }
    }

    private var nextStep: Setup? {
        if hasLegacy {
            return [.automationC, .automationB, .automationA, .brightnessTest].first { model.runs[$0.rawValue] == nil }
        }
        return model.runs[Setup.brightnessTest.rawValue] == nil ? .brightnessTest : nil
    }

    /// Unlike `nextStep`, this includes each generic target's own automation evidence.
    private var missingKeys: [String] {
        if model.state.settings.targets.isEmpty { return ["TARGETS"] }
        return Setup.missing(runs: model.runs, targets: model.state.settings.targets)
    }

    var body: some View {
        List {
            if model.testRecoveryPending && !model.testRunning { RecoverySection() }
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "마지막으로 iPhone에 연결해 주세요"))
                        .font(.title2.weight(.semibold))
                    Text(String(localized: "동작은 모두 준비했어요. 공통 연결을 먼저 확인한 뒤, 고른 앱의 자동화를 켜고 처음 한 번 재생해 주세요. 첫 연결 확인은 밝기를 바꾸지 않아요."))
                }
                .padding(.vertical, 8)
            }
            if let importError {
                Section { Label(importError, systemImage: "exclamationmark.triangle") }
            }

            if model.state.settings.targets.contains(where: { !$0.verifiedWording && ($0.entry || $0.notification) }) {
                Section {
                    if model.runs["CONNECTION_V1"] != nil {
                        Label(String(localized: "공통 연결을 확인했어요"), systemImage: "checkmark.circle")
                    }
                    Button(String(localized: "공통 동작 추가하기")) { requestImport(.common) }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("setup.install.common")
                        .disabled(!model.canUseEngine || model.isBusy || model.testRecoveryPending || model.state.session != nil)
                    Text(String(localized: "처음 한 번만 추가해요. 이름은 ‘MolReel’ 그대로 두세요."))
                        .font(.footnote).foregroundStyle(Color.readableSecondary)
                    Text(String(localized: "추가한 ‘MolReel’의 재생을 한 번 누르고, 권한은 ‘항상 허용’을 선택해 주세요. 이 연결 확인은 밝기를 바꾸지 않아요."))
                        .font(.callout)
                }
            }
            TargetAutomationGuide { requestImport($0) }

            if hasLegacy {
                step(1, .automationC, template: .restore,
                     title: String(localized: "나오면 밝기 되돌리기"),
                     detail: String(localized: "Instagram을 나왔을 때 이전 밝기로 돌아오도록 먼저 연결해요."))
                step(2, .automationB, template: .entry,
                     title: String(localized: "들어가면 어둡게 하기"),
                     detail: String(localized: "릴스 알림 뒤에 Instagram을 열면 설정한 밝기로 낮춰요."))
                step(3, .automationA, template: .notification,
                     title: String(localized: "릴스 알림 연결하기"),
                     detail: String(localized: "‘릴스를 보냈습니다’라는 알림을 알아봐요. 알림이 온 것만으로 화면을 어둡게 하지는 않아요."))
            }

            if hasLegacy {
                step(4, .brightnessTest, template: nil,
                     title: String(localized: "밝기 한 번 확인하기"),
                     detail: String(localized: "잠깐 어두워졌다 돌아오는지 확인해요. 이후에는 다시 누르지 않아도 돼요."))
            }
            Section {
                Text(String(localized: "가져올 때 ‘단축어’를 선택하고 ‘추가’를 누르세요. 파일을 저장하거나 동작을 직접 만들 필요는 없어요."))
                Text(String(localized: "알림은 설정한 시간이 지나면 밝기를 되돌려요. iPhone은 배너가 사라지는 순간을 알려주지 않아요."))
                    .font(.footnote).foregroundStyle(Color.readableSecondary)
            }
        }
        .navigationTitle(String(localized: "단축어 연결"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $selectedTemplate) { template in
            if let url = template.url {
                ShortcutInstaller(url: url) { error in
                    selectedTemplate = nil
                    importError = error
                }
                .presentationDetents([.medium])
            }
        }
    }

    private func requestImport(_ template: AutomationTemplate) {
        guard template.url != nil else {
            importError = String(localized: "단축어 파일을 찾지 못했어요. 최신 버전의 앱으로 다시 시도해 주세요.")
            return
        }
        importError = nil
        selectedTemplate = template
    }

    private func step(_ number: Int, _ item: Setup, template: AutomationTemplate?, title: String, detail: String) -> some View {
        Section {
            if nextStep == item {
                VStack(alignment: .leading, spacing: 16) {
                    heading(number, item, title)
                    contents(item, template, detail, primary: true)
                }
                .padding(.vertical, 8)
            } else {
                DisclosureGroup {
                    VStack(alignment: .leading, spacing: 16) {
                        contents(item, template, detail, primary: false)
                    }
                    .padding(.vertical, 8)
                } label: {
                    heading(number, item, title)
                }
                .accessibilityIdentifier("setup.expand.\(item.rawValue)")
            }
        }
    }

    private func heading(_ number: Int, _ item: Setup, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("\(number). \(title)").font(.headline)
            Text(model.runs[item.rawValue] == nil ? String(localized: "확인 전") : String(localized: "확인했어요"))
                .font(.subheadline).foregroundStyle(Color.readableSecondary)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private func contents(_ item: Setup, _ template: AutomationTemplate?, _ detail: String, primary: Bool) -> some View {
        Text(detail).font(.body)
        if let template {
            let addButton = Button {
                importError = nil
                guard template.url != nil else {
                    importError = String(localized: "단축어 파일을 찾지 못했어요. 최신 버전의 앱으로 다시 시도해 주세요.")
                    return
                }
                selectedTemplate = template
            } label: {
                Text(String(localized: "단축어 추가하기"))
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .accessibilityIdentifier("setup.install.\(item.rawValue)")
            .disabled(!model.canUseEngine || model.isBusy || model.testRecoveryPending || model.state.session != nil)
            if primary {
                addButton.buttonStyle(.borderedProminent)
            } else {
                addButton.buttonStyle(.bordered).tint(Color.primary)
            }
            Text(String(localized: "다음 화면에서 ‘단축어’를 선택하고 추가해 주세요."))
                .font(.callout).foregroundStyle(Color.readableSecondary)
            Text(String(localized: "추가한 단축어 맨 위에서 ‘자동화’를 켜고 한 번 실행하세요. 권한을 묻는 화면에서는 허용해 주세요."))
                .font(.callout)
        } else {
            BrightnessPreviewControl()
        }
    }
}

/// Import and enabling belong to Shortcuts. Execution history never claims OS activation.
private struct TargetAutomationGuide: View {
    @Environment(AppModel.self) private var model
    let install: (AutomationTemplate) -> Void

    var body: some View {
        ForEach(model.state.settings.targets.filter { !$0.verifiedWording && ($0.entry || $0.notification) }, id: \.id) { target in
            let name = TargetCatalog.displayName(id: target.id, fallback: target.label)
            Section(name) {
                if let app = TargetCatalog.shared.first(where: { TargetCatalog.targetId(for: $0) == target.id }) {
                    if target.entry {
                        button(String(localized: "나오면 되돌리기 연결"), app: app, event: "Exit")
                        button(String(localized: "열 때 어둡게 하기 연결"), app: app, event: "Entry")
                    }
                    if target.notification {
                        button(String(localized: "알림이 올 때 연결"), app: app, event: "Notification")
                    }
                } else {
                    Text(String(localized: "이 앱의 완성된 자동화가 아직 없어요. 목록의 앱을 선택해 주세요."))
                }
            }
        }
    }

    private func button(_ title: String, app: CatalogApp, event: String) -> some View {
        let key = TargetAutomationConnection.key(TargetCatalog.targetId(for: app), event)
        return Button { install(.target(bundleId: app.bundleId, event: event)) } label: {
            HStack {
                Text(title)
                Spacer()
                if model.runs[key] != nil { Image(systemName: "checkmark.circle") }
            }
        }
            .frame(minHeight: 44)
            .accessibilityIdentifier("setup.install.\(app.bundleId).\(event)")
            .disabled(!model.canUseEngine || model.isBusy || model.testRecoveryPending || model.state.session != nil || model.runs["CONNECTION_V1"] == nil)
    }
}
