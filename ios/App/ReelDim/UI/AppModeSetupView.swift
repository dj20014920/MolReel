import ReelDimCore
import SwiftUI

/// Per-app dimming rule picker shared by the add flow and row-menu reconfiguration.
struct AppModeSetupView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    let app: CatalogApp
    let targetId: String
    let shortcutName: String?
    let isEditing: Bool
    let onBack: (() -> Void)?
    let onNext: ((AppMode, [String]) -> Void)?

    @State private var selectedMode: AppMode
    @State private var draftKeywords: [String]
    @State private var keywordInput = ""
    @State private var paywallContext: PaywallContext?
    @State private var pendingProMode: AppMode?

    init(
        app: CatalogApp,
        targetId: String? = nil,
        shortcutName: String? = nil,
        initialMode: AppMode = .open,
        initialKeywords: [String] = [],
        isEditing: Bool = false,
        onBack: (() -> Void)? = nil,
        onNext: ((AppMode, [String]) -> Void)? = nil
    ) {
        self.app = app
        self.targetId = targetId ?? TargetCatalog.targetId(for: app)
        self.shortcutName = shortcutName
        self.isEditing = isEditing
        self.onBack = onBack
        self.onNext = onNext
        _selectedMode = State(initialValue: initialMode)
        _draftKeywords = State(initialValue: initialKeywords)
    }

    private var effectiveKeywords: [String] {
        let pending = keywordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if pending.isEmpty { return draftKeywords }
        return AppRulesState.cleanKeywords(draftKeywords + [pending])
    }

    private var canConfirm: Bool {
        if selectedMode.requiresPro && !model.hasPro { return true }
        return selectedMode != .keyword || !effectiveKeywords.isEmpty
    }

    private var keywordOptionTitle: String {
        let words = effectiveKeywords
        if words.isEmpty {
            return String(localized: "“특정 친구”에게 온 알림을 눌러서 들어갈 때")
        }
        if words.count == 1, let first = words.first {
            return String(localized: "“\(first)”에게 온 알림을 눌러서 들어갈 때")
        }
        if let first = words.first {
            return String(localized: "“\(first)” 외 \(words.count - 1)명에게 온 알림을 눌러서 들어갈 때")
        }
        return String(localized: "“특정 친구”에게 온 알림을 눌러서 들어갈 때")
    }

    private var editorURL: URL? {
        guard let shortcutName else { return nil }
        var components = URLComponents(string: "shortcuts://open-shortcut")
        components?.queryItems = [URLQueryItem(name: "name", value: shortcutName.decomposedStringWithCanonicalMapping)]
        return components?.url
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        AppIconView(url: app.iconURL, name: app.displayName(), size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(app.displayName()).font(.body.weight(.medium))
                            Text(String(localized: "이 앱을 언제 어둡게 할지 골라 주세요."))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }

                Section {
                    modeRow(
                        mode: .open,
                        title: String(localized: "이 앱을 열 때"),
                        subtitle: String(localized: "이 앱을 열면 항상 어두워져요."),
                        locked: false
                    )
                    modeRow(
                        mode: .keyword,
                        title: keywordOptionTitle,
                        subtitle: String(localized: "적어 둔 이름이나 아이디가 든 알림을 받았을 때만 어두워져요."),
                        locked: !model.hasPro
                    )
                    modeRow(
                        mode: .away,
                        title: String(localized: "외출·복귀할 때"),
                        subtitle: String(localized: "집을 나가면 이 앱 어둡게가 자동으로 켜지고, 집에 오면 꺼져요."),
                        locked: !model.hasPro
                    )
                } header: {
                    Text(String(localized: "이 앱, 언제 어둡게 할까요?"))
                }

                if selectedMode == .keyword, model.hasPro {
                    Section {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(String(localized: "알림에 뜨는 그 사람의 이름이나 아이디를 그대로 적어 주세요."))
                                .font(.subheadline)
                            Text(String(localized: "예) ‘제이님이 메시지를 보냈어요’ → 제이 또는 cdj_studio999"))
                                .font(.caption)
                                .foregroundStyle(Color.readableSecondary)
                        }
                        .padding(.vertical, 2)

                        HStack(spacing: 8) {
                            TextField(String(localized: "알림에 뜨는 이름이나 아이디"), text: $keywordInput)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .submitLabel(.done)
                                .onSubmit(addDraftKeyword)
                                .accessibilityIdentifier("mode.keyword.input")
                            Button(String(localized: "추가"), action: addDraftKeyword)
                                .buttonStyle(.borderedProminent)
                                .controlSize(.small)
                                .disabled(
                                    keywordInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                        || draftKeywords.count >= AppRulesState.maxKeywordsPerApp
                                )
                                .accessibilityIdentifier("mode.keyword.add")
                        }

                        ForEach(draftKeywords, id: \.self) { word in
                            HStack {
                                Text(word)
                                Spacer()
                                Button {
                                    draftKeywords.removeAll { $0.lowercased() == word.lowercased() }
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(String(localized: "키워드 삭제"))
                            }
                        }
                        .onDelete { offsets in
                            let targets = Set(offsets.map { draftKeywords[$0].lowercased() })
                            draftKeywords.removeAll { targets.contains($0.lowercased()) }
                        }
                    } header: {
                        Text(String(localized: "알림에서 찾을 이름·아이디"))
                    } footer: {
                        Text(String(localized: "아이폰은 알림을 눌렀는지 직접 알 수 없어서, 알림이 온 뒤 다음에 이 앱을 열 때 한 번 어두워져요. 외출 모드가 ‘집’일 때는 어두워지지 않아요. 미리보기 숨김·집중 모드 요약에서는 감지가 안 될 수 있어요."))
                    }

                    if isEditing,
                       let target = model.state.target(targetId),
                       model.launcherConnected(target),
                       !model.notifyConnected(target) {
                        if model.hasLegacyOnlyLauncher(target) {
                            Section {
                                Text(String(localized: "이전 버전에서 추가한 단축어에는 알림 자동화가 없어요. 목록의 ··· 메뉴에서 ‘다시 추가’를 눌러 주세요."))
                                    .font(.footnote)
                                    .foregroundStyle(Color.readableSecondary)
                            }
                        } else if let editorURL {
                            Section {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text(String(localized: "이미 단축어가 있다면 ‘단축어 열기’에서 아래쪽 알림 자동화도 켜 주세요."))
                                        .font(.footnote)
                                        .foregroundStyle(Color.readableSecondary)
                                    Button {
                                        openURL(editorURL)
                                    } label: {
                                        Label(String(localized: "단축어 열기"), systemImage: "arrow.up.forward.app")
                                    }
                                }
                            }
                        }
                    }
                }

                if selectedMode.requiresPro && !model.hasPro {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(
                                selectedMode == .keyword
                                    ? String(localized: "키워드 알림 어둡게는 MolReel Pro 기능이에요.")
                                    : String(localized: "외출·복귀 기준 어둡게는 MolReel Pro 기능이에요.")
                            )
                            .font(.subheadline)
                            if selectedMode == .keyword, !draftKeywords.isEmpty {
                                Text(draftKeywords.joined(separator: ", "))
                                    .font(.caption)
                                    .foregroundStyle(Color.readableSecondary)
                            }
                            Button("MolReel Pro") {
                                pendingProMode = selectedMode
                                paywallContext = PaywallContext()
                            }
                            .buttonStyle(.borderedProminent)
                            .controlSize(.small)
                        }
                        .padding(.vertical, 4)
                    }
                }

                if selectedMode == .away, model.hasPro {
                    Section {
                        if model.pro.place == .unknown {
                            Picker(String(localized: "지금 집에 계세요?"), selection: Binding(
                                get: { model.pro.place },
                                set: { place in model.updatePro { $0.place = place } }
                            )) {
                                Text(String(localized: "아직 몰라요")).tag(Place.unknown)
                                Text(String(localized: "집")).tag(Place.home)
                                Text(String(localized: "밖")).tag(Place.away)
                            }
                            .accessibilityIdentifier("mode.away.place")
                        }
                        NavigationLink {
                            HomeModeView()
                        } label: {
                            Label(String(localized: "외출·집에 올 때 단축어 설정"), systemImage: "figure.walk")
                        }
                    } footer: {
                        Text(String(localized: "집인지 밖인지는 외출·집에 올 때 단축어가 알려 줘요. 아직 모를 때는 어두워져요."))
                    }
                }
            }
            .listSectionSpacing(.compact)
            .safeAreaInset(edge: .bottom) {
                MetalActionButton(
                    title: isEditing ? String(localized: "저장") : String(localized: "다음"),
                    identifier: isEditing ? "mode.save" : "mode.next"
                ) {
                    confirm()
                }
                .disabled(!canConfirm)
                .opacity(canConfirm ? 1 : 0.45)
                .padding(.horizontal, 20)
                .padding(.vertical, 8)
                .background(.bar)
            }
            .navigationTitle(isEditing ? String(localized: "어둡게 하는 방법") : String(localized: "동작 고르기"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if let onBack {
                        Button(String(localized: "뒤로")) { onBack() }
                    } else {
                        Button(String(localized: "취소")) { dismiss() }
                    }
                }
            }
            .sheet(item: $paywallContext, onDismiss: {
                if !model.hasPro { pendingProMode = nil }
            }) { context in
                PaywallView(context: context)
                    .tint(.lamp)
            }
            .onChange(of: model.hasPro) { _, hasPro in
                if hasPro, let pending = pendingProMode {
                    selectedMode = pending
                    pendingProMode = nil
                }
            }
        }
    }

    private func modeRow(mode: AppMode, title: String, subtitle: String, locked: Bool) -> some View {
        let selected = selectedMode == mode
        return Button {
            if locked {
                pendingProMode = mode
                paywallContext = PaywallContext()
            } else {
                selectedMode = mode
            }
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.accentColor : Color.secondary)
                    .font(.title3)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                        if locked {
                            Image(systemName: "lock.fill")
                                .font(.caption)
                                .foregroundStyle(Color.readableSecondary)
                        }
                    }
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.readableSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mode.option.\(mode.rawValue)")
    }

    private func addDraftKeyword() {
        let trimmed = keywordInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, draftKeywords.count < AppRulesState.maxKeywordsPerApp else { return }
        draftKeywords = AppRulesState.cleanKeywords(draftKeywords + [trimmed])
        keywordInput = ""
    }

    private func confirm() {
        if selectedMode.requiresPro && !model.hasPro {
            pendingProMode = selectedMode
            paywallContext = PaywallContext()
            return
        }
        let finalKeywords = effectiveKeywords
        guard selectedMode != .keyword || !finalKeywords.isEmpty else { return }
        if isEditing {
            model.setAppRule(targetId: targetId, mode: selectedMode, keywords: finalKeywords)
            dismiss()
        } else {
            onNext?(selectedMode, finalKeywords)
        }
    }
}
