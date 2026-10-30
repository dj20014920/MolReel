package app.reeldim.core

import kotlin.math.abs

/**
 * RECOVERY_REQUIRED means a write's outcome could not be confirmed. Users could not tell what "pick a brightness"
 * asked of them, so the next reading decides instead: a field still at the value MolReel set → put the baseline
 * back; anything else (already back, never applied, or the user's own change) → keep it and end the session.
 * A failed restore lands here again and the next reading retries; it never blocks later dims.
 */
object RecoveryResolution {
    fun decide(state: RuntimeState, current: BrightnessReading?): EventKind? {
        val session = state.session ?: return null
        if (session.state != SessionState.RECOVERY_REQUIRED || current == null) return null
        val baseline = session.baseline ?: return EventKind.RecoveryDismissed
        val dim = state.journal.lastOrNull { it.sessionId == session.sessionId && it.type == OpType.DIM }?.patch
        val tol = Levels.tolerance(state.platform)
        val level = session.applied.level ?: dim?.level
        val mode = session.applied.mode ?: dim?.mode
        val levelStill = level != null && !Levels.userChangedLevel(current.level, level, baseline.level, state.platform) &&
            abs(current.level - baseline.level) > tol
        val modeStill = mode != null && baseline.mode != null && mode != baseline.mode && current.mode == mode
        return if (levelStill || modeStill) EventKind.ManualRestoreRequested else EventKind.RecoveryDismissed
    }

    /** An unfinished brightness check: is the screen still at the check's own dim? */
    fun checkStillDimmed(snapshot: BrightnessTestSnapshot, current: BrightnessReading?): Boolean {
        val original = snapshot.original
        val target = snapshot.targetLevel ?: return false
        if (current == null || original.mode == null || original.level <= target) return false
        return current == BrightnessReading(target, BrightnessMode.MANUAL)
    }
}
