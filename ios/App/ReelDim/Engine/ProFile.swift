import Foundation
import ReelDimCore

enum ProLoadError: Error {
    case unavailable
    case unreadable
}

/// The paid state and Pro settings, coordinated across the app, widget, and shortcut actions.
/// Purchases are re-read from the App Store whenever the app opens or activates, so a copied or
/// restored file cannot grant anything.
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

    private static func readState(at url: URL) -> Result<ProState, ProLoadError> {
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode(ProState.self, from: data)
            return .success(decoded)
        } catch let error as NSError where error.domain == NSCocoaErrorDomain && error.code == NSFileReadNoSuchFileError {
            return .success(ProState())
        } catch {
            return .failure(.unreadable)
        }
    }

    static func loadStrict() -> Result<ProState, ProLoadError> {
        guard let url else { return .failure(.unavailable) }
        var coordError: NSError?
        var result: Result<ProState, ProLoadError> = .failure(.unreadable)
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &coordError) { coordinatedURL in
            result = readState(at: coordinatedURL)
        }
        if coordError != nil, case .failure = result {
            return .failure(.unreadable)
        }
        return result
    }

    static func load() -> ProState {
        (try? loadStrict().get()) ?? ProState()
    }

    @discardableResult
    static func save(_ state: ProState) -> Bool {
        guard let url, let data = try? JSONEncoder().encode(state) else { return false }
        var coordError: NSError?
        var wrote = false
        NSFileCoordinator().coordinate(writingItemAt: url, options: .forReplacing, error: &coordError) { coordinatedURL in
            wrote = (try? data.write(to: coordinatedURL, options: .atomic)) != nil
        }
        return coordError == nil && wrote
    }

    /// Coordinated read-modify-write. Never overwrites corrupt/unreadable state on transient read failure.
    @discardableResult
    static func updateStrict<T>(_ change: (inout ProState) -> T) -> Result<T, ProLoadError> {
        guard let url else { return .failure(.unavailable) }
        var coordError: NSError?
        var result: Result<T, ProLoadError> = .failure(.unreadable)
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

    /// Read, change, write. Returns what the change returned.
    @discardableResult
    static func update<T>(_ change: (inout ProState) -> T) -> T {
        if case .success(let value) = updateStrict(change) {
            return value
        }
        // Fail closed in memory without clobbering an unreadable file on disk.
        var fallback = ProState()
        return change(&fallback)
    }
}
