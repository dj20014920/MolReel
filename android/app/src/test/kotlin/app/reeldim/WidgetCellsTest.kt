package app.reeldim

import org.junit.Assert.assertEquals
import org.junit.Test

class WidgetCellsTest {
    private fun apps(n: Int) = (1..n).map { ChosenApp("pkg$it", "App $it") }

    @Test
    fun noAppsIsTheSwitchAndAddTiles() {
        assertEquals(listOf(WidgetCell.All) + List(3) { WidgetCell.Add }, WidgetCells.of(2, emptyList(), emptySet()))
        assertEquals(listOf(WidgetCell.All) + List(7) { WidgetCell.Add }, WidgetCells.of(4, emptyList(), emptySet()))
    }

    @Test
    fun appsFillAfterTheSwitchAndAddTilesFillTheRest() {
        val cells = WidgetCells.of(2, apps(2), emptySet())
        assertEquals(
            listOf(WidgetCell.All, WidgetCell.App("pkg1", "App 1", true), WidgetCell.App("pkg2", "App 2", true), WidgetCell.Add),
            cells,
        )
    }

    @Test
    fun moreAppsThanTilesAreLeftOutAndThereIsNoAddTile() {
        val cells = WidgetCells.of(2, apps(6), emptySet())
        assertEquals(4, cells.size)
        assertEquals(listOf("pkg1", "pkg2", "pkg3"), cells.filterIsInstance<WidgetCell.App>().map { it.id })
        assertEquals(8, WidgetCells.of(4, apps(20), emptySet()).size)
    }

    @Test
    fun aSwitchedOffAppIsShownOff() {
        val cells = WidgetCells.of(2, apps(2), off = setOf("pkg2")).filterIsInstance<WidgetCell.App>()
        assertEquals(listOf(true, false), cells.map { it.on })
    }

    @Test
    fun theMoonMarkerIsLeftOffTheName() {
        val cell = WidgetCells.of(2, listOf(ChosenApp("p", "Instagram 🌙")), emptySet())[1] as WidgetCell.App
        assertEquals("Instagram", cell.label)
    }

    @Test
    fun monogramIsTheFirstLetterOrAFallback() {
        assertEquals("I", WidgetCell.App("p", " instagram", true).monogram)
        assertEquals("?", WidgetCell.App("p", "  ", true).monogram)
        assertEquals("🌙", WidgetCell.App("p", "🌙x", true).monogram)
    }
}
