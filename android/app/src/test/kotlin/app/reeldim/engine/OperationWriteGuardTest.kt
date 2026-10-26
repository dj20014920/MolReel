package app.reeldim.engine

import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessReading
import app.reeldim.core.JournalEntry
import app.reeldim.core.OpPhase
import app.reeldim.core.OpType
import app.reeldim.core.Patch
import app.reeldim.core.Platform
import app.reeldim.core.RuntimeState
import app.reeldim.core.Session
import app.reeldim.core.SessionState
import app.reeldim.core.Stage
import app.reeldim.core.Ownership
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class OperationWriteGuardTest {
    private val baseline = BrightnessReading(153, BrightnessMode.MANUAL)

    private fun entry(
        type: OpType = OpType.DIM,
        patch: Patch = Patch(level = 38),
        phase: OpPhase = OpPhase.ISSUED,
        sessionId: String = "s1",
        revision: Int = 4,
    ) = JournalEntry(
        opId = "o1",
        sessionId = sessionId,
        configRevision = revision,
        type = type,
        preimage = baseline,
        patch = patch,
        phase = phase,
        issuedAt = 100,
        observed = null,
        manual = false,
    )

    private fun state(sessionId: String = "s1", revision: Int = 4, opId: String? = "o1") = RuntimeState(
        platform = Platform.ANDROID,
        installationId = "device-a",
        epoch = "boot-1",
        session = Session(
            sessionId = sessionId,
            state = SessionState.PREPARING,
            configRevision = revision,
            targetLevel = 38,
            startedAt = 1,
            trigger = "notification",
            baseline = baseline,
            applied = Patch(),
            own = Ownership(level = false, mode = false),
            stage = Stage.ISSUED,
            opId = opId,
            waitingDeadline = null,
            cleanupRequested = false,
            resetRequested = false,
        ),
    )

    @Test
    fun writeMustStillBelongToTheCurrentSessionRevisionAndInstall() {
        assertTrue(OperationWriteGuard.belongsToCurrentOperation(state(), entry(), "o1", "device-a"))
        assertFalse(OperationWriteGuard.belongsToCurrentOperation(state(sessionId = "s2"), entry(), "o1", "device-a"))
        assertFalse(OperationWriteGuard.belongsToCurrentOperation(state(revision = 5), entry(), "o1", "device-a"))
        assertFalse(OperationWriteGuard.belongsToCurrentOperation(state(opId = "o2"), entry(), "o1", "device-a"))
        assertFalse(OperationWriteGuard.belongsToCurrentOperation(state(), entry(phase = OpPhase.PREPARED), "o1", "device-a"))
        assertFalse(OperationWriteGuard.belongsToCurrentOperation(state(), entry(), "o1", "device-b"))
    }

    @Test
    fun dimChecksTheWholeReadingAndRestoreChecksOnlyOwnedFields() {
        val dim = entry()
        assertTrue(OperationWriteGuard.matchesPreimage(dim, baseline))
        assertFalse(OperationWriteGuard.matchesPreimage(dim, BrightnessReading(90, BrightnessMode.MANUAL)))
        assertFalse(OperationWriteGuard.matchesPreimage(dim, BrightnessReading(153, BrightnessMode.AUTO)))

        val restore = entry(type = OpType.RESTORE, patch = Patch(level = 153))
        assertTrue(OperationWriteGuard.matchesPreimage(restore, baseline))
        assertFalse(OperationWriteGuard.matchesPreimage(restore, BrightnessReading(90, BrightnessMode.MANUAL)))
        assertTrue(OperationWriteGuard.matchesPreimage(restore, BrightnessReading(153, BrightnessMode.AUTO)))
        assertFalse(OperationWriteGuard.matchesPreimage(restore, null))
    }

    @Test
    fun unknownSystemBrightnessModeIsRejected() {
        assertTrue(brightnessModeFromSetting(0) == BrightnessMode.MANUAL)
        assertTrue(brightnessModeFromSetting(1) == BrightnessMode.AUTO)
        assertTrue(brightnessModeFromSetting(2) == null)
        assertTrue(brightnessModeFromSetting(-1) == null)
    }
}
