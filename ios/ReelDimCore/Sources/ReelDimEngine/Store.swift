import Foundation
import ReelDimCore
import SQLite3

public struct BrightnessTestSnapshot: Sendable {
    public let level: Int
    public let installationId: String?
    public let epoch: String?
    public let targetLevel: Int?
}

public enum WhitePointAutomation {
    public static let apps = "WP:APPS"
    public static let notifications = "WP:NOTIF"
    public static let wake = "WP:WAKE"
}

/// One reduced-white-point lease for a notification banner. Wall-clock time so the lease survives process
/// restarts; it is dropped as soon as the person leaves the target app.
public struct WhitePointHold: Codable, Equatable, Sendable {
    public var targetId: String
    public var expiresAt: Int64

    public init(targetId: String, expiresAt: Int64) {
        self.targetId = targetId
        self.expiresAt = expiresAt
    }
}

/// The whole state the reduce-white-point path needs: which target is in front, and how long a banner keeps the
/// screen dim. There is no brightness baseline to remember and no write to recover, so no ledger, journal or
/// recovery state exists here (unlike the brightness reducer this replaces).
public struct WhitePointSnapshot: Codable, Equatable, Sendable {
    public static let currentSchema = 1
    public var schema = Self.currentSchema
    public var bootId: String
    public var activeTarget: String?
    public var holds: [WhitePointHold] = []
    public var didEnable: Bool

    public init(bootId: String, activeTarget: String? = nil, holds: [WhitePointHold] = [], didEnable: Bool = false) {
        self.bootId = bootId
        self.activeTarget = activeTarget
        self.holds = holds
        self.didEnable = didEnable
    }

    private enum CodingKeys: String, CodingKey { case schema, bootId, activeTarget, holds, didEnable }

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schema = try values.decode(Int.self, forKey: .schema)
        bootId = try values.decode(String.self, forKey: .bootId)
        activeTarget = try values.decodeIfPresent(String.self, forKey: .activeTarget)
        holds = try values.decode([WhitePointHold].self, forKey: .holds)
        didEnable = try values.decodeIfPresent(Bool.self, forKey: .didEnable) ?? false
    }

    /// A reboot ends every in-app and banner lease: nothing is known to be in front after it.
    public mutating func advanceBoot(_ currentBoot: String) {
        guard bootId != currentBoot else { return }
        bootId = currentBoot
        activeTarget = nil
        holds = []
        didEnable = false
    }

    public mutating func prune(now: Int64, settings: Settings) {
        holds.removeAll { hold in
            hold.expiresAt <= now || !settings.targets.contains { $0.id == hold.targetId && $0.notification }
        }
    }

    public func shouldEnable(settings: Settings) -> Bool {
        guard settings.enabled else { return false }
        if let activeTarget, settings.targets.contains(where: { $0.id == activeTarget && $0.entry }) {
            return true
        }
        return holds.contains { hold in
            settings.targets.contains { $0.id == hold.targetId && $0.notification }
        }
    }
}

public enum WhitePointEvent: String, Sendable {
    case app, notification, wake
}

/// One reply: on = 1, off = 0, leave the user's filter untouched = -1.
public enum WhitePointPolicy {
    public static let turnOn = 1.0
    public static let turnOff = 0.0
    public static let unchanged = -1.0
    public static let notificationCompensationMs: Int64 = 800

    public static func decide(_ snapshot: inout WhitePointSnapshot, settings: Settings,
                              event: WhitePointEvent, targetId: String?, at now: Int64) -> Double {
        guard settings.enabled else {
            snapshot.activeTarget = nil
            snapshot.holds = []
            let answer = snapshot.didEnable ? turnOff : unchanged
            snapshot.didEnable = false
            return answer
        }
        snapshot.prune(now: now, settings: settings)
        switch event {
        case .app:
            if let targetId, settings.targets.contains(where: { $0.id == targetId && $0.entry }) {
                snapshot.activeTarget = targetId
            } else {
                // Leaving to anything else restores immediately: a banner lease never outlives its app.
                snapshot.activeTarget = nil
                snapshot.holds = []
            }
        case .notification:
            if let targetId, let target = settings.targets.first(where: { $0.id == targetId }),
               target.notification {
                let expiresAt = now + Int64(max(1_000, settings.bannerVisibleMs)) - notificationCompensationMs
                let previous = snapshot.holds.first { $0.targetId == targetId }?.expiresAt ?? 0
                snapshot.holds.removeAll { $0.targetId == targetId }
                if max(previous, expiresAt) > now {
                    snapshot.holds.append(WhitePointHold(targetId: targetId, expiresAt: max(previous, expiresAt)))
                }
            }
        case .wake:
            break
        }
        snapshot.prune(now: now, settings: settings)
        if snapshot.shouldEnable(settings: settings) {
            // The app-entry filter already owns the screen; finishing a banner must not rewrite it.
            if event == .wake, snapshot.holds.isEmpty, snapshot.activeTarget != nil { return unchanged }
            snapshot.didEnable = true
            return turnOn
        }
        let answer = snapshot.didEnable ? turnOff : unchanged
        snapshot.didEnable = false
        return answer
    }
}

/// Device-local transactional store (01 §4.1). One row holds the whole RuntimeState, so the reducer's
/// next state, its journal and its snapshot are committed together. Excluded from iCloud backup (FR-15).
public final class Store {
    enum StoreError: Error { case sqlite(String), unexpectedInitializationCommand }

    private var db: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
    private let installationId: String?

    public init(url: URL, installationId: String? = nil) throws {
        self.installationId = installationId
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            closeDatabase()
            throw StoreError.sqlite("open")
        }
        var initialized = false
        defer { if !initialized { closeDatabase() } }
        try exec("PRAGMA journal_mode=WAL; PRAGMA busy_timeout=3000;")
        try exec("""
            CREATE TABLE IF NOT EXISTS runtime (id INTEGER PRIMARY KEY CHECK (id = 1), schema INTEGER NOT NULL, body BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS diagnostics (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, session TEXT, wall_ms INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS test_snapshot (id INTEGER PRIMARY KEY CHECK (id = 1), level INTEGER NOT NULL, installation TEXT, epoch TEXT, target INTEGER);
            CREATE TABLE IF NOT EXISTS automation_runs (name TEXT PRIMARY KEY, wall_ms INTEGER NOT NULL, ok INTEGER NOT NULL, installation TEXT);
            CREATE TABLE IF NOT EXISTS environment_signatures (installation TEXT PRIMARY KEY, signature TEXT);
            CREATE TABLE IF NOT EXISTS white_point (id INTEGER PRIMARY KEY CHECK (id = 1), schema INTEGER NOT NULL, body BLOB NOT NULL);
            """)
        // Legacy baselines survive migration, but an unknown boot/target never grants an automatic restore.
        try transaction {
            let columns = try query("PRAGMA table_info(test_snapshot)") { String(cString: sqlite3_column_text($0, 1)) }
            for (name, type) in [("installation", "TEXT"), ("epoch", "TEXT"), ("target", "INTEGER")] where !columns.contains(name) {
                try exec("ALTER TABLE test_snapshot ADD COLUMN \(name) \(type)")
            }
            if !columns.contains("installation"), let state = try? loadState() {
                try run("UPDATE test_snapshot SET installation = ? WHERE installation IS NULL") {
                    sqlite3_bind_text($0, 1, state.installationId, -1, transient)
                }
            }

            // Setup proof is device-installation specific. Only migrate legacy rows when the saved
            // runtime ledger identifies the same installation; orphaned rows remain untrusted.
            let runColumns = try query("PRAGMA table_info(automation_runs)") { String(cString: sqlite3_column_text($0, 1)) }
            if !runColumns.contains("installation") {
                try exec("ALTER TABLE automation_runs ADD COLUMN installation TEXT")
                if let installationId, let state = try? loadState(), state.installationId == installationId {
                    try run("UPDATE automation_runs SET installation = ? WHERE installation IS NULL") {
                        sqlite3_bind_text($0, 1, installationId, -1, transient)
                    }
                }
            }

            // The first white-point build created this table without its schema column; without the
            // migration every save/load failed on "no such column: schema".
            let whitePointColumns = try query("PRAGMA table_info(white_point)") { String(cString: sqlite3_column_text($0, 1)) }
            if !whitePointColumns.contains("schema") {
                try exec("ALTER TABLE white_point ADD COLUMN schema INTEGER NOT NULL DEFAULT \(WhitePointSnapshot.currentSchema)")
            }
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        for suffix in ["", "-wal", "-shm"] {
            var file = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: file.path) { try file.setResourceValues(values) }
        }
        initialized = true
    }

    deinit { closeDatabase() }

    private func closeDatabase() {
        guard let db else { return }
        self.db = nil
        sqlite3_close(db)
    }

    func exec(_ sql: String) throws {
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw StoreError.sqlite(String(cString: sqlite3_errmsg(db)))
        }
    }

    /// BEGIN IMMEDIATE serializes writers across processes (App Intents may run outside the app UI).
    public func transaction<T>(_ body: () throws -> T) throws -> T {
        try exec("BEGIN IMMEDIATE")
        do {
            let value = try body()
            try exec("COMMIT")
            return value
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    static let schema = 3

    public func loadState() throws -> RuntimeState? {
        try query("SELECT schema, body FROM runtime WHERE id = 1") { stmt in
            let schema = Int(sqlite3_column_int(stmt, 0))
            guard [1, 2, Store.schema].contains(schema) else { throw StoreError.sqlite("unknown schema \(schema)") }
            let data = Data(bytes: sqlite3_column_blob(stmt, 1), count: Int(sqlite3_column_bytes(stmt, 1)))
            var state = try JSONDecoder().decode(RuntimeState.self, from: data)
            if schema < Store.schema { state.migrateLegacyRuntimeState() }
            let problems = SettingsValidation.problems(SettingsPatch(
                targetBrightness: state.settings.targetBrightness,
                iosValidityMs: Double(state.settings.iosValidityMs),
                bannerVisibleMs: Double(state.settings.bannerVisibleMs),
                targets: state.settings.targets
            ))
            guard state.settings.revision >= 1, problems.isEmpty else {
                throw StoreError.sqlite("invalid persisted settings")
            }
            guard state.notificationWindows.count <= maxNotificationWindows + SettingsValidation.maxTargets,
                  Set(state.notificationWindows.map(\.windowId)).count == state.notificationWindows.count,
                  state.notificationWindows.allSatisfy({ !$0.windowId.isEmpty && !$0.targetId.isEmpty && $0.deadlineAt >= 0 }) else {
                throw StoreError.sqlite("invalid persisted notification windows")
            }
            return state
        }.first
    }

    public func saveState(_ state: RuntimeState) throws {
        let data = try JSONEncoder().encode(state)
        try run("INSERT OR REPLACE INTO runtime (id, schema, body) VALUES (1, ?, ?)") { stmt in
            sqlite3_bind_int(stmt, 1, Int32(Store.schema))
            _ = data.withUnsafeBytes { sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32(data.count), transient) }
        }
    }

    public func loadWhitePoint() throws -> WhitePointSnapshot? {
        try query("SELECT schema, body FROM white_point WHERE id = 1") { stmt in
            let schema = Int(sqlite3_column_int(stmt, 0))
            guard schema == WhitePointSnapshot.currentSchema else {
                throw StoreError.sqlite("unknown white point schema \(schema)")
            }
            let data = Data(bytes: sqlite3_column_blob(stmt, 1), count: Int(sqlite3_column_bytes(stmt, 1)))
            let snapshot = try JSONDecoder().decode(WhitePointSnapshot.self, from: data)
            guard snapshot.holds.count <= maxNotificationWindows,
                  Set(snapshot.holds.map(\.targetId)).count == snapshot.holds.count,
                  snapshot.holds.allSatisfy({ !$0.targetId.isEmpty && $0.expiresAt > 0 }) else {
                throw StoreError.sqlite("invalid white point snapshot")
            }
            return snapshot
        }.first
    }

    public func saveWhitePoint(_ snapshot: WhitePointSnapshot) throws {
        let data = try JSONEncoder().encode(snapshot)
        try run("INSERT OR REPLACE INTO white_point (id, schema, body) VALUES (1, ?, ?)") { stmt in
            sqlite3_bind_int(stmt, 1, Int32(WhitePointSnapshot.currentSchema))
            _ = data.withUnsafeBytes { sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32(data.count), transient) }
        }
    }

    public func appendDiagnostic(_ record: DiagnosticRecord) throws {
        try run("INSERT INTO diagnostics (code, session, wall_ms) VALUES (?, ?, ?)") { stmt in
            sqlite3_bind_text(stmt, 1, record.code, -1, transient)
            if let s = record.sessionId { sqlite3_bind_text(stmt, 2, s, -1, transient) } else { sqlite3_bind_null(stmt, 2) }
            sqlite3_bind_int64(stmt, 3, record.wallClockMs)
        }
        try pruneDiagnostics(nowMs: record.wallClockMs)
    }

    public func diagnostics(nowMs: Int64 = SystemClock.wallMs()) throws -> [DiagnosticRecord] {
        try transaction {
            try pruneDiagnostics(nowMs: nowMs)
            return try query("SELECT code, session, wall_ms FROM diagnostics ORDER BY id DESC") { stmt in
                DiagnosticRecord(code: String(cString: sqlite3_column_text(stmt, 0)),
                                 sessionId: sqlite3_column_text(stmt, 1).map { String(cString: $0) },
                                 wallClockMs: sqlite3_column_int64(stmt, 2))
            }
        }
    }

    private func pruneDiagnostics(nowMs: Int64) throws {
        let (cutoff, overflow) = nowMs.subtractingReportingOverflow(DiagnosticLog.maxAgeMs)
        try run("DELETE FROM diagnostics WHERE wall_ms < ?") {
            sqlite3_bind_int64($0, 1, overflow ? Int64.min : cutoff)
        }
        try exec("DELETE FROM diagnostics WHERE id NOT IN (SELECT id FROM diagnostics ORDER BY id DESC LIMIT \(DiagnosticLog.maxEvents))")
    }

    public func clearDiagnostics() throws { try exec("DELETE FROM diagnostics;") }

    /// A full runtime-data reset also invalidates setup evidence for this installation.
    public func clearAutomationRuns() throws { try exec("DELETE FROM automation_runs;") }

    func clearAutomationRuns(for installationId: String) throws {
        try run("DELETE FROM automation_runs WHERE installation = ?") {
            sqlite3_bind_text($0, 1, installationId, -1, transient)
        }
    }

    public func forgetAutomationRuns(_ names: [String]) throws {
        guard let installationId else { return }
        for name in names {
            try run("DELETE FROM automation_runs WHERE name = ? AND installation = ?") { stmt in
                sqlite3_bind_text(stmt, 1, name, -1, transient)
                sqlite3_bind_text(stmt, 2, installationId, -1, transient)
            }
        }
    }

    func environmentSignature() throws -> (exists: Bool, value: String?) {
        guard let installationId else { return (false, nil) }
        let values: [String?] = try query(
            "SELECT signature FROM environment_signatures WHERE installation = ?",
            bind: { sqlite3_bind_text($0, 1, installationId, -1, transient) }
        ) { stmt in
            sqlite3_column_type(stmt, 0) == SQLITE_NULL ? nil : String(cString: sqlite3_column_text(stmt, 0))
        }
        return values.isEmpty ? (false, nil) : (true, values[0])
    }

    func setEnvironmentSignature(_ signature: String?) throws {
        guard let installationId else { throw StoreError.sqlite("environment signature requires installation identity") }
        try run("INSERT OR REPLACE INTO environment_signatures (installation, signature) VALUES (?, ?)") { stmt in
            sqlite3_bind_text(stmt, 1, installationId, -1, transient)
            if let signature { sqlite3_bind_text(stmt, 2, signature, -1, transient) }
            else { sqlite3_bind_null(stmt, 2) }
        }
    }

    public func recordAutomationRun(_ name: String, ok: Bool, wallMs: Int64) throws {
        guard let installationId else { throw StoreError.sqlite("setup evidence requires installation identity") }
        try run("INSERT OR REPLACE INTO automation_runs (name, wall_ms, ok, installation) VALUES (?, ?, ?, ?)") { stmt in
            sqlite3_bind_text(stmt, 1, name, -1, transient)
            sqlite3_bind_int64(stmt, 2, wallMs)
            sqlite3_bind_int(stmt, 3, ok ? 1 : 0)
            sqlite3_bind_text(stmt, 4, installationId, -1, transient)
        }
    }

    public func automationRuns() throws -> [String: Int64] {
        guard let installationId else { return [:] }
        return Dictionary(uniqueKeysWithValues: try query(
            "SELECT name, wall_ms FROM automation_runs WHERE ok = 1 AND installation = ?",
            bind: { sqlite3_bind_text($0, 1, installationId, -1, transient) }
        ) { stmt in
            (String(cString: sqlite3_column_text(stmt, 0)), sqlite3_column_int64(stmt, 1))
        })
    }

    public func testSnapshot() throws -> Int? {
        try query("SELECT level FROM test_snapshot WHERE id = 1") { Int(sqlite3_column_int($0, 0)) }.first
    }

    public func brightnessTestSnapshot() throws -> BrightnessTestSnapshot? {
        try query("SELECT level, installation, epoch, target FROM test_snapshot WHERE id = 1") { stmt in
            BrightnessTestSnapshot(level: Int(sqlite3_column_int(stmt, 0)),
                installationId: sqlite3_column_text(stmt, 1).map { String(cString: $0) },
                epoch: sqlite3_column_text(stmt, 2).map { String(cString: $0) },
                targetLevel: sqlite3_column_type(stmt, 3) == SQLITE_NULL ? nil : Int(sqlite3_column_int(stmt, 3)))
        }.first
    }

    public func setTestSnapshot(_ level: Int?, installationId: String? = nil, epoch: String? = nil, targetLevel: Int? = nil) throws {
        if let level {
            try run("INSERT OR REPLACE INTO test_snapshot (id, level, installation, epoch, target) VALUES (1, ?, ?, ?, ?)") { stmt in
                sqlite3_bind_int(stmt, 1, Int32(level))
                if let installationId { sqlite3_bind_text(stmt, 2, installationId, -1, transient) } else { sqlite3_bind_null(stmt, 2) }
                if let epoch { sqlite3_bind_text(stmt, 3, epoch, -1, transient) } else { sqlite3_bind_null(stmt, 3) }
                if let targetLevel { sqlite3_bind_int(stmt, 4, Int32(targetLevel)) } else { sqlite3_bind_null(stmt, 4) }
            }
        } else {
            try exec("DELETE FROM test_snapshot")
        }
    }

    // MARK: - Statement helpers

    private func run(_ sql: String, bind: (OpaquePointer?) -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw StoreError.sqlite(String(cString: sqlite3_errmsg(db))) }
        defer { sqlite3_finalize(stmt) }
        bind(stmt)
        guard sqlite3_step(stmt) == SQLITE_DONE else { throw StoreError.sqlite(String(cString: sqlite3_errmsg(db))) }
    }

    private func query<T>(_ sql: String, row: (OpaquePointer?) throws -> T) throws -> [T] {
        try query(sql, bind: { _ in }, row: row)
    }

    private func query<T>(_ sql: String, bind: (OpaquePointer?) -> Void, row: (OpaquePointer?) throws -> T) throws -> [T] {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw StoreError.sqlite(String(cString: sqlite3_errmsg(db))) }
        defer { sqlite3_finalize(stmt) }
        bind(stmt)
        var rows: [T] = []
        while true {
            switch sqlite3_step(stmt) {
            case SQLITE_ROW: rows.append(try row(stmt))
            case SQLITE_DONE: return rows
            default: throw StoreError.sqlite(String(cString: sqlite3_errmsg(db)))
            }
        }
    }
}
