package app.reeldim

enum class Move { DIM, UNDIM, KEEP }

/** What the line under the "dim automatically" switch says. */
enum class MasterNote { NORMAL, OFF, NO_APP_ON }

/** Pure decisions, so the rules are host-testable without a device. */
object DimRule {
    /**
     * Chosen apps that dim: the ones the user has not switched off, and that Pro (or the one free app) allows right now.
     * [order] is the user's app list; every route that switches an app on (the app, the widget) ends up here.
     */
    fun activeTargets(
        order: List<String>,
        off: Set<String>,
        pro: ProState,
        now: Long,
        awayIds: Set<String> = emptySet(),
        proOnlyIds: Set<String> = awayIds,
    ): Set<String> {
        val on = order.filter { it !in off }
        return on.filterTo(LinkedHashSet()) { pro.dims(on, it, now, awayIds, proOnlyIds) }
    }

    /**
     * The note under the master switch. The master switch and the per-app switches are independent: off wins, then
     * "nothing is switched on" (an app waiting for Pro still counts as switched on). An empty list says nothing special.
     */
    fun masterNote(enabled: Boolean, appIds: List<String>, off: Set<String>): MasterNote = when {
        !enabled -> MasterNote.OFF
        appIds.isNotEmpty() && appIds.all { it in off } -> MasterNote.NO_APP_ON
        else -> MasterNote.NORMAL
    }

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
