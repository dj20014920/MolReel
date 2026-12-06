package app.reeldim

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class DimDeciderTest {
    private val now = 1_800_000_000_000L

    @Test
    fun openModeDimsEvenAtHome() {
        val pro = ProState(owned = true, place = Place.HOME)
        assertTrue(
            DimDecider.shouldDim(
                enabled = true,
                activeIds = listOf("app.a"),
                appId = "app.a",
                mode = AppMode.OPEN,
                pro = pro,
                nowMs = now,
                proOnlyIds = emptySet(),
                keywordSessionActive = false,
            ),
        )
    }

    @Test
    fun awayModeSkipsAtHomeAndDimsAwayOrUnknown() {
        val homePro = ProState(owned = true, place = Place.HOME)
        val awayPro = ProState(owned = true, place = Place.AWAY)
        val unknownPro = ProState(owned = true, place = Place.UNKNOWN)
        val awayIds = setOf("app.a")

        assertFalse(DimDecider.shouldDim(true, listOf("app.a"), "app.a", AppMode.AWAY, homePro, now, awayIds, false))
        assertTrue(DimDecider.shouldDim(true, listOf("app.a"), "app.a", AppMode.AWAY, awayPro, now, awayIds, false))
        assertTrue(DimDecider.shouldDim(true, listOf("app.a"), "app.a", AppMode.AWAY, unknownPro, now, awayIds, false))
    }

    @Test
    fun keywordModeRequiresProAndIgnoresAtHome() {
        val homePro = ProState(owned = true, place = Place.HOME)
        val awayPro = ProState(owned = true, place = Place.AWAY)
        val unknownPro = ProState(owned = true, place = Place.UNKNOWN)
        val expiredAway = ProState(owned = false, place = Place.AWAY)
        val kwIds = setOf("app.kw")

        assertTrue(DimDecider.suppressKeywordAtHome(homePro, now))
        assertFalse(DimDecider.suppressKeywordAtHome(awayPro, now))
        assertFalse(DimDecider.suppressKeywordAtHome(expiredAway, now))

        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, homePro, now, kwIds, true))
        assertTrue(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, awayPro, now, kwIds, true))
        assertTrue(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, unknownPro, now, kwIds, true))
        // Without Pro, keyword mode NEVER dims even as the only active app.
        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, expiredAway, now, kwIds, true))
        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, awayPro, now, kwIds, false))
        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, awayPro, now, kwIds, true, hasKeywords = false))
    }

    @Test
    fun expiredProExcludesAwayAndKeywordAppsFromFreeTargetAndLocksThem() {
        val expiredWithStaleFree = ProState(owned = false, freeTargetId = "app.away")
        val on = listOf("app.away", "app.kw", "app.open", "app.open2")
        val proOnlyIds = setOf("app.away", "app.kw")

        assertEquals("app.open", expiredWithStaleFree.freeTarget(on, proOnlyIds))
        assertTrue(expiredWithStaleFree.locked(on, "app.away", now, proOnlyIds))
        assertTrue(expiredWithStaleFree.locked(on, "app.kw", now, proOnlyIds))
        assertFalse(expiredWithStaleFree.locked(on, "app.open", now, proOnlyIds))
        assertTrue(expiredWithStaleFree.locked(on, "app.open2", now, proOnlyIds))
        assertFalse(DimDecider.shouldDim(true, on, "app.away", AppMode.AWAY, expiredWithStaleFree, now, proOnlyIds, false))
        assertFalse(DimDecider.shouldDim(true, on, "app.kw", AppMode.KEYWORD, expiredWithStaleFree, now, proOnlyIds, true))
        assertTrue(DimDecider.shouldDim(true, on, "app.open", AppMode.OPEN, expiredWithStaleFree, now, proOnlyIds, false))
        assertNull(expiredWithStaleFree.freeTarget(listOf("app.away", "app.kw"), proOnlyIds))
        assertTrue(expiredWithStaleFree.gated(listOf("app.away", "app.kw"), "app.away", now, proOnlyIds))
        assertTrue(expiredWithStaleFree.gated(listOf("app.away", "app.kw"), "app.kw", now, proOnlyIds))
    }
}
