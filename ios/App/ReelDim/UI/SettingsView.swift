import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        Form {
            SenderScopeSection()
            Section {
                BrightnessLevelControl()
                    .disabled(model.isBusy || model.recoveryPercent != nil)
            } footer: {
                Text(String(localized: "선택한 앱에서 사용할 밝기예요. 이미 이보다 어두우면 그대로 둬요."))
            }
            Section {
                NavigationLink(String(localized: "감광할 앱")) { TargetsView() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.targets")
                NavigationLink(String(localized: "단축어 연결 확인")) { SetupView() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.setup")
                NavigationLink(String(localized: "밝기 미리 보기")) { BrightnessPreviewView() }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.preview")
            }
            Section {
                NavigationLink(String(localized: "최근 밝기 변화")) { HistoryView() }
                    .frame(minHeight: 44)
            }
            Section {
                Link(String(localized: "개인정보 처리방침"), destination: URL(string: "https://molreel.pages.dev/#privacy")!)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.privacy")
                Link(String(localized: "도움말 및 문의"), destination: URL(string: "https://molreel.pages.dev/#support")!)
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("settings.support")
            }
            Section {
                Button(String(localized: "설정과 기록 지우기"), role: .destructive) { confirmReset = true }
                    .frame(minHeight: 44)
                    .disabled(model.isBusy)
            } footer: {
                Text(String(localized: "처음부터 다시 연결할 때만 사용하세요. 되돌릴 밝기가 남아 있으면 먼저 되돌려요."))
            }
        }
        .navigationTitle(String(localized: "밝기·연결 설정"))
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog(String(localized: "설정과 기록을 지울까요?"), isPresented: $confirmReset, titleVisibility: .visible) {
            Button(String(localized: "설정과 기록 지우기"), role: .destructive) { model.resetData() }
            Button(String(localized: "취소"), role: .cancel) {}
        } message: {
            Text(String(localized: "낮출 밝기와 연결 확인 기록이 지워져요. 단축어 앱에 추가한 항목은 남아 있어요."))
        }
    }
}

/// Public Notification filters expose text, not a unique Instagram sender identity.
struct SenderScopeSection: View {
    var body: some View {
        Section {
            LabeledContent(String(localized: "Reel notification scope"), value: String(localized: "All senders"))
                .accessibilityIdentifier("sender.scope")
            LabeledContent(String(localized: "Selected sender only"), value: String(localized: "Unavailable on iPhone"))
        } footer: {
            Text(String(localized: "Shortcuts exposes notification title, subtitle and message filters, not a unique Instagram account ID. Duplicate names and groups cannot be distinguished safely, so sender selection is unavailable. All-sender mode is unchanged; a name filter alone is not sender verification."))
        }
    }
}

/// Drag to choose quickly; use the native stepper for exact one-percent adjustments.
private struct BrightnessLevelControl: View {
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
        VStack(spacing: 12) {
            Stepper(value: Binding(
                get: { Int(value.wrappedValue.rounded()) },
                set: { value.wrappedValue = Double($0) }), in: 1...100) {
                LabeledContent(String(localized: "낮출 밝기"), value: "\(Int(value.wrappedValue.rounded()))%")
            }
            .frame(minHeight: 44)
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
            .frame(minHeight: 44)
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

struct BrightnessPreviewView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        List {
            if model.testRecoveryPending && !model.testRunning { RecoverySection() }
            Section {
                VStack(alignment: .leading, spacing: 16) {
                    Text(String(localized: "화면이 잠깐 어두워졌다 돌아와요"))
                        .font(.title2.weight(.semibold))
                    Text(String(localized: "밝기를 낮추고 되돌릴 수 있는지 처음 한 번만 확인해요. 앱을 열 때마다 할 필요는 없어요."))
                    BrightnessPreviewControl()
                }
                .padding(.vertical, 8)
            }
        }
        .navigationTitle(String(localized: "밝기 미리 보기"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct BrightnessPreviewControl: View {
    @Environment(AppModel.self) private var model
    @State private var confirmPreview = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if model.testRunning {
                ProgressView(String(localized: "잠시 뒤 원래 밝기로 돌아와요"))
                    .accessibilityIdentifier("preview.running")
            } else {
                Button(String(localized: "밝기 미리 보기")) { confirmPreview = true }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("preview.request")
                    .disabled(!model.canUseEngine || model.isBusy || model.testRecoveryPending || model.state.session != nil)
                if let message = model.testMessage {
                    Label(message, systemImage: "checkmark.circle")
                        .accessibilityIdentifier("preview.result")
                }
            }
            Text(String(localized: "시작하면 약 3초 동안 어두워져요. 확인이 끝날 때까지 앱을 열어 두세요."))
                .font(.callout)
                .foregroundStyle(Color.readableSecondary)
        }
        .alert(String(localized: "화면을 잠깐 어둡게 할까요?"), isPresented: $confirmPreview) {
            Button(String(localized: "취소"), role: .cancel) {}
            Button(String(localized: "어둡게 해보기")) {
                Task { await model.runBrightnessTest() }
            }
            .accessibilityIdentifier("preview.confirm")
        } message: {
            Text(String(localized: "지금보다 어두워졌다가 원래 밝기로 돌아와요. 확인 중에는 앱을 열어 두세요."))
        }
    }
}
