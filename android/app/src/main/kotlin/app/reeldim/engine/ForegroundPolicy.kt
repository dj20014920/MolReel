package app.reeldim.engine

sealed class ForegroundEvent {
    data class TargetEntry(val targetId: String) : ForegroundEvent()
    data object OtherApp : ForegroundEvent()
}

data class ForegroundTransition(
    val reported: String?,
    val events: List<ForegroundEvent>,
)

/**
 * Pure foreground transition policy. The reducer owns target-switch ordering (restore, then start the new target),
 * so this layer only reports "a selected app came to the front" and "another app stayed in front".
 */
object ForegroundPolicy {
    fun transitions(
        reported: String?,
        front: String?,
        frontSince: Long,
        now: Long,
        targets: Set<String>,
        exitConfirmMs: Long,
    ): ForegroundTransition {
        if (front != null && front in targets) {
            return if (reported != front) {
                ForegroundTransition(front, listOf(ForegroundEvent.TargetEntry(front)))
            } else {
                ForegroundTransition(reported, emptyList())
            }
        }
        // The shade comes and goes above an app without meaning "left"; systemui is filtered by the caller.
        if (front != null && front != reported && now - frontSince >= exitConfirmMs) {
            return ForegroundTransition(front, listOf(ForegroundEvent.OtherApp))
        }
        return ForegroundTransition(reported, emptyList())
    }
}
