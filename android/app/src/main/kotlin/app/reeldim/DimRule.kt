package app.reeldim

enum class Move { DIM, UNDIM, KEEP }

/** Pure decisions, so the rules are host-testable without a device. */
object DimRule {
    /** Chosen apps that dim: the ones the user has not switched off (in the app or on the widget). */
    fun activeTargets(chosen: Set<String>, off: Set<String>): Set<String> = chosen - off

    /**
     * What a newly shown window means. Only a full app screen (an activity) switches apps; the shade, keyboards,
     * pop-ups and other apps' floating bubbles are not activities and leave the current state alone.
     */
    fun onWindow(pkg: String, isActivity: Boolean, targets: Set<String>, enabled: Boolean): Move = when {
        !isActivity -> Move.KEEP
        pkg in targets && enabled -> Move.DIM
        else -> Move.UNDIM
    }

    /**
     * Window brightness to hold (0–1, the system setting divided by its maximum, usually 255), or null when the
     * screen is already at or below it, or its brightness is unknown: never make the screen brighter than the user had it.
     */
    fun level(currentRaw: Int?, maxRaw: Int, strengthPercent: Int): Float? {
        val target = strengthPercent.coerceIn(1, 100) / 100f
        val current = (currentRaw ?: return null).coerceIn(0, maxRaw) / maxRaw.coerceAtLeast(1).toFloat()
        return if (current <= target) null else target
    }
}
