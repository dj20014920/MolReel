package app.reeldim.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class ForegroundPolicyTest {
    private val a = "com.example.a"
    private val b = "com.example.b"
    private val targets = setOf(a, b)

    @Test
    fun enteringATargetIsReportedOnce() {
        val first = ForegroundPolicy.transitions(null, a, 0, 0, targets, 500)
        assertEquals(listOf(ForegroundEvent.TargetEntry(a)), first.events)
        assertEquals(a, first.reported)

        val repeat = ForegroundPolicy.transitions(first.reported, a, 0, 1_000, targets, 500)
        assertTrue(repeat.events.isEmpty())
    }

    @Test
    fun eachNewTargetEntryIsReportedAndTheCoreOwnsTheSwitch() {
        val switch = ForegroundPolicy.transitions(a, b, 1_000, 1_000, targets, 500)
        assertEquals(listOf(ForegroundEvent.TargetEntry(b)), switch.events)
        assertEquals(b, switch.reported)

        val repeat = ForegroundPolicy.transitions(switch.reported, b, 1_000, 1_100, targets, 500)
        assertTrue(repeat.events.isEmpty())
    }

    @Test
    fun leavingToANonTargetNeedsTheConfirmationWindow() {
        val early = ForegroundPolicy.transitions(a, "com.example.other", 2_000, 2_100, targets, 500)
        assertTrue(early.events.isEmpty())
        assertEquals(a, early.reported)

        val confirmed = ForegroundPolicy.transitions(a, "com.example.other", 2_000, 2_500, targets, 500)
        assertEquals(listOf(ForegroundEvent.OtherApp), confirmed.events)
        assertEquals("com.example.other", confirmed.reported)
    }

    @Test
    fun unknownForegroundDoesNothing() {
        val result = ForegroundPolicy.transitions(a, null, 0, 5_000, targets, 500)
        assertTrue(result.events.isEmpty())
        assertEquals(a, result.reported)
    }
}
