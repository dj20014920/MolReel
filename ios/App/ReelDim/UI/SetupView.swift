import ReelDimCore
import ReelDimEngine
import SwiftUI
import UIKit

/// One checklist: add each shortcut, turn its automation on, run it once. Import and enabling belong to
/// Shortcuts; a checkmark only means the app has seen that shortcut run, never that iOS keeps it enabled.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @AppStorage("didOfferGenericAppPicker") private var didOfferAppPicker = false
    @State private var activeSheet: SetupSheet?
    @State private var importError: String?

    private enum SetupSheet: Identifiable {
        case appPicker
        case template(AutomationTemplate)

        var id: String {
            switch self {
            case .appPicker: "app-picker"
            case .template(let template): template.id
            }
        }
    }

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
                Button {
                    activeSheet = .appPicker
                } label: {
                    Label(String(localized: "앱 고르기"), systemImage: "plus.circle")
                        .frame(minHeight: 44)
                }
                .accessibilityIdentifier("setup.appPicker")
            } footer: {
                Text(String(localized: "어둡게 할 앱을 골라요"))
            }
            if !genericTargets.isEmpty {
                Section {
                    row(String(localized: "MolReel 단축어"), done: model.runs["CONNECTION_V1"] != nil,
                        id: "setup.install.common", locked: importLocked) { requestImport(.common) }
                } footer: {
                    Text(String(localized: "모든 앱 단축어가 이 단축어를 불러요. 추가한 뒤 ▶로 한 번 실행해요."))
                }
            }

            ForEach(genericTargets, id: \.id) { target in
                targetSection(target)
            }

            if hasLegacy {
                Section {
                    pairRow(String(localized: "앱 열 때·나갈 때"),
                            first: model.runs[Setup.automationC.rawValue] != nil, second: model.runs[Setup.automationB.rawValue] != nil,
                            id: "setup.install.\(Setup.automationB.rawValue)", locked: importLocked,
                            addFirst: { requestImport(.restore) }, addSecond: { requestImport(.entry) })
                    row(String(localized: "릴스 알림"), done: model.runs[Setup.automationA.rawValue] != nil,
                        id: "setup.install.\(Setup.automationA.rawValue)", locked: importLocked) { requestImport(.notification) }
                } header: {
                    appHeader(id: instagramTargetId, fallback: "Instagram")
                }
            }

            Section {
                RainbowShimmerText(String(localized: "단축어마다 이렇게 켜요"))
                GuideStep(1, String(localized: "‘추가’ → ‘단축어’ → ‘단축어 추가’ 순서로 눌러요"), image: nil)
                GuideStep(2, String(localized: "‘편집’ 버튼이 보이면 눌러요"), image: "guide1")
                GuideStep(3, String(localized: "맨 위 점선 카드의 ›를 눌러요"), image: "guide2")
                GuideStep(4, String(localized: "‘자동화’ 스위치를 켜요. 초록색이면 켜진 거예요"), image: "guide3")
                GuideStep(5, String(localized: "▶를 눌러 한 번 실행하고, 권한은 ‘항상 허용’"), image: "guide4")
                GuideStep(6, String(localized: "가져온 자동화의 앱이 비어 있으면 그 앱을 다시 골라요"), image: nil)
            }

            Section {
                brightnessCheck
            }
        }
        .contentMargins(.top, 0, for: .scrollContent)
        .navigationTitle(String(localized: "연결"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: offerAppPickerIfNeeded)
        .sheet(item: $activeSheet) { sheet in
            switch sheet {
            case .appPicker:
                TargetSelectionFlow(existing: Set(model.state.settings.targets.map(\.id))) { apps, mode in
                    guard model.addCatalogTargets(apps, mode: mode) else { return false }
                    didOfferAppPicker = true
                    return true
                }
            case .template(let template):
                if let url = template.url {
                    ShortcutInstaller(url: url) { error in
                        activeSheet = nil
                        importError = error
                    }
                    .presentationDetents([.medium])
                }
            }
        }
    }

    /// First visit starts with the app picker instead of an Instagram-only checklist. The flag keeps
    /// later setup visits focused on the remaining automation steps.
    private func offerAppPickerIfNeeded() {
        guard !didOfferAppPicker, genericTargets.isEmpty else { return }
        didOfferAppPicker = true
        activeSheet = .appPicker
    }

    @ViewBuilder
    private func appHeader(id: String, fallback: String) -> some View {
        let name = TargetCatalog.displayName(id: id, fallback: fallback)
        HStack(spacing: 8) {
            AppIconView(url: TargetCatalog.iconURL(forTargetId: id), name: name, size: 24)
            Text(name)
        }
        .textCase(nil)
    }

    @ViewBuilder
    private func targetSection(_ target: Target) -> some View {
        let app = TargetCatalog.app(forTargetId: target.id)
        Section {
            if let app {
                if target.entry {
                    targetRow(String(localized: "앱을 열 때"), app: app, event: "Entry")
                    targetRow(String(localized: "앱을 나갈 때"), app: app, event: "Exit")
                }
                if target.notification {
                    targetRow(String(localized: "알림이 올 때"), app: app, event: "Notification")
                }
            } else {
                Text(String(localized: "아직 연결할 수 없는 앱이에요."))
            }
        } header: {
            appHeader(id: target.id, fallback: target.label)
        } footer: {
            if model.runs["CONNECTION_V1"] == nil {
                Text(String(localized: "‘MolReel 단축어’를 먼저 추가하고 ▶로 한 번 실행해야 열려요."))
            } else if target.entry && (!isConnected(target, "Entry") || !isConnected(target, "Exit")) {
                Text(String(localized: "열기와 나가기 단축어를 모두 추가해야 감광이 시작돼요."))
            }
        }
    }

    private func isConnected(_ target: Target, _ event: String) -> Bool {
        model.runs[TargetAutomationConnection.key(target.id, event)] != nil
    }

    private func targetRow(_ title: String, app: CatalogApp, event: String) -> some View {
        let key = TargetAutomationConnection.key(TargetCatalog.targetId(for: app), event)
        return row(title, done: model.runs[key] != nil,
                   id: "setup.install.\(app.bundleId).\(event)",
                   locked: importLocked || model.runs["CONNECTION_V1"] == nil) {
            requestImport(.target(bundleId: app.bundleId, event: event))
        }
    }

    /// The legacy Instagram preset needs two shortcuts for one open/leave flow; the button adds whichever is still missing.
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
            Button { first ? addSecond() : addFirst() } label: {
                Text(String(localized: "추가"))
                    .frame(minWidth: 44, minHeight: 44)
            }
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
            Button(action: action) {
                Text(String(localized: "추가"))
                    .frame(minWidth: 44, minHeight: 44)
            }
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
        activeSheet = .template(template)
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
