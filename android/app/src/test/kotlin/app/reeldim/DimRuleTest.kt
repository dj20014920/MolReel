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

    @Test
    fun anAppSwitchedOffIsNotATarget() {
        val chosen = setOf("com.instagram.android", "com.google.android.youtube")
        val active = DimRule.activeTargets(chosen, off = setOf("com.instagram.android"))
        assertEquals(setOf("com.google.android.youtube"), active)
        assertEquals(Move.UNDIM, DimRule.onWindow("com.instagram.android", true, active, enabled = true))
        assertEquals(Move.DIM, DimRule.onWindow("com.google.android.youtube", true, active, enabled = true))
    }

    @Test
    fun nothingSwitchedOffMeansEveryChosenAppDims() =
        assertEquals(targets, DimRule.activeTargets(targets, off = emptySet()))

    @Test
    fun anOffSwitchForAnAppThatIsNotChosenAddsNothing() =
        assertEquals(targets, DimRule.activeTargets(targets, off = setOf("com.removed.app")))
}
