package app.reeldim.engine

sealed class ForegroundEvent {
    data class TargetEntry(val targetId: String) : ForegroundEvent()
    data object OtherApp : ForegroundEvent()
}

data class ForegroundTransition(
    val reported: String?,
    val pendingEntry: String?,
    val events: List<ForegroundEvent>,
)

/**
 * Pure foreground transition policy. One active session is the invariant, so entering a second target asks the
 * reducer to restore the first, then replays the new target's entry once the restore has finished.
 */
object ForegroundPolicy {
    fun transitions(
        reported: String?,
        pendingEntry: String?,
        front: String?,
        frontSince: Long,
        now: Long,
        targets: Set<String>,
        sessionTarget: String?,
        hasSession: Boolean,
        exitConfirmMs: Long,
    ): ForegroundTransition {
        if (front != null && front in targets) {
            if (reported != front) {
                val pending = if (hasSession && sessionTarget != null && sessionTarget != front) front else pendingEntry
                return ForegroundTransition(front, pending, listOf(ForegroundEvent.TargetEntry(front)))
            }
            if (pendingEntry == front && !hasSession) {
                return ForegroundTransition(front, null, listOf(ForegroundEvent.TargetEntry(front)))
            }
            return ForegroundTransition(reported, pendingEntry, emptyList())
        }
        // The shade comes and goes above an app without meaning "left"; systemui is filtered by the caller.
        if (front != null && front != reported && now - frontSince >= exitConfirmMs) {
            return ForegroundTransition(front, null, listOf(ForegroundEvent.OtherApp))
        }
        return ForegroundTransition(reported, pendingEntry, emptyList())
    }
}
