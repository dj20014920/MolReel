import ReelDimCore
import ReelDimEngine
import SwiftUI
import UIKit

/// One checklist: add each shortcut, turn its automation on, run it once. Import and enabling belong to
/// Shortcuts; a checkmark only means the app has seen that shortcut run, never that iOS keeps it enabled.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var selectedTemplate: AutomationTemplate?
    @State private var importError: String?

    /// The legacy Instagram preset keeps its tested A/B/C workflows; generic targets use the multi-target actions.
    private var hasLegacy: Bool {
        model.state.settings.targets.contains { $0.verifiedWording && $0.id == instagramTargetId }
    }

    private var genericTargets: [Target] {
        model.state.settings.targets.filter { !$0.verifiedWording && ($0.entry || $0.notification) }
    }

    private var importLocked: Bool {
        !model.canUseEngine || model.isBusy || model.testRecoveryPending || model.state.session != nil
    }

    var body: some View {
        List {
            if model.testRecoveryPending && !model.testRunning { RecoverySection() }
            if let importError {
                Section { Label(importError, systemImage: "exclamationmark.triangle") }
            }
            Section {
                RainbowShimmerText(String(localized: "단축어마다 이렇게 켜요"))
                GuideStep(1, String(localized: "‘추가’ → ‘단축어’ → ‘단축어 추가’ 순서로 눌러요"), image: nil)
                GuideStep(2, String(localized: "‘편집’ 버튼이 보이면 눌러요"), image: "guide1")
                GuideStep(3, String(localized: "맨 위 점선 카드의 ›를 눌러요"), image: "guide2")
                GuideStep(4, String(localized: "‘자동화’ 스위치를 켜요. 초록색이면 켜진 거예요"), image: "guide3")
                GuideStep(5, String(localized: "▶를 눌러 한 번 실행하고, 권한은 ‘항상 허용’"), image: "guide4")
            }
            if !genericTargets.isEmpty {
                Section {
                    row(String(localized: "MolReel 단축어"), done: model.runs["CONNECTION_V1"] != nil,
                        id: "setup.install.common", locked: importLocked) { requestImport(.common) }
                }
            }

            ForEach(genericTargets, id: \.id) { target in
                targetSection(target)
            }

            if hasLegacy {
                Section(TargetCatalog.displayName(id: instagramTargetId, fallback: "Instagram")) {
                    pairRow(String(localized: "앱 열 때·나갈 때"),
                            first: model.runs[Setup.automationC.rawValue] != nil, second: model.runs[Setup.automationB.rawValue] != nil,
                            id: "setup.install.\(Setup.automationB.rawValue)", locked: importLocked,
                            addFirst: { requestImport(.restore) }, addSecond: { requestImport(.entry) })
                    row(String(localized: "릴스 알림"), done: model.runs[Setup.automationA.rawValue] != nil,
                        id: "setup.install.\(Setup.automationA.rawValue)", locked: importLocked) { requestImport(.notification) }
                }
            }

            Section {
                brightnessCheck
            }
        }
        .contentMargins(.top, 0, for: .scrollContent)
        .navigationTitle(String(localized: "연결"))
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

    @ViewBuilder
    private func targetSection(_ target: Target) -> some View {
        let name = TargetCatalog.displayName(id: target.id, fallback: target.label)
        Section(name) {
            if let app = TargetCatalog.shared.first(where: { TargetCatalog.targetId(for: $0) == target.id }) {
                if target.entry {
                    let tid = TargetCatalog.targetId(for: app)
                    pairRow(String(localized: "앱 열 때·나갈 때"),
                            first: model.runs[TargetAutomationConnection.key(tid, "Exit")] != nil,
                            second: model.runs[TargetAutomationConnection.key(tid, "Entry")] != nil,
                            id: "setup.install.\(app.bundleId).Entry",
                            locked: importLocked || model.runs["CONNECTION_V1"] == nil,
                            addFirst: { requestImport(.target(bundleId: app.bundleId, event: "Exit")) },
                            addSecond: { requestImport(.target(bundleId: app.bundleId, event: "Entry")) })
                }
                if target.notification {
                    targetRow(String(localized: "알림이 올 때"), app: app, event: "Notification")
                }
            } else {
                Text(String(localized: "아직 연결할 수 없는 앱이에요."))
            }
        }
    }

    private func targetRow(_ title: String, app: CatalogApp, event: String) -> some View {
        let key = TargetAutomationConnection.key(TargetCatalog.targetId(for: app), event)
        return row(title, done: model.runs[key] != nil,
                   id: "setup.install.\(app.bundleId).\(event)",
                   locked: importLocked || model.runs["CONNECTION_V1"] == nil) {
            requestImport(.target(bundleId: app.bundleId, event: event))
        }
    }

    /// Open and exit are one flow to the user; iOS needs two separate shortcuts, so one button adds whichever is still missing.
    private func pairRow(_ title: String, first: Bool, second: Bool, id: String, locked: Bool,
                         addFirst: @escaping () -> Void, addSecond: @escaping () -> Void) -> some View {
        let done = first && second
        return HStack {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.lamp)
                    .accessibilityLabel(String(localized: "완료"))
            }
            Text(title)
            if !done && (first || second) {
                Text("1/2").font(.footnote.monospacedDigit()).foregroundStyle(Color.readableSecondary)
            }
            Spacer()
            Button(String(localized: "추가")) { first ? addSecond() : addFirst() }
                .buttonStyle(.bordered)
                .tint(done ? Color.primary : Color.lamp)
                .disabled(locked)
                .accessibilityIdentifier(id)
        }
        .frame(minHeight: 44)
    }

    private func row(_ title: String, done: Bool, id: String, locked: Bool, action: @escaping () -> Void) -> some View {
        HStack {
            if done {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Color.lamp)
                    .accessibilityLabel(String(localized: "완료"))
            }
            Text(title)
            Spacer()
            Button(String(localized: "추가"), action: action)
                .buttonStyle(.bordered)
                .tint(done ? Color.primary : Color.lamp)
                .disabled(locked)
                .accessibilityIdentifier(id)
        }
        .frame(minHeight: 44)
    }

    /// A tap on the button is the explicit approval for the one ~3 second dim-and-restore check.
    private var brightnessCheck: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                if model.runs[Setup.brightnessTest.rawValue] != nil {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Color.lamp)
                        .accessibilityLabel(String(localized: "완료"))
                }
                Text(String(localized: "밝기 확인"))
                Spacer()
                if model.testRunning {
                    ProgressView().accessibilityIdentifier("preview.running")
                } else {
                    Button(String(localized: "해보기")) { Task { await model.runBrightnessTest() } }
                        .buttonStyle(.bordered)
                        .tint(model.runs[Setup.brightnessTest.rawValue] != nil ? Color.primary : Color.lamp)
                        .disabled(importLocked)
                        .accessibilityIdentifier("preview.request")
                }
            }
            .frame(minHeight: 44)
            Text(model.testRunning ? String(localized: "곧 원래 밝기로 돌아와요.") : String(localized: "3초 동안 어두워졌다 돌아와요."))
                .font(.footnote).foregroundStyle(Color.readableSecondary)
        }
    }

    private func requestImport(_ template: AutomationTemplate) {
        guard template.url != nil else {
            importError = String(localized: "단축어 파일을 찾지 못했어요. 앱을 최신 버전으로 업데이트해 주세요.")
            return
        }
        importError = nil
        selectedTemplate = template
    }
}

/// The one instruction that matters on this screen, so it shimmers in rainbow colors (still when Reduce Motion is on).
private struct RainbowShimmerText: View {
    let text: String
    @State private var phase: CGFloat = 0
    @State private var glow = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text)
            .font(.headline.weight(.heavy))
            .multilineTextAlignment(.leading)
            .foregroundStyle(LinearGradient(
                colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                startPoint: UnitPoint(x: phase - 1, y: 0), endPoint: UnitPoint(x: phase, y: 0)))
            .opacity(glow ? 1 : 0.82)
            .frame(maxWidth: .infinity, alignment: .leading)
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 3).repeatForever(autoreverses: false)) { phase = 2 }
                withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { glow = true }
            }
    }
}

/// One numbered step with a small real Shortcuts screenshot. iOS only lets people turn a personal automation on themselves.
private struct GuideStep: View {
    let number: Int
    let caption: String
    let image: String?

    init(_ number: Int, _ caption: String, image: String?) {
        self.number = number
        self.caption = caption
        self.image = image
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("\(number)")
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.lamp))
                .accessibilityHidden(true)
            Text(caption)
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let image {
                Image(GuideImage.name(image))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 128)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// Guide screenshots exist per language (`guide1_ja`, ...); Korean uses the original, anything unknown falls back to English.
private enum GuideImage {
    static func name(_ base: String) -> String {
        let code = Bundle.main.preferredLocalizations.first ?? "en"
        if code.hasPrefix("ko") { return base }
        for candidate in ["\(base)_\(code)", "\(base)_en"] where UIImage(named: candidate) != nil { return candidate }
        return base
    }
}
