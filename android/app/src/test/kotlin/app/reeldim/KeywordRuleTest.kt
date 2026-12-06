package app.reeldim

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class KeywordRuleTest {
    @Test
    fun cleanTrimsDeduplicatesAndCapsKeywords() {
        val raw = listOf("  제이  ", "", "   ", "Alpha", "alpha", "ALPHA", "Beta") +
            (1..40).map { "kw$it" }
        val cleaned = KeywordMatcher.clean(raw)
        assertEquals(KeywordMatcher.MAX_KEYWORDS, cleaned.size)
        assertEquals(listOf("제이", "Alpha", "Beta"), cleaned.take(3))
    }

    @Test
    fun emptyKeywordsFailClosed() {
        assertFalse(KeywordMatcher.matches(listOf("제이", "cdj_studio999"), emptyList()))
    }

    @Test
    fun matchesSubstringCaseInsensitive() {
        assertTrue(KeywordMatcher.matches(listOf("X", "제이님이 쪽지를 보냈습니다"), listOf("제이")))
        assertTrue(KeywordMatcher.matches(listOf(null, "DM from CDJ_Studio999"), listOf("cdj_studio999")))
        assertFalse(KeywordMatcher.matches(listOf("철수", "일반 알림"), listOf("제이")))
    }

    @Test
    fun onlyClickedMatchedNotificationDimsOnEnterAndUndimsOnLeave() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.twitter.android")
        val keywords = listOf("제이")

        tracker.onNotificationPosted("k1", "com.twitter.android", listOf("제이", "안녕"), keywords, watched)

        // Swiping away or opening via launcher without click must NOT arm dimming.
        assertFalse(tracker.onNotificationRemoved("k1", "com.twitter.android", isClick = false, isGroupSummary = false, nowMs = 1_000L))
        assertFalse(tracker.onAppEntered("com.twitter.android", nowMs = 1_500L))

        // Re-post and tap notification -> arms click -> entering dims -> staying dims -> leaving undims -> re-entering stays bright.
        tracker.onNotificationPosted("k2", "com.twitter.android", listOf("제이", "안녕"), keywords, watched)
        assertTrue(tracker.onNotificationRemoved("k2", "com.twitter.android", isClick = true, isGroupSummary = false, nowMs = 2_000L))
        assertTrue(tracker.hasArmedClick("com.twitter.android", nowMs = 3_000L))
        assertTrue(tracker.onAppEntered("com.twitter.android", nowMs = 3_000L))
        assertTrue(tracker.isSessionActive("com.twitter.android"))
        // Same-app activity navigation keeps session active.
        assertTrue(tracker.onAppEntered("com.twitter.android", nowMs = 5_000L))

        tracker.onAppLeft("com.sec.android.app.launcher")
        assertFalse(tracker.isSessionActive("com.twitter.android"))
        // Direct entry afterwards without a new notification click does not dim.
        assertFalse(tracker.onAppEntered("com.twitter.android", nowMs = 6_000L))
    }

    @Test
    fun expiredClickDoesNotDim() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.kakao.talk")
        tracker.onNotificationPosted("k1", "com.kakao.talk", listOf("제이"), listOf("제이"), watched)
        assertTrue(tracker.onNotificationRemoved("k1", "com.kakao.talk", isClick = true, isGroupSummary = false, nowMs = 1_000L))
        assertFalse(tracker.hasArmedClick("com.kakao.talk", nowMs = 1_000L + KeywordMatcher.CLICK_TTL_MS + 1L))
        assertFalse(tracker.onAppEntered("com.kakao.talk", nowMs = 1_000L + KeywordMatcher.CLICK_TTL_MS + 1L))
    }

    @Test
    fun groupSummaryClickArmsOnlyWhenMatchedChildExists() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.kakao.talk")
        tracker.onNotificationPosted("child-match", "com.kakao.talk", listOf("제이"), listOf("제이"), watched)
        tracker.onNotificationPosted("child-other", "com.kakao.talk", listOf("영희"), listOf("제이"), watched)

        // Tapping the non-matching child does not arm.
        assertFalse(tracker.onNotificationRemoved("child-other", "com.kakao.talk", isClick = true, isGroupSummary = false, nowMs = 1_000L))
        // Tapping the group summary while a matched child is still tracked DOES arm.
        assertTrue(tracker.onNotificationRemoved("summary", "com.kakao.talk", isClick = true, isGroupSummary = true, nowMs = 2_000L))
        assertTrue(tracker.onAppEntered("com.kakao.talk", nowMs = 2_500L))
    }

    @Test
    fun foregroundClickActivatesSessionImmediately() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.instagram.android")
        tracker.onNotificationPosted("k1", "com.instagram.android", listOf("제이"), listOf("제이"), watched)
        assertTrue(tracker.onNotificationRemoved("k1", "com.instagram.android", isClick = true, isGroupSummary = false, nowMs = 1_000L))
        assertTrue(tracker.onForegroundClick("com.instagram.android", nowMs = 1_100L))
        assertTrue(tracker.isSessionActive("com.instagram.android"))
    }

    @Test
    fun unwatchedOrUpdatedNonMatchingNotificationsDoNotArm() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.twitter.android")
        tracker.onNotificationPosted("k1", "com.other.app", listOf("제이"), listOf("제이"), watched)
        assertFalse(tracker.onNotificationRemoved("k1", "com.other.app", isClick = true, isGroupSummary = false, nowMs = 1_000L))

        tracker.onNotificationPosted("k2", "com.twitter.android", listOf("제이"), listOf("제이"), watched)
        // Notification updated with non-matching text clears previous match.
        tracker.onNotificationPosted("k2", "com.twitter.android", listOf("광고"), listOf("제이"), watched)
        assertFalse(tracker.onNotificationRemoved("k2", "com.twitter.android", isClick = true, isGroupSummary = false, nowMs = 2_000L))
    }

    @Test
    fun deletedKeywordsAndDisabledArmingPreventOldMatchFromDimmingP2() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.twitter.android")
        tracker.onNotificationPosted("k1", "com.twitter.android", listOf("제이"), listOf("제이"), watched)

        // When keywords are deleted for a package, clearPackage invalidates matches and armed clicks.
        tracker.clearPackage("com.twitter.android", clearSession = true)
        assertFalse(tracker.onNotificationRemoved("k1", "com.twitter.android", isClick = true, isGroupSummary = false, nowMs = 1_000L, allowArming = false))
        assertFalse(tracker.hasArmedClick("com.twitter.android", nowMs = 1_500L))
    }

    @Test
    fun clickingFirstMatchingAlertKeepsSecondMatchingAlertPresentP3() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.twitter.android")
        tracker.onNotificationPosted("k1", "com.twitter.android", listOf("제이 첫째"), listOf("제이"), watched)
        tracker.onNotificationPosted("k2", "com.twitter.android", listOf("제이 둘째"), listOf("제이"), watched)

        assertTrue(tracker.onNotificationRemoved("k1", "com.twitter.android", isClick = true, isGroupSummary = false, nowMs = 1_000L))
        assertTrue(tracker.onAppEntered("com.twitter.android", nowMs = 1_200L))
        tracker.onAppLeft("com.sec.android.app.launcher")

        // Second notification was never tapped yet; tapping it later still arms and dims.
        assertTrue(tracker.onNotificationRemoved("k2", "com.twitter.android", isClick = true, isGroupSummary = false, nowMs = 2_000L))
        assertTrue(tracker.onAppEntered("com.twitter.android", nowMs = 2_200L))
    }

    @Test
    fun unrelatedGroupSummaryTapDoesNotBorrowOtherGroupMatchP4() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.kakao.talk")
        tracker.onNotificationPosted("child-a", "com.kakao.talk", listOf("일반 메시지"), listOf("제이"), watched, groupKey = "groupA")
        tracker.onNotificationPosted("child-b", "com.kakao.talk", listOf("제이 메시지"), listOf("제이"), watched, groupKey = "groupB")

        assertFalse(
            tracker.onNotificationRemoved(
                key = "summary-a",
                pkg = "com.kakao.talk",
                isClick = true,
                isGroupSummary = true,
                nowMs = 1_000L,
                groupKey = "groupA",
            ),
        )
        assertTrue(
            tracker.onNotificationRemoved(
                key = "summary-b",
                pkg = "com.kakao.talk",
                isClick = true,
                isGroupSummary = true,
                nowMs = 2_000L,
                groupKey = "groupB",
            ),
        )
    }

    @Test
    fun groupSummaryCanceledRaceStillArmsWhenSummaryClickedA11() {
        val tracker = KeywordClickTracker()
        val watched = setOf("com.kakao.talk")
        tracker.onNotificationPosted("child-b", "com.kakao.talk", listOf("제이 메시지"), listOf("제이"), watched, groupKey = "groupB")

        assertFalse(
            tracker.onNotificationRemoved(
                key = "child-b",
                pkg = "com.kakao.talk",
                isClick = false,
                isGroupSummary = false,
                nowMs = 1_000L,
                groupKey = "groupB",
                isGroupSummaryCanceled = true,
            ),
        )
        assertTrue(
            tracker.onNotificationRemoved(
                key = "summary-b",
                pkg = "com.kakao.talk",
                isClick = true,
                isGroupSummary = true,
                nowMs = 1_200L,
                groupKey = "groupB",
            ),
        )
    }

    @Test
    fun multiAppClicksStayIndependentAndClearPackagePreservesOtherAppSessionA8A9() {
        val tracker = KeywordClickTracker()
        val watched = setOf("app.a", "app.b")
        tracker.onNotificationPosted("ka", "app.a", listOf("제이"), listOf("제이"), watched)
        tracker.onNotificationPosted("kb", "app.b", listOf("제이"), listOf("제이"), watched)

        assertTrue(tracker.onNotificationRemoved("ka", "app.a", isClick = true, isGroupSummary = false, nowMs = 1_000L))
        assertTrue(tracker.onNotificationRemoved("kb", "app.b", isClick = true, isGroupSummary = false, nowMs = 1_100L))
        assertTrue(tracker.hasArmedClick("app.a", nowMs = 1_200L))
        assertTrue(tracker.hasArmedClick("app.b", nowMs = 1_200L))

        assertTrue(tracker.onAppEntered("app.a", nowMs = 1_300L))
        tracker.clearPackage("app.b", clearSession = true)
        assertTrue(tracker.isSessionActive("app.a"))

        // Listener restart clears pending notification matches without killing active foreground session.
        tracker.clearMatchesOnly()
        assertTrue(tracker.isSessionActive("app.a"))
    }
}
