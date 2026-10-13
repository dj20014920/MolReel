package app.reeldim.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class WordingRegistrationTest {
    private val body = "회원님에게 릴스를 보냈습니다"
    private fun notification(text: String = body) = NotificationContent(INSTAGRAM_PACKAGE, text = text)

    @Test fun separateTitleDoesNotBecomeASenderFilter() {
        for (sender in listOf("제이", "다른 친구", null, "")) {
            val pattern = Classifier.registrationPattern(sender, notification())
            assertEquals(body, pattern)
            val classifier = Classifier(listOf(ReelTemplate("confirmed", "ko", pattern!!, true)))
            assertEquals(Classification.REEL_SHARE, classifier.classify(notification()))
            assertEquals(Classification.NON_REEL, classifier.classify(notification("안녕하세요")))
            assertEquals(Classification.NON_REEL, classifier.classify(notification("제이")))
        }
    }

    @Test fun embeddedSenderStillUsesWildcard() {
        assertEquals("{*}님이 릴스를 보냈습니다", Classifier.registrationPattern("제이", notification("제이님이 릴스를 보냈습니다")))
        assertEquals("{*} sent you a reel", Classifier.registrationPattern("Jay", notification("Jay sent you a reel")))
    }

    @Test fun normalizationAndMessagingBodyMatchClassification() {
        assertEquals(body, Classifier.registrationPattern("제이", notification("  회원님에게\n릴스를 보냈습니다  ")))
        val n = notification("unrelated summary").copy(messages = listOf(body, body))
        assertEquals(body, Classifier.registrationPattern("제이", n))
        val classifier = Classifier(listOf(ReelTemplate("confirmed", "ko", body, true)))
        assertEquals(Classification.REEL_SHARE, classifier.classify(n))
    }

    @Test fun unsafeOrAmbiguousNotificationsCannotBeRegistered() {
        for (n in listOf(
            notification(""), notification("0%"), notification("안녕하세요"), notification("제이"),
            notification("{*} 회원님에게 릴스를 보냈습니다"),
            notification().copy(packageName = "other.app"),
            notification().copy(personalProfile = false),
            notification().copy(isGroupSummary = true),
            notification().copy(messages = listOf("안녕하세요", body)),
            notification().copy(messages = listOf(body, "안녕하세요")),
        )) assertNull(Classifier.registrationPattern("제이", n))
    }
}
