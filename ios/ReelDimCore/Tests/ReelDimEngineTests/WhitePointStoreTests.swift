import Foundation
import SQLite3
import Testing
import ReelDimCore
import ReelDimEngine

/// White-point persistence regression: the table must keep its schema column so the intent can
/// save and load a snapshot on both fresh and previously created stores.
struct WhitePointStoreTests {
    private func makeURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("wp-\(UUID().uuidString).sqlite")
    }

    private func remove(_ url: URL) {
        for suffix in ["", "-wal", "-shm"] {
            try? FileManager.default.removeItem(at: URL(fileURLWithPath: url.path + suffix))
        }
    }

    private enum SQLiteTestError: Error { case open, exec(String) }

    private func execute(_ sql: String, at url: URL) throws {
        var db: OpaquePointer?
        guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK else {
            if let db { sqlite3_close(db) }
            throw SQLiteTestError.open
        }
        defer { sqlite3_close(db) }
        guard sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK else {
            throw SQLiteTestError.exec(String(cString: sqlite3_errmsg(db)))
        }
    }

    private func snapshot() -> WhitePointSnapshot {
        WhitePointSnapshot(bootId: "boot-1", activeTarget: "com.example.app",
                           holds: [WhitePointHold(targetId: "com.example.app", expiresAt: 9_000)])
    }

    @Test func snapshotRoundTripsThroughSQLite() throws {
        let url = makeURL()
        defer { remove(url) }
        let store = try Store(url: url, installationId: "test")
        try store.transaction { try store.saveWhitePoint(snapshot()) }
        #expect(try store.loadWhitePoint() == snapshot())
    }

    @Test func migratesWhitePointTableCreatedWithoutSchemaColumn() throws {
        let url = makeURL()
        defer { remove(url) }
        // The first white-point build created the table with this two-column shape.
        try execute("CREATE TABLE white_point (id INTEGER PRIMARY KEY CHECK (id = 1), body BLOB NOT NULL);", at: url)

        let store = try Store(url: url, installationId: "test")
        try store.transaction { try store.saveWhitePoint(snapshot()) }
        #expect(try store.loadWhitePoint() == snapshot())
    }
}
