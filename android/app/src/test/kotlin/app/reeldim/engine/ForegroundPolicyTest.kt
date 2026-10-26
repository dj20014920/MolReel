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
        val first = ForegroundPolicy.transitions(null, null, a, 0, 0, targets, null, false, 500)
        assertEquals(listOf(ForegroundEvent.TargetEntry(a)), first.events)
        assertEquals(a, first.reported)

        val repeat = ForegroundPolicy.transitions(first.reported, first.pendingEntry, a, 0, 1_000, targets, null, false, 500)
        assertTrue(repeat.events.isEmpty())
    }

    @Test
    fun switchingTargetsRestoresFirstThenReplaysTheNewEntryOnce() {
        val switch = ForegroundPolicy.transitions(a, null, b, 1_000, 1_000, targets, a, hasSession = true, exitConfirmMs = 500)
        assertEquals(listOf(ForegroundEvent.TargetEntry(b)), switch.events)
        assertEquals(b, switch.pendingEntry)

        val stillRestoring = ForegroundPolicy.transitions(switch.reported, switch.pendingEntry, b, 1_000, 1_100, targets, a, hasSession = true, exitConfirmMs = 500)
        assertTrue(stillRestoring.events.isEmpty())
        assertEquals(b, stillRestoring.pendingEntry)

        val restored = ForegroundPolicy.transitions(stillRestoring.reported, stillRestoring.pendingEntry, b, 1_000, 1_200, targets, null, hasSession = false, exitConfirmMs = 500)
        assertEquals(listOf(ForegroundEvent.TargetEntry(b)), restored.events)
        assertEquals(null, restored.pendingEntry)

        val afterReplay = ForegroundPolicy.transitions(restored.reported, restored.pendingEntry, b, 1_000, 1_300, targets, b, hasSession = true, exitConfirmMs = 500)
        assertTrue(afterReplay.events.isEmpty())
    }

    @Test
    fun leavingToANonTargetNeedsTheConfirmationWindow() {
        val early = ForegroundPolicy.transitions(a, null, "com.example.other", 2_000, 2_100, targets, a, hasSession = true, exitConfirmMs = 500)
        assertTrue(early.events.isEmpty())
        assertEquals(a, early.reported)

        val confirmed = ForegroundPolicy.transitions(a, null, "com.example.other", 2_000, 2_500, targets, a, hasSession = true, exitConfirmMs = 500)
        assertEquals(listOf(ForegroundEvent.OtherApp), confirmed.events)
        assertEquals("com.example.other", confirmed.reported)
        assertEquals(null, confirmed.pendingEntry)
    }

    @Test
    fun pendingEntryIsClearedWhenTheUserLeavesBeforeRestoreFinishes() {
        val pending = ForegroundPolicy.transitions(a, b, "com.example.other", 3_000, 3_500, targets, a, hasSession = true, exitConfirmMs = 500)
        assertEquals(listOf(ForegroundEvent.OtherApp), pending.events)
        assertEquals(null, pending.pendingEntry)
    }

    @Test
    fun unknownForegroundDoesNothing() {
        val result = ForegroundPolicy.transitions(a, b, null, 0, 5_000, targets, a, hasSession = true, exitConfirmMs = 500)
        assertTrue(result.events.isEmpty())
        assertEquals(a, result.reported)
        assertEquals(b, result.pendingEntry)
    }
}
