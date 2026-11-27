import Darwin
import Foundation
import ReelDimCore
import ReelDimEngine
import Security

enum EngineInitializationError: LocalizedError {
    case keychainUnlockRequired
    case keychainUnavailable
    case savedStateUnavailable

    var errorDescription: String? {
        switch self {
        case .keychainUnlockRequired, .keychainUnavailable:
            return String(localized: "기기 정보를 읽을 수 없어요. iPhone 잠금을 풀고 다시 시도해 주세요.")
        case .savedStateUnavailable:
            return String(localized: "기록을 열지 못해 밝기를 바꾸지 않았어요. 잠금을 풀고 다시 시도해 주세요.")
        }
    }
}

/// Caches only a successfully initialized engine. A failed Keychain or SQLite open can be retried.
final class LazyEngineProvider: @unchecked Sendable {
    private let lock = NSLock()
    private let factory: () throws -> Engine
    private var engine: Engine?

    init(factory: @escaping () throws -> Engine) {
        self.factory = factory
    }

    func get() throws -> Engine {
        lock.lock()
        defer { lock.unlock() }
        if let engine { return engine }
        let initialized = try factory()
        engine = initialized
        return initialized
    }
}

extension Engine {
    private static let sharedProvider = LazyEngineProvider { try Engine.createShared() }

    static func requireShared() throws -> Engine {
        try sharedProvider.get()
    }

    private static func createShared() throws -> Engine {
        #if DEBUG
        // UI automation must never reset or seed the user's real ledger or keychain identity.
        let environment = ProcessInfo.processInfo.environment
        if let namespace = environment["REELDIM_UI_TEST_STORE"], UUID(uuidString: namespace) != nil {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("ui-test-\(namespace).sqlite")
            let engine: Engine
            do {
                engine = try Engine(storeURL: url, installationId: "ui-test")
            } catch {
                throw EngineInitializationError.savedStateUnavailable
            }
            if environment["REELDIM_UI_TEST_READY"] == "1" {
                for step in Setup.allCases { engine.recordAutomationRun(step.rawValue) }
            }
            if environment["REELDIM_UI_TEST_RECOVERY"] == "1" {
                do {
                    _ = try engine.beginBrightnessTest(observed: 0.6)
                    try engine.store.setTestSnapshot(6000, installationId: "ui-test", epoch: "previous-test-boot", targetLevel: 1500)
                } catch {
                    throw EngineInitializationError.savedStateUnavailable
                }
            }
            if environment["REELDIM_UI_TEST_EMPTY"] == "1" {
                let result = engine.dispatch(.settingsChanged(SettingsPatch(targets: [])), actuator: .shortcut(observed: nil))
                guard result.didCommit else { throw EngineInitializationError.savedStateUnavailable }
            }
            // Pro screens need more than one app in the list: two switched-on apps, X first in id order.
            if environment["REELDIM_UI_TEST_TWO_APPS"] == "1" {
                let targets = [Target(id: "com.atebits.Tweetie2", label: "X", entry: true),
                               Target(id: "com.zhiliaoapp.musically", label: "TikTok", entry: true)]
                let result = engine.dispatch(.settingsChanged(SettingsPatch(targets: targets)), actuator: .shortcut(observed: nil))
                guard result.didCommit else { throw EngineInitializationError.savedStateUnavailable }
            }
            return engine
        }
        #endif

        #if REELDIM_WIDGET
        // A widget must never create an identity or seed a ledger. It only opens the exact store
        // the app prepared, and leaves environment reconciliation to the app.
        guard let storeURL = SharedStore.existingStoreURL else {
            throw EngineInitializationError.savedStateUnavailable
        }
        do {
            let installationId = try DeviceIdentity.existingSharedInstallationId()
            let engine = try Engine(storeURL: storeURL, installationId: installationId,
                                    environmentId: try AutomationEnvironment.current(),
                                    reconcileEnvironment: false)
            guard try engine.store.loadState() != nil else { throw EngineInitializationError.savedStateUnavailable }
            return engine
        } catch {
            let keychainError = error as NSError
            if keychainError.domain == NSOSStatusErrorDomain,
               (keychainError.code == Int(errSecInteractionNotAllowed) || keychainError.code == Int(errSecNotAvailable)) {
                throw EngineInitializationError.keychainUnlockRequired
            }
            throw EngineInitializationError.savedStateUnavailable
        }
        #else
        let installationId: String
        do {
            installationId = try DeviceIdentity.installationId()
        } catch {
            let keychainError = error as NSError
            if keychainError.domain == NSOSStatusErrorDomain,
               (keychainError.code == Int(errSecInteractionNotAllowed) || keychainError.code == Int(errSecNotAvailable)) {
                throw EngineInitializationError.keychainUnlockRequired
            }
            throw EngineInitializationError.keychainUnavailable
        }

        guard let prepared = SharedStore.prepareForApp() else {
            throw EngineInitializationError.savedStateUnavailable
        }
        do {
            let isNewStore = !FileManager.default.fileExists(atPath: prepared.url.path)
            let engine = try Engine(storeURL: prepared.url, installationId: installationId,
                                    environmentId: try AutomationEnvironment.current())
            if isNewStore {
                let result = engine.dispatch(.settingsChanged(SettingsPatch(targets: [])), actuator: .shortcut(observed: nil))
                guard result.didCommit else { throw EngineInitializationError.savedStateUnavailable }
            }
            if prepared.shared,
               (try? DeviceIdentity.existingSharedInstallationId()) == installationId,
               SharedStore.markReady(prepared.url) {
                // The widget can read both the marker-gated store and the same identity.
                SharedStore.removeLegacy()
            }
            return engine
        } catch {
            throw EngineInitializationError.savedStateUnavailable
        }
        #endif
    }
}

/// Current verification context only; iOS does not expose Instagram's installed version to this app.
enum AutomationEnvironment {
    static func current() throws -> String {
        guard let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String,
              let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String,
              !version.isEmpty, !build.isEmpty else { throw EngineInitializationError.savedStateUnavailable }
        var size = 0
        guard sysctlbyname("kern.osversion", nil, &size, nil, 0) == 0, (2...1024).contains(size) else {
            throw EngineInitializationError.savedStateUnavailable
        }
        var bytes = [CChar](repeating: 0, count: size)
        guard sysctlbyname("kern.osversion", &bytes, &size, nil, 0) == 0 else {
            throw EngineInitializationError.savedStateUnavailable
        }
        let os = ProcessInfo.processInfo.operatingSystemVersion
        let osBuild = String(decoding: bytes.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        // Build-only store updates keep the same automation contract. The marketing version still
        // invalidates setup proof so a narrowed or changed intent contract is re-verified once.
        return "ios=\(os.majorVersion).\(os.minorVersion).\(os.patchVersion)(\(osBuild))|app=\(version)|adapter=2|shortcuts=1"
    }
}

enum DeviceIdentity {
    private static let service = "app.reeldim.installation"

    /// App-side identity. The App Group item is shared with the widget; the legacy item is copied
    /// once so an existing ledger keeps the same installation id (FR-15).
    static func installationId(service: String = service) throws -> String {
        if let id = try read(service: service, accessGroup: SharedStore.appGroup) { return id }
        if let legacy = try read(service: service, accessGroup: nil) {
            // If another process already put a shared item in place, align with it rather than
            // keeping two identities that would make the widget read a different ledger.
            if let shared = try? add(legacy, service: service, accessGroup: SharedStore.appGroup) {
                return shared
            }
            return legacy
        }
        do {
            return try add(UUID().uuidString, service: service, accessGroup: SharedStore.appGroup)
        } catch {
            return try add(UUID().uuidString, service: service, accessGroup: nil)
        }
    }

    /// Widget-side identity. Never creates one: without the app's shared item the app has not
    /// completed its first launch yet.
    static func existingSharedInstallationId(service: String = service) throws -> String {
        guard let id = try read(service: service, accessGroup: SharedStore.appGroup) else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(errSecItemNotFound))
        }
        return id
    }

    private static func read(service: String, accessGroup: String?) throws -> String? {
        var query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecReturnData as String: true]
        if let accessGroup { query[kSecAttrAccessGroup as String] = accessGroup }
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound || status == errSecMissingEntitlement { return nil }
        guard status == errSecSuccess, let data = item as? Data,
              let id = String(data: data, encoding: .utf8), !id.isEmpty else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status == errSecSuccess ? errSecDecode : status))
        }
        return id
    }

    private static func add(_ id: String, service: String, accessGroup: String?) throws -> String {
        var add: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                  kSecAttrService as String: service,
                                  kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                  kSecValueData as String: Data(id.utf8)]
        if let accessGroup { add[kSecAttrAccessGroup as String] = accessGroup }
        let status = SecItemAdd(add as CFDictionary, nil)
        // Another process may have created the item after our read. Use its id, never an unpersisted one.
        if status == errSecDuplicateItem,
           let existing = try read(service: service, accessGroup: accessGroup) {
            return existing
        }
        guard status == errSecSuccess else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status))
        }
        return id
    }
}
