import Foundation
import ReelDimCore
import SQLite3

public struct BrightnessTestSnapshot: Sendable {
    public let level: Int
    public let installationId: String?
    public let epoch: String?
    public let targetLevel: Int?
}

/// Device-local transactional store (01 §4.1). One row holds the whole RuntimeState, so the reducer's
/// next state, its journal and its snapshot are committed together. Excluded from iCloud backup (FR-15).
public final class Store {
    enum StoreError: Error { case sqlite(String) }

    private var db: OpaquePointer?
    private let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(url: URL) throws {
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            sqlite3_close(db)
            throw StoreError.sqlite("open")
        }
        var initialized = false
        defer { if !initialized { sqlite3_close(db) } }
        try exec("PRAGMA journal_mode=WAL; PRAGMA busy_timeout=3000;")
        try exec("""
            CREATE TABLE IF NOT EXISTS runtime (id INTEGER PRIMARY KEY CHECK (id = 1), schema INTEGER NOT NULL, body BLOB NOT NULL);
            CREATE TABLE IF NOT EXISTS diagnostics (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, session TEXT, wall_ms INTEGER NOT NULL);
            CREATE TABLE IF NOT EXISTS test_snapshot (id INTEGER PRIMARY KEY CHECK (id = 1), level INTEGER NOT NULL, installation TEXT, epoch TEXT, target INTEGER);
            CREATE TABLE IF NOT EXISTS automation_runs (name TEXT PRIMARY KEY, wall_ms INTEGER NOT NULL, ok INTEGER NOT NULL);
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
        }
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        for suffix in ["", "-wal", "-shm"] {
            var file = URL(fileURLWithPath: url.path + suffix)
            if FileManager.default.fileExists(atPath: file.path) { try file.setResourceValues(values) }
        }
        initialized = true
    }

    deinit { sqlite3_close(db) }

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

    static let schema = 1

    public func loadState() throws -> RuntimeState? {
        try query("SELECT schema, body FROM runtime WHERE id = 1") { stmt in
            let schema = Int(sqlite3_column_int(stmt, 0))
            guard schema == Store.schema else { throw StoreError.sqlite("unknown schema \(schema)") }
            let data = Data(bytes: sqlite3_column_blob(stmt, 1), count: Int(sqlite3_column_bytes(stmt, 1)))
            return try JSONDecoder().decode(RuntimeState.self, from: data)
        }.first
    }

    public func saveState(_ state: RuntimeState) throws {
        let data = try JSONEncoder().encode(state)
        try run("INSERT OR REPLACE INTO runtime (id, schema, body) VALUES (1, ?, ?)") { stmt in
            sqlite3_bind_int(stmt, 1, Int32(Store.schema))
            _ = data.withUnsafeBytes { sqlite3_bind_blob(stmt, 2, $0.baseAddress, Int32(data.count), transient) }
        }
    }

    public func appendDiagnostic(_ record: DiagnosticRecord) throws {
        try run("INSERT INTO diagnostics (code, session, wall_ms) VALUES (?, ?, ?)") { stmt in
            sqlite3_bind_text(stmt, 1, record.code, -1, transient)
            if let s = record.sessionId { sqlite3_bind_text(stmt, 2, s, -1, transient) } else { sqlite3_bind_null(stmt, 2) }
            sqlite3_bind_int64(stmt, 3, record.wallClockMs)
        }
        // Retention: 200 records or 7 days, whichever comes first (TC-SYS-004).
        try run("DELETE FROM diagnostics WHERE wall_ms < ?") { sqlite3_bind_int64($0, 1, record.wallClockMs - DiagnosticLog.maxAgeMs) }
        try exec("DELETE FROM diagnostics WHERE id NOT IN (SELECT id FROM diagnostics ORDER BY id DESC LIMIT \(DiagnosticLog.maxEvents))")
    }

    public func diagnostics() throws -> [DiagnosticRecord] {
        try query("SELECT code, session, wall_ms FROM diagnostics ORDER BY id DESC") { stmt in
            DiagnosticRecord(code: String(cString: sqlite3_column_text(stmt, 0)),
                             sessionId: sqlite3_column_text(stmt, 1).map { String(cString: $0) },
                             wallClockMs: sqlite3_column_int64(stmt, 2))
        }
    }

    public func clearDiagnostics() throws { try exec("DELETE FROM diagnostics; DELETE FROM automation_runs;") }

    public func recordAutomationRun(_ name: String, ok: Bool, wallMs: Int64) throws {
        try run("INSERT OR REPLACE INTO automation_runs (name, wall_ms, ok) VALUES (?, ?, ?)") { stmt in
            sqlite3_bind_text(stmt, 1, name, -1, transient)
            sqlite3_bind_int64(stmt, 2, wallMs)
            sqlite3_bind_int(stmt, 3, ok ? 1 : 0)
        }
    }

    public func automationRuns() throws -> [String: Int64] {
        Dictionary(uniqueKeysWithValues: try query("SELECT name, wall_ms FROM automation_runs WHERE ok = 1") { stmt in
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
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw StoreError.sqlite(String(cString: sqlite3_errmsg(db))) }
        defer { sqlite3_finalize(stmt) }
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
