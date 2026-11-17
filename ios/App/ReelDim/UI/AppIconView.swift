import SwiftUI
import UIKit
import WidgetKit

/// Square app artwork with a local monogram fallback. The image is decorative: the row keeps the app name as its label.
struct AppIconView: View {
    let url: URL?
    let name: String
    var size: CGFloat = 40

    var body: some View {
        Group {
            if let url {
                AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 0.15))) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    default:
                        monogram
                    }
                }
            } else {
                monogram
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.23, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: size * 0.23, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08))
        }
        .accessibilityHidden(true)
    }

    private var monogram: some View {
        ZStack {
            Color.secondary.opacity(0.16)
            Text(name.trimmingCharacters(in: .whitespacesAndNewlines).first.map(String.init)?.uppercased() ?? "?")
                .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                .foregroundStyle(Color.readableSecondary)
        }
    }
}

/// Saves the selected apps' artwork where the widget can read it, once per app.
@MainActor
enum WidgetIcons {
    static func sync(_ targetIds: [String]) async {
        var saved = false
        for id in targetIds {
            guard let file = SharedStore.widgetIconURL(id), !FileManager.default.fileExists(atPath: file.path),
                  let url = TargetCatalog.iconURL(forTargetId: id),
                  let (data, _) = try? await URLSession.shared.data(from: url), UIImage(data: data) != nil
            else { continue }
            try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
            if (try? data.write(to: file, options: .atomic)) != nil { saved = true }
        }
        if saved { WidgetCenter.shared.reloadAllTimelines() }
    }
}
