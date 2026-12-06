import Foundation
import ReelDimCore

enum AppRulesLoadError: Error {
    case unavailable
    case unreadable
}

/// Cross-process coordinated storage for per-app dimming modes, keywords, pending candidates, and dim ownership.
/// Never overwrites corrupt/unreadable data and never silently fail-opens when unreadable.
enum AppRulesFile {
    #if DEBUG
    nonisolated(unsafe) static var testURL: URL?
    #endif

    static var url: URL? {
        #if DEBUG
        if let testURL { return testURL }
        if let namespace = ProcessInfo.processInfo.environment["REELDIM_UI_TEST_STORE"], UUID(uuidString: namespace) != nil {
            return FileManager.default.temporaryDirectory.appendingPathComponent("ui-test-\(namespace)-app-rules.json")
        }
        #endif
        return SharedStore.containerURL?.appendingPathComponent("app-rules.json")
    }

    private static func readState(at url: URL) -> Result<AppRulesState, AppRulesLoadError> {
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(AppRulesState.self, from: data)
            return .success(decoded)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            return .success(AppRulesState())
        } catch {
            return .failure(.unreadable)
        }
    }

    static func loadStrict() -> Result<AppRulesState, AppRulesLoadError> {
        guard let url else { return .failure(.unavailable) }
        var coordError: NSError?
        var result: Result<AppRulesState, AppRulesLoadError> = .failure(.unreadable)
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
            result = readState(at: coordinatedURL)
        }
        if coordError != nil, case .failure = result {
            return .failure(.unreadable)
        }
        return result
    }

    static func load() -> AppRulesState {
        (try? loadStrict().get()) ?? AppRulesState()
    }

    @discardableResult
    static func updateStrict<T>(_ change: (inout AppRulesState) -> T) -> Result<T, AppRulesLoadError> {
        guard let url else { return .failure(.unavailable) }
        var coordError: NSError?
        var result: Result<T, AppRulesLoadError> = .failure(.unreadable)
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forMerging, error: &coordError) { coordinatedURL in
            let loaded = readState(at: coordinatedURL)
            guard case .success(var state) = loaded else {
                if case .failure(let err) = loaded { result = .failure(err) }
                return
            }
            let before = state
            let value = change(&state)
            if state != before {
                guard let data = try? JSONEncoder().encode(state),
                      (try? data.write(to: coordinatedURL, options: .atomic)) != nil else {
                    result = .failure(.unreadable)
                    return
                }
            }
            result = .success(value)
        }
        if coordError != nil, case .failure = result {
            return .failure(.unreadable)
        }
        return result
    }

    @discardableResult
    static func update<T>(_ change: (inout AppRulesState) -> T) -> T? {
        try? updateStrict(change).get()
    }

    static func clear() {
        guard let url else { return }
        var coordError: NSError?
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forDeleting, error: &coordError) { coordinatedURL in
            try? FileManager.default.removeItem(at: coordinatedURL)
        }
        let legacy = url.deletingLastPathComponent().appendingPathComponent("keywords.json")
        try? FileManager.default.removeItem(at: legacy)
    }

    /// One-time migration from legacy global `awayOnly` to per-app `.away` mode.
    static func migrateLegacyAwayOnly(settings: Settings, nowMs: Int) {
        var proCopy = ProFile.load()
        guard proCopy.awayOnly else { return }
        var changed = false
        let outcome = updateStrict { rules in
            changed = rules.migrateAwayOnly(pro: &proCopy, settings: settings, nowMs: nowMs)
        }
        if case .success = outcome, changed {
            _ = ProFile.updateStrict { $0.awayOnly = false }
        }
    }
}
