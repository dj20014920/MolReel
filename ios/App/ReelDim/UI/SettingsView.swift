import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(ProStore.self) private var store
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
                NavigationLink { WidgetLayoutView() } label: {
                    Text(String(localized: "위젯 꾸미기")).frame(minHeight: 44)
                }
                .accessibilityIdentifier("settings.widget")
            }
            Section {
                // Always reachable, also after buying or reinstalling: the paywall is not the only way to it.
                Button(String(localized: "구매 복원")) { Task { await store.restore() } }
                    .frame(minHeight: 44)
                    .disabled(store.busy)
                    .accessibilityIdentifier("settings.restore")
            }
            Section {
                Button(String(localized: "모두 지우기"), role: .destructive) { confirmReset = true }
                    .frame(minHeight: 44)
                    .disabled(model.isBusy)
            }
        }
        .navigationTitle(String(localized: "설정"))
        .navigationBarTitleDisplayMode(.inline)
        .alert(store.message ?? "", isPresented: Binding(
            get: { store.message != nil }, set: { if !$0 { store.message = nil } })) {
            Button(String(localized: "닫기"), role: .cancel) {}
        }
        .confirmationDialog(String(localized: "모두 지울까요?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(String(localized: "모두 지우기"), role: .destructive) { model.resetData() }
            Button(String(localized: "취소"), role: .cancel) {}
        } message: {
            Text(String(localized: "고른 앱이 모두 지워져요. 단축어는 단축어 앱에서 직접 지워 주세요."))
        }
    }
}
