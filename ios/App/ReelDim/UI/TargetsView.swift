import Foundation
import ReelDimCore
import ReelDimEngine
import SwiftUI
import UIKit

/// The same per-app list as Home, kept for the widget's deep link.
struct TargetsView: View {
    @Environment(AppModel.self) private var model
    @State private var adding: Bool

    /// Deep link from the widget's plus button opens the app picker immediately.
    init(openPickerOnAppear: Bool = false) {
        _adding = State(initialValue: openPickerOnAppear)
    }

    var body: some View {
        List {
            TargetsSections(adding: $adding)
        }
        .listSectionSpacing(.compact)
        .navigationTitle(String(localized: "앱"))
        .navigationBarTitleDisplayMode(.inline)
        .targetPicker(isPresented: $adding)
    }
}

/// What dims one app: it dims when opened, the same for every app, Instagram included.
struct TargetTriggers: Equatable {
    var entry = false

    init(entry: Bool = false) {
        self.entry = entry
    }

    init(_ target: Target) {
        self.init(entry: target.entry)
    }

    var isEmpty: Bool { !entry }

    func applying(to target: Target) -> Target {
        var updated = target
        updated.entry = entry
        updated.verifiedWording = false
        return updated
    }
}

/// The one unified shortcut an app needs.
struct ShortcutSlot: Identifiable {
    let id: String
    let template: AutomationTemplate
    var name: String? = nil
}

extension AppModel {
    /// One signed unified shortcut per selected app. The open/close/notify triggers live inside it.
    func slots(for target: Target) -> [ShortcutSlot] {
        guard let app = TargetCatalog.app(forTargetId: target.id)
                ?? TargetCatalog.shared.first(where: { $0.bundleId == target.id })
        else { return [] }
        let name = AutomationTemplate.launcherName(target.label, fallback: app.displayName())
        return [ShortcutSlot(id: "launcher.\(target.id)", template: .launcher(bundleId: app.bundleId), name: name)]
    }
}

struct ModeEditDraft: Identifiable {
    let id: String
    let app: CatalogApp
    let shortcutName: String?
}

/// Home's app list: one compact section. Each app shows its menu and chosen mode.
struct TargetsSections: View {
    @Environment(AppModel.self) private var model
    @Binding var adding: Bool
    @State private var activeTemplate: AutomationTemplate?
    @State private var activeName: String?
    @State private var importError: String?
    @State private var pendingDelete: Target?

    var body: some View {
        let targets = model.state.settings.targets
        Section {
            if let importError {
                Label(importError, systemImage: "exclamationmark.triangle").font(.footnote)
            }
            ForEach(targets, id: \.id) { target in
                appRow(target)
            }
            Button {
                // A free user already has the one app: the next one is a Pro question, not a picker.
                if model.freePlaceTaken() { model.paywall = PaywallContext() } else { adding = true }
            } label: {
                Label(String(localized: "앱 추가"), systemImage: "plus")
                    .font(.subheadline.weight(.medium))
            }
            .accessibilityIdentifier("targets.add")
            .disabled(model.isBusy || !model.canUseEngine || targets.count >= SettingsValidation.maxTargets)
        }
        // Presentation lives on one view; a modifier on a list fragment would be copied per row.
        .sheet(item: $activeTemplate) { template in
            if let url = template.url(named: activeName) {
                ShortcutInstaller(url: url) { error in
                    activeTemplate = nil
                    activeName = nil
                    importError = error
                }
                .presentationDetents([.medium])
            }
        }
        .confirmationDialog(
            String(localized: "이 앱을 뺄까요?"),
            isPresented: Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
            titleVisibility: .visible,
            presenting: pendingDelete
        ) { target in
            Button(String(localized: "빼기"), role: .destructive) {
                model.removeTarget(id: target.id)
                pendingDelete = nil
            }
            Button(String(localized: "취소"), role: .cancel) { pendingDelete = nil }
        } message: { _ in
            Text(String(localized: "이제 이 앱은 어두워지지 않아요. 단축어와 홈 화면 아이콘은 직접 지워 주세요."))
        }
    }

    private func appRow(_ target: Target) -> some View {
        let name = TargetCatalog.shortName(TargetCatalog.displayName(id: target.id, fallback: target.label))
        let mode = model.mode(for: target.id)
        let appKeywords = model.keywords(for: target.id)
        let launcherOK = model.launcherConnected(target)
        let notifyOK = model.notifyConnected(target)
        let legacyOnly = model.hasLegacyOnlyLauncher(target)
        let connected = mode == .keyword ? (launcherOK && notifyOK) : launcherOK
        let locked = model.isLocked(target)

        return HStack(spacing: 10) {
            AppIconView(url: TargetCatalog.iconURL(forTargetId: target.id), name: name, size: 30)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(name)
                        .font(.body.weight(.medium))
                        .lineLimit(1)
                    if connected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(.green)
                            .accessibilityLabel(String(localized: "실행 확인됨"))
                            .accessibilityIdentifier("targets.connected.\(target.id)")
                    }
                }
                if mode == .keyword {
                    Text(keywordBadgeText(appKeywords))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("targets.keywordBadge.\(target.id)")
                } else if mode == .away {
                    Text(String(localized: "외출할 때만"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("targets.awayBadge.\(target.id)")
                }
                if locked {
                    HStack(spacing: 4) {
                        Image(systemName: "lock.fill")
                        Text(String(localized: "Pro가 있어야 켤 수 있어요"))
                    }
                    .font(.caption)
                    .foregroundStyle(Color.readableSecondary)
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("targets.locked.\(target.id)")
                } else if target.entry && !connected {
                    Text(setupHintText(mode: mode, launcherOK: launcherOK, notifyOK: notifyOK, legacyOnly: legacyOnly))
                        .font(.caption)
                        .foregroundStyle(Color.readableSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("targets.hint.\(target.id)")
                }
            }
            Spacer(minLength: 6)
            // The switch shows what really happens: an app waiting for Pro reads as off, and switching it on asks.
            Toggle(name, isOn: Binding(get: { target.entry && !locked },
                                       set: { on in
                                           if on, locked {
                                               model.paywall = PaywallContext(targetId: mode.requiresPro ? nil : target.id)
                                           } else {
                                               model.setTargetOn(id: target.id, on: on)
                                           }
                                       }))
                .labelsHidden()
                .opacity(model.state.settings.enabled ? 1 : 0.22)
                .disabled(model.isBusy || !model.canUseEngine)
                .accessibilityLabel(name)
                .accessibilityIdentifier("targets.switch.\(target.id)")
            TriggerMenu(
                target: target,
                mode: mode,
                onChangeMode: changeMode(target),
                onReinstall: reinstall(target),
                onGuide: launcherGuide(target, mode: mode),
                onRemove: { pendingDelete = target }
            )
        }
    }

    private func keywordBadgeText(_ words: [String]) -> String {
        if words.count == 1, let first = words.first {
            return String(localized: "“\(first)” 알림")
        }
        if let first = words.first {
            return String(localized: "“\(first)” 외 \(words.count - 1)명 알림")
        }
        return String(localized: "키워드 알림만")
    }

    private func setupHintText(mode: AppMode, launcherOK: Bool, notifyOK: Bool, legacyOnly: Bool) -> String {
        switch mode {
        case .open:
            return String(localized: "홈 화면의 새 아이콘으로 한 번 열어 주세요")
        case .away:
            return String(localized: "단축어를 추가하고 자동화를 켜 주세요")
        case .keyword:
            if legacyOnly {
                return String(localized: "··· 메뉴에서 ‘다시 추가’를 눌러 알림 포함 단축어를 넣어 주세요")
            }
            if !launcherOK {
                return String(localized: "단축어를 추가하고 자동화 두 개를 켜 주세요")
            }
            return String(localized: "단축어에서 아래쪽 ‘알림’ 자동화 실행을 기다리고 있어요")
        }
    }

    private func catalogApp(for target: Target) -> CatalogApp? {
        TargetCatalog.app(forTargetId: target.id)
            ?? TargetCatalog.shared.first(where: { $0.bundleId == target.id })
    }

    private func changeMode(_ target: Target) -> (() -> Void)? {
        guard let app = catalogApp(for: target) else { return nil }
        let slotName = model.slots(for: target).first?.name
        return {
            model.editingMode = ModeEditDraft(id: target.id, app: app, shortcutName: slotName)
        }
    }

    /// Reopens the setup steps for an app's own shortcut, with the name it was created under.
    private func launcherGuide(_ target: Target, mode: AppMode) -> (() -> Void)? {
        guard let slot = model.slots(for: target).first, let name = slot.name,
              let app = catalogApp(for: target)
        else { return nil }
        return { model.launcherGuide = LauncherDraft(app: app, name: name, mode: mode) }
    }

    /// Imports this app's own shortcut again, under the name it was created with.
    private func reinstall(_ target: Target) -> (() -> Void)? {
        guard let slot = model.slots(for: target).first else { return nil }
        return {
            model.forgetLauncherConnection(targetId: target.id)
            model.forgetNotifyConnection(targetId: target.id)
            install(slot.template, name: slot.name)
        }
    }

    private func install(_ template: AutomationTemplate, name: String? = nil) {
        guard template.url(named: name) != nil else {
            importError = String(localized: "단축어 파일을 찾지 못했어요. 앱을 최신 버전으로 업데이트해 주세요.")
            return
        }
        importError = nil
        activeName = name
        activeTemplate = template
    }
}

private struct TriggerMenu: View {
    @Environment(AppModel.self) private var model
    let target: Target
    let mode: AppMode
    let onChangeMode: (() -> Void)?
    let onReinstall: (() -> Void)?
    let onGuide: (() -> Void)?
    let onRemove: () -> Void

    var body: some View {
        Menu {
            if let onChangeMode {
                Button(String(localized: "어둡게 하는 방법 바꾸기"), systemImage: "slider.horizontal.3", action: onChangeMode)
            }
            if let onGuide {
                Button(
                    mode == .open ? String(localized: "홈 화면 아이콘 만들기") : String(localized: "단축어 설정 방법"),
                    systemImage: mode == .open ? "plus.app" : "list.bullet.rectangle",
                    action: onGuide
                )
            }
            if let onReinstall {
                Button(String(localized: "다시 추가"), systemImage: "arrow.down.app", action: onReinstall)
            }
            Divider()
            Button(String(localized: "앱 빼기"), systemImage: "minus.circle", role: .destructive, action: onRemove)
        } label: {
            Image(systemName: "ellipsis")
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.readableSecondary)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .disabled(model.isBusy || !model.canUseEngine)
        .accessibilityLabel(String(localized: "더 보기"))
        .accessibilityValue(Text(TargetCatalog.shortName(TargetCatalog.displayName(id: target.id, fallback: target.label))))
        .accessibilityIdentifier("targets.menu.\(target.id)")
    }
}

extension View {
    /// Catalog → mode picker → launcher/shortcut install, full screen so the list behind never shows through.
    func targetPicker(isPresented: Binding<Bool>) -> some View {
        modifier(TargetPickerModifier(isPresented: isPresented))
    }
}

private struct TargetPickerModifier: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var isPresented: Bool

    func body(content: Content) -> some View {
        @Bindable var model = model
        // Both covers hang off the whole list; a list row cannot present reliably.
        content.fullScreenCover(isPresented: $isPresented) {
            TargetSelectionFlow(existing: Set(model.state.settings.targets.map(\.id))) { app, name, mode, keywords in
                model.addLauncherTarget(app, name: name, mode: mode, keywords: keywords)
            }
        }
        .fullScreenCover(item: $model.launcherGuide) { draft in
            LauncherSetupView(app: draft.app, name: draft.name, mode: draft.mode) { model.launcherGuide = nil }
        }
        .sheet(item: $model.editingMode) { draft in
            AppModeSetupView(
                app: draft.app,
                targetId: draft.id,
                shortcutName: draft.shortcutName,
                initialMode: model.mode(for: draft.id),
                initialKeywords: model.keywords(for: draft.id),
                isEditing: true
            )
        }
    }
}

struct TargetSelectionFlow: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<String>
    let onApply: (CatalogApp, String, AppMode, [String]) -> Bool
    @State private var selectedApp: CatalogApp?
    @State private var chosenMode: AppMode?
    @State private var chosenKeywords: [String] = []

    var body: some View {
        if let app = selectedApp, let mode = chosenMode {
            LauncherNameView(
                app: app,
                mode: mode,
                onBack: { chosenMode = nil },
                onCreate: { onApply(app, $0, mode, chosenKeywords) },
                onDone: { dismiss() }
            )
        } else if let app = selectedApp {
            AppModeSetupView(
                app: app,
                isEditing: false,
                onBack: { selectedApp = nil },
                onNext: { mode, words in
                    chosenKeywords = words
                    chosenMode = mode
                }
            )
        } else {
            TargetCatalogSheet(existing: existing) { selectedApp = $0 }
        }
    }
}

struct LauncherDraft: Identifiable {
    let id = UUID()
    let app: CatalogApp
    let name: String
    var mode: AppMode = .open
}

private struct LauncherNameView: View {
    let app: CatalogApp
    let mode: AppMode
    let onBack: () -> Void
    /// Called once the user confirms: adds the target to the model. False keeps this screen open.
    let onCreate: (String) -> Bool
    /// Dismisses the entire fullScreenCover once the installer sheet closes.
    let onDone: () -> Void
    /// The home screen would otherwise show two icons with the same name: the real app and this one.
    static let nameMarker = " 🌙"

    private var defaultName: String {
        TargetCatalog.shortName(app.displayName()) + Self.nameMarker
    }

    private var summaryText: String {
        switch mode {
        case .open: return String(localized: "이 앱을 열 때만 어두워져요.")
        case .keyword: return String(localized: "고른 친구 알림 뒤 다음에 열 때 어두워져요.")
        case .away: return String(localized: "집 밖에서 이 앱을 열 때만 어두워져요.")
        }
    }

    @State private var showingInstaller = false

    var body: some View {
        NavigationStack {
            List {
                // ── App card ──────────────────────────────────────────────
                Section {
                    HStack(spacing: 12) {
                        AppIconView(url: app.iconURL, name: app.displayName(), size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.displayName()).font(.body.weight(.medium))
                            Text(summaryText)
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                // ── Guide steps (inline, no extra screen) ─────────────────
                Section {
                    LauncherSteps(step1Done: false, mode: mode)
                }
            }
            // ── Create button: pinned so it is reachable without scrolling past the pictures ──
            .safeAreaInset(edge: .bottom) {
                MetalActionButton(title: String(localized: "만들기"), identifier: "launcher.create") {
                    let name = AutomationTemplate.launcherName(defaultName, fallback: app.displayName())
                    if onCreate(name) { showingInstaller = true }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .navigationTitle(mode == .open ? String(localized: "아이콘 만들기") : String(localized: "단축어 만들기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "뒤로")) { onBack() }
                }
            }
            // Installer opens immediately when 만들기 is tapped; dismiss the whole flow when done.
            .sheet(isPresented: $showingInstaller, onDismiss: { onDone() }) {
                if let url = AutomationTemplate.launcher(bundleId: app.bundleId).url(named: defaultName) {
                    ShortcutInstaller(url: url) { _ in showingInstaller = false }
                        .presentationDetents([.medium])
                }
            }
        }
    }
}

/// Which Shortcuts screen iOS shows right after adding or opening a shortcut depends on the iPhone (checked on both):
/// - iPhone 12 Pro (no Apple Intelligence), iOS 27.2.1: the editor opens at once, Automation card dashed with a "›".
/// - iPhone 16 Pro (Apple Intelligence), iOS 27.2: a summary page with an "편집" button opens first; "편집" leads to the same editor.
/// A card can also be long-pressed in the Shortcuts library for "편집" on either. So the Edit step is shown with its
/// picture on iPhones that can have the summary page, and as a one-line hint elsewhere.
private enum SummaryPage {
    /// iPhone 15 Pro and later (iPhone16,1 / 16,2 and iPhone17,x and up). Anything unknown counts as capable.
    static var likelyShown: Bool {
        var info = utsname()
        uname(&info)
        let id = withUnsafeBytes(of: &info.machine) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        guard id.hasPrefix("iPhone") else { return true }
        let parts = id.dropFirst("iPhone".count).split(separator: ",").compactMap { Int($0) }
        guard parts.count == 2 else { return true }
        return parts[0] >= 17 || (parts[0] == 16 && parts[1] <= 2)
    }
}

private struct LauncherSteps: View {
    /// true  → shown after 만들기 was already tapped (menu re-setup path): step ① is done.
    /// false → shown before 만들기 is tapped (new inline flow): step ① is a pending instruction.
    var step1Done: Bool = true
    var mode: AppMode = .open

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if step1Done {
                Label(String(localized: "① 단축어를 만들었어요. ②부터 이어서 해 주세요."), systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.secondary)
            } else {
                Text(String(localized: "① ‘만들기’를 눌러 주세요. 곧 단축어 가져오기 창이 열려요."))
            }
        }
        .accessibilityIdentifier("launcher.guideHint")
        step(String(localized: "② 공유 창에서 ‘단축어’를 눌러 주세요."), image: "guideShare")
        step(String(localized: "③ 이어지는 화면에서 ‘단축어 추가’를 눌러 주세요."), image: "guideAdd")
        // Adding a name that already exists asks "Replace / Keep Both"; Replace opens the editor with Automation off again.
        Text(String(localized: "‘같은 이름이 있어요’라고 나오면 ‘대치’를 누르고, ④에서 ‘자동화’를 다시 켜 주세요."))
            .font(.footnote).foregroundStyle(.secondary)
            .padding(.leading, 18)
        VStack(alignment: .leading, spacing: 4) {
            if SummaryPage.likelyShown {
                step(String(localized: "‘편집’ 버튼이 보이면 눌러 주세요"), image: "guideEdit", maxWidth: 240)
            } else {
                Text(String(localized: "‘편집’ 버튼이 보이면 눌러 주세요"))
            }
            Text(String(localized: "편집 화면이 열리지 않았다면, 단축어 앱에서 카드를 꾹 눌러 ‘편집’을 골라 주세요."))
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(.leading, 18)
        if mode == .keyword {
            step(String(localized: "④ 두 가지 ‘자동화’를 모두 켜 주세요: 위쪽 ‘앱이 열리거나 닫힐 때’와 아래쪽 ‘앱에서 알림을 수신할 때’의 화살표(›)를 각각 눌러 켜 주세요."), image: "guideSwitchKeyword")
        } else {
            step(String(localized: "④ 위쪽 화살표(›)를 눌러 ‘자동화’를 켜 주세요."), image: "guideSwitch")
        }
        if mode == .open {
            step(String(localized: "⑤ 맨 위 이름을 눌러, ‘홈 화면에 추가’를 선택해 주세요."), image: "guideIcon")
            Text(String(localized: "사진을 고른 뒤 오른쪽 위 파란색 체크(✓)를 누르면 홈 화면에 추가돼요."))
                .font(.footnote).foregroundStyle(.secondary)
                .padding(.leading, 18)
            step(String(localized: "⑥ 새 아이콘을 눌러 보세요. 처음에만 뜨는 창 두 개는 ‘허용’, ‘항상 허용’을 눌러 주세요."), image: "guideAllow")
        } else {
            step(String(localized: "⑤ 이제 평소처럼 앱을 열거나 알림을 받아 보세요. 처음 한 번 뜨는 창은 ‘허용’, ‘항상 허용’을 눌러 주세요."), image: "guideAllow")
        }
        Text(String(localized: "동작하지 않으면 단축어 앱 › 자동화에서 스위치가 켜져 있는지 확인해 주세요."))
            .font(.footnote).foregroundStyle(.secondary)
            .padding(.leading, 18)
    }

    /// The pictures are decorative (the text says the same), so VoiceOver skips them.
    private func step(_ text: String, image: String, maxWidth: CGFloat = 320) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
            Image(HomeView.localizedPicture(image))
                .resizable().scaledToFit()
                .frame(maxWidth: maxWidth)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.separator))
                .accessibilityHidden(true)
        }
    }
}

private struct LauncherSetupView: View {
    let app: CatalogApp
    let name: String
    let mode: AppMode
    let onDone: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var showingInstaller = false

    /// An imported shortcut takes its name from the file name, which iOS stores decomposed;
    /// Shortcuts matches the link's name byte for byte.
    private var editorURL: URL? {
        var components = URLComponents(string: "shortcuts://open-shortcut")
        components?.queryItems = [URLQueryItem(name: "name", value: name.decomposedStringWithCanonicalMapping)]
        return components?.url
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        AppIconView(url: app.iconURL, name: app.displayName(), size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(name).font(.body.weight(.medium))
                            Text(app.displayName()).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    LauncherSteps(step1Done: true, mode: mode)
                }
                Section {
                    Button {
                        // Importing again may replace the shortcut and switch its automation off, so the app must be checked again.
                        let targetId = TargetCatalog.targetId(for: app)
                        model.forgetLauncherConnection(targetId: targetId)
                        model.forgetNotifyConnection(targetId: targetId)
                        showingInstaller = true
                    } label: {
                        Label(String(localized: "단축어 추가"), systemImage: "plus.app")
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("launcher.install")
                    Button { if let editorURL { openURL(editorURL) } } label: {
                        Label(String(localized: "단축어 열기"), systemImage: "arrow.up.forward.app")
                    }
                    .frame(minHeight: 44)
                    .accessibilityIdentifier("launcher.open")
                }
                Section {
                    MetalActionButton(title: String(localized: "완료"), identifier: "launcher.done") { onDone() }
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            }
            .navigationTitle(String(localized: "만드는 방법"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "닫기")) { onDone() }
                }
            }
            .sheet(isPresented: $showingInstaller) {
                if let url = AutomationTemplate.launcher(bundleId: app.bundleId).url(named: name) {
                    ShortcutInstaller(url: url) { _ in showingInstaller = false }
                        .presentationDetents([.medium])
                }
            }
        }
    }
}

private struct CatalogGroup: Identifiable {
    let id: String
    let apps: [CatalogApp]
}

struct TargetCatalogSheet: View {
    @Environment(\.dismiss) private var dismiss
    let existing: Set<String>
    let onAdd: (CatalogApp) -> Void

    @State private var query = ""

    /// An app already in the list can be set up again; only a new one counts against the limit.
    private func isFull(_ app: CatalogApp) -> Bool {
        existing.count >= SettingsValidation.maxTargets && !existing.contains(TargetCatalog.targetId(for: app))
    }

    // The one-app flow may reconfigure an app that is already in the list; it updates the
    // same target instead of creating a duplicate.
    private var filtered: [CatalogApp] { TargetCatalog.shared.filter { $0.matches(query) } }

    private var groups: [CatalogGroup] {
        let popular = filtered.filter { $0.category != "dating" && $0.displayPriority != nil }.sorted { lhs, rhs in
            func tier(_ app: CatalogApp) -> Int {
                if app.category == "social" { return (app.displayPriority ?? .max) <= 5 ? 0 : 2 }
                return (app.displayPriority ?? .max) <= 4 ? 1 : 3
            }
            return tier(lhs) == tier(rhs) ? TargetCatalog.precedes(lhs, rhs) : tier(lhs) < tier(rhs)
        }
        let popularIds = Set(popular.map(\.id))
        let remaining = TargetCatalog.categories.compactMap { category in
            let apps = filtered.filter { $0.category == category && !popularIds.contains($0.id) }.sorted(by: TargetCatalog.precedes)
            return apps.isEmpty ? nil : CatalogGroup(id: apps[0].categoryTitle, apps: apps)
        }
        return (popular.isEmpty ? [] : [CatalogGroup(id: String(localized: "인기 앱"), apps: popular)]) + remaining
    }

    var body: some View {
        NavigationStack {
            List {
                if existing.count >= SettingsValidation.maxTargets {
                    Text(String(localized: "앱은 최대 20개까지 선택할 수 있어요."))
                        .font(.footnote).foregroundStyle(Color.readableSecondary)
                }
                if groups.isEmpty && !query.isEmpty {
                    ContentUnavailableView.search(text: query)
                        .listRowBackground(Color.clear)
                }
                ForEach(groups) { group in
                    Section(group.id) {
                        ForEach(group.apps) { app in
                            let added = existing.contains(TargetCatalog.targetId(for: app))
                            Button { onAdd(app) } label: {
                                HStack(spacing: 12) {
                                    AppIconView(url: app.iconURL, name: app.displayName(), size: 36)
                                    Text(app.displayName())
                                    if added {
                                        Spacer(minLength: 6)
                                        Image(systemName: "checkmark").foregroundStyle(.tint)
                                    }
                                }
                                .frame(minHeight: 44)
                            }
                            .disabled(isFull(app))
                            .accessibilityAddTraits(added ? .isSelected : [])
                            .accessibilityIdentifier("catalog.\(app.bundleId)")
                        }
                    }
                }
            }
            .safeAreaInset(edge: .top) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField(String(localized: "앱 검색"), text: $query)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("catalog.search")
                }
                .padding(12)
                .background(.background, in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .background(Color(uiColor: .systemGroupedBackground))
            }
            .navigationTitle(String(localized: "앱 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(String(localized: "취소")) { dismiss() }
                        .accessibilityIdentifier("catalog.cancel")
                }
            }
        }
    }
}
