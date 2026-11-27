package app.reeldim

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class DimRuleTest {
    private val targets = setOf("com.instagram.android")

    @Test
    fun chosenAppScreenDims() =
        assertEquals(Move.DIM, DimRule.onWindow("com.instagram.android", true, targets, enabled = true))

    @Test
    fun chosenAppWhileTurnedOffDoesNotDim() =
        assertEquals(Move.UNDIM, DimRule.onWindow("com.instagram.android", true, targets, enabled = false))

    @Test
    fun anyOtherAppScreenUndims() =
        assertEquals(Move.UNDIM, DimRule.onWindow("com.sec.android.app.launcher", true, targets, enabled = true))

    @Test
    fun shadeKeyboardAndPopupsKeepTheCurrentState() {
        assertEquals(Move.KEEP, DimRule.onWindow("com.android.systemui", false, targets, enabled = true))
        assertEquals(Move.KEEP, DimRule.onWindow("com.instagram.android", false, targets, enabled = true))
    }

    @Test
    fun levelIsTheStrengthOnTheSystemScale() = assertEquals(0.15f, DimRule.level(120, 255, 15)!!, 0.0001f)

    @Test
    fun aLargerSettingScaleIsReadAsAFraction() {
        // Some phones keep the setting on 0–2047; 300 there is darker than 15 %.
        assertNull(DimRule.level(300, 2047, 15))
        assertEquals(0.15f, DimRule.level(1500, 2047, 15)!!, 0.0001f)
    }

    @Test
    fun neverBrightensAScreenThatIsAlreadyDarker() {
        assertNull(DimRule.level(38, 255, 15))
        assertNull(DimRule.level(10, 255, 15))
    }

    @Test
    fun unknownBrightnessIsLeftAlone() = assertNull(DimRule.level(null, 255, 15))

    private val pro = ProState(owned = true)
    private val now = 1_800_000_000_000L

    @Test
    fun anAppSwitchedOffIsNotATarget() {
        val chosen = listOf("com.instagram.android", "com.google.android.youtube")
        val active = DimRule.activeTargets(chosen, off = setOf("com.instagram.android"), pro = pro, now = now)
        assertEquals(setOf("com.google.android.youtube"), active)
        assertEquals(Move.UNDIM, DimRule.onWindow("com.instagram.android", true, active, enabled = true))
        assertEquals(Move.DIM, DimRule.onWindow("com.google.android.youtube", true, active, enabled = true))
    }

    @Test
    fun nothingSwitchedOffMeansEveryChosenAppDims() =
        assertEquals(targets, DimRule.activeTargets(targets.toList(), off = emptySet(), pro = pro, now = now))

    @Test
    fun anOffSwitchForAnAppThatIsNotChosenAddsNothing() =
        assertEquals(targets, DimRule.activeTargets(targets.toList(), off = setOf("com.removed.app"), pro = pro, now = now))

    @Test
    fun masterOffWinsOverEverythingElse() {
        assertEquals(MasterNote.OFF, DimRule.masterNote(false, listOf("a", "b"), emptySet()))
        assertEquals(MasterNote.OFF, DimRule.masterNote(false, listOf("a"), setOf("a")))
        assertEquals(MasterNote.OFF, DimRule.masterNote(false, emptyList(), emptySet()))
    }

    @Test
    fun masterOnWithEveryAppSwitchedOffSaysNoAppIsOn() {
        assertEquals(MasterNote.NO_APP_ON, DimRule.masterNote(true, listOf("a", "b"), setOf("a", "b")))
        // An off switch for an app that is no longer in the list does not count.
        assertEquals(MasterNote.NO_APP_ON, DimRule.masterNote(true, listOf("a"), setOf("a", "gone")))
    }

    @Test
    fun masterOnWithSomeAppOnOrNoAppsAtAllIsNormal() {
        assertEquals(MasterNote.NORMAL, DimRule.masterNote(true, listOf("a", "b"), setOf("a")))
        assertEquals(MasterNote.NORMAL, DimRule.masterNote(true, listOf("a"), emptySet()))
        assertEquals(MasterNote.NORMAL, DimRule.masterNote(true, emptyList(), emptySet()))
    }
}
