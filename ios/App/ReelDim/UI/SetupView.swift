import SwiftUI

struct SetupView: View {
    @State private var adding = false

    var body: some View {
        List { TargetsSections(adding: $adding) }
            .listSectionSpacing(.compact)
            .navigationTitle(String(localized: "단축어 추가"))
            .navigationBarTitleDisplayMode(.inline)
            .targetPicker(isPresented: $adding)
    }
}

struct ShortcutGuideSection: View {
    var body: some View {
        Section {
            DisclosureGroup(String(localized: "단축어마다 이렇게 켜요")) {
                GuideStep(1, String(localized: "‘추가’ → ‘단축어’ → ‘단축어 추가’ 순서로 눌러요"))
                GuideStep(2, String(localized: "점선 카드의 +에서 어둡게 할 앱을 골라요."))
                GuideStep(3, String(localized: "맨 위 점선 카드의 ›를 눌러요"))
                GuideStep(4, String(localized: "‘자동화’ 스위치를 켜요. 초록색이면 켜진 거예요"))
                Text(String(localized: "‘알림이 사라진 뒤’에서는 앱을 바꾸지 마세요."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct GuideStep: View {
    let number: Int
    let caption: String

    init(_ number: Int, _ caption: String) {
        self.number = number
        self.caption = caption
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("\(number)")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(caption).font(.footnote)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
