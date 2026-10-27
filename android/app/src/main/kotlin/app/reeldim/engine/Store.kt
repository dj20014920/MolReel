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
import app.reeldim.notify.SenderIdentity
import app.reeldim.notify.SenderPolicy
import app.reeldim.notify.SenderSelection
import java.util.UUID

/**
 * Device-local transactional store (01 §4.1). One row holds the whole RuntimeState so the next state,
 * its journal and snapshot commit together. Lives in the no-backup area via allowBackup=false (FR-15).
 */
class Store(context: Context) : SQLiteOpenHelper(context, "reeldim.db", null, 5) {
    class UnknownSchema(schema: Int) : Exception("unknown runtime schema $schema")

    override fun onCreate(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE runtime (id INTEGER PRIMARY KEY CHECK (id = 1), schema INTEGER NOT NULL, body TEXT NOT NULL)")
        db.execSQL("CREATE TABLE diagnostics (id INTEGER PRIMARY KEY AUTOINCREMENT, code TEXT NOT NULL, session TEXT, wall_ms INTEGER NOT NULL)")
        db.execSQL("CREATE TABLE templates (id TEXT PRIMARY KEY, language TEXT NOT NULL, pattern TEXT NOT NULL, environment_key TEXT, environment_generation TEXT)")
        db.execSQL("CREATE TABLE runs (name TEXT PRIMARY KEY, wall_ms INTEGER NOT NULL, environment_key TEXT, environment_generation TEXT)")
        db.execSQL("CREATE TABLE test_snapshot (id INTEGER PRIMARY KEY CHECK (id = 1), level INTEGER NOT NULL, mode TEXT NOT NULL, installation TEXT, epoch TEXT, target_level INTEGER)")
        createEnvironmentTable(db)
        createSenderSelection(db)
    }

    override fun onUpgrade(db: SQLiteDatabase, oldVersion: Int, newVersion: Int) {
        if (oldVersion < 2) {
            db.execSQL("ALTER TABLE test_snapshot ADD COLUMN installation TEXT")
            db.execSQL("ALTER TABLE test_snapshot ADD COLUMN epoch TEXT")
            db.execSQL("ALTER TABLE test_snapshot ADD COLUMN target_level INTEGER")
        }
        if (oldVersion < 3) {
            db.execSQL("ALTER TABLE templates ADD COLUMN environment_key TEXT")
            db.execSQL("ALTER TABLE runs ADD COLUMN environment_key TEXT")
            createEnvironmentTable(db)
        }
        if (oldVersion < 5) createSenderSelection(db)
        if (oldVersion < 4) {
            db.execSQL("ALTER TABLE templates ADD COLUMN environment_generation TEXT")
            db.execSQL("ALTER TABLE runs ADD COLUMN environment_generation TEXT")
            if (oldVersion >= 3) {
                db.execSQL("ALTER TABLE environment_context ADD COLUMN proof_generation TEXT NOT NULL DEFAULT ''")
                db.execSQL("UPDATE environment_context SET proof_generation = ?", arrayOf(UUID.randomUUID().toString()))
                db.execSQL("UPDATE environment_context SET revalidation_pending = 1 WHERE EXISTS (SELECT 1 FROM templates) OR EXISTS (SELECT 1 FROM runs)")
            }
        }
    }

    private fun createSenderSelection(db: SQLiteDatabase) {
        db.execSQL("CREATE TABLE sender_selection (id INTEGER PRIMARY KEY CHECK (id = 1), selected_only INTEGER NOT NULL, digest TEXT, label TEXT, generation TEXT NOT NULL)")
        saveSenderSelection(db, SenderSelection(generation = UUID.randomUUID().toString()))
    }

    fun senderSelection(db: SQLiteDatabase = readableDatabase): SenderSelection =
        db.rawQuery("SELECT selected_only, digest, label, generation FROM sender_selection WHERE id = 1", null).use { c ->
            check(c.moveToFirst()) { "missing sender scope" }
            check(c.getType(0) == android.database.Cursor.FIELD_TYPE_INTEGER) { "invalid sender scope type" }
            val mode = c.getInt(0)
            check(mode == 0 || mode == 1) { "invalid sender scope" }
            val sender = if (c.isNull(1) && c.isNull(2)) null else {
                check(c.getType(1) == android.database.Cursor.FIELD_TYPE_STRING &&
                    c.getType(2) == android.database.Cursor.FIELD_TYPE_STRING) { "invalid sender selection" }
                SenderIdentity(c.getString(1), c.getString(2)).also { check(SenderPolicy.valid(it)) }
            }
            check(c.getType(3) == android.database.Cursor.FIELD_TYPE_STRING) { "invalid sender generation type" }
            val generation = c.getString(3)
            check(generation.isNotBlank()) { "invalid sender generation" }
            SenderSelection(mode == 1, sender, generation)
        }

    fun saveSenderSelection(db: SQLiteDatabase, selection: SenderSelection) {
        require(selection.generation.isNotBlank() && (selection.sender == null || SenderPolicy.valid(selection.sender)))
        check(db.insertWithOnConflict("sender_selection", null, ContentValues().apply {
            put("id", 1)
            put("selected_only", if (selection.selectedOnly) 1 else 0)
            put("digest", selection.sender?.digest)
            put("label", selection.sender?.label)
            put("generation", selection.generation)
        }, SQLiteDatabase.CONFLICT_REPLACE) != -1L)
    }

    private fun createEnvironmentTable(db: SQLiteDatabase) {
        db.execSQL("""CREATE TABLE environment_context (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            installation_id TEXT NOT NULL,
            context_key TEXT NOT NULL,
            proof_generation TEXT NOT NULL,
            os_release TEXT NOT NULL,
            os_api INTEGER NOT NULL,
            os_build_id TEXT NOT NULL,
            os_build_incremental TEXT NOT NULL,
            app_version_name TEXT NOT NULL,
            app_version_code INTEGER NOT NULL,
            adapter_version INTEGER NOT NULL,
            instagram_version_name TEXT NOT NULL,
            instagram_version_code INTEGER NOT NULL,
            revalidation_pending INTEGER NOT NULL
        )""".trimIndent())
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
            if (!StateCodec.accepts(schema)) throw UnknownSchema(schema)
            StateCodec.decode(c.getString(1), schema = schema)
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
        pruneDiagnostics(db, r.wallClockMs)
    }

    /** Retention is enforced on reads as well as writes, so stale diagnostic text does not linger indefinitely. */
    fun diagnostics(nowWallMs: Long = System.currentTimeMillis()): List<DiagnosticRecord> = transaction { db ->
        pruneDiagnostics(db, nowWallMs)
        db.rawQuery("SELECT code, session, wall_ms FROM diagnostics ORDER BY id DESC", null).use { c ->
            buildList { while (c.moveToNext()) add(DiagnosticRecord(c.getString(0), c.getString(1), c.getLong(2))) }
        }
    }

    private fun pruneDiagnostics(db: SQLiteDatabase, nowWallMs: Long) {
        // 200 records or 7 days, whichever first (TC-SYS-004). The journal lives in `runtime` and is untouched.
        db.execSQL("DELETE FROM diagnostics WHERE wall_ms < ?", arrayOf(nowWallMs - DiagnosticLog.MAX_AGE_MS))
        db.execSQL("DELETE FROM diagnostics WHERE id NOT IN (SELECT id FROM diagnostics ORDER BY id DESC LIMIT ${DiagnosticLog.MAX_EVENTS})")
    }

    fun clearAuxiliary(db: SQLiteDatabase) {
        db.execSQL("DELETE FROM diagnostics")
        db.execSQL("DELETE FROM runs")
        db.execSQL("DELETE FROM templates")
        saveSenderSelection(db, SenderSelection(generation = UUID.randomUUID().toString()))
        // A data reset must not discard an unconfirmed brightness-test restoration.
    }

    /** Wording templates the user confirmed from a real notification on this device, sender removed. */
    fun templates(current: EnvironmentContext? = null): List<ReelTemplate> {
        val db = readableDatabase
        val currentKey = current?.key()
        val currentGeneration = current?.let { proofGeneration(db, it) }
        return db.rawQuery("SELECT id, language, pattern, environment_key, environment_generation FROM templates ORDER BY id", null).use { c ->
            buildList {
                while (c.moveToNext()) {
                    val storedKey = if (c.isNull(3)) null else c.getString(3)
                    val storedGeneration = if (c.isNull(4)) null else c.getString(4)
                    add(ReelTemplate(c.getString(0), c.getString(1), c.getString(2), verified =
                        currentKey != null && currentGeneration != null && storedKey == currentKey && storedGeneration == currentGeneration))
                }
            }
        }
    }

    fun addTemplate(t: ReelTemplate, environmentKey: String? = null) {
        writableDatabase.insertWithOnConflict("templates", null, ContentValues().apply {
            put("id", t.id)
            put("language", t.language)
            put("pattern", t.pattern)
            if (environmentKey == null) putNull("environment_key") else put("environment_key", environmentKey)
            putNull("environment_generation")
        }, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun addTemplate(t: ReelTemplate, current: EnvironmentContext, expectedGeneration: String): Boolean = transaction { db ->
        val generation = proofGeneration(db, current) ?: return@transaction false
        if (generation != expectedGeneration) return@transaction false
        db.insertWithOnConflict("templates", null, templateValues(t, current.key(), generation), SQLiteDatabase.CONFLICT_REPLACE) != -1L
    }

    fun removeTemplate(id: String) {
        writableDatabase.delete("templates", "id = ?", arrayOf(id))
    }

    fun recordRun(name: String, wallMs: Long, environmentKey: String? = null) {
        writableDatabase.insertWithOnConflict("runs", null, ContentValues().apply {
            put("name", name)
            put("wall_ms", wallMs)
            if (environmentKey == null) putNull("environment_key") else put("environment_key", environmentKey)
            putNull("environment_generation")
        }, SQLiteDatabase.CONFLICT_REPLACE)
    }

    fun recordRun(name: String, wallMs: Long, current: EnvironmentContext, expectedGeneration: String): Boolean = transaction { db ->
        val generation = proofGeneration(db, current) ?: return@transaction false
        if (generation != expectedGeneration) return@transaction false
        db.insertWithOnConflict("runs", null, runValues(name, wallMs, current.key(), generation), SQLiteDatabase.CONFLICT_REPLACE) != -1L
    }

    fun hasRun(name: String, current: EnvironmentContext?): Boolean {
        if (current == null) return false
        val generation = proofGeneration(readableDatabase, current) ?: return false
        return readableDatabase.rawQuery(
            "SELECT 1 FROM runs WHERE name = ? AND environment_key = ? AND environment_generation = ? LIMIT 1",
            arrayOf(name, current.key(), generation),
        ).use { it.moveToFirst() }
    }

    fun runs(): Map<String, Long> = readableDatabase.rawQuery("SELECT name, wall_ms FROM runs", null).use { c ->
        buildMap { while (c.moveToNext()) put(c.getString(0), c.getLong(1)) }
    }

    /** Persist the current installation environment and invalidate legacy or changed setup evidence atomically. */
    fun observeEnvironment(current: EnvironmentContext): EnvironmentObservation = transaction { db ->
        val previous = db.rawQuery(
            "SELECT installation_id, context_key, revalidation_pending, proof_generation FROM environment_context WHERE id = 1",
            null,
        ).use { c ->
            if (!c.moveToFirst()) null else EnvironmentRow(c.getString(0), c.getString(1), c.getInt(2) != 0, c.getString(3))
        }
        val hasEvidence = db.rawQuery("SELECT 1 FROM templates UNION ALL SELECT 1 FROM runs LIMIT 1", null).use { it.moveToFirst() }
        val observation = EnvironmentContextPolicy.observe(
            previousInstallationId = previous?.installationId,
            previousKey = previous?.key,
            revalidationPending = previous?.pending ?: false,
            legacyEvidenceExists = hasEvidence,
            current = current,
        )
        val pending = when (observation) {
            EnvironmentObservation.CHANGED, EnvironmentObservation.LEGACY_UNVERIFIABLE,
            EnvironmentObservation.REVALIDATION_PENDING -> true
            else -> false
        }
        val proofGeneration = if (observation == EnvironmentObservation.CHANGED ||
            observation == EnvironmentObservation.LEGACY_UNVERIFIABLE || previous == null
        ) UUID.randomUUID().toString() else requireNotNull(previous).proofGeneration
        db.insertWithOnConflict("environment_context", null, environmentValues(current, pending, proofGeneration), SQLiteDatabase.CONFLICT_REPLACE)
        observation
    }

    /**
     * Old rows stay available for deletion. Verified-wording targets additionally require every pattern to be
     * current; generic-only setups only need a current brightness test.
     */
    fun completeEnvironmentRevalidation(current: EnvironmentContext, requireTemplates: Boolean): Boolean = transaction { db ->
        val row = db.rawQuery(
            "SELECT context_key, proof_generation, revalidation_pending FROM environment_context WHERE id = 1 AND installation_id = ?",
            arrayOf(current.installationId),
        ).use { c -> if (c.moveToFirst()) Triple(c.getString(0), c.getString(1), c.getInt(2) != 0) else null }
        if (row == null || row.first != current.key()) return@transaction false
        if (!row.third) return@transaction true
        val hasCurrentBrightnessTest = db.rawQuery(
            "SELECT 1 FROM runs WHERE name = ? AND environment_key = ? AND environment_generation = ? LIMIT 1",
            arrayOf(Capability.TEST_RUN, current.key(), row.second),
        ).use { it.moveToFirst() }
        if (!hasCurrentBrightnessTest) return@transaction false
        if (requireTemplates) {
            val templateCounts = db.rawQuery(
                "SELECT COUNT(*), SUM(CASE WHEN environment_key = ? AND environment_generation = ? THEN 1 ELSE 0 END) FROM templates",
                arrayOf(current.key(), row.second),
            ).use { c -> if (c.moveToFirst()) c.getInt(0) to (if (c.isNull(1)) 0 else c.getInt(1)) else 0 to 0 }
            if (templateCounts.first == 0 || templateCounts.first != templateCounts.second) return@transaction false
        }
        db.execSQL("UPDATE environment_context SET revalidation_pending = 0 WHERE id = 1 AND context_key = ? AND proof_generation = ?", arrayOf(current.key(), row.second))
        true
    }

    private data class EnvironmentRow(val installationId: String, val key: String, val pending: Boolean, val proofGeneration: String)

    private fun proofGeneration(db: SQLiteDatabase, current: EnvironmentContext): String? = db.rawQuery(
        "SELECT proof_generation FROM environment_context WHERE id = 1 AND installation_id = ? AND context_key = ?",
        arrayOf(current.installationId, current.key()),
    ).use { c -> if (c.moveToFirst()) c.getString(0).takeIf { it.isNotEmpty() } else null }

    fun environmentProofGeneration(current: EnvironmentContext): String? = proofGeneration(readableDatabase, current)

    private fun templateValues(t: ReelTemplate, key: String, generation: String) = ContentValues().apply {
        put("id", t.id)
        put("language", t.language)
        put("pattern", t.pattern)
        put("environment_key", key)
        put("environment_generation", generation)
    }

    private fun runValues(name: String, wallMs: Long, key: String, generation: String) = ContentValues().apply {
        put("name", name)
        put("wall_ms", wallMs)
        put("environment_key", key)
        put("environment_generation", generation)
    }

    private fun environmentValues(current: EnvironmentContext, pending: Boolean, proofGeneration: String) = ContentValues().apply {
        put("id", 1)
        put("installation_id", current.installationId)
        put("context_key", current.key())
        put("proof_generation", proofGeneration)
        put("os_release", current.osRelease)
        put("os_api", current.osApi)
        put("os_build_id", current.osBuildId)
        put("os_build_incremental", current.osBuildIncremental)
        put("app_version_name", current.appVersionName)
        put("app_version_code", current.appVersionCode)
        put("adapter_version", current.adapterVersion)
        put("instagram_version_name", current.instagramVersionName)
        put("instagram_version_code", current.instagramVersionCode)
        put("revalidation_pending", if (pending) 1 else 0)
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
        transaction { db -> setTestSnapshot(db, value) }
    }

    fun setTestSnapshot(db: SQLiteDatabase, value: BrightnessTestSnapshot?) {
        if (value == null) {
            db.delete("test_snapshot", null, null)
        } else {
            db.insertWithOnConflict("test_snapshot", null, ContentValues().apply {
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
