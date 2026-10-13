package app.reeldim.engine

import android.content.Context
import android.os.SystemClock
import android.provider.Settings
import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessReading
import app.reeldim.core.BrightnessTestRecoveryPolicy
import app.reeldim.core.BrightnessTestRestoreDecision
import app.reeldim.core.BrightnessTestSnapshot
import app.reeldim.core.Levels
import app.reeldim.core.Readiness
import app.reeldim.core.Command
import app.reeldim.core.DiagnosticRecord
import app.reeldim.core.Event
import app.reeldim.core.EventKind
import app.reeldim.core.Platform
import app.reeldim.core.RuntimeState
import app.reeldim.core.reduce
import java.io.File
import java.util.UUID
import java.util.concurrent.CopyOnWriteArrayList

/**
 * Runs reducer steps inside one store transaction and performs OS writes only after COMMIT, so the snapshot and
 * the ISSUED journal phase are durable before brightness changes (FR-06). One instance per process; the
 * lock is the in-process serializer (01 §4.3) and SQLite transactions cover the rest.
 */
class Engine(context: Context) {
    private val store = Store(context)
    private val brightness = Brightness(context.contentResolver)
    private val resolver = context.contentResolver
    val installationId: String = installationId(context)
    private val listeners = CopyOnWriteArrayList<(RuntimeState) -> Unit>()
    private var announcedProcessStart = false

    val storage: Store get() = store

    init {
        store.bindLegacyTestSnapshot(installationId)
    }

    fun addListener(l: (RuntimeState) -> Unit) = listeners.add(l)
    fun removeListener(l: (RuntimeState) -> Unit) = listeners.remove(l)

    @Synchronized
    fun state(): RuntimeState = try {
        store.loadState() ?: fresh()
    } catch (_: Store.UnknownSchema) {
        fresh()
    }

    @Synchronized
    fun dispatch(kind: EventKind, instagramForegroundAtStart: Boolean? = null): RuntimeState {
        var next = kind
        while (true) {
            val (state, writes) = step(next, instagramForegroundAtStart)
            if (writes.isEmpty()) {
                listeners.forEach { it(state) }
                return state
            }
            next = perform(writes)
        }
    }

    /** Executes the writes of one operation, then reports what the settings actually say now. */
    private fun perform(writes: List<Command>): EventKind {
        val opId = when (val w = writes.first()) {
            is Command.WriteBrightness -> w.opId
            is Command.WriteAutoBrightnessMode -> w.opId
            else -> error("not a write")
        }
        var landed = 0
        try {
            for (w in writes) {
                when (w) {
                    is Command.WriteBrightness -> brightness.writeLevel(w.level)
                    is Command.WriteAutoBrightnessMode -> brightness.writeMode(w.mode)
                    else -> {}
                }
                landed++
            }
        } catch (_: RuntimeException) {
            // Permission revoked or write refused: stop, then let the read-back decide what took effect.
        }
        val observed = brightness.read() ?: return EventKind.OperationIndeterminate(opId)
        return if (landed == 0) EventKind.OperationFailedNoEffect(opId, observed) else EventKind.OperationVerified(opId, observed)
    }

    private fun step(kind: EventKind, foregroundAtStart: Boolean?): Pair<RuntimeState, List<Command>> {
        val writes = mutableListOf<Command>()
        val state = try {
            store.transaction { db ->
                var state = store.loadState(db) ?: fresh()
                val queue = ArrayDeque<EventKind>()
                if (!announcedProcessStart) queue += EventKind.ProcessRestarted(foregroundAtStart)
                if (store.testSnapshot() != null) queue += EventKind.CapabilityChanged(Readiness.NEEDS_SETUP, "BRIGHTNESS_TEST")
                queue += kind
                while (queue.isNotEmpty()) {
                    val reduction = reduce(state, event(queue.removeFirst()))
                    state = reduction.state
                    for (c in reduction.commands) {
                        when (c) {
                            is Command.ReadBrightness -> queue += EventKind.BrightnessObserved(c.sessionId, c.purpose, brightness.read())
                            // Durable at COMMIT; no write runs before that (writes are returned, not executed here).
                            is Command.PersistSnapshot -> queue += EventKind.SnapshotPersisted(c.opId)
                            is Command.PersistJournal -> queue += EventKind.JournalPersisted(c.opId)
                            is Command.IssueOperation -> queue += EventKind.OperationIssued(c.opId)
                            is Command.WriteBrightness, is Command.WriteAutoBrightnessMode -> writes += c
                            is Command.RecordDiagnostic ->
                                store.appendDiagnostic(db, DiagnosticRecord(c.code, c.sessionId, System.currentTimeMillis()))
                            is Command.WipeRuntimeData -> {
                                store.clearAuxiliary(db)
                            }
                            is Command.ShowRecoveryStatus -> {} // The UI derives the recovery banner from state.
                        }
                    }
                }
                store.saveState(db, state)
                state
            }
        } catch (_: Exception) {
            // Nothing committed (unknown schema, disk error): no write may follow and no new dimming starts.
            return state() to emptyList()
        }
        announcedProcessStart = true
        return state to writes
    }

    private fun fresh() = RuntimeState(Platform.ANDROID, installationId, bootEpoch(), lastAt = SystemClock.elapsedRealtime())

    private fun event(kind: EventKind) = Event(kind, SystemClock.elapsedRealtime(), bootEpoch(), installationId)

    /** elapsedRealtime() includes deep sleep; BOOT_COUNT identifies the boot session it belongs to (01 §4.2). */
    private fun bootEpoch(): String =
        "boot-" + Settings.Global.getInt(resolver, Settings.Global.BOOT_COUNT, -1)

    @Synchronized
    fun beginBrightnessTest(observed: BrightnessReading): Boolean {
        val mode = observed.mode ?: return false
        if (observed.level !in 0..255) return false
        val original = observed.copy(mode = mode)
        return store.transaction { db ->
            val state = store.loadState(db) ?: fresh()
            if (state.installationId != installationId || state.session != null || store.testSnapshot() != null) return@transaction false
            store.saveState(db, state)
            val target = minOf(original.level, Levels.target(state.settings, Platform.ANDROID))
            store.setTestSnapshot(BrightnessTestSnapshot(original, installationId, bootEpoch(), target))
            db.delete("runs", "name = ?", arrayOf(Capability.TEST_RUN))
            true
        }
    }

    /** Refuse automatic restore after a reboot or an external brightness change; keep the snapshot for user choice. */
    @Synchronized
    fun restoreBrightnessTest(manuallyApproved: Boolean = false): Boolean {
        val snapshot = store.testSnapshot() ?: return true
        if (store.loadState()?.installationId != installationId) return false
        val current = brightness.read() ?: return false
        when (BrightnessTestRecoveryPolicy.decide(snapshot, current, installationId, bootEpoch(), manuallyApproved)) {
            BrightnessTestRestoreDecision.REFUSE -> return false
            BrightnessTestRestoreDecision.ALREADY_RESTORED -> {
                store.setTestSnapshot(null)
                return true
            }
            BrightnessTestRestoreDecision.RESTORE -> Unit
        }
        return try {
            val original = snapshot.original
            if (current != original) {
                brightness.writeLevel(original.level)
                brightness.writeMode(original.mode!!)
                if (brightness.read() != original) return false
            }
            store.setTestSnapshot(null)
            true
        } catch (_: RuntimeException) {
            false
        }
    }

    /** Clear an unresolved preview only after the user chooses to keep the current brightness. */
    @Synchronized
    fun dismissBrightnessTest() {
        store.setTestSnapshot(null)
    }

    fun readBrightness(): BrightnessReading? = brightness.read()

    fun brightnessAccess(): Brightness = brightness

    private companion object {
        /** In noBackupFilesDir, so a restored backup on another phone never reuses it (FR-15). */
        fun installationId(context: Context): String {
            val file = File(context.noBackupFilesDir, "installation-id")
            if (file.exists()) return file.readText()
            return UUID.randomUUID().toString().also { file.writeText(it) }
        }
    }
}
