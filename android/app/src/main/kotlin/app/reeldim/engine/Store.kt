package app.reeldim.engine

import android.content.ContentValues
import android.content.Context
import android.database.sqlite.SQLiteDatabase
import android.database.sqlite.SQLiteOpenHelper
import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessReading
import app.reeldim.core.BrightnessTestSnapshot
import app.reeldim.core.DiagnosticLog
import app.reeldim.core.DiagnosticRecord
import app.reeldim.core.ReelTemplate
import app.reeldim.core.RuntimeState
import app.reeldim.core.StateCodec

/**
 * Device-local transactional store (01 §4.1). One row holds the whole RuntimeState so the next state,
 * its journal and snapshot commit together. Lives in the no-backup area via allowBackup=false (FR-15).
 */
class Store(context: Context) : SQLiteOpenHelper(context, "reeldim.db", null, 2) {
    class UnknownSchema(schema: Int) : Exception("unknown runtime schema $schema")

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE runtime (id INTEGER PRIMARY KEY CHECK (id = 1), schema INTEGER NOT NULL, body TEXT NOT NULL)")
        db.execSQL("CREATE TABLE diagnostics (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, session TEXT, wall_ms INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE templates (id TEXT PRIMARY KEY, language TEXT NOT NULL, pattern TEXT NOT NULL)")
        db.execSQL("CREATE TABLE runs (name TEXT PRIMARY KEY, wall_ms INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE test_snapshot (id INTEGER PRIMARY KEY CHECK (id = 1), level INTEGER NOT NULL, mode TEXT NOT NULL, installation TEXT, epoch TEXT, target_level INTEGER)")
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            db.execSQL("ALTER TABLE test_snapshot ADD COLUMN installation TEXT")
            db.execSQL("ALTER TABLE test_snapshot ADD COLUMN epoch TEXT")
            db.execSQL("ALTER TABLE test_snapshot ADD COLUMN target_level INTEGER")
        }
    }

    fun <T> transaction(body: (SQLiteDatabase) -> T): T {
        val db = writableDatabase
        db.beginTransactionNonExclusive()
        try {
            val value = body(db)
            db.setTransactionSuccessful()
            return value
        } finally {
            db.endTransaction()
        }
    }

    fun loadState(db: SQLiteDatabase = readableDatabase): RuntimeState? =
        db.rawQuery("SELECT schema, body FROM runtime WHERE id = 1", null).use { c ->
            if (!c.moveToFirst()) return null
            val schema = c.getInt(0)
            if (schema != StateCodec.SCHEMA) throw UnknownSchema(schema)
            StateCodec.decode(c.getString(1))
        }

    fun saveState(db: SQLiteDatabase, state: RuntimeState) {
        db.insertWithOnConflict("runtime", null, ContentValues().apply {
            put("id", 1)
            put("schema", StateCodec.SCHEMA)
            put("body", StateCodec.encode(state))
        }, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun appendDiagnostic(db: SQLiteDatabase, r: DiagnosticRecord) {
        db.insertOrThrow("diagnostics", null, ContentValues().apply {
            put("code", r.code)
            put("session", r.sessionId)
            put("wall_ms", r.wallClockMs)
        })
        // 200 records or 7 days, whichever first (TC-SYS-004). The journal lives in `runtime` and is untouched.
        db.execSQL("DELETE FROM diagnostics WHERE wall_ms < ?", arrayOf(r.wallClockMs - DiagnosticLog.MAX_AGE_MS))
        db.execSQL("DELETE FROM diagnostics WHERE id NOT IN (SELECT id FROM diagnostics ORDER BY id DESC LIMIT ${DiagnosticLog.MAX_EVENTS})")
    }

    fun diagnostics(): List<DiagnosticRecord> =
        readableDatabase.rawQuery("SELECT code, session, wall_ms FROM diagnostics ORDER BY id DESC", null).use { c ->
            buildList { while (c.moveToNext()) add(DiagnosticRecord(c.getString(0), c.getString(1), c.getLong(2))) }
        }

    fun clearAuxiliary(db: SQLiteDatabase) {
        db.execSQL("DELETE FROM diagnostics")
        db.execSQL("DELETE FROM runs")
        // A data reset must not discard an unconfirmed brightness-test restoration.
    }

    /** Wording templates the user confirmed from a real notification on this device, sender removed. */
    fun templates(): List<ReelTemplate> =
        readableDatabase.rawQuery("SELECT id, language, pattern FROM templates ORDER BY id", null).use { c ->
            buildList { while (c.moveToNext()) add(ReelTemplate(c.getString(0), c.getString(1), c.getString(2), verified = true)) }
        }

    fun addTemplate(t: ReelTemplate) {
        writableDatabase.insertWithOnConflict("templates", null, ContentValues().apply {
            put("id", t.id)
            put("language", t.language)
            put("pattern", t.pattern)
        }, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun removeTemplate(id: String) {
        writableDatabase.delete("templates", "id = ?", arrayOf(id))
    }

    fun recordRun(name: String, wallMs: Long) {
        writableDatabase.insertWithOnConflict("runs", null, ContentValues().apply {
            put("name", name)
            put("wall_ms", wallMs)
        }, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun runs(): Map<String, Long> = readableDatabase.rawQuery("SELECT name, wall_ms FROM runs", null).use { c ->
        buildMap { while (c.moveToNext()) put(c.getString(0), c.getLong(1)) }
    }

    fun testSnapshot(): BrightnessTestSnapshot? =
        readableDatabase.rawQuery("SELECT level, mode, installation, epoch, target_level FROM test_snapshot WHERE id = 1", null).use { c ->
            if (!c.moveToFirst()) return null
            BrightnessTestSnapshot(
                original = BrightnessReading(c.getInt(0), BrightnessMode.valueOf(c.getString(1))),
                installationId = c.getString(2),
                epoch = c.getString(3),
                targetLevel = if (c.isNull(4)) null else c.getInt(4),
            )
        }

    fun setTestSnapshot(value: BrightnessTestSnapshot?) {
        if (value == null) {
            writableDatabase.delete("test_snapshot", null, null)
        } else {
            writableDatabase.insertWithOnConflict("test_snapshot", null, ContentValues().apply {
                put("id", 1)
                put("level", value.original.level)
                put("mode", value.original.mode?.name ?: error("brightness test mode missing"))
                put("installation", value.installationId)
                put("epoch", value.epoch)
                if (value.targetLevel == null) putNull("target_level") else put("target_level", value.targetLevel)
            }, SQLiteDatabase.CONFLICT_REPLACE)
        }
    }

    /** Attach legacy preview records only when the persisted runtime still proves this installation owns them. */
    fun bindLegacyTestSnapshot(installationId: String) {
        val state = runCatching { loadState() }.getOrNull() ?: return
        if (state.installationId != installationId) return
        writableDatabase.execSQL(
            "UPDATE test_snapshot SET installation = ? WHERE id = 1 AND installation IS NULL",
            arrayOf(installationId),
        )
    }
}
