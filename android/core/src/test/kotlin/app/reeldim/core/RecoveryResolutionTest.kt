package app.reeldim.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class RecoveryResolutionTest {
    private val baseline = BrightnessReading(153, BrightnessMode.AUTO)

    private fun recovering(applied: Patch) = RuntimeState(Platform.ANDROID, "i", "boot-1").copy(
        session = Session(
            sessionId = "s", state = SessionState.RECOVERY_REQUIRED, configRevision = 1, targetLevel = 38,
            startedAt = 0, trigger = "test", baseline = baseline, applied = applied,
            own = Ownership(level = true, mode = true), stage = null, opId = null, waitingDeadline = null,
            cleanupRequested = false, resetRequested = false,
        ),
    )

    @Test
    fun stillAtTheDimRestoresWithoutAsking() {
        val state = recovering(Patch(38, BrightnessMode.MANUAL))
        assertEquals(EventKind.ManualRestoreRequested, RecoveryResolution.decide(state, BrightnessReading(38, BrightnessMode.MANUAL)))
    }

    @Test
    fun alreadyBackOrChangedByTheUserIsKept() {
        val state = recovering(Patch(38, BrightnessMode.MANUAL))
        assertEquals(EventKind.RecoveryDismissed, RecoveryResolution.decide(state, baseline))
        assertEquals(EventKind.RecoveryDismissed, RecoveryResolution.decide(state, BrightnessReading(200, BrightnessMode.AUTO)))
    }

    @Test
    fun nothingToDecideWithoutARecoveryOrAReading() {
        assertNull(RecoveryResolution.decide(recovering(Patch(38, null)), null))
        assertNull(RecoveryResolution.decide(RuntimeState(Platform.ANDROID, "i", "boot-1"), baseline))
    }

    @Test
    fun anUnfinishedCheckIsRestoredOnlyWhileItStillShowsItsDim() {
        val snapshot = BrightnessTestSnapshot(BrightnessReading(153, BrightnessMode.MANUAL), "i", "boot-0", 38)
        assertTrue(RecoveryResolution.checkStillDimmed(snapshot, BrightnessReading(38, BrightnessMode.MANUAL)))
        assertFalse(RecoveryResolution.checkStillDimmed(snapshot, BrightnessReading(90, BrightnessMode.MANUAL)))
        assertFalse(RecoveryResolution.checkStillDimmed(snapshot, null))
    }
}
