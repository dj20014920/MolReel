import ReelDimCore
import ReelDimEngine
import SwiftUI
import UIKit

/// Settings → 연결 상태: the same per-app shortcut list as Home, plus the guide even when everything is connected.
/// A checkmark only means the app has seen that shortcut run, never that iOS keeps it enabled.
struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var adding = false

    var body: some View {
        List {
            if model.state.settings.targets.isEmpty {
                Section {
                    AppPickerCard { adding = true }
                        .listRowInsets(EdgeInsets(top: 6, leading: 0, bottom: 6, trailing: 0))
                        .listRowBackground(Color.clear)
                }
            } else {
                TargetsSections(adding: $adding)
            }
            if !model.globalSlots().allSatisfy(\.done)
                || model.state.settings.targets.contains(where: { target in model.slots(for: target).contains { !$0.done } }) {
                ShortcutGuideSection()
            }
        }
        .listSectionSpacing(.compact)
        .contentMargins(.top, 0, for: .scrollContent)
        .navigationTitle(String(localized: "연결"))
        .navigationBarTitleDisplayMode(.inline)
        .targetPicker(isPresented: $adding)
    }
}

/// How to switch one imported shortcut on. iOS only lets people turn a personal automation on themselves.
/// Open by default until any shortcut has reached the app; after that it folds to one line.
struct ShortcutGuideSection: View {
    @Environment(AppModel.self) private var model
    @State private var expanded: Bool?

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: Binding(
                get: { expanded ?? model.runs.keys.allSatisfy { $0 == Setup.brightnessTest.rawValue } },
                set: { expanded = $0 })
            ) {
                GuideStep(1, String(localized: "‘추가’ → ‘단축어’ → ‘단축어 추가’ 순서로 눌러요"), image: nil)
                GuideStep(2, String(localized: "‘편집’ 버튼이 보이면 눌러요"), image: "guide1")
                GuideStep(3, String(localized: "맨 위 점선 카드의 ›를 눌러요"), image: "guide2")
                GuideStep(4, String(localized: "‘자동화’ 스위치를 켜요. 초록색이면 켜진 거예요"), image: "guide3")
                GuideStep(5, String(localized: "▶를 눌러 한 번 실행하고, 권한은 ‘항상 허용’"), image: "guide4")
                GuideStep(6, String(localized: "가져온 자동화의 앱이 비어 있으면 그 앱을 다시 골라요"), image: nil)
            } label: {
                RainbowShimmerText(String(localized: "단축어마다 이렇게 켜요"))
            }
        }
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
            .font(.subheadline.weight(.bold))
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
        HStack(spacing: 10) {
            Text("\(number)")
                .font(.caption.weight(.bold))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(Circle().fill(Color.lamp))
                .accessibilityHidden(true)
            Text(caption)
                .font(.footnote)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let image {
                Image(GuideImage.name(image))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 84)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.secondary.opacity(0.3)))
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 2)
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
