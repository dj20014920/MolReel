package app.reeldim.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class MediaRegistrationTest {
    private val reel = "회원님에게 릴스를 보냈습니다"
    private fun content(vararg messages: String) = NotificationContent(
        packageName = INSTAGRAM_PACKAGE,
        text = reel,
        messages = messages.toList(),
    )

    @Test fun leadingEmptyThumbnailDoesNotBlockReelRegistration() {
        // Instagram 452 on Galaxy: empty image message, then its text, at the same timestamp.
        val notification = content("", reel)
        assertEquals(reel, Classifier.registrationPattern("제이", notification))
        val classifier = Classifier(listOf(ReelTemplate("test", "ko", reel, verified = true)))
        assertEquals(Classification.REEL_SHARE, classifier.classify(notification))
        assertEquals(reel, Classifier.registrationPattern("제이", content(" \n", "", reel)))
    }

    @Test fun emptyAndAmbiguousMessagesStillCannotBeRegistered() {
        for (notification in listOf(
            content(""),
            content("", " "),
            content("일반 메시지입니다", reel),
            content(reel, ""),
            content(reel, "", reel),
            content("", "일반 메시지입니다", reel),
            content("", reel).copy(isGroupSummary = true),
            content("", reel).copy(personalProfile = false),
        )) assertNull(Classifier.registrationPattern("제이", notification))
    }
}
