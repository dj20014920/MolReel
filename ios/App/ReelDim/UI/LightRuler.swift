import SwiftUI

/// Plain-language brightness summary; this view never changes screen brightness.
struct LightRuler: View {
    var targetPercent: Int
    var currentPercent: Int?
    var returnPercent: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent(String(localized: "낮출 밝기")) {
                Text("\(targetPercent)%").foregroundStyle(Color.primary)
            }
            if let currentPercent {
                LabeledContent(String(localized: "지금 화면 밝기")) {
                    Text("\(currentPercent)%").foregroundStyle(Color.readableSecondary)
                }
                .foregroundStyle(Color.readableSecondary)
            }
            if let returnPercent {
                LabeledContent(String(localized: "돌아갈 밝기")) {
                    Text("\(returnPercent)%").foregroundStyle(Color.primary)
                }
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home.brightness")
    }
}

extension Color {
    static let readableSecondary = Color.primary.opacity(0.72)

    /// Preserve the app's single warm interaction tint in both system appearances.
    static let lamp = Color(UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0xE3 / 255, green: 0xA5 / 255, blue: 0x48 / 255, alpha: 1)
            : UIColor(red: 0x9A / 255, green: 0x5B / 255, blue: 0x0B / 255, alpha: 1)
    })
}
