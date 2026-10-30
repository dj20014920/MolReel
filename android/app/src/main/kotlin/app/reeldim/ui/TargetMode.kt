package app.reeldim.ui

import app.reeldim.core.Target

/** What dims one app. Each switch is independent and the same for every app, Instagram included. */
data class TargetTriggers(val notification: Boolean = false, val entry: Boolean = false) {
    val isEmpty: Boolean get() = !notification && !entry

    fun apply(target: Target): Target = target.copy(
        entry = entry,
        notification = notification,
        verifiedWording = false,
    )

    companion object {
        fun of(target: Target) = TargetTriggers(target.notification, target.entry)
    }
}
