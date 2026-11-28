import ReelDimCore
import SwiftUI

/// The Pro rows on Home: where the trial stands, and the way into going-out mode.
struct ProSection: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Section {
            if let days = model.trialDaysLeft {
                proRow(String(localized: "Pro 체험 \(days)일 남았어요"),
                       detail: String(localized: "체험이 끝나면 앱 1개만 어두워져요."), identifier: "pro.trial")
            } else if !model.hasPro {
                proRow(model.pro.trialUsed ? String(localized: "Pro 체험이 끝났어요") : "MolReel Pro",
                       detail: model.pro.trialUsed ? String(localized: "지금은 앱 1개만 어두워져요.")
                                                   : String(localized: "앱 20개, 외출 모드. 7일 무료로 써 볼 수 있어요."),
                       identifier: "pro.open")
            }
            NavigationLink { HomeModeView() } label: {
                HStack {
                    Label(String(localized: "외출 모드"), systemImage: "figure.walk")
                    Spacer()
                    if !model.hasPro {
                        Image(systemName: "lock.fill").font(.footnote).foregroundStyle(Color.readableSecondary)
                    } else if model.pro.awayOnly || model.pro.muteOnLeave {
                        Text(HomeModeText.place(model.pro.place)).foregroundStyle(Color.readableSecondary)
                    }
                }
            }
            .frame(minHeight: 44)
            .accessibilityIdentifier("pro.home")
        }
    }

    private func proRow(_ title: String, detail: String, identifier: String) -> some View {
        Button { model.paywall = PaywallContext() } label: {
            HStack(spacing: 12) {
                Image(systemName: "sparkles").foregroundStyle(Color.lamp)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.medium)).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(Color.readableSecondary)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .frame(minHeight: 44)
        .accessibilityIdentifier(identifier)
    }
}

enum HomeModeText {
    static func place(_ place: Place) -> String {
        switch place {
        case .home: String(localized: "지금 집")
        case .away: String(localized: "지금 밖")
        case .unknown: String(localized: "아직 몰라요")
        }
    }

    static func mode(_ mode: LeaveMode) -> String {
        switch mode {
        case .media: String(localized: "소리만 꺼요")
        case .silent: String(localized: "무음 모드로 바꿔요")
        case .dnd: String(localized: "방해금지 모드를 켜요")
        }
    }

    /// What the chosen mode does, in one or two plain sentences.
    static func detail(_ mode: LeaveMode) -> String {
        switch mode {
        case .media: String(localized: "영상과 음악 소리만 꺼요. 벨소리와 알람은 그대로예요.")
        case .silent: String(localized: "영상·음악 소리를 끄고 무음 모드로 바꿔요. 전화는 진동으로 알려 줘요(iPhone 설정을 따라요).")
        case .dnd: String(localized: "영상·음악 소리를 끄고 방해금지 모드를 켜요. 전화와 알림이 조용히 와요.")
        }
    }

    /// What coming home undoes. A shortcut cannot read whether silent mode or Do Not Disturb was already on before
    /// leaving, so it is said outright: coming home switches it off.
    static func arriving(_ pro: ProState) -> String {
        guard pro.restoreOnArrive else { return String(localized: "집에 와도 그대로 둬요.") }
        switch HomeShortcuts.modes.contains(pro.leaveMode) ? pro.leaveMode : .media {
        case .media: return String(localized: "집에 오면 소리를 되돌려요. 밖에서 직접 소리를 올렸다면 그대로 둬요.")
        case .silent: return String(localized: "집에 오면 소리를 되돌리고 무음 모드를 꺼요.")
        case .dnd: return String(localized: "집에 오면 소리를 되돌리고 방해금지 모드를 꺼요.")
        }
    }

    /// Names the two shortcuts exactly as they were imported, in the user's language.
    static var removal: String {
        let leave = "MolReel - " + String(localized: "외출할 때")
        let arrive = "MolReel - " + String(localized: "집에 올 때")
        return String(localized: "이 기능을 완전히 없애려면 단축어 앱에서 ‘\(leave)’, ‘\(arrive)’ 두 개를 지워 주세요. 여기서 스위치를 꺼도 단축어는 iPhone에 남아 있어요.")
    }

    static func event(_ pro: ProState) -> String? {
        guard let event = pro.lastEvent, let at = pro.lastEventAt else { return nil }
        let time = Date(timeIntervalSince1970: Double(at) / 1000)
            .formatted(.dateTime.month().day().hour().minute())
        switch event {
        case .left: return String(localized: "\(time) 외출했어요.")
        case .leftMuted:
            switch pro.appliedMode {
            case .silent: return String(localized: "\(time) 외출해서 무음 모드로 바꿨어요.")
            case .dnd: return String(localized: "\(time) 외출해서 방해금지 모드를 켰어요.")
            default: return String(localized: "\(time) 외출해서 소리를 껐어요.")
            }
        case .arrived: return String(localized: "\(time) 집에 왔어요.")
        case .arrivedRestored: return String(localized: "\(time) 집에 와서 원래대로 되돌렸어요.")
        }
    }
}

/// Which quiet modes this iPhone's shortcuts can switch. Silent mode can be set by a shortcut only on iPhones
/// without the ring/silent switch (iPhone 15 Pro and later), and only when the matching shortcut is bundled.
enum HomeShortcuts {
    static var hasActionButton: Bool {
        var info = utsname()
        uname(&info)
        let id = withUnsafeBytes(of: &info.machine) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        let parts = id.dropFirst("iPhone".count).split(separator: ",").compactMap { Int($0) }
        guard id.hasPrefix("iPhone"), parts.count == 2 else { return false }
        return parts[0] >= 17 || (parts[0] == 16 && parts[1] <= 2)
    }

    static var silentVariantBundled: Bool {
        Bundle.main.url(forResource: "Home-Leave-Silent", withExtension: "shortcut", subdirectory: "HomeTemplates") != nil
    }

    static var modes: [LeaveMode] {
        hasActionButton && silentVariantBundled ? [.media, .silent, .dnd] : [.media, .dnd]
    }
}

/// Going-out mode: MolReel never asks for location. Two shortcuts with iPhone's own "arrive / leave" automations
/// tell it where the phone is, and they are the ones that change the sound and the phone's mode.
struct HomeModeView: View {
    @Environment(AppModel.self) private var model
    @State private var installing: AutomationTemplate?
    @State private var importError: String?
    @State private var removalNotice = false
    /// The "how to remove it completely" note pops up once, the first time the user switches the feature off.
    @AppStorage("leaveQuietRemovalNoticeShown") private var removalNoticeShown = false

    var body: some View {
        let pro = model.pro
        let quiet = model.hasPro && pro.muteOnLeave
        Form {
            Section {
                Picker(String(localized: "지금"), selection: Binding(
                    get: { pro.place }, set: { place in model.setProSetting(true) { $0.place = place } })) {
                    if pro.place == .unknown { Text(HomeModeText.place(.unknown)).tag(Place.unknown) }
                    Text(String(localized: "집")).tag(Place.home)
                    Text(String(localized: "밖")).tag(Place.away)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("home.place")
            } footer: {
                Text(HomeModeText.event(pro)
                     ?? String(localized: "지금 있는 곳이에요. 아래 단축어가 한 번 실행되면 알아서 바뀌어요. 틀리면 눌러서 고쳐 주세요."))
            }
            Section {
                Toggle(String(localized: "외출할 때 조용히"), isOn: Binding(
                    get: { quiet },
                    set: { on in
                        model.setProSetting(on) { $0.muteOnLeave = on }
                        if !on, !removalNoticeShown { removalNoticeShown = true; removalNotice = true }
                    }))
                    .accessibilityIdentifier("home.mute")
                if quiet {
                    Picker(String(localized: "어떻게 할까요?"), selection: Binding(
                        get: { HomeShortcuts.modes.contains(pro.leaveMode) ? pro.leaveMode : .media },
                        set: { mode in model.updatePro { $0.leaveMode = mode } })) {
                        ForEach(HomeShortcuts.modes, id: \.self) { Text(HomeModeText.mode($0)).tag($0) }
                    }
                    .accessibilityIdentifier("home.mode")
                    Toggle(String(localized: "집에 오면 원래대로"), isOn: Binding(
                        get: { pro.restoreOnArrive },
                        set: { on in model.updatePro { $0.restoreOnArrive = on } }))
                        .accessibilityIdentifier("home.restore")
                }
            } footer: {
                Text(quiet
                     ? HomeModeText.detail(HomeShortcuts.modes.contains(pro.leaveMode) ? pro.leaveMode : .media)
                        + " " + HomeModeText.arriving(pro)
                        // Silent mode is an Apple action, so the shortcut asks once more; refused, only the sound goes off.
                        + (pro.leaveMode == .silent && HomeShortcuts.modes.contains(.silent)
                           ? " " + String(localized: "처음 한 번은 허용을 묻는 창이 떠요. ‘항상 허용’을 눌러야 무음 모드로 바뀌어요.") : "")
                     : String(localized: "출근하거나 외출할 때 휴대폰을 알아서 조용하게 해요. 소리 끄기, 무음, 방해금지 중에 고를 수 있어요."))
            }
            Section {
                Toggle(String(localized: "밖에서만 화면 어둡게"), isOn: Binding(
                    get: { model.hasPro && pro.awayOnly },
                    set: { on in model.setProSetting(on) { $0.awayOnly = on } }))
                    .accessibilityIdentifier("home.awayOnly")
            } footer: {
                Text(String(localized: "집에서는 고른 앱을 열어도 어두워지지 않아요. 집인지 밖인지 모를 때는 어둡게 해요."))
            }
            Section {
                if let importError {
                    Label(importError, systemImage: "exclamationmark.triangle").font(.footnote)
                }
                installRow(String(localized: "외출할 때"), template: .homeLeave, identifier: "home.install.leave")
                installRow(String(localized: "집에 올 때"), template: .homeArrive, identifier: "home.install.arrive")
                HomeSetupSteps()
            } header: {
                Text(String(localized: "집이 어디인지 알려 주기"))
            } footer: {
                Text(String(localized: "위치는 iPhone의 단축어 앱이 확인해요. MolReel은 위치를 받지 않아요."))
            }
            Section {
                Label(HomeModeText.removal,
                      systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(Color.readableSecondary)
                    .accessibilityIdentifier("home.removal")
            }
        }
        .navigationTitle(String(localized: "외출 모드"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $installing) { template in
            if let url = template.url {
                ShortcutInstaller(url: url) { error in
                    installing = nil
                    importError = error
                }
                .presentationDetents([.medium])
            }
        }
        .alert(String(localized: "꺼 뒀어요"), isPresented: $removalNotice) {
            Button(String(localized: "닫기"), role: .cancel) {}
        } message: {
            Text(HomeModeText.removal)
        }
    }

    private func installRow(_ title: String, template: AutomationTemplate, identifier: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Button(String(localized: "추가")) {
                if model.hasPro { installing = template } else { model.paywall = PaywallContext() }
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(identifier)
        }
        .frame(minHeight: 44)
    }
}

/// The same picture-per-step guide as an app's icon setup, for the two home shortcuts.
private struct HomeSetupSteps: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            step(String(localized: "① ‘추가’를 누르고, 열리는 창에서 ‘단축어 추가’를 눌러 주세요."), image: "guideAdd")
            step(String(localized: "② 맨 위의 ‘위치’를 눌러 우리 집을 골라 주세요."), image: "homePlace")
            step(String(localized: "③ 화살표(›)를 눌러 ‘자동화’를 켜 주세요."), image: "homeSwitch")
            Text(String(localized: "④ ‘집에 올 때’도 같은 방법으로 해 주세요."))
        }
        .font(.subheadline)
        .padding(.vertical, 4)
        .accessibilityIdentifier("home.steps")
    }

    private func step(_ text: String, image: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(text)
            // Decorative: the step text says the same, so VoiceOver skips the picture.
            Image(HomeView.localizedPicture(image))
                .resizable().scaledToFit()
                .frame(maxWidth: 320)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.separator))
                .accessibilityHidden(true)
        }
    }
}
