import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section {
                NavigationLink(String(localized: "연결 상태")) { SetupView() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.setup")
                NavigationLink(String(localized: "최근 기록")) { HistoryView() }
                    .frame(minHeight: 44)
            } footer: {
                Text("알림 실행은 iOS 사정에 따라 늦어질 수 있어요. 평소 화이트 포인트 줄이기를 켜 두었다면, 앱을 나갈 때 이 설정도 꺼지는 점을 확인해 주세요.")
            }
            Section {
                Link(String(localized: "개인정보 처리방침"), destination: URL(string: "https://molreel.pages.dev/#privacy")!)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.privacy")
                Link(String(localized: "문의하기"), destination: URL(string: "https://molreel.pages.dev/#support")!)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.support")
            }
            Section {
                Button(String(localized: "모두 지우기"), role: .destructive) { confirmReset = true }
                    .frame(minHeight: 44)
                    .disabled(model.isBusy)
            }
        }
        .navigationTitle(String(localized: "설정"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(String(localized: "모두 지울까요?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(String(localized: "모두 지우기"), role: .destructive) { model.resetData() }
            Button(String(localized: "취소"), role: .cancel) {}
        } message: {
            Text(String(localized: "앱 선택과 연결 기록이 지워져요. 단축어는 그대로 남으니 단축어 앱에서 꺼 주세요."))
        }
    }
}

struct BannerTimeControl: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Stepper(
            value: Binding(
                get: { model.state.settings.bannerVisibleMs / 1000 },
                set: { model.setBannerVisible(ms: $0 * 1000) }
            ),
            in: 1...8
        ) {
            LabeledContent(String(localized: "배너 시간"),
                           value: String(localized: "\(model.state.settings.bannerVisibleMs / 1000)초"))
        }
        .disabled(model.isBusy || !model.canUseEngine)
        .accessibilityIdentifier("targets.banner")
    }
}
