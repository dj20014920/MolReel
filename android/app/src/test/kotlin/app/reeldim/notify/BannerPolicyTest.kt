package app.reeldim.notify

import android.app.NotificationManager
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class BannerPolicyTest {
    @Test fun onlyKnownHighPriorityInterruptionsAreEligible() {
        for (importance in listOf(null, -1000, 0, 1, 2, 3)) {
            assertFalse(BannerPolicy.allows(importance, true, 0, false, false))
        }
        assertTrue(BannerPolicy.allows(4, true, 0, false, false))
    }

    @Test fun dndAmbientSuspendedAndSuppressedBannersNeverDim() {
        assertFalse(BannerPolicy.allows(4, false, 0, false, false))
        assertFalse(BannerPolicy.allows(4, true, 0, true, false))
        assertFalse(BannerPolicy.allows(4, true, 0, false, true))
        assertFalse(BannerPolicy.allows(4, true, NotificationManager.Policy.SUPPRESSED_EFFECT_PEEK, false, false))
    }
}
