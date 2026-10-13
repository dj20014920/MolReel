import Foundation
import ReelDimEngine
import Security

enum EngineInitializationError: LocalizedError {
    case keychainUnlockRequired
    case keychainUnavailable
    case savedStateUnavailable

    var errorDescription: String? {
        switch self {
        case .keychainUnlockRequired, .keychainUnavailable:
            return String(localized: "MolReel이 기기 정보에 접근할 수 없어요. iPhone 잠금을 한 번 해제한 뒤 다시 시도해 주세요.")
        case .savedStateUnavailable:
            return String(localized: "MolReel이 저장된 복구 기록을 열지 못해 밝기를 변경하지 않았어요. iPhone 잠금을 해제한 뒤 다시 시도해 주세요. 계속되면 데이터를 지우지 말고 현재 밝기를 유지해 주세요.")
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
            return try Engine(storeURL: storeURL, installationId: installationId)
        } catch {
            throw EngineInitializationError.savedStateUnavailable
        }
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
