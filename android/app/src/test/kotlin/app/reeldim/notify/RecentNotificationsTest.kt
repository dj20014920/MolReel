package app.reeldim.notify

import app.reeldim.core.NotificationContent
import app.reeldim.core.INSTAGRAM_PACKAGE
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test

class RecentNotificationsTest {
    @After
    fun clearProcessMemory() {
        RecentNotifications.clear()
    }

    @Test
    fun resetCanClearNotificationPreviewsHeldOnlyInMemory() {
        repeat(6) { index ->
            RecentNotifications.remember(
                sender = "sender-$index",
                content = NotificationContent(INSTAGRAM_PACKAGE, text = "private preview $index"),
                environmentKey = "test-environment",
                proofGeneration = "test-generation",
            )
        }
        assertEquals(5, RecentNotifications.snapshot().size)

        RecentNotifications.clear()

        assertEquals(emptyList<RecentNotifications.Item>(), RecentNotifications.snapshot())
    }
}
