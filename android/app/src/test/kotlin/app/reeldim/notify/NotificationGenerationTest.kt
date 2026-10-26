package app.reeldim.notify

import org.junit.Assert.assertNotEquals
import org.junit.Test

class NotificationGenerationTest {
    @Test
    fun equalPostAndMessageTimesDoNotCollapseEveryGenerationToZero() {
        val time = 1_793_000_000_000L
        assertNotEquals(notificationGeneration(time, time), notificationGeneration(time + 1, time + 1))
    }

    @Test
    fun bothTimestampsParticipateInTheToken() {
        val time = 1_793_000_000_000L
        assertNotEquals(notificationGeneration(time, time - 1000), notificationGeneration(time + 1, time - 1000))
        assertNotEquals(notificationGeneration(time, time - 1000), notificationGeneration(time, time - 999))
    }
}
