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
import app.reeldim.core.INSTAGRAM_TARGET_ID
import app.reeldim.core.Platform
import app.reeldim.core.RecoveryResolution
import app.reeldim.core.ReelTemplate
import app.reeldim.core.RuntimeState
import app.reeldim.core.reduce
import app.reeldim.notify.SenderEvidence
import app.reeldim.notify.SenderIdentity
import app.reeldim.notify.SenderPolicy
import app.reeldim.notify.SenderSelection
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
    private val installation = installationIdentity(context)
    val installationId: String = installation.id
    private val listeners = CopyOnWriteArrayList<(RuntimeState) -> Unit>()
    private val processFallbackEpoch = "unknown-boot-${UUID.randomUUID()}"
    private var announcedProcessStart = false
    @Volatile private var storeFailure: String? = null
    private var lastKnownState: RuntimeState? = null

    val storage: Store get() = store

    init {
        if (installation.persisted) {
            try {
                store.bindLegacyTestSnapshot(installationId)
                if (store.loadState() == null) {
                    store.transaction { db ->
                        if (store.loadState(db) == null) {
                            val initial = fresh()
                            store.saveState(db, initial.copy(settings = initial.settings.copy(targets = emptyList())))
                        }
                    }
                }
            } catch (error: Exception) {
                noteStoreFailure(error)
            }
        }
    }

    fun addListener(l: (RuntimeState) -> Unit) = listeners.add(l)
    fun removeListener(l: (RuntimeState) -> Unit) = listeners.remove(l)

    val persistenceUnavailable: Boolean get() = storeFailure != null || !installation.persisted

    @Synchronized
    fun state(): RuntimeState {
        val loaded = try {
            store.loadState() ?: fresh()
        } catch (error: Exception) {
            noteStoreFailure(error)
            lastKnownState ?: fresh()
        }
        lastKnownState = loaded
        if (!installation.persisted) {
            return loaded.copy(readiness = Readiness.UNSUPPORTED, readinessReason = "INSTALL_IDENTITY_UNAVAILABLE")
        }
        return storeFailure?.let { loaded.copy(readiness = Readiness.DEGRADED, readinessReason = it) } ?: loaded
    }

    fun hasReliableBootIdentity(): Boolean = bootCount() != null

    fun hasReliableInstallationIdentity(): Boolean = installation.persisted

    fun senderSelection(): SenderSelection = safeStoreRead(
        SenderSelection(selectedOnly = true, generation = "unavailable"),
    ) { store.senderSelection() }

    /** Scope and candidate invalidation commit together. Recovery/preview ownership is never discarded. */
    @Synchronized
    fun changeSenderSelection(selectedOnly: Boolean, sender: SenderIdentity?, expectedGeneration: String): Boolean {
        if (!installation.persisted || persistenceUnavailable || (sender != null && !SenderPolicy.valid(sender))) return false
        return safeStoreResult {
            store.transaction { db ->
                val previous = store.senderSelection(db)
                val state = store.loadState(db) ?: fresh()
                if (previous.generation != expectedGeneration || state.installationId != installationId ||
                    state.session != null || store.testSnapshot() != null
                ) return@transaction false
                if (previous.selectedOnly == selectedOnly && previous.sender == sender) return@transaction true
                store.saveSenderSelection(db, SenderSelection(selectedOnly, sender, UUID.randomUUID().toString()))
                store.saveState(db, state.copy(
                    iosCandidate = null, notificationCandidates = emptyList(),
                    settings = state.settings.copy(revision = state.settings.revision + 1),
                ))
                true
            }
        }
    }

    fun templates(current: EnvironmentContext? = null): List<ReelTemplate> =
        safeStoreRead(emptyList()) { store.templates(current) }

    fun diagnostics(): List<DiagnosticRecord> = safeStoreRead(emptyList()) { store.diagnostics() }

    fun testSnapshot(): BrightnessTestSnapshot? = safeStoreRead(null) { store.testSnapshot() }

    fun hasBrightnessTestRun(current: EnvironmentContext? = null): Boolean =
        safeStoreRead(false) { store.hasRun(Capability.TEST_RUN, current) }

    fun environmentProofGeneration(current: EnvironmentContext): String? =
        safeStoreRead(null) { store.environmentProofGeneration(current) }

    fun addTemplate(template: ReelTemplate, environment: EnvironmentContext, proofGeneration: String): Boolean =
        environment.installationId == installationId && safeStoreResult {
            store.addTemplate(template, environment, proofGeneration)
        }

    fun removeTemplate(id: String): Boolean = safeStoreMutation { store.removeTemplate(id) }

    fun recordBrightnessTestRun(wallMs: Long, environment: EnvironmentContext, proofGeneration: String): Boolean =
        environment.installationId == installationId && safeStoreResult {
            store.recordRun(Capability.TEST_RUN, wallMs, environment, proofGeneration)
        }

    fun observeEnvironment(environment: EnvironmentContext?): EnvironmentObservation {
        if (!installation.persisted || environment == null || environment.installationId != installationId) return EnvironmentObservation.UNAVAILABLE
        return try {
            store.observeEnvironment(environment).also { storeFailure = null }
        } catch (error: Exception) {
            noteStoreFailure(error)
            EnvironmentObservation.UNAVAILABLE
        }
    }

    fun completeEnvironmentRevalidation(environment: EnvironmentContext, requireTemplates: Boolean): Boolean {
        if (!installation.persisted || environment.installationId != installationId) return false
        return try {
            store.completeEnvironmentRevalidation(environment, requireTemplates).also { storeFailure = null }
        } catch (error: Exception) {
            noteStoreFailure(error)
            false
        }
    }

    @Synchronized
    fun dispatch(kind: EventKind, foregroundTargetAtStart: String? = null, senderEvidence: SenderEvidence? = null): RuntimeState {
        // An unreadable identity is not evidence that the existing recovery ledger belongs to another installation.
        if (!installation.persisted || (kind == EventKind.DataResetRequested && (testSnapshot() != null || persistenceUnavailable))) {
            val unchanged = state()
            listeners.forEach { it(unchanged) }
            return unchanged
        }
        var next = kind
        while (true) {
            val (state, writes) = step(next, foregroundTargetAtStart, senderEvidence)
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
        val stateAndEntry = try {
            val state = store.loadState()
            state to state?.journal?.firstOrNull { it.opId == opId }
        } catch (error: Exception) {
            noteStoreFailure(error)
            return EventKind.OperationIndeterminate(opId)
        }
        val current = brightness.read() ?: return EventKind.OperationIndeterminate(opId)
        val entry = stateAndEntry.second ?: return EventKind.OperationIndeterminate(opId)
        if (!OperationWriteGuard.belongsToCurrentOperation(stateAndEntry.first ?: return EventKind.OperationIndeterminate(opId), entry, opId, installationId)) {
            return EventKind.OperationIndeterminate(opId)
        }
        if (!OperationWriteGuard.matchesPreimage(entry, current)) {
            // The restore reducer can distinguish an already-restored value, a third-party value, and a
            // still-applied value from this read-back. For dimming, no field is claimed or overwritten.
            return if (entry.type == app.reeldim.core.OpType.DIM) {
                EventKind.OperationFailedNoEffect(opId, current)
            } else {
                EventKind.OperationVerified(opId, current)
            }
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

    private fun step(kind: EventKind, foregroundAtStart: String?, senderEvidence: SenderEvidence?): Pair<RuntimeState, List<Command>> {
        val writes = mutableListOf<Command>()
        val state = try {
            store.transaction { db ->
                var state = store.loadState(db) ?: fresh()
                val queue = ArrayDeque<EventKind>()
                if (!announcedProcessStart) queue += EventKind.ProcessRestarted(foregroundAtStart)
                if (store.testSnapshot() != null) queue += EventKind.CapabilityChanged(Readiness.NEEDS_SETUP, "BRIGHTNESS_TEST")
                if (storeFailure != null) queue += EventKind.CapabilityChanged(Readiness.DEGRADED, "RUNTIME_STORE_UNAVAILABLE")
                // An explicit "keep it" is final; it must not first retry a restore that just failed.
                if (kind != EventKind.RecoveryDismissed) RecoveryResolution.decide(state, brightness.read())?.let { queue += it }
                // Sender selection belongs to the Instagram wording preset; generic targets carry no content.
                queue += if (kind is EventKind.NotificationUpdated && kind.info.targetId == INSTAGRAM_TARGET_ID) {
                    kind.copy(info = kind.info.copy(classification = SenderPolicy.classification(
                        kind.info.classification, store.senderSelection(db), senderEvidence,
                    )))
                } else kind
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
        } catch (error: Exception) {
            // Nothing committed (unknown schema, disk error): no write may follow and no new dimming starts.
            // Keep the detail out of UI/log storage because it can include local paths or database text.
            noteStoreFailure(error)
            return state() to emptyList()
        }
        announcedProcessStart = true
        storeFailure = null
        lastKnownState = state
        return state to writes
    }

    private fun fresh() = RuntimeState(Platform.ANDROID, installationId, bootEpoch(), lastAt = SystemClock.elapsedRealtime())

    private fun event(kind: EventKind) = Event(kind, SystemClock.elapsedRealtime(), bootEpoch(), installationId)

    /** elapsedRealtime() includes deep sleep; an unknown boot id gets a per-process epoch, so old candidates cannot be reused. */
    private fun bootCount(): Int? = try {
        Settings.Global.getInt(resolver, Settings.Global.BOOT_COUNT, -1).takeIf { it >= 0 }
    } catch (_: RuntimeException) {
        null
    }

    private fun bootEpoch(): String = bootCount()?.let { "boot-$it" } ?: processFallbackEpoch

    private fun noteStoreFailure(error: Exception) {
        storeFailure = if (error is Store.UnknownSchema) "UNSUPPORTED_RUNTIME_SCHEMA" else "RUNTIME_STORE_UNAVAILABLE"
    }

    private inline fun <T> safeStoreRead(fallback: T, read: () -> T): T = try {
        read()
    } catch (error: Exception) {
        noteStoreFailure(error)
        fallback
    }

    private inline fun safeStoreResult(write: () -> Boolean): Boolean {
        if (!installation.persisted) return false
        return try {
            write().also { storeFailure = null }
        } catch (error: Exception) {
            noteStoreFailure(error)
            false
        }
    }

    private inline fun safeStoreMutation(write: () -> Unit): Boolean = safeStoreResult { write(); true }

    @Synchronized
    fun beginBrightnessTest(observed: BrightnessReading): Boolean {
        if (!installation.persisted) return false
        val mode = observed.mode ?: return false
        if (observed.level !in 0..255) return false
        val original = observed.copy(mode = mode)
        return try {
            val began = store.transaction { db ->
                val state = store.loadState(db) ?: fresh()
                if (state.installationId != installationId || state.session != null || store.testSnapshot() != null) return@transaction false
                store.saveState(db, state)
                val target = minOf(original.level, Levels.target(state.settings, Platform.ANDROID))
                store.setTestSnapshot(db, BrightnessTestSnapshot(original, installationId, bootEpoch(), target))
                db.delete("runs", "name = ?", arrayOf(Capability.TEST_RUN))
                true
            }
            if (began) storeFailure = null
            began
        } catch (error: Exception) {
            noteStoreFailure(error)
            false
        }
    }

    /** Refuse automatic restore after a reboot or an external brightness change; keep the snapshot for user choice. */
    @Synchronized
    fun restoreBrightnessTest(manuallyApproved: Boolean = false): Boolean {
        if (!installation.persisted) return false
        val snapshot = try {
            store.testSnapshot()
        } catch (error: Exception) {
            noteStoreFailure(error)
            return false
        } ?: return true
        val savedState = try {
            store.loadState()
        } catch (error: Exception) {
            noteStoreFailure(error)
            return false
        }
        if (savedState?.installationId != installationId) return false
        val current = brightness.read() ?: return false
        when (BrightnessTestRecoveryPolicy.decide(snapshot, current, installationId, bootEpoch(), manuallyApproved)) {
            BrightnessTestRestoreDecision.REFUSE -> return false
            BrightnessTestRestoreDecision.ALREADY_RESTORED -> {
                return clearBrightnessTestSnapshot()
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
            clearBrightnessTestSnapshot()
        } catch (_: RuntimeException) {
            false
        }
    }

    /** Clear an unresolved preview only after the user chooses to keep the current brightness. */
    @Synchronized
    fun dismissBrightnessTest(): Boolean = clearBrightnessTestSnapshot()

    private fun clearBrightnessTestSnapshot(): Boolean = safeStoreMutation {
        store.transaction { db -> store.setTestSnapshot(db, null) }
    }

    fun readBrightness(): BrightnessReading? = brightness.read()

    fun brightnessAccess(): Brightness = brightness

    private companion object {
        private data class InstallationIdentity(val id: String, val persisted: Boolean)

        /** In noBackupFilesDir, so a restored backup on another phone never reuses it (FR-15). */
        fun installationIdentity(context: Context): InstallationIdentity {
            return try {
                val file = File(context.noBackupFilesDir, "installation-id")
                if (file.exists()) {
                    file.readText().takeIf { it.isNotBlank() }?.let { InstallationIdentity(it, true) }
                        ?: InstallationIdentity(UUID.randomUUID().toString(), false)
                } else {
                    val id = UUID.randomUUID().toString()
                    file.writeText(id)
                    if (file.readText() == id) InstallationIdentity(id, true)
                    else InstallationIdentity(UUID.randomUUID().toString(), false)
                }
            } catch (_: Exception) {
                InstallationIdentity(UUID.randomUUID().toString(), false)
            }
        }
    }
}
