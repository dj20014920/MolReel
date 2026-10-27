package app.reeldim.ui

import app.reeldim.R
import app.reeldim.core.Target

/** One atomic choice; switching modes cannot leave conflicting flags behind. */
enum class TargetMode(val title: Int) {
    NOTIFICATION(R.string.targets_notification), ENTRY(R.string.targets_entry),
    BOTH(R.string.targets_mode_both), LEGACY(R.string.targets_verified), OFF(R.string.targets_mode_none);

    fun apply(target: Target): Target = target.copy(
        entry = this == ENTRY || this == BOTH,
        notification = this == NOTIFICATION || this == BOTH,
        verifiedWording = this == LEGACY,
    )

    companion object {
        fun of(target: Target): TargetMode = when {
            target.verifiedWording -> LEGACY
            target.entry && target.notification -> BOTH
            target.entry -> ENTRY
            target.notification -> NOTIFICATION
            else -> OFF
        }
    }
}
