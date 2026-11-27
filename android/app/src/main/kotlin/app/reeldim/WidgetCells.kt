package app.reeldim

/** One tile of the home screen widget. */
sealed interface WidgetCell {
    /** The all-apps switch ("ALL"). */
    data object All : WidgetCell

    /** A chosen app and whether its own switch is on; [locked] = it waits for Pro (the tile opens the paywall). */
    data class App(val id: String, val label: String, val on: Boolean, val locked: Boolean = false) : WidgetCell {
        /** First letter shown when the app's icon cannot be loaded (uninstalled). */
        val monogram: String
            get() = label.trim().let { if (it.isEmpty()) "?" else it.substring(0, it.offsetByCodePoints(0, 1)).uppercase() }
    }

    /** The "quiet when I go out" switch (last tile, Pro only) and the way the user chose to be quiet. */
    data class Away(val on: Boolean, val mode: LeaveMode, val locked: Boolean = false) : WidgetCell

    /** A tile the user left empty: nothing is drawn and nothing happens on a tap. */
    data object Empty : WidgetCell

    /** An empty slot that leads to the app picker. */
    data object Add : WidgetCell
}

/** Pure layout of the widget: two rows, only the number of columns changes with the size. */
object WidgetCells {
    /** The name carries a " 🌙" marker on the iPhone home screen; the tile is too small for it. */
    private const val MOON = " 🌙"

    /**
     * [away] is the user's chosen way and whether it is on; null (no Pro) leaves the going-out tile out unless the user
     * put it there by hand, then it is shown locked. [layout] says what each tile shows (default: all automatic).
     */
    fun of(
        columns: Int, apps: List<ChosenApp>, off: Set<String>, locked: Set<String> = emptySet(),
        away: Pair<LeaveMode, Boolean>? = null, layout: List<String> = WidgetLayout.DEFAULT,
    ): List<WidgetCell> = WidgetLayout.items(layout, columns * 2, apps.map { it.id }, quiet = away != null).map { code ->
        when {
            code == "all" -> WidgetCell.All
            code == "quiet" -> WidgetCell.Away(away?.second ?: false, away?.first ?: LeaveMode.SOUND, locked = away == null)
            code == "empty" -> WidgetCell.Empty
            code.startsWith("app:") -> apps.first { it.id == code.removePrefix("app:") }
                .let { WidgetCell.App(it.id, it.label.replace(MOON, ""), it.id !in off, it.id in locked) }
            else -> WidgetCell.Add
        }
    }
}
