package app.reeldim

/** One tile of the home screen widget. */
sealed interface WidgetCell {
    /** The all-apps switch ("ALL"). */
    data object All : WidgetCell

    /** A chosen app and whether its own switch is on. */
    data class App(val id: String, val label: String, val on: Boolean) : WidgetCell {
        /** First letter shown when the app's icon cannot be loaded (uninstalled). */
        val monogram: String
            get() = label.trim().let { if (it.isEmpty()) "?" else it.substring(0, it.offsetByCodePoints(0, 1)).uppercase() }
    }

    /** An empty slot that leads to the app picker. */
    data object Add : WidgetCell
}

/** Pure layout of the widget: two rows, only the number of columns changes with the size. */
object WidgetCells {
    /** The name carries a " 🌙" marker on the iPhone home screen; the tile is too small for it. */
    private const val MOON = " 🌙"

    fun of(columns: Int, apps: List<ChosenApp>, off: Set<String>): List<WidgetCell> {
        val total = columns * 2
        val shown = apps.take(total - 1).map { WidgetCell.App(it.id, it.label.replace(MOON, ""), it.id !in off) }
        return listOf<WidgetCell>(WidgetCell.All) + shown + List(total - 1 - shown.size) { WidgetCell.Add }
    }
}
