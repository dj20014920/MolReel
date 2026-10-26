package app.reeldim.engine

import android.content.Context
import android.content.Intent

/** One launchable app the user can select as a dim target. */
data class InstalledApp(val packageName: String, val label: String)

/**
 * Launcher apps only. The manifest declares a MAIN/LAUNCHER <queries> intent, so this works on Android 11+
 * without QUERY_ALL_PACKAGES and without reading any app data.
 */
object InstalledApps {
    fun launcherApps(context: Context): List<InstalledApp> {
        val manager = context.packageManager
        val intent = Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER)
        val resolved = try {
            manager.queryIntentActivities(intent, 0)
        } catch (_: RuntimeException) {
            return emptyList()
        }
        return visible(
            resolved.map { it.activityInfo.packageName to it.loadLabel(manager).toString() },
            context.packageName,
        )
    }

    /** Pure filter so the ordering/dedup rules are host-testable. */
    internal fun visible(entries: List<Pair<String, String>>, ownPackage: String): List<InstalledApp> =
        entries.asSequence()
            .filter { (packageName, label) -> packageName.isNotBlank() && packageName != ownPackage && label.isNotBlank() }
            .map { (packageName, label) -> InstalledApp(packageName, label) }
            .distinctBy { it.packageName }
            .sortedWith(compareBy({ it.label.lowercase() }, { it.packageName }))
            .toList()
}
