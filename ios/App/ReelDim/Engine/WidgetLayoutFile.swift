import Foundation
import ReelDimCore

/// What the user put in each widget tile, in one small file beside the shared ledger so the app and the widget
/// read the same layout. It is not part of the ledger: nothing about dimming depends on it.
enum WidgetLayoutFile {
    #if DEBUG
    /// Unit tests point the file somewhere of their own.
    nonisolated(unsafe) static var testURL: URL?
    #endif

    static var url: URL? {
        #if DEBUG
        if let testURL { return testURL }
        // UI automation gets its own file, like its own ledger.
        if let namespace = ProcessInfo.processInfo.environment["REELDIM_UI_TEST_STORE"], UUID(uuidString: namespace) != nil {
            return FileManager.default.temporaryDirectory.appendingPathComponent("ui-test-\(namespace)-widget.json")
        }
        #endif
        return SharedStore.containerURL?.appendingPathComponent("widget.json")
    }

    /// A missing or damaged file is the default layout.
    static func load() -> WidgetLayout {
        guard let url, let data = try? Data(contentsOf: url),
              let layout = try? JSONDecoder().decode(WidgetLayout.self, from: data) else { return WidgetLayout() }
        return layout
    }

    @discardableResult
    static func save(_ layout: WidgetLayout) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(layout) else { return false }
        return (try? data.write(to: url, options: .atomic)) != nil
    }
}
