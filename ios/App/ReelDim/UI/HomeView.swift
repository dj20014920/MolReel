import ReelDimCore
import ReelDimEngine
import SwiftUI
import UIKit
import UserNotifications

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openURL) private var openURL
    @State private var adding = false
    @AppStorage(GuideNotice.lostKey) private var guideWasLost = false
    @AppStorage(GuideNotice.closedKey) private var noticeClosed = false
    @AppStorage(GuideNotice.sentKey) private var noticeSent = false
    /// The strength guide folds only when the user taps its header, never on its own.
    @AppStorage("dimStrengthFolded") private var strengthFolded = false

    var body: some View {
        let s = model.state
        ScrollViewReader { proxy in
        List {
            if guideWasLost, !noticeClosed {
                guideNotice {
                    strengthFolded = false
                    // A guide folded by hand has to be laid out again before there is anywhere to scroll to.
                    DispatchQueue.main.async { withAnimation { proxy.scrollTo(Self.strengthRow, anchor: .top) } }
                }
            }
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
            // Ready is the normal state, not a message: Home shows only the apps and what each still needs.
            if s.settings.targets.isEmpty {
                Section {
                    AppPickerCard { adding = true }
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            } else {
                Section {
                    Toggle(String(localized: "자동으로 어둡게"), isOn: Binding(
                        get: { s.settings.enabled }, set: { model.setEnabled($0) }))
                        .disabled(model.isBusy || !model.canUseEngine)
                        .accessibilityIdentifier("home.enabled")
                } footer: {
                    // Only when nothing will dim: the list below still shows switches, so say why they do nothing.
                    if let note = StatusText.masterNote(s) {
                        Text(note).accessibilityIdentifier("home.enabled.note")
                    }
                }
                TargetsSections(adding: $adding)
                ProSection()
            }
            // The strength card is a one-time extra, so it always comes after the app picker or the app list.
            strengthSection
        }
        }
        .navigationTitle("MolReel")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink { SettingsView() } label: {
                    Image(systemName: "gearshape")
                }
                .accessibilityLabel(String(localized: "설정"))
                .accessibilityIdentifier("home.settings")
            }
        }
        .listSectionSpacing(.compact)
        .environment(\.defaultMinListRowHeight, 40)
        .contentMargins(.top, 0, for: .scrollContent)
        .targetPicker(isPresented: $adding)
    }
}

extension HomeView {
    fileprivate static let strengthRow = "home.strength"

    /// Shown after an update to whoever lost the guide to the old one-time card. It stays until the user closes it.
    fileprivate func guideNotice(jump: @escaping () -> Void) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text(GuideNotice.text)
                    .font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 10) {
                    Button(String(localized: "바로가기"), action: jump)
                        .buttonStyle(.borderedProminent)
                        .accessibilityIdentifier("home.notice.go")
                    Button(String(localized: "닫기")) {
                        withAnimation { noticeClosed = true }
                        GuideNotice.clearNotification()
                    }
                        .buttonStyle(.bordered)
                        .accessibilityIdentifier("home.notice.close")
                }
                .frame(minHeight: 44)
            }
            .padding(.vertical, 4)
            // Seen here, so the same words need not also arrive as a notification.
            .onAppear { noticeSent = true }
        }
    }

    /// How dark the screen gets is iPhone's own "Reduce White Point" slider; neither this app nor a shortcut can set it.
    /// So the user sets it once, here, with a button that jumps straight to that screen.
    @ViewBuilder fileprivate var strengthSection: some View {
        Section {
            // The header folds and unfolds the guide; nothing else does, so the steps are still there after Settings.
            Button { withAnimation { strengthFolded.toggle() } } label: {
                HStack {
                    if strengthFolded {
                        Label(String(localized: "얼마나 어둡게 할지 바꾸기"), systemImage: "circle.lefthalf.filled")
                    } else {
                        Text(String(localized: "화면을 얼마나 어둡게 할까요?")).font(.headline).foregroundStyle(Color.primary)
                    }
                    Spacer(minLength: 6)
                    Image(systemName: strengthFolded ? "chevron.right" : "chevron.down")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                .contentShape(Rectangle())
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("home.strength")
            .id(Self.strengthRow)
            if !strengthFolded {
                VStack(alignment: .leading, spacing: 12) {
                    Text(String(localized: "1. 아래 ‘설정 열기’를 눌러 주세요. 설정이 열리면 큰 ‘설정’ 글씨가 보일 때까지 왼쪽 위 ‘<’를 눌러 주세요."))
                    // Right under step 1, so the button is on the first screen instead of below three pictures.
                    MetalActionButton(title: String(localized: "설정 열기"), identifier: "home.strength.open") {
                        openStrengthSettings()
                    }
                    strengthStep(String(localized: "2. 설정 맨 위 검색창에 ‘화이트 포인트’를 입력하고, 나온 ‘화이트 포인트 줄이기’를 눌러 주세요."), image: "strengthSearch")
                    strengthStep(String(localized: "검색이 어렵다면 이 순서로 찾아가도 돼요: 설정 → 손쉬운 사용 → 디스플레이 및 텍스트 크기 → 화이트 포인트 줄이기"), image: "settingsPath")
                    strengthStep(String(localized: "3. 스위치를 켜고 동그라미를 밀어 밝기를 골라 주세요. 숫자가 클수록 더 어두워요."), image: "strengthSlider")
                    Text(String(localized: "4. 마음에 드는 정도를 찾았다면 스위치는 꺼 주세요. 앱을 열 때마다 MolReel이 알아서 켜 드려요."))
                }
                .font(.subheadline)
                .padding(.vertical, 4)
            }
        }
    }

    /// A step with a picture of the Settings screen it refers to, so the user knows what to look for before leaving the app.
    /// The pictures are decorative (the step text says the same), so VoiceOver skips them.
    fileprivate func strengthStep(_ text: String, image: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
            Image(Self.localizedPicture(image))
                .resizable().scaledToFit()
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.separator))
                .accessibilityHidden(true)
        }
    }

    /// The pictures are screenshots of iPhone Settings, so each language has its own (English when there is none).
    /// Picked by name, not through the asset catalog's language matching, which cannot tell Simplified from Traditional Chinese.
    static func localizedPicture(_ name: String) -> String {
        let language = Bundle.main.preferredLocalizations.first ?? "en"
        // Own language, then English, then the Korean original, so a picture is never blank.
        for suffix in [language, "en", "ko"] where UIImage(named: "\(name)_\(suffix)") != nil { return "\(name)_\(suffix)" }
        return "\(name)_ko"
    }

    /// Opens iPhone Settings. Third-party apps cannot link into the Accessibility screen on iOS 27 (tested: Settings
    /// links from an app, Safari and Shortcuts all land on Settings > Apps), so the card tells the user how to search there.
    fileprivate func openStrengthSettings() {
        if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
    }
}

enum StatusText {
    /// Why no app is dimming although apps are listed. The master switch and each app's own switch are separate:
    /// switching everything off keeps what each app was set to.
    static func masterNote(_ s: RuntimeState) -> String? {
        if !s.settings.enabled { return String(localized: "꺼져 있어요. 켜면 앱마다 정해 둔 대로 다시 어두워져요.") }
        if !s.settings.targets.contains(where: \.entry) { return String(localized: "켜 둔 앱이 없어요. 어둡게 할 앱을 켜 주세요.") }
        return nil
    }

    static func title(_ s: RuntimeState) -> String {
        if s.settings.targets.isEmpty { return String(localized: "앱을 골라 주세요") }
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
            case .recoveryRequired: return String(localized: "되돌리는 중이에요.")
            }
        }
        if s.readiness != .ready {
            return String(localized: "연결을 마치면 시작해요.")
        }
        return ""
    }
}

/// One prominent entry point for choosing the first app, styled apart from form rows.
struct AppPickerCard: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "plus")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.28), radius: 1, y: 1)
                    .frame(width: 32, height: 32)
                    .background(
                        LinearGradient(
                            colors: [.white.opacity(0.80), Color.lamp.opacity(0.55), .gray.opacity(0.30)],
                            startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .strokeBorder(.white.opacity(0.75), lineWidth: 1))
                    .shadow(color: .black.opacity(0.14), radius: 2.5, y: 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(String(localized: "앱 고르기")).font(.subheadline.weight(.semibold))
                    Text(String(localized: "어둡게 할 앱을 골라요."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial)
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(LinearGradient(
                            colors: [.white.opacity(0.55), Color.lamp.opacity(0.12), .gray.opacity(0.08), .white.opacity(0.28)],
                            startPoint: .topLeading, endPoint: .bottomTrailing))
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(LinearGradient(
                            colors: [.white.opacity(0.85), .white.opacity(0.10), .black.opacity(0.10)],
                            startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(0.10), radius: 7, y: 3)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("app.picker")
    }
}

/// Full-width metallic primary action; the system bordered button's border looked too thin here.
struct MetalActionButton: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.headline)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 54)
                .background {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16, style: .continuous).fill(.ultraThinMaterial)
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(LinearGradient(
                                colors: [.white.opacity(0.55), Color.lamp.opacity(0.24), .gray.opacity(0.12), .white.opacity(0.35)],
                                startPoint: .topLeading, endPoint: .bottomTrailing))
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(LinearGradient(
                                colors: [.white.opacity(0.90), .white.opacity(0.15), .black.opacity(0.12)],
                                startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    }
                }
                .shadow(color: .black.opacity(0.12), radius: 8, y: 4)
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}

/// 1.1.0 to 1.3.1 set `lostKey` the moment ‘설정 열기’ was tapped and swapped the strength guide for one row, so the
/// steps were gone on the way back from Settings. Nothing writes it now: true marks a user who lost the guide.
/// They get a card on Home that stays until they close it, and one notification if MolReel runs before they open it.
enum GuideNotice {
    static let lostKey = "dimStrengthOpened"
    static let closedKey = "dimStrengthNoticeClosed"
    static let sentKey = "dimStrengthNoticeSent"
    static let identifier = "app.reeldim.guide-notice"

    static var text: String {
        String(localized: "지난 버전에서 밝기 정도를 정하는 안내가 빠지는 버그가 있어서 수정했어요. 죄송해요. 다시 한번 정해 주세요.")
    }

    /// An app's shortcut asks this every time it runs and the answer is almost always no, so it stays off the main actor.
    static var owed: Bool {
        let defaults = UserDefaults.standard
        return defaults.bool(forKey: lostKey) && !defaults.bool(forKey: closedKey) && !defaults.bool(forKey: sentKey)
    }

    /// After an update an app's shortcut can run MolReel in the background long before the user opens it.
    /// Only then is a notification worth it; with the app in front the card says the same.
    @MainActor static func notifyIfInBackground() async {
        guard owed, UIApplication.shared.applicationState == .background else { return }
        // One try, whatever comes of it: someone who refused notifications must not pay for this on every app they open.
        UserDefaults.standard.set(true, forKey: sentKey)
        guard await BannerEndTimer.canNotify() else { return }
        let content = UNMutableNotificationContent()
        content.title = "MolReel"
        content.body = text
        try? await UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: identifier, content: content, trigger: nil))
    }

    static func clearNotification() {
        UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: [identifier])
    }
}
