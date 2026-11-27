package app.reeldim

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** Every case of the iPhone's WidgetLayoutTests.swift, as slot codes. */
class WidgetLayoutTest {
    private val apps = listOf("a", "b", "c", "d", "e", "f", "g", "h")
    private fun layout(vararg changes: Pair<Int, String>) = WidgetLayout.DEFAULT.toMutableList().apply { changes.forEach { (i, c) -> this[i] = c } }
    private val add = "add"

    @Test
    fun allAutomaticIsTodaysWidget() {
        assertEquals(listOf("all", "app:a", "app:b", add), WidgetLayout.items(WidgetLayout.DEFAULT, 4, listOf("a", "b"), quiet = false))
        assertEquals(listOf("all", "app:a", "app:b", "quiet"), WidgetLayout.items(WidgetLayout.DEFAULT, 4, apps, quiet = true))
        assertEquals(listOf("all", "app:a") + List(5) { add } + "quiet", WidgetLayout.items(WidgetLayout.DEFAULT, 8, listOf("a"), quiet = true))
        assertEquals(listOf("all") + List(7) { add }, WidgetLayout.items(WidgetLayout.DEFAULT, 8, emptyList(), quiet = false))
    }

    @Test
    fun chosenSlotsStayPutAndAutoFillsAroundThem() {
        val l = layout(0 to "app:c", 3 to "all")
        assertEquals(listOf("app:c", "app:a", "app:b", "all"), WidgetLayout.items(l, 4, apps, quiet = false))
    }

    @Test
    fun aRemovedAppBecomesAuto() =
        assertEquals(listOf("all", "app:a", add, add), WidgetLayout.items(layout(1 to "app:gone"), 4, listOf("a"), quiet = false))

    @Test
    fun aChosenQuietTileShowsWithoutProAndIsNotAddedTwiceWithPro() {
        val q = layout(1 to "quiet")
        val abc = listOf("a", "b", "c")
        assertEquals(listOf("all", "quiet", "app:a", "app:b"), WidgetLayout.items(q, 4, abc, quiet = false))
        assertEquals(listOf("all", "quiet", "app:a", "app:b"), WidgetLayout.items(q, 4, abc, quiet = true))
    }

    @Test
    fun nothingAutomaticLeftForcesNoTilesAndAllowsDuplicates() {
        val l = listOf("app:a", "app:a", "empty", "add", "all", "quiet", "empty", "empty")
        assertEquals(listOf("app:a", "app:a", "empty", add), WidgetLayout.items(l, 4, apps, quiet = true))
    }

    @Test
    fun damagedInputReadsAsTheDefault() {
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.clean(listOf("all", "nope")))
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.clean(List(8) { "wat" }))
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.clean(null))
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.decode("not json"))
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.decode("""["all"]"""))
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.decode(null))
        assertEquals(WidgetLayout.DEFAULT, WidgetLayout.decode("""["auto","auto","auto","auto","auto","auto","auto","app:"]"""))
    }

    @Test
    fun perWidgetOverridesFollowTheBaseWhereNotSet() {
        val base = layout(0 to "app:b")
        val over = List(8) { "follow" }.toMutableList().also { it[1] = "empty" }
        assertEquals(listOf("app:b", "empty", "auto", "auto", "auto", "auto", "auto", "auto"), WidgetLayout.overlaid(base, over))
        assertEquals(base, WidgetLayout.overlaid(base, listOf("all")))
        assertEquals(base, WidgetLayout.overlaid(base, null))
        assertEquals(base, WidgetLayout.overlaid(base, List(8) { "wat" }))
    }

    @Test
    fun storedTextRoundTripsAndADamagedOverrideIsIgnored() {
        val base = layout(0 to "app:b", 5 to "quiet")
        assertEquals(base, WidgetLayout.decode(WidgetLayout.encode(base)))
        val over = List(8) { "follow" }.toMutableList().also { it[2] = "all" }
        assertEquals(over, WidgetLayout.decodeOverride(WidgetLayout.encode(over)))
        assertNull(WidgetLayout.decodeOverride("garbage"))
        assertNull(WidgetLayout.decodeOverride(null))
        assertTrue(WidgetLayout.isDefault(WidgetLayout.DEFAULT) && !WidgetLayout.isDefault(base))
    }
}
