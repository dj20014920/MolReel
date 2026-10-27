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
            return engine
        }
        #endif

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

        do {
            let directory = try FileManager.default.url(for: .applicationSupportDirectory,
                                                        in: .userDomainMask,
                                                        appropriateFor: nil,
                                                        create: true)
            let storeURL = directory.appendingPathComponent("reeldim.sqlite")
            let isNewStore = !FileManager.default.fileExists(atPath: storeURL.path)
            let engine = try Engine(storeURL: storeURL, installationId: installationId,
                                    environmentId: try AutomationEnvironment.current())
            if isNewStore {
                let result = engine.dispatch(.settingsChanged(SettingsPatch(targets: [])), actuator: .shortcut(observed: nil))
                guard result.didCommit else { throw EngineInitializationError.savedStateUnavailable }
            }
            return engine
        } catch {
            throw EngineInitializationError.savedStateUnavailable
        }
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
    /// Kept in the keychain as ThisDeviceOnly so a backup restored onto another iPhone gets a new id (FR-15).
    static func installationId(service: String = "app.reeldim.installation") throws -> String {
        let query: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: service,
                                    kSecReturnData as String: true]
        var item: CFTypeRef?
        var status = SecItemCopyMatching(query as CFDictionary, &item)
        if status == errSecItemNotFound {
            let id = UUID().uuidString
            let add: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                      kSecAttrService as String: service,
                                      kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
                                      kSecValueData as String: Data(id.utf8)]
            status = SecItemAdd(add as CFDictionary, nil)
            if status == errSecSuccess { return id }
            // Another process may have created the item after our read. Use its id, never an unpersisted one.
            if status == errSecDuplicateItem { status = SecItemCopyMatching(query as CFDictionary, &item) }
        }
        guard status == errSecSuccess, let data = item as? Data,
              let id = String(data: data, encoding: .utf8), !id.isEmpty else {
            throw NSError(domain: NSOSStatusErrorDomain, code: Int(status == errSecSuccess ? errSecDecode : status))
        }
        return id
    }
}
