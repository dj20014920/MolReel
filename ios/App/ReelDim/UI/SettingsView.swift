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
            Text(String(localized: "낮출 밝기와 연결 기록이 지워져요. 단축어는 그대로 남아요."))
        }
    }
}


/// Drag to choose quickly; use the native stepper for exact one-percent adjustments.
struct BrightnessLevelControl: View {
    @Environment(AppModel.self) private var model
    @State private var dragging = false
    @State private var draft = 15.0

    private var value: Binding<Double> {
        Binding(get: {
            dragging ? draft : (model.state.settings.targetBrightness * 100).rounded()
        }, set: { percent in
            if dragging { draft = percent }
            else { model.setTarget(percent: Int(percent.rounded())) }
        })
    }

    var body: some View {
        VStack(spacing: 4) {
            Stepper(value: Binding(
                get: { Int(value.wrappedValue.rounded()) },
                set: { value.wrappedValue = Double($0) }), in: 1...100) {
                LabeledContent(String(localized: "낮출 밝기"), value: "\(Int(value.wrappedValue.rounded()))%")
            }
            .disabled(dragging)
            .accessibilityIdentifier("settings.brightness.stepper")

            Slider(value: value, in: 1...100, step: 1, onEditingChanged: { editing in
                if editing {
                    draft = value.wrappedValue
                    dragging = true
                } else {
                    finishDrag()
                }
            }) {
                Text(String(localized: "낮출 밝기"))
            }
            .accessibilityValue("\(Int(value.wrappedValue.rounded()))%")
            .accessibilityIdentifier("settings.brightness.slider")
        }
        .onDisappear { finishDrag() }
    }

    private func finishDrag() {
        guard dragging else { return }
        dragging = false
        // Persist once when the drag ends, not for every pixel of movement.
        model.setTarget(percent: Int(draft.rounded()))
    }
}

/// How long a notification banner keeps the screen dim. Only shown while some app uses notifications.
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
