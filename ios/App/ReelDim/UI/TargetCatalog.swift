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

    /// App Store artwork is kept outside the catalog so a catalog rebuild cannot silently drop it.
    var iconURL: URL? { TargetCatalog.iconURL(for: self) }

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
    private static let icons: [String: URL] = loadIcons()

    static func iconURL(for app: CatalogApp) -> URL? { icons[app.bundleId] }
    static func iconURL(forTargetId id: String) -> URL? {
        app(forTargetId: id).flatMap(iconURL(for:))
    }

    static func app(forTargetId id: String) -> CatalogApp? {
        shared.first { targetId(for: $0) == id }
    }

    /// Catalog names are store titles ("ZEPETO: 아바타, 채팅"); the home screen and Shortcuts show the part
    /// before the tagline.
    static func shortName(_ title: String) -> String {
        let cut = title.range(of: #":| - | – |, "#, options: .regularExpression)?.lowerBound ?? title.endIndex
        let short = title[..<cut].trimmingCharacters(in: .whitespaces)
        return short.isEmpty ? title : short
    }

    /// Notification.App is rendered by Shortcuts as an app name (or bundle ID). Ambiguous names fail closed.
    static func targetId(named value: String) -> String? {
        let name = value.trimmingCharacters(in: .whitespacesAndNewlines).precomposedStringWithCanonicalMapping
        guard !name.isEmpty else { return nil }
        if let app = shared.first(where: { $0.bundleId == name }) { return targetId(for: app) }
        let matches = shared.filter { app in
            [app.displayName(), app.name, app.nameKo].compactMap { $0 }.contains {
                let title = $0.precomposedStringWithCanonicalMapping
                return title == name || shortName(title).caseInsensitiveCompare(name) == .orderedSame
            }
        }
        let ids = Set(matches.map { targetId(for: $0) })
        return ids.count == 1 ? ids.first : nil
    }

    static func precedes(_ first: CatalogApp, _ second: CatalogApp) -> Bool {
        let firstPriority = first.displayPriority ?? Int.max
        let secondPriority = second.displayPriority ?? Int.max
        if firstPriority != secondPriority { return firstPriority < secondPriority }
        return first.displayName().localizedStandardCompare(second.displayName()) == .orderedAscending
    }

    static func displayName(id: String, fallback: String) -> String {
        app(forTargetId: id)?.displayName() ?? fallback
    }

    private struct Root: Decodable { let apps: [CatalogApp] }
    private struct IconRoot: Decodable { let icons: [String: String] }

    private static func load() -> [CatalogApp] {
        let url = Bundle.main.url(forResource: "apps", withExtension: "json", subdirectory: "catalog")
            ?? Bundle.main.url(forResource: "apps", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode(Root.self, from: data))?.apps ?? []
    }

    private static func loadIcons() -> [String: URL] {
        let url = Bundle.main.url(forResource: "app_icons", withExtension: "json", subdirectory: "catalog")
            ?? Bundle.main.url(forResource: "app_icons", withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url),
              let root = try? JSONDecoder().decode(IconRoot.self, from: data) else { return [:] }
        return root.icons.compactMapValues(URL.init(string:))
    }

    /// Instagram keeps the shared preset id so the legacy reel-wording flow stays in one place.
    static func targetId(for app: CatalogApp) -> String { targetId(forBundleId: app.bundleId) }

    static func targetId(forBundleId bundleId: String) -> String {
        bundleId == "com.burbn.instagram" ? instagramTargetId : bundleId
    }
}
