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

    var body: some View {
        List {
            SenderScopeSection()
            if model.testRecoveryPending && !model.testRunning { RecoverySection() }
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(nextStep == nil ? String(localized: "연결 확인을 마쳤어요") : String(localized: "위에서부터 하나씩 연결해 주세요"))
                        .font(.title2.weight(.semibold))
                    Text(String(localized: "앱마다 자동화를 한 번씩 만들어요. 동작 블록은 직접 만들지 않고, MolReel이 제공하는 동작을 고르기만 하면 돼요."))
                }
                .padding(.vertical, 8)
            }
            if let importError {
                Section { Label(importError, systemImage: "exclamationmark.triangle") }
            }

            TargetAutomationGuide()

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

            step(hasLegacy ? 4 : 1, .brightnessTest, template: nil,
                 title: String(localized: "밝기 한 번 확인하기"),
                 detail: String(localized: "잠깐 어두워졌다 돌아오는지 확인해요. 이후에는 다시 누르지 않아도 돼요."))

            Section {
                Text(String(localized: "마지막으로 실제 앱에서 확인해 주세요. 앱을 열면 어두워지고, 나가거나 알림 배너가 사라지면 이전 밝기로 돌아오는지 보세요."))
                DisclosureGroup(String(localized: "잘 안 된다면")) {
                    Text(String(localized: "자동화에서 선택한 앱과 MolReel 동작의 ‘감광 대상 앱’이 같은지 확인해 주세요. 둘 중 하나라도 다르면 동작하지 않아요."))
                    Text(String(localized: "알림 감광은 알림 배너가 사라질 때까지 기다린 뒤 복구해요. iPhone은 알림이 삭제되는 순간을 앱에 알려주지 않아요."))
                    Text(String(localized: "단축어를 끄거나 지웠다면 다시 연결해 주세요. 여기에는 예전에 실행한 기록이 남아 있을 수 있어요."))
                }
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

/// Per-target Shortcuts automations. iOS cannot create these, so the app gives the exact steps and
/// verifies that each action reached the app on this installation.
private struct TargetAutomationGuide: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ForEach(model.state.settings.targets, id: \.id) { target in
            Section {
                if target.verifiedWording {
                    Text(String(localized: "Instagram은 아래 1~3단계의 기존 릴스 알림 자동화를 사용해요."))
                        .font(.callout).foregroundStyle(Color.readableSecondary)
                    status(String(localized: "릴스 알림 기록"), Setup.automationA.rawValue)
                    status(String(localized: "Instagram 진입"), Setup.automationB.rawValue)
                    status(String(localized: "Instagram 이탈"), Setup.automationC.rawValue)
                } else {
                    Text(String(localized: "단축어 앱 → 자동화 → 앱 열림 → \(target.label)을 고르고, 동작으로 ‘앱 진입 처리’를 추가한 뒤 감광 대상 앱에서 \(target.label)을 고르세요."))
                    Text(String(localized: "같은 방식으로 앱 닫힘 자동화에 ‘앱 이탈 처리’를 추가하세요."))
                    if target.notification {
                        Text(String(localized: "알림 자동화: 앱 = \(target.label) → ‘알림 감광’ → ‘배너 표시 시간’만큼 대기 → ‘알림 배너 복구’. 알림이 사라지는 순간은 iPhone이 알려주지 않아요."))
                    }
                    if target.entry {
                        status(String(localized: "앱 열림 자동화"), "T:\(target.id):ENTRY")
                        status(String(localized: "앱 닫힘 자동화"), "T:\(target.id):EXIT")
                    }
                    if target.notification {
                        status(String(localized: "알림 자동화"), "T:\(target.id):NOTIFICATION")
                    }
                }
            } header: {
                Text(target.label)
            }
        }
    }

    private func status(_ label: String, _ key: String) -> some View {
        LabeledContent(label) {
            Text(model.runs[key] == nil ? String(localized: "필요") : String(localized: "확인됨"))
                .foregroundStyle(model.runs[key] == nil ? Color.readableSecondary : Color.primary)
        }
    }
}
