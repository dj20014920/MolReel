package app.reeldim.engine

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class ForegroundWatcherTest {
    @Test fun lookbackLockCannotCancelANewNotificationClick() {
        val clickWatchStarted = 600_000L
        // Galaxy: a lock followed by unlock four minutes before tapping a Reel.
        assertFalse(isLiveLockEvent(clickWatchStarted - 4 * 60_000, clickWatchStarted))
        assertFalse(isLiveLockEvent(clickWatchStarted - 1, clickWatchStarted))
    }

    @Test fun liveLocksStillCancelOrRestoreTheActiveSession() {
        assertTrue(isLiveLockEvent(600_000, 600_000))
        assertTrue(isLiveLockEvent(600_001, 600_000))
    }
}
