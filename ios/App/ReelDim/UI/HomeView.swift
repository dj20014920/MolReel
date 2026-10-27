import ReelDimCore
import ReelDimEngine
import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var showSetup = false

    var body: some View {
        let s = model.state
        let genericKeys = Setup.requiredKeys(for: s.settings.targets)
            .filter { $0 != Setup.brightnessTest.rawValue }
            .map { $0.hasPrefix("T:") ? "C:\($0.dropFirst(2))" : $0 }
        let needsCommon = s.settings.targets.contains { !$0.verifiedWording && ($0.entry || $0.notification) }
            && model.runs["CONNECTION_V1"] == nil
        let needsConnection = needsCommon || genericKeys.contains { model.runs[$0] == nil }
        let needsRecovery = s.session?.state == .recoveryRequired || (model.testRecoveryPending && !model.testRunning)
        // A/B/C are recorded and only the in-app brightness proof is missing. Make that one tap
        // reachable from Home; otherwise the app looks "connected" while every event is ignored.
        let needsTestOnly = s.readiness == .needsSetup && s.readinessReason == "TEST"
            && !model.testRecoveryPending && !needsRecovery
        List {
            if !model.canUseEngine {
                Section {
                    Label(String(localized: "기록을 열 수 없어요"), systemImage: "exclamationmark.triangle")
                        .font(.headline)
                    Text(model.persistenceError ?? String(localized: "기록을 열 수 없어요"))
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
                        Text(model.testRunning ? String(localized: "확인하는 중이에요")
                             : needsTestOnly ? String(localized: "밝기 확인")
                             : needsConnection ? String(localized: "연결만 하면 끝나요") : StatusText.title(s))
                            .font(.title2.weight(.semibold))
                        if s.settings.targets.isEmpty {
                            NavigationLink { TargetsView() } label: {
                                Text(String(localized: "앱 고르기")).frame(maxWidth: .infinity, minHeight: 44)
                            }.buttonStyle(.borderedProminent)
                        } else if needsTestOnly {
                            Button { Task { await model.runBrightnessTest() } } label: {
                                Text(String(localized: "해보기"))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!model.canUseEngine || model.isBusy)
                            .accessibilityIdentifier("home.brightnessTest")
                        } else if s.readiness != .ready || needsConnection {
                            Button { showSetup = true } label: {
                                Text(String(localized: "연결하기"))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(!model.canUseEngine)
                            .accessibilityIdentifier("home.setup")
                        }
                        Text(model.testRunning
                             ? String(localized: "곧 원래 밝기로 돌아와요.")
                             : needsTestOnly ? String(localized: "3초 동안 어두워졌다 돌아와요.")
                             : StatusText.sentence(s))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.vertical, 8)
                }
            }
            Section {
                NavigationLink { TargetsView() } label: {
                    LabeledContent(String(localized: "앱"),
                                   value: "\(model.state.settings.targets.count)")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("home.targets")
                Toggle(String(localized: "자동 밝기 낮추기"), isOn: Binding(
                    get: { s.settings.enabled }, set: { model.setEnabled($0) }))
                    .disabled(model.isBusy || !model.canUseEngine)
                BrightnessLevelControl()
                    .disabled(model.isBusy || model.recoveryPercent != nil)
                LightRuler(currentPercent: model.screenBrightness.map { Int(($0 * 100).rounded()) },
                           returnPercent: model.recoveryPercent)
            }
            Section {
                NavigationLink { SettingsView() } label: {
                    Text(String(localized: "설정")).frame(minHeight: 44)
                }
                .disabled(!model.canUseEngine)
                .accessibilityIdentifier("home.settings")
            }
        }
        .navigationTitle("MolReel")
        .navigationBarTitleDisplayMode(.inline)
        .contentMargins(.top, 0, for: .scrollContent)
        .navigationDestination(isPresented: $showSetup) { SetupView() }
    }
}

struct RecoverySection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            Label(String(localized: "밝기를 골라 주세요"), systemImage: "exclamationmark.triangle")
                .font(.headline)
            Text(String(localized: "원래 밝기로 돌아왔는지 알 수 없어요. 고르기 전에는 낮추지 않아요."))
            if let base = model.recoveryPercent {
                Button(String(localized: "\(base)%로 되돌리기")) { model.manualRestore() }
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
        if s.settings.targets.isEmpty { return String(localized: "어둡게 할 앱을 골라요") }
        if !s.settings.enabled { return String(localized: "꺼져 있어요") }
        switch s.readiness {
        case .needsSetup: return String(localized: "연결만 하면 끝나요")
        case .degraded: return String(localized: "다시 확인 필요")
        case .unsupported: return String(localized: "지원하지 않음")
        case .ready: return String(localized: "준비됐어요")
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
            return String(localized: "켜면 다시 시작해요.")
        }
        if let session = s.session {
            switch session.state {
            case .dimmed: return String(localized: "끝나면 이전 밝기로 돌아와요.")
            case .userControlled: return String(localized: "직접 바꾼 밝기는 그대로 둘게요.")
            case .bypassed: return String(localized: "이미 어두워서 그대로 뒀어요.")
            case .preparing, .waitingEntry: return String(localized: "밝기를 낮추는 중이에요.")
            case .restoring: return String(localized: "되돌리는 중이에요.")
            case .recoveryRequired: return String(localized: "밝기를 골라 주세요.")
            }
        }
        if s.readiness != .ready {
            return String(localized: "연결을 마치면 시작해요.")
        }
        return String(localized: "고른 앱에서 \(target)%로 낮추고, 끝나면 되돌려요.")
    }
}
