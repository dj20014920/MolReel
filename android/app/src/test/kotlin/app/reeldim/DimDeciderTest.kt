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
                awayIds = emptySet(),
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
    fun keywordModeIgnoresAtHomeOnlyForProAndAllowsFreeExpiredUnknown() {
        val homePro = ProState(owned = true, place = Place.HOME)
        val awayPro = ProState(owned = true, place = Place.AWAY)
        val expiredHome = ProState(owned = false, place = Place.HOME)

        assertTrue(DimDecider.suppressKeywordAtHome(homePro, now))
        assertFalse(DimDecider.suppressKeywordAtHome(awayPro, now))
        assertFalse(DimDecider.suppressKeywordAtHome(expiredHome, now))

        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, homePro, now, emptySet(), true))
        assertTrue(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, awayPro, now, emptySet(), true))
        assertTrue(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, expiredHome, now, emptySet(), true))
        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, awayPro, now, emptySet(), false))
        assertFalse(DimDecider.shouldDim(true, listOf("app.kw"), "app.kw", AppMode.KEYWORD, awayPro, now, emptySet(), true, hasKeywords = false))
    }

    @Test
    fun expiredProExcludesAwayAppsFromFreeTargetAndLocksThem() {
        val expiredWithStaleFree = ProState(owned = false, freeTargetId = "app.away")
        val on = listOf("app.away", "app.open", "app.kw")
        val awayIds = setOf("app.away")

        assertEquals("app.open", expiredWithStaleFree.freeTarget(on, awayIds))
        assertTrue(expiredWithStaleFree.locked(on, "app.away", now, awayIds))
        assertFalse(expiredWithStaleFree.locked(on, "app.open", now, awayIds))
        assertTrue(expiredWithStaleFree.locked(on, "app.kw", now, awayIds))
        assertFalse(DimDecider.shouldDim(true, on, "app.away", AppMode.AWAY, expiredWithStaleFree, now, awayIds, false))
        assertNull(expiredWithStaleFree.freeTarget(listOf("app.away"), awayIds))
        assertTrue(expiredWithStaleFree.gated(listOf("app.away"), "app.away", now, awayIds))
    }
}
