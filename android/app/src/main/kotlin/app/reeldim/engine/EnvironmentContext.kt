package app.reeldim.engine

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.os.Build
import app.reeldim.core.INSTAGRAM_PACKAGE

/** Non-sensitive, installation-scoped build inputs used to qualify setup evidence. */
data class EnvironmentContext(
    val installationId: String,
    val osRelease: String,
    val osApi: Int,
    val osBuildId: String,
    val osBuildIncremental: String,
    val appVersionName: String,
    val appVersionCode: Long,
    val adapterVersion: Int,
    val instagramVersionName: String,
    val instagramVersionCode: Long,
) {
    /** Length-prefixing makes the key unambiguous without storing account or device identifiers. */
    fun key(): String = listOf(
        installationId,
        osRelease,
        osApi.toString(),
        osBuildId,
        osBuildIncremental,
        appVersionName,
        appVersionCode.toString(),
        adapterVersion.toString(),
        instagramVersionName,
        instagramVersionCode.toString(),
    ).joinToString(separator = "") { "${it.length}:$it" }
}

enum class EnvironmentObservation { FIRST_SEEN, MATCH, CHANGED, REVALIDATION_PENDING, LEGACY_UNVERIFIABLE, UNAVAILABLE }

/** Pure comparison policy so install/build changes are host-testable without Android package services. */
object EnvironmentContextPolicy {
    fun observe(
        previousInstallationId: String?,
        previousKey: String?,
        revalidationPending: Boolean,
        legacyEvidenceExists: Boolean,
        current: EnvironmentContext,
    ): EnvironmentObservation = when {
        previousInstallationId == null || previousKey == null ->
            if (legacyEvidenceExists) EnvironmentObservation.LEGACY_UNVERIFIABLE else EnvironmentObservation.FIRST_SEEN
        previousInstallationId != current.installationId || previousKey != current.key() -> EnvironmentObservation.CHANGED
        revalidationPending -> EnvironmentObservation.REVALIDATION_PENDING
        else -> EnvironmentObservation.MATCH
    }

    fun proofMatches(storedKey: String?, current: EnvironmentContext?): Boolean =
        current != null && storedKey != null && storedKey == current.key()

    fun evidenceMatches(
        storedKey: String?, current: EnvironmentContext?, storedGeneration: String?, currentGeneration: String?,
    ): Boolean = proofMatches(storedKey, current) && storedGeneration != null && storedGeneration == currentGeneration
}

object AndroidEnvironmentContext {
    /** Bump when notification classification or foreground-observation semantics change. */
    const val ADAPTER_VERSION = 3

    @Suppress("DEPRECATION")
    fun capture(context: Context, installationId: String): EnvironmentContext? = try {
        val app = context.packageManager.getPackageInfo(context.packageName, 0)
        val instagram = try {
            context.packageManager.getPackageInfo(INSTAGRAM_PACKAGE, 0)
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }
        val release = Build.VERSION.RELEASE
        val buildId = Build.ID
        val incremental = Build.VERSION.INCREMENTAL
        val appCode = app.longVersionCode
        if (release.isNullOrBlank() || buildId.isNullOrBlank() || incremental.isNullOrBlank() || appCode <= 0) {
            null
        } else {
            EnvironmentContext(
                installationId = installationId,
                osRelease = release,
                osApi = Build.VERSION.SDK_INT,
                osBuildId = buildId,
                osBuildIncremental = incremental,
                appVersionName = app.versionName.orEmpty(),
                appVersionCode = appCode,
                adapterVersion = ADAPTER_VERSION,
                instagramVersionName = instagram?.versionName ?: "NOT_INSTALLED",
                instagramVersionCode = instagram?.longVersionCode ?: -1L,
            )
        }
    } catch (_: PackageManager.NameNotFoundException) {
        null
    } catch (_: RuntimeException) {
        null
    }
}
