import Foundation
import ReelDimEngine

/// One SQLite ledger for the app and the widget extension. The app migrates the existing
/// app-container ledger once and writes a marker only after the shared store opened successfully,
/// so the widget never reads a half-copied database.
enum SharedStore {
    static let appGroup = "group.app.reeldim.ios"
    static let fileName = "reeldim.sqlite"
    private static let markerName = "reeldim.ready"

    static var containerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
    }

    static var groupStoreURL: URL? {
        containerURL?.appendingPathComponent(fileName)
    }

    static var markerURL: URL? {
        containerURL?.appendingPathComponent(markerName)
    }

    /// The widget cannot download images, so the app leaves each selected app's artwork here.
    static func widgetIconURL(_ targetId: String) -> URL? {
        containerURL?.appendingPathComponent("widget-icons", isDirectory: true)
            .appendingPathComponent(targetId.replacingOccurrences(of: "/", with: "-"))
    }

    static var legacyStoreURL: URL? {
        (try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask,
                                      appropriateFor: nil, create: true))?
            .appendingPathComponent(fileName)
    }

    /// Widget-side read gate. No marker means the app has not completed migration yet.
    static var existingStoreURL: URL? {
        guard let store = groupStoreURL, let marker = markerURL,
              FileManager.default.fileExists(atPath: store.path),
              FileManager.default.fileExists(atPath: marker.path) else { return nil }
        return store
    }

    /// App-side migration. A failed copy keeps the old store and leaves the widget unavailable
    /// instead of silently starting with an empty ledger.
    static func prepareForApp() -> (url: URL, shared: Bool)? {
        guard let container = containerURL, let destination = groupStoreURL else {
            return legacyStoreURL.map { ($0, false) }
        }
        try? FileManager.default.createDirectory(at: container, withIntermediateDirectories: true)

        if let marker = markerURL, FileManager.default.fileExists(atPath: destination.path),
           FileManager.default.fileExists(atPath: marker.path) {
            return (destination, true)
        }
        if FileManager.default.fileExists(atPath: destination.path) {
            if storeLoads(destination) { return (destination, true) }
            removeStore(at: destination)
        }
        if let legacy = legacyStoreURL, FileManager.default.fileExists(atPath: legacy.path) {
            copyStore(from: legacy, to: destination)
            if storeLoads(destination) { return (destination, true) }
            removeStore(at: destination)
            return (legacy, false)
        }
        return (destination, true)
    }

    /// Called only after the shared store was opened by the app successfully. The caller keeps
    /// the legacy copy until this marker is actually on disk.
    @discardableResult
    static func markReady(_ url: URL) -> Bool {
        guard url.standardizedFileURL == groupStoreURL?.standardizedFileURL,
              let marker = markerURL else { return false }
        try? Data().write(to: marker, options: .atomic)
        excludeFromBackup(marker)
        for suffix in ["", "-wal", "-shm"] {
            excludeFromBackup(URL(fileURLWithPath: url.path + suffix))
        }
        return FileManager.default.fileExists(atPath: marker.path)
    }

    /// The old copy is no longer authoritative once the shared store is marked ready.
    static func removeLegacy() {
        guard let legacy = legacyStoreURL else { return }
        removeStore(at: legacy)
    }

    private static func copyStore(from source: URL, to destination: URL) {
        removeStore(at: destination)
        // The shared-memory file is rebuilt by SQLite; the WAL must travel with the main file.
        for suffix in ["", "-wal"] {
            let from = URL(fileURLWithPath: source.path + suffix)
            guard FileManager.default.fileExists(atPath: from.path) else { continue }
            try? FileManager.default.copyItem(at: from, to: URL(fileURLWithPath: destination.path + suffix))
        }
    }

    private static func storeLoads(_ url: URL) -> Bool {
        guard FileManager.default.fileExists(atPath: url.path) else { return false }
        do {
            let store = try Store(url: url)
            return try store.loadState() != nil
        } catch {
            return false
        }
    }

    private static func removeStore(at url: URL) {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    private static func excludeFromBackup(_ url: URL) {
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try? target.setResourceValues(values)
    }
}
