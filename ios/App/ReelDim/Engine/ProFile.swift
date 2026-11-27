import Foundation
import ReelDimCore

/// The paid state and Pro settings, in one small file next to the shared ledger so the app, the widget and the
/// shortcut actions all read the same answer. Purchases are re-read from the App Store whenever the app opens,
/// so a copied or restored file cannot grant anything.
enum ProFile {
    #if DEBUG
    /// Unit tests point the file somewhere of their own.
    nonisolated(unsafe) static var testURL: URL?
    #endif

    static var url: URL? {
        #if DEBUG
        if let testURL { return testURL }
        // UI automation gets its own file, like its own ledger: it must never touch the real paid state.
        if let namespace = ProcessInfo.processInfo.environment["REELDIM_UI_TEST_STORE"], UUID(uuidString: namespace) != nil {
            return FileManager.default.temporaryDirectory.appendingPathComponent("ui-test-\(namespace)-pro.json")
        }
        #endif
        return SharedStore.containerURL?.appendingPathComponent("pro.json")
    }

    static var now: Int { Int(Date().timeIntervalSince1970 * 1000) }

    static func load() -> ProState {
        guard let url, let data = try? Data(contentsOf: url),
              let state = try? JSONDecoder().decode(ProState.self, from: data) else { return ProState() }
        return state
    }

    @discardableResult
    static func save(_ state: ProState) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(state) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }

    /// Read, change, write. Returns what the change returned.
    @discardableResult
    static func update<T>(_ change: (inout ProState) -> T) -> T {
        var state = load()
        let before = state
        let result = change(&state)
        if state != before { save(state) }
        return result
    }
}
