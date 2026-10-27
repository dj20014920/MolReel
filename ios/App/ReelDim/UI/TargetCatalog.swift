import Foundation
import ReelDimCore

/// One row from the bundled App Store catalog. iOS cannot enumerate installed apps, so the app offers a
/// curated catalog plus manual entry through Shortcuts; the trigger app is chosen by the user there.
struct CatalogApp: Decodable, Identifiable, Hashable {
    let bundleId: String
    let name: String
    let category: String
    let verified: Bool
    let nameKo: String?
    let searchAliases: [String]?
    let displayPriority: Int?

    init(bundleId: String, name: String, category: String, verified: Bool,
         nameKo: String? = nil, searchAliases: [String]? = nil, displayPriority: Int? = nil) {
        self.bundleId = bundleId
        self.name = name
        self.category = category
        self.verified = verified
        self.nameKo = nameKo
        self.searchAliases = searchAliases
        self.displayPriority = displayPriority
    }

    var id: String { bundleId }

    func displayName(language: String = Locale.current.language.languageCode?.identifier ?? "en") -> String {
        language == "ko" ? (nameKo ?? name) : name
    }

    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return query.isEmpty || ([name, nameKo ?? "", bundleId] + (searchAliases ?? []))
            .contains { $0.localizedStandardContains(query) }
    }

    var categoryTitle: String {
        switch category {
        case "dating": String(localized: "소개팅")
        case "messaging": String(localized: "메신저")
        default: String(localized: "SNS")
        }
    }
}

enum TargetCatalog {
    static let categories = ["social", "messaging", "dating"]
    static let shared: [CatalogApp] = load()

    static func precedes(_ first: CatalogApp, _ second: CatalogApp) -> Bool {
        let firstPriority = first.displayPriority ?? Int.max
        let secondPriority = second.displayPriority ?? Int.max
        if firstPriority != secondPriority { return firstPriority < secondPriority }
        return first.displayName().localizedStandardCompare(second.displayName()) == .orderedAscending
    }

    static func displayName(id: String, fallback: String) -> String {
        shared.first { targetId(for: $0) == id }?.displayName() ?? fallback
    }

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
