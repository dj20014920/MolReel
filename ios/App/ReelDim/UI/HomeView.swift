import ReelDimCore
import ReelDimEngine
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showSetup = false

    var body: some View {
        let s = model.state
        let needsRecovery = s.session?.state == .recoveryRequired || (model.testRecoveryPending && !model.testRunning)
        List {
            if !model.canUseEngine {
                Section {
                    Label(String(localized: "저장된 복구 기록에 접근할 수 없어요"), systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    Text(model.persistenceError ?? String(localized: "저장된 복구 기록에 접근할 수 없어요"))
                    Button(String(localized: "다시 시도")) { model.retryEngine() }
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("storage.retry")
                    Link(String(localized: "개인정보 처리방침"), destination: URL(string: "https://molreel.pages.dev/#privacy")!)
                        .frame(minHeight: 44)
                        .accessibilityIdentifier("storage.privacy")
                }
            }
            if needsRecovery { RecoverySection() }
            if !needsRecovery {
                Section {
                    VStack(alignment: .leading, spacing: 16) {
                        Text(model.testRunning ? String(localized: "밝기를 확인하고 있어요") : StatusText.title(s))
                            .font(.title2.weight(.semibold))
                        if s.readiness != .ready {
                            Button { showSetup = true } label: {
                                Text(String(localized: "설정 이어하기"))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!model.canUseEngine)
                            .accessibilityIdentifier("home.setup")
                        }
                        Text(model.testRunning
                             ? String(localized: "잠시 뒤 원래 밝기로 돌아와요. 앱을 열어 두세요.")
                             : StatusText.sentence(s))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 8)
                }
            }
            Section {
                NavigationLink { TargetsView() } label: {
                    LabeledContent(String(localized: "감광할 앱"),
                                   value: "\(model.state.settings.targets.count)")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("home.targets")
                Toggle(String(localized: "자동으로 밝기 낮추기"), isOn: Binding(
                    get: { s.settings.enabled }, set: { model.setEnabled($0) }))
                    .disabled(model.isBusy || !model.canUseEngine)
                LabeledContent(String(localized: "Reel notification scope"), value: String(localized: "All senders"))
                    .accessibilityIdentifier("home.senderScope")
                LabeledContent(String(localized: "준비 상태"), value: StatusText.readiness(s))
                    .accessibilityIdentifier("home.readiness")
                LightRuler(targetPercent: Int((s.settings.targetBrightness * 100).rounded()),
                           currentPercent: model.screenBrightness.map { Int(($0 * 100).rounded()) },
                           returnPercent: model.recoveryPercent)
            } footer: {
                Text(String(localized: "선택한 앱을 열거나 알림 배너가 뜨면 밝기를 낮추고, 앱을 나가거나 배너가 스스로 사라지면 되돌려요."))
                    .foregroundStyle(Color.readableSecondary)
            }
            Section {
                NavigationLink { SettingsView() } label: {
                    Text(String(localized: "밝기·연결 설정")).frame(minHeight: 44)
                }
                .disabled(!model.canUseEngine)
                .accessibilityIdentifier("home.settings")
            }
        }
        .navigationTitle("ReelDim")
        .navigationDestination(isPresented: $showSetup) { SetupView() }
        .alert(String(localized: "확인을 마치지 못했어요"), isPresented: Binding(
            get: { model.canUseEngine && model.lastError != nil },
            set: { if !$0 && model.canUseEngine { model.lastError = nil } })) {
            Button(String(localized: "닫기"), role: .cancel) {}
        } message: {
            Text(model.lastError ?? "")
        }
    }
}

struct RecoverySection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Label(String(localized: "밝기를 어떻게 할까요?"), systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text(String(localized: "이전 밝기로 돌아왔는지 확인하지 못했어요. 원하는 밝기를 선택하기 전까지 자동으로 낮추지 않아요."))
            if let base = model.recoveryPercent {
                Button(String(localized: "이전 밝기 \(base)%로 되돌리기")) { model.manualRestore() }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .accessibilityIdentifier("recovery.restore")
            }
            Button(String(localized: "지금 밝기 유지")) { model.keepCurrentBrightness() }
                .frame(minHeight: 44)
                .accessibilityIdentifier("recovery.keep")
        }
        .disabled(model.isBusy || !model.canUseEngine)
    }
}

enum StatusText {
    static func title(_ s: RuntimeState) -> String {
        if !s.settings.enabled { return String(localized: "자동 밝기를 꺼뒀어요") }
        switch s.readiness {
        case .needsSetup: return String(localized: "처음 한 번만 연결해 주세요")
        case .degraded: return String(localized: "다시 확인 필요")
        case .unsupported: return String(localized: "지원하지 않음")
        case .ready: return String(localized: "선택한 앱을 기다리고 있어요")
        }
    }

    static func readiness(_ s: RuntimeState) -> String {
        switch s.readiness {
        case .needsSetup: return String(localized: "확인 전")
        case .degraded: return String(localized: "다시 확인 필요")
        case .unsupported: return String(localized: "지원하지 않음")
        case .ready: return String(localized: "준비됨")
        }
    }

    static func sentence(_ s: RuntimeState) -> String {
        let target = Int((s.settings.targetBrightness * 100).rounded())
        guard s.settings.enabled || s.session != nil else {
            return String(localized: "다시 켜기 전까지 밝기를 그대로 둬요.")
        }
        if let session = s.session {
            switch session.state {
            case .dimmed: return String(localized: "앱을 나가거나 알림 배너가 사라지면 이전 밝기로 돌아와요.")
            case .userControlled: return String(localized: "직접 바꾼 밝기를 그대로 둘게요.")
            case .bypassed: return String(localized: "이미 충분히 어두워서 그대로 뒀어요.")
            case .preparing, .waitingEntry: return String(localized: "밝기를 낮추고 있어요.")
            case .restoring: return String(localized: "이전 밝기로 돌아가고 있어요.")
            case .recoveryRequired: return String(localized: "위에서 사용할 밝기를 선택해 주세요.")
            }
        }
        if s.readiness != .ready {
            return String(localized: "앱별 단축어 자동화를 연결하면 앱을 열거나 알림이 올 때 밝기를 낮추고, 나가면 되돌려요.")
        }
        return String(localized: "선택한 앱을 열거나 알림이 오면 \(target)%로 낮추고, 나가거나 배너가 사라지면 되돌려요.")
    }
}
