import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        Form {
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
            Text(String(localized: "앱 선택이 지워져요. 단축어는 직접 지워 주세요."))
        }
    }
}
