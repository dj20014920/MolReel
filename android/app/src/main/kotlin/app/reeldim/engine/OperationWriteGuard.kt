package app.reeldim.engine

import app.reeldim.core.BrightnessReading
import app.reeldim.core.OpPhase
import app.reeldim.core.OpType
import app.reeldim.core.JournalEntry
import app.reeldim.core.Platform
import app.reeldim.core.RuntimeState
import app.reeldim.core.Stage

/** Final adapter-side check immediately before applying a persisted brightness command (FR-09, FR-17). */
internal object OperationWriteGuard {
    fun belongsToCurrentOperation(state: RuntimeState, entry: JournalEntry, opId: String, installationId: String): Boolean {
        val session = state.session ?: return false
        return state.platform == Platform.ANDROID &&
            state.installationId == installationId &&
            entry.opId == opId && entry.phase == OpPhase.ISSUED &&
            session.sessionId == entry.sessionId &&
            session.configRevision == entry.configRevision &&
            session.opId == opId && session.stage == Stage.ISSUED
    }

    /** A dim is allowed only if no setting changed since its baseline read. A restore compares owned fields. */
    fun matchesPreimage(entry: JournalEntry, current: BrightnessReading?): Boolean {
        val preimage = entry.preimage ?: return false
        current ?: return false
        return when (entry.type) {
            OpType.DIM -> current == preimage
            OpType.RESTORE ->
                (entry.patch.level == null || current.level == preimage.level) &&
                    (entry.patch.mode == null || current.mode == preimage.mode)
        }
    }
}
