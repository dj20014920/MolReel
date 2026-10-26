package app.reeldim.notify

import app.reeldim.core.*
import org.junit.Assert.*
import org.junit.Test

class SenderSelectionTest {
    private val secret = ByteArray(32) { it.toByte() }
    private fun identity(key: String? = "provider-person-1", label: String? = "Jay", group: Boolean? = false,
                         summary: Boolean = false, title: String? = label, people: List<Pair<String?, String?>>? = null) =
        SenderPolicy.identity(true, summary, group, null, title, people ?: listOf(key to label), secret)
    private val selected = SenderIdentity("a".repeat(64), "Jay")
    private val selection = SenderSelection(true, selected, "new")

    @Test fun stableKeyIsLocallyKeyedAndNeverRaw() {
        val first = identity()!!
        assertEquals(first, identity())
        assertEquals(64, first.digest.length)
        assertFalse(first.digest.contains("provider-person"))
        val differentDevice = SenderPolicy.identity(true, false, false, null, "Jay", listOf("provider-person-1" to "Jay"), ByteArray(32) { 7 })
        assertNotEquals(first, differentDevice)
    }

    @Test fun duplicateDisplayNamesRemainDifferentPeople() {
        val first = identity()!!
        val other = identity("provider-person-2")!!
        assertNotEquals(first.digest, other.digest)
        assertFalse(SenderPolicy.permits(SenderSelection(true, first, "new"), SenderEvidence(other, "new")))
    }

    @Test fun missingIdentityGroupsMixedSendersAndNameKeysFailClosed() {
        assertNull(identity(key = null))
        assertNull(identity(key = "Jay"))
        assertNull(identity(group = null))
        assertNull(identity(group = true))
        assertNull(identity(summary = true))
        assertNull(identity(title = "A group"))
        assertNull(identity(people = listOf("1" to "Jay", "2" to "Jay")))
        assertNull(identity(people = listOf("1" to "Jay", null to null)))
        assertNull(identity(label = "Jay\nGroup"))
        assertNull(SenderPolicy.identity(false, false, false, null, "Jay", listOf("1" to "Jay"), secret))
        assertNull(SenderPolicy.identity(true, false, false, "Group", "Jay", listOf("1" to "Jay"), secret))
    }

    @Test fun positiveNegativeOrdinaryDmAndUnknownControls() {
        val good = SenderEvidence(selected, "new")
        assertEquals(Classification.REEL_SHARE, SenderPolicy.classification(Classification.REEL_SHARE, selection, good))
        assertEquals(Classification.NON_REEL, SenderPolicy.classification(Classification.NON_REEL, selection, good))
        for (evidence in listOf(null, SenderEvidence(null, "new"), SenderEvidence(selected.copy(digest = "b".repeat(64)), "new"))) {
            assertEquals(Classification.UNKNOWN, SenderPolicy.classification(Classification.REEL_SHARE, selection, evidence))
        }
        assertFalse(SenderPolicy.permits(selection.copy(sender = null), good))
    }

    @Test fun renameOldGenerationAndGenericCallsCannotAuthorizeSelectedOnly() {
        assertFalse(SenderPolicy.permits(selection, SenderEvidence(selected.copy(label = "Renamed"), "new")))
        assertFalse(SenderPolicy.permits(selection, SenderEvidence(selected, "old")))
        assertFalse(SenderPolicy.permits(selection, null))
        assertTrue(SenderPolicy.permits(selection.copy(selectedOnly = false), null)) // MVP1 default
        assertFalse(SenderPolicy.permits(selection.copy(selectedOnly = false), SenderEvidence(selected, "old")))
    }

    @Test fun adapterDecisionReachesRealCoreCandidateAndClickContract() {
        fun afterClick(sender: SenderIdentity?, original: Classification): RuntimeState {
            var state = RuntimeState(Platform.ANDROID, "install", "boot", readiness = Readiness.READY)
            fun apply(kind: EventKind, at: Long) { state = reduce(state, Event(kind, at, "boot", "install")).state }
            val classified = SenderPolicy.classification(original, selection, SenderEvidence(sender, "new"))
            apply(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "key", Int.MIN_VALUE, classified, false)), 1)
            apply(EventKind.NotificationRemoved("key", Int.MIN_VALUE, RemovalReason.CLICK), 2)
            apply(EventKind.InstagramEntryObserved, 3)
            return state
        }
        assertEquals(SessionState.PREPARING, afterClick(selected, Classification.REEL_SHARE).session?.state)
        assertNull(afterClick(selected.copy(digest = "b".repeat(64)), Classification.REEL_SHARE).session)
        assertNull(afterClick(null, Classification.REEL_SHARE).session)
        assertNull(afterClick(selected, Classification.NON_REEL).session)
    }
}
