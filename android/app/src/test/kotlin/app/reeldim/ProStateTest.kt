package app.reeldim

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Every case of the iPhone's ProTests.swift, on ints. */
class ProStateTest {
    private val day = 86_400_000L
    private val t0 = 1_800_000_000_000L

    private fun ids(n: Int) = (0 until n).map { "app$it" }

    @Test
    fun freeKeepsOnlyOneApp() {
        val pro = ProState()
        val on = listOf("a", "b", "c")
        assertTrue(pro.dims(on, "a", t0))
        assertFalse(pro.dims(on, "b", t0))
        assertTrue(pro.locked(on, "b", t0))
        assertFalse(pro.locked(on, "a", t0))
    }

    @Test
    fun freeAppCanBeChosenAndFallsBackWhenSwitchedOff() {
        val pro = ProState(freeTargetId = "b")
        assertTrue(pro.dims(listOf("a", "b"), "b", t0))
        assertFalse(pro.dims(listOf("a", "b"), "a", t0))
        assertTrue(pro.dims(listOf("a"), "a", t0))
    }

    /** The widget back door: whatever switches on a second app, the answer stays "leave it". */
    @Test
    fun switchingOnMoreAppsNeverUnlocksThem() {
        val on = ids(20)
        assertEquals(1, on.count { ProState().dims(on, it, t0) })
        assertEquals(1, DimRule.activeTargets(on, emptySet(), ProState(), t0).size)
    }

    @Test
    fun trialUnlocksForSevenDaysThenFallsBack() {
        val pro = ProState(trialStartedAt = t0)
        val on = listOf("a", "b")
        assertTrue(pro.dims(on, "b", t0))
        assertEquals(7, pro.trialDaysLeft(t0))
        assertEquals(1, pro.trialDaysLeft(t0 + 6 * day + 1))
        assertTrue(pro.dims(on, "b", t0 + 7 * day - 1))
        assertFalse(pro.dims(on, "b", t0 + 7 * day))
        assertNull(pro.trialDaysLeft(t0 + 7 * day))
        assertTrue(pro.dims(on, "a", t0 + 30 * day))
    }

    @Test
    fun settingTheClockBackDoesNotReopenTheTrial() {
        val pro = ProState(trialStartedAt = t0).seen(t0 + 8 * day)
        assertEquals(t0 + 8 * day, pro.latestSeenAt)
        assertFalse(pro.hasPro(t0 + day))
        assertNull(pro.trialDaysLeft(t0 + day))
    }

    @Test
    fun theClockMarkOnlyMovesWhenItIsWorthSaving() {
        val pro = ProState(latestSeenAt = t0)
        assertEquals(pro, pro.seen(t0 + 3_600_000L))
        assertNotEquals(pro, pro.seen(t0 + 3_600_001L))
    }

    @Test
    fun purchaseOutlivesTheTrial() {
        val pro = ProState(trialStartedAt = t0, owned = true)
        assertTrue(pro.hasPro(t0 + 400 * day))
        assertNull(pro.trialDaysLeft(t0))
    }

    @Test
    fun masterAndAppSwitchesStillWin() {
        val pro = ProState(owned = true)
        assertEquals(Move.UNDIM, DimRule.onWindow("a", true, DimRule.activeTargets(listOf("a"), emptySet(), pro, t0), enabled = false))
        assertEquals(Move.DIM, DimRule.onWindow("a", true, DimRule.activeTargets(listOf("a"), emptySet(), pro, t0), enabled = true))
        assertFalse(pro.dims(listOf("a"), "zz", t0))
        assertTrue(DimRule.activeTargets(listOf("a"), off = setOf("a"), pro = pro, now = t0).isEmpty())
    }

    @Test
    fun anAppWaitingForProIsGatedEvenWhileSwitchedOff() {
        val pro = ProState()
        assertTrue(pro.gated(listOf("a"), "b", t0))
        assertFalse(pro.gated(listOf("a"), "a", t0))
        assertFalse(pro.gated(emptyList(), "b", t0))
        assertFalse(ProState(owned = true).gated(listOf("a"), "b", t0))
    }

    @Test
    fun theTrialShowsItsNextChangeAtTheNextDayBoundary() {
        val pro = ProState(trialStartedAt = t0)
        assertEquals(t0 + day, pro.nextTrialChange(t0))
        assertEquals(t0 + 7 * day, pro.nextTrialChange(t0 + 6 * day + 5))
        assertNull(pro.nextTrialChange(t0 + 7 * day))
        assertNull(ProState().nextTrialChange(t0))
    }

    @Test
    fun oldFilesDecodeWithDefaults() {
        val pro = ProState.decode("""{"owned":true,"place":"mars"}""")
        assertTrue(pro.owned && pro.place == Place.UNKNOWN && pro.restoreOnArrive && !pro.muteOnLeave)
        assertEquals(ProState(), ProState.decode(null))
        assertEquals(ProState(), ProState.decode("not json"))
    }

    @Test
    fun encodeAndDecodeKeepEverything() {
        val pro = ProState(true, t0, t0 + 5, "x", true, true, false, Place.AWAY, 7, HomeEvent.LEFT_MUTED, t0 + 9)
        assertEquals(pro, ProState.decode(pro.encode()))
    }

    // Home mode

    private fun pro(awayOnly: Boolean = false, mute: Boolean = false) =
        ProState(owned = true, awayOnly = awayOnly, muteOnLeave = mute)

    @Test
    fun awayOnlyLeavesTheScreenAloneAtHomeOnly() {
        var p = pro(awayOnly = true)
        val on = listOf("a")
        assertTrue(p.dims(on, "a", t0)) // unknown place dims
        p = p.copy(place = Place.HOME)
        assertFalse(p.dims(on, "a", t0))
        p = p.copy(place = Place.AWAY)
        assertTrue(p.dims(on, "a", t0))
    }

    @Test
    fun awayOnlyNeedsPro() = assertTrue(ProState(awayOnly = true, place = Place.HOME).dims(listOf("a"), "a", t0))

    @Test
    fun proKeywordAppStaysActiveAtHomeWhileExpiredKeywordAppIsBlocked() {
        val on = listOf("kw")
        val awayIds = emptySet<String>()
        val proOnlyIds = setOf("kw")
        val proHome = ProState(owned = true, place = Place.HOME)
        val freeHome = ProState(owned = false, place = Place.HOME)

        assertTrue(proHome.dims(on, "kw", t0, awayIds, proOnlyIds))
        assertFalse(freeHome.dims(on, "kw", t0, awayIds, proOnlyIds))
        assertTrue(freeHome.gated(on, "kw", t0, proOnlyIds))
    }

    @Test
    fun leavingMutesAndArrivingRestores() {
        val left = pro(mute = true).leaveHome(volume = 9, now = t0)
        assertEquals(0, left.volume)
        assertTrue(left.state.place == Place.AWAY && left.state.savedVolume == 9 && left.state.lastEvent == HomeEvent.LEFT_MUTED)
        val back = left.state.arriveHome(volume = 0, now = t0 + 1)
        assertEquals(9, back.volume)
        assertTrue(back.state.place == Place.HOME && back.state.savedVolume == null && back.state.lastEvent == HomeEvent.ARRIVED_RESTORED)
    }

    @Test
    fun repeatedLeaveKeepsTheFirstVolume() {
        val first = pro(mute = true).leaveHome(9, t0)
        val again = first.state.leaveHome(0, t0 + 1)
        assertEquals(-1, again.volume)
        assertEquals(9, again.state.savedVolume)
        val back = again.state.arriveHome(0, t0 + 2)
        assertEquals(9, back.volume)
        assertEquals(-1, back.state.arriveHome(9, t0 + 3).volume)
    }

    @Test
    fun volumeRaisedOutsideIsLeftAlone() {
        val left = pro(mute = true).leaveHome(9, t0)
        val back = left.state.arriveHome(volume = 4, now = t0 + 1)
        assertEquals(-1, back.volume)
        assertTrue(back.state.savedVolume == null && back.state.lastEvent == HomeEvent.ARRIVED)
    }

    @Test
    fun muteOffOnlyRecordsThePlace() {
        val left = pro().leaveHome(9, t0)
        assertEquals(-1, left.volume)
        assertTrue(left.state.place == Place.AWAY && left.state.savedVolume == null && left.state.lastEvent == HomeEvent.LEFT)
        assertEquals(-1, left.state.arriveHome(9, t0 + 1).volume)
    }

    @Test
    fun alreadySilentIsNotTouchedOrRemembered() {
        val left = pro(mute = true).leaveHome(0, t0)
        assertEquals(-1, left.volume)
        assertNull(left.state.savedVolume)
    }

    @Test
    fun restoreOffForgetsTheVolume() {
        val left = pro(mute = true).copy(restoreOnArrive = false).leaveHome(9, t0)
        val back = left.state.arriveHome(0, t0 + 1)
        assertEquals(-1, back.volume)
        assertNull(back.state.savedVolume)
    }

    @Test
    fun withoutProLeavingDoesNotMuteButArrivingStillGivesTheVolumeBack() {
        var p = ProState(muteOnLeave = true)
        assertEquals(-1, p.leaveHome(9, t0).volume)
        p = p.copy(trialStartedAt = t0)
        val left = p.leaveHome(9, t0 + 1)
        assertEquals(0, left.volume)
        assertEquals(9, left.state.arriveHome(0, t0 + 8 * day).volume)
    }
}

/** The phone modes of "quiet when I go out" (the iPhone's LeaveModes, plus vibrate). Ringer: 0 silent, 1 vibrate, 2 normal. Filter: 1 all, 2 priority. */
class LeaveModeTest {
    private val t0 = 1_800_000_000_000L
    private fun pro(mode: LeaveMode, restore: Boolean = true) =
        ProState(owned = true, muteOnLeave = true, leaveMode = mode, restoreOnArrive = restore)

    @Test
    fun soundOnlyNeverTouchesThePhoneMode() {
        val s = pro(LeaveMode.SOUND).leavePhone(ringer = 2, filter = 1, now = t0)
        assertEquals(-1, s.ringer)
        assertEquals(-1, s.filter)
        assertNull(s.state.appliedMode)
    }

    @Test
    fun silentAndVibrateSetTheRingerAndRememberTheOldOne() {
        val silent = pro(LeaveMode.SILENT).leavePhone(2, 1, t0)
        assertEquals(0, silent.ringer)
        assertTrue(silent.state.appliedMode == LeaveMode.SILENT && silent.state.savedRinger == 2)
        assertEquals(HomeEvent.LEFT_SILENT, silent.state.leaveEvent())
        val vibrate = pro(LeaveMode.VIBRATE).leavePhone(2, 1, t0)
        assertEquals(1, vibrate.ringer)
        assertEquals(HomeEvent.LEFT_VIBRATE, vibrate.state.leaveEvent())
    }

    @Test
    fun dndSwitchesTheFilterOn() {
        val s = pro(LeaveMode.DND).leavePhone(2, 1, t0)
        assertEquals(2, s.filter)
        assertEquals(HomeEvent.LEFT_DND, s.state.leaveEvent())
    }

    @Test
    fun aPhoneAlreadyQuietIsLeftAloneAndNotRemembered() {
        assertNull(pro(LeaveMode.SILENT).leavePhone(0, 1, t0).state.appliedMode)
        assertNull(pro(LeaveMode.VIBRATE).leavePhone(1, 1, t0).state.appliedMode)
        assertNull(pro(LeaveMode.DND).leavePhone(2, 2, t0).state.appliedMode)
    }

    @Test
    fun arrivingPutsBackWhatMolReelChanged() {
        val left = pro(LeaveMode.VIBRATE).leavePhone(2, 1, t0).state
        val back = left.arrivePhone(ringer = 1, filter = 1)
        assertEquals(2, back.ringer)
        assertTrue(back.state.appliedMode == null && back.state.savedRinger == null)
        val dnd = pro(LeaveMode.DND).leavePhone(2, 1, t0).state.arrivePhone(ringer = 2, filter = 2)
        assertEquals(1, dnd.filter)
    }

    @Test
    fun aChangeTheUserMadeWhileOutIsLeftAlone() {
        val left = pro(LeaveMode.SILENT).leavePhone(2, 1, t0).state
        assertEquals(-1, left.arrivePhone(ringer = 1, filter = 1).ringer) // turned to vibrate by hand
        assertEquals(-1, left.arrivePhone(ringer = 2, filter = 1).ringer) // already back to normal
        val dnd = pro(LeaveMode.DND).leavePhone(2, 1, t0).state
        assertEquals(-1, dnd.arrivePhone(2, filter = 1).filter) // DND already switched off by hand
    }

    @Test
    fun repeatedLeaveKeepsTheFirstRingerMode() {
        val first = pro(LeaveMode.SILENT).leavePhone(2, 1, t0).state
        val again = first.leavePhone(ringer = 1, filter = 1, now = t0 + 1)
        assertEquals(2, again.state.savedRinger)
    }

    @Test
    fun restoreOffForgetsWithoutChanging() {
        val left = pro(LeaveMode.SILENT, restore = false).leavePhone(2, 1, t0).state
        val back = left.arrivePhone(0, 1)
        assertEquals(-1, back.ringer)
        assertNull(back.state.appliedMode)
    }

    @Test
    fun withoutProLeavingChangesNothingButArrivingStillPutsBack() {
        assertEquals(-1, ProState(muteOnLeave = true, leaveMode = LeaveMode.SILENT).leavePhone(2, 1, t0).ringer)
        val left = pro(LeaveMode.SILENT).leavePhone(2, 1, t0).state.copy(owned = false)
        assertEquals(2, left.arrivePhone(0, 1).ringer)
    }

    @Test
    fun oldFilesDefaultToSoundOnlyAndPhoneModesSurviveEncoding() {
        val old = ProState.decode("""{"muteOnLeave":true,"leaveMode":"loud"}""")
        assertTrue(old.muteOnLeave && old.leaveMode == LeaveMode.SOUND && old.appliedMode == null)
        val s = pro(LeaveMode.VIBRATE).leavePhone(2, 1, t0).state
        assertEquals(s, ProState.decode(s.encode()))
    }
}
