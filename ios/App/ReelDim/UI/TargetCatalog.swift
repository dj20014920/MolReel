import Foundation
import ReelDimCore

/// One row from the bundled App Store catalog. iOS cannot enumerate installed apps, so the app offers a
/// curated catalog plus manual entry through Shortcuts; the trigger app is chosen by the user there.
struct CatalogApp: Decodable, Identifiable, Hashable {
    let bundleId: String
    let name: String
    let category: String
    let verified: Bool

    var id: String { bundleId }

    var categoryTitle: String {
        switch category {
        case "dating": String(localized: "소개팅")
        case "messaging": String(localized: "메신저")
        default: String(localized: "SNS")
        }
    }
}

enum TargetCatalog {
    static let shared: [CatalogApp] = load()

    private struct Root: Decodable { let apps: [CatalogApp] }

    private static func load() -> [CatalogApp] {
        let url = Bundle.main.url(forResource: "apps", withExtension: "json", subdirectory: "catalog")
            ?? Bundle.main.url(forResource: "apps", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode(Root.self, from: data))?.apps ?? []
    }

    /// Instagram keeps the shared preset id so the legacy reel-wording flow stays in one place.
    static func targetId(for app: CatalogApp) -> String {
        app.bundleId == "com.burbn.instagram" ? instagramTargetId : app.bundleId
    }
}
