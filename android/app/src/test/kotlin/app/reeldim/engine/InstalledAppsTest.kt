package app.reeldim.engine

import org.junit.Assert.assertEquals
import org.junit.Test

class InstalledAppsTest {
    @Test
    fun ownPackageAndBlankRowsAreExcluded() {
        val rows = InstalledApps.visible(
            listOf(
                "app.reeldim" to "MolReel",
                "" to "Broken",
                "com.example.a" to " ",
                "com.example.b" to "Beta",
            ),
            ownPackage = "app.reeldim",
        )
        assertEquals(listOf("com.example.b"), rows.map { it.packageName })
    }

    @Test
    fun duplicatePackagesKeepTheFirstLabelAndSortByLabel() {
        val rows = InstalledApps.visible(
            listOf(
                "com.example.z" to "Zeta",
                "com.example.a" to "alpha",
                "com.example.a" to "duplicate",
                "com.example.b" to "Beta",
            ),
            ownPackage = "app.reeldim",
        )
        assertEquals(listOf("com.example.a", "com.example.b", "com.example.z"), rows.map { it.packageName })
        assertEquals(listOf("alpha", "Beta", "Zeta"), rows.map { it.label })
    }
}
