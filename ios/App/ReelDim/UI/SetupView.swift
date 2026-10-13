import ReelDimCore
import ReelDimEngine
import SwiftUI

struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedTemplate: AutomationTemplate?
    @State private var importError: String?

    private var nextStep: Setup? {
        [.automationC, .automationB, .automationA, .brightnessTest].first { model.runs[$0.rawValue] == nil }
    }

    var body: some View {
        List {
            if model.testRecoveryPending && !model.testRunning { RecoverySection() }
            Section {
                VStack(alignment: .leading, spacing: 12) {
                    Text(nextStep == nil ? String(localized: "연결 확인을 마쳤어요") : String(localized: "위에서부터 하나씩 연결해 주세요"))
                        .font(.title2.weight(.semibold))
                    Text(String(localized: "완성된 단축어를 추가해요. 직접 만들 필요는 없어요."))
                }
                .padding(.vertical, 8)
            }
            if let importError {
                Section { Label(importError, systemImage: "exclamationmark.triangle") }
            }
            step(1, .automationC, template: .restore,
                 title: String(localized: "나오면 밝기 되돌리기"),
                 detail: String(localized: "Instagram을 나왔을 때 이전 밝기로 돌아오도록 먼저 연결해요."))
            step(2, .automationB, template: .entry,
                 title: String(localized: "들어가면 어둡게 하기"),
                 detail: String(localized: "릴스 알림 뒤에 Instagram을 열면 설정한 밝기로 낮춰요."))
            step(3, .automationA, template: .notification,
                 title: String(localized: "릴스 알림 연결하기"),
                 detail: String(localized: "‘릴스를 보냈습니다’라는 알림을 알아봐요. 알림이 온 것만으로 화면을 어둡게 하지는 않아요."))
            step(4, .brightnessTest, template: nil,
                 title: String(localized: "밝기 한 번 확인하기"),
                 detail: String(localized: "잠깐 어두워졌다 돌아오는지 확인해요. 이후에는 다시 누르지 않아도 돼요."))
            Section {
                Text(String(localized: "마지막으로 새 릴스 알림을 눌러 보세요. Instagram에서 어두워지고, 나오면 이전 밝기로 돌아오는지 확인하세요."))
                DisclosureGroup(String(localized: "잘 안 된다면")) {
                    Text(String(localized: "단축어를 끄거나 지웠다면 다시 연결해 주세요. 여기에는 예전에 실행한 기록이 남아 있을 수 있어요."))
                    Text(String(localized: "정보 공유를 물으면 ‘항상 허용’을 선택하세요. 알림 언어가 다르면 단축어의 ‘릴스를 보냈습니다’를 실제 알림 문구로 바꿔주세요."))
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
