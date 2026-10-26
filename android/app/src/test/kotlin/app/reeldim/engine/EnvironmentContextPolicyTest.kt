package app.reeldim.engine

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class EnvironmentContextPolicyTest {
    private val current = EnvironmentContext(
        installationId = "install-a",
        osRelease = "15",
        osApi = 35,
        osBuildId = "BP1A.250605.004",
        osBuildIncremental = "13144126",
        appVersionName = "1.0.1",
        appVersionCode = 5,
        adapterVersion = AndroidEnvironmentContext.ADAPTER_VERSION,
        instagramVersionName = "390.0.0.45.76",
        instagramVersionCode = 649000045,
    )

    @Test
    fun onlyTheSameInstallationAndCompleteEnvironmentMatches() {
        assertTrue(EnvironmentContextPolicy.proofMatches(current.key(), current))
        assertFalse(EnvironmentContextPolicy.proofMatches(null, current))
        assertFalse(EnvironmentContextPolicy.proofMatches(current.key(), null))
        listOf(
            current.copy(installationId = "install-b"),
            current.copy(osRelease = "16"),
            current.copy(osApi = 36),
            current.copy(osBuildId = "new-build"),
            current.copy(osBuildIncremental = "new-incremental"),
            current.copy(appVersionName = "1.0.2"),
            current.copy(appVersionCode = 6),
            current.copy(adapterVersion = current.adapterVersion + 1),
            current.copy(instagramVersionName = "391.0"),
            current.copy(instagramVersionCode = current.instagramVersionCode + 1),
        ).forEach { changed ->
            assertFalse("$changed", EnvironmentContextPolicy.proofMatches(current.key(), changed))
            assertTrue("$changed", changed.key() != current.key())
        }
    }

    @Test
    fun priorProofGenerationDoesNotBecomeValidAgainAfterEnvironmentRollback() {
        val priorGeneration = "revalidation-a"
        val currentGeneration = "revalidation-b"
        assertTrue(EnvironmentContextPolicy.evidenceMatches(current.key(), current, priorGeneration, priorGeneration))
        assertFalse(EnvironmentContextPolicy.evidenceMatches(current.key(), current, priorGeneration, currentGeneration))
        assertFalse(EnvironmentContextPolicy.evidenceMatches(null, current, currentGeneration, currentGeneration))
    }

    @Test
    fun observationDistinguishesFirstUseChangePendingAndUnverifiableLegacyEvidence() {
        assertEquals(
            EnvironmentObservation.FIRST_SEEN,
            EnvironmentContextPolicy.observe(null, null, false, false, current),
        )
        assertEquals(
            EnvironmentObservation.LEGACY_UNVERIFIABLE,
            EnvironmentContextPolicy.observe(null, null, false, true, current),
        )
        assertEquals(
            EnvironmentObservation.MATCH,
            EnvironmentContextPolicy.observe(current.installationId, current.key(), false, false, current),
        )
        assertEquals(
            EnvironmentObservation.REVALIDATION_PENDING,
            EnvironmentContextPolicy.observe(current.installationId, current.key(), true, false, current),
        )
        assertEquals(
            EnvironmentObservation.CHANGED,
            EnvironmentContextPolicy.observe(current.installationId, current.key(), false, true, current.copy(instagramVersionCode = 1)),
        )
        assertEquals(
            EnvironmentObservation.CHANGED,
            EnvironmentContextPolicy.observe("foreign-install", current.key(), false, false, current),
        )
    }
}
