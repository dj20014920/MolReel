package app.reeldim.core

import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Assert.assertThrows
import org.junit.Test
import java.io.File

private val repoRoot = File(System.getProperty("reeldim.repoRoot") ?: "../..")
private fun json(relative: String) = JSONObject(File(repoRoot, relative).readText())

class ScenarioTest {
    /** Every shared scenario; the replay file is compared byte-for-byte with the Swift run (TC-SYS-010). */
    @Test
    fun allScenariosPassAndReplayIsWritten() {
        val all = ScenarioRunner.loadAll(File(repoRoot, "contracts/scenarios"))
        assertTrue(all.size >= 100)
        val lines = mutableListOf<String>()
        val failed = mutableListOf<String>()
        for (spec in all) {
            val r = ScenarioRunner.run(spec)
            lines += "SCENARIO ${r.id} ${if (r.passed) "PASS" else "FAIL"} ${hex(fnv1a64(r.trace.joinToString("\n")))}"
            r.failures.forEach { lines += "  - $it" }
            if (!r.passed) failed += "${r.id}\n${r.failures.joinToString("\n")}\n${r.trace.joinToString("\n")}"
        }
        lines += "TOTAL ${all.size} FAILED ${failed.size}"
        writeReplay("scenarios.txt", lines)
        assertTrue(failed.joinToString("\n\n"), failed.isEmpty())
    }
}

class PropertyTest {
    /** 10 000 seeded histories (02 §4); same generator and digest as `reeldim-replay fuzz 1 10000`. */
    @Test
    fun invariantsHoldOnRandomHistories() {
        val lines = mutableListOf<String>()
        val violations = mutableListOf<String>()
        val coverage = sortedMapOf<String, Int>()
        var combined = FNV_OFFSET
        var steps = 0
        for (seed in 1L..10_000L) {
            val o = fuzzHistory(seed)
            lines += "SEED $seed ${hex(o.digest)} ${o.steps}"
            combined = fnv1a64(hex(o.digest), combined)
            steps += o.steps
            violations += o.violations
            o.transitions.forEach { coverage[it] = (coverage[it] ?: 0) + 1 }
        }
        coverage.forEach { (t, n) -> lines += "TRANSITION $t $n" }
        violations.take(50).forEach { lines += "VIOLATION $it" }
        lines += "FUZZ histories=10000 reducerSteps=$steps violations=${violations.size} digest=${hex(combined)}"
        writeReplay("fuzz.txt", lines)
        assertTrue(violations.take(20).joinToString("\n"), violations.isEmpty())
    }

    /** INV-01: with no entry or click in the history there is never an OS write. */
    @Test
    fun notificationsAloneNeverWrite() {
        val violations = (1L..2_000L).flatMap { fuzzHistory(it, notificationsOnly = true).violations }
        assertTrue(violations.take(20).joinToString("\n"), violations.isEmpty())
    }
}

class DefaultConfigTest {
    /** TC-CFG-001: the shipped defaults equal the confirmed values in 03_default_config.json. */
    @Test
    fun defaultsMatchConfigFile() {
        val c = json("03_default_config.json")
        val ios = c.getJSONObject("ios")
        val android = c.getJSONObject("android")
        val settings = Settings()
        val tuning = Tuning()
        assertEquals(c.getBoolean("enabled"), settings.enabled)
        assertEquals(c.getDouble("targetBrightness"), settings.targetBrightness, 0.0)
        assertEquals("ON_INSTAGRAM_EXIT", c.getString("restorePolicy"))
        assertTrue(c.isNull("scheduledRestoreAfterMs"))
        assertEquals(ios.getInt("notificationValidityMs"), settings.iosValidityMs)
        assertEquals(android.getLong("entryConfirmationTimeoutMs"), tuning.entryConfirmationTimeoutMs)
        assertEquals(android.getLong("foregroundObservationMaxAgeMs"), tuning.foregroundObservationMaxAgeMs)
        assertEquals(c.getLong("operationResultTimeoutMs"), tuning.operationResultTimeoutMs)
        assertEquals(android.getInt("systemSettingsTargetRaw"), Levels.target(settings, Platform.ANDROID))
        assertEquals(android.getInt("ownershipToleranceNativeSteps"), Levels.tolerance(Platform.ANDROID))
        assertEquals(Math.round(ios.getDouble("ownershipToleranceNormalized") * 10_000).toInt(), Levels.tolerance(Platform.IOS))
        assertFalse(android.getBoolean("applyIosCandidateExpiry"))
        assertEquals(android.getBoolean("temporaryManualConsentDefault"), settings.androidTemporaryManualConsent)
        val v = c.getJSONObject("settingsValidation")
        assertEquals(v.getDouble("targetBrightnessMin"), SettingsValidation.TARGET_MIN, 0.0)
        assertEquals(v.getDouble("targetBrightnessMax"), SettingsValidation.TARGET_MAX, 0.0)
        assertEquals(v.getDouble("iosValidityMsMax"), SettingsValidation.IOS_VALIDITY_MAX_MS, 0.0)
        val fresh = RuntimeState(Platform.ANDROID, "i", "e")
        assertEquals(Readiness.NEEDS_SETUP, fresh.readiness)
        assertFalse(fresh.effectiveEnabled)
    }

    @Test
    fun targetLevels() {
        assertEquals(1500, Levels.target(Settings(), Platform.IOS))
        assertEquals(38, Levels.target(Settings(), Platform.ANDROID))
        assertEquals(3, Levels.target(Settings(targetBrightness = 0.01), Platform.ANDROID))
        assertEquals(255, Levels.target(Settings(targetBrightness = 1.0), Platform.ANDROID))
    }

    @Test
    fun settingsValidation() {
        listOf(Double.NaN, -0.1, 0.0, 0.009, 1.0001, Double.POSITIVE_INFINITY).forEach {
            assertTrue("$it", SettingsValidation.problems(SettingsPatch(targetBrightness = it)).isNotEmpty())
        }
        listOf(0.01, 0.15, 1.0).forEach { assertTrue(SettingsValidation.problems(SettingsPatch(targetBrightness = it)).isEmpty()) }
        listOf(-1.0, 1.5, 300_001.0, Double.NaN).forEach {
            assertTrue("$it", SettingsValidation.problems(SettingsPatch(iosValidityMs = it)).isNotEmpty())
        }
    }
}

class ReducerParityRegressionTest {
    private fun notification(generation: Int, classification: Classification) =
        NotificationInfo(INSTAGRAM_PACKAGE, true, "candidate-key", generation, classification, false)

    @Test
    fun notificationGenerationsAreOpaqueAndLatestClassificationWins() {
        val initial = RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
        val accepted = reduce(initial, Event(EventKind.NotificationUpdated(notification(2, Classification.REEL_SHARE)), 1, "boot-1", "device-A"))
        val nonReel = reduce(accepted.state, Event(EventKind.NotificationUpdated(notification(1, Classification.NON_REEL)), 2, "boot-1", "device-A"))
        assertTrue(nonReel.state.androidCandidates.isEmpty())

        val latest = reduce(nonReel.state, Event(EventKind.NotificationUpdated(notification(-17, Classification.REEL_SHARE)), 3, "boot-1", "device-A"))
        assertEquals(-17, latest.state.androidCandidates.single().generation)
        val staleClick = reduce(latest.state, Event(EventKind.NotificationRemoved("candidate-key", 2, RemovalReason.CLICK), 4, "boot-1", "device-A"))
        assertTrue(staleClick.state.androidCandidates.isEmpty())
        assertNull(staleClick.state.session)

        val reposted = reduce(staleClick.state, Event(EventKind.NotificationUpdated(notification(-17, Classification.REEL_SHARE)), 5, "boot-1", "device-A"))
        val clicked = reduce(reposted.state, Event(EventKind.NotificationRemoved("candidate-key", -17, RemovalReason.CLICK), 6, "boot-1", "device-A"))
        assertEquals(SessionState.WAITING_ENTRY, clicked.state.session?.state)
    }

    @Test
    fun invalidVerifiedObservationMovesIssuedOperationToRecoveryWithoutClaimingOwnership() {
        val harness = Harness(
            RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null),
            SimDevice(153, BrightnessMode.MANUAL),
        )
        harness.policy.dimWrite = WriteOutcome.HOLD
        harness.dispatch(EventKind.NotificationUpdated(notification(1, Classification.REEL_SHARE)), at = 1)
        harness.dispatch(EventKind.NotificationRemoved("candidate-key", 1, RemovalReason.CLICK), at = 2)
        harness.dispatch(EventKind.InstagramEntryObserved, at = 3)
        val opId = requireNotNull(harness.state.session?.opId)

        harness.dispatch(EventKind.OperationVerified(opId, BrightnessReading(256, BrightnessMode.MANUAL)), at = 4)

        assertEquals(SessionState.RECOVERY_REQUIRED, harness.state.session?.state)
        assertEquals(OpPhase.INDETERMINATE, harness.state.journal.first { it.opId == opId }.phase)
        assertNull(harness.state.journal.first { it.opId == opId }.observed)
        assertFalse(harness.state.session?.own?.level ?: true)
        assertFalse(harness.state.session?.own?.mode ?: true)
        assertTrue(harness.commands.filterIsInstance<Command.RecordDiagnostic>()
            .any { it.code == "OPERATION_RESULT_INVALID_OBSERVATION" })
    }
}

class ClassifierTest {
    private fun templates(verifiedOnly: Boolean): List<ReelTemplate> {
        val a = json("fixtures/notification_templates.json").getJSONArray("templates")
        return (0 until a.length()).map { a.getJSONObject(it) }
            .map { ReelTemplate(it.getString("id"), it.getString("language"), it.getString("pattern"), it.getBoolean("verified")) }
            .filter { !verifiedOnly || it.verified }
    }

    @Test
    fun noTemplateIsVerifiedYet() {
        assertTrue("G0 has not recorded real notifications", templates(verifiedOnly = true).isEmpty())
    }

    @Test
    fun sharedFixtures() {
        val cases = json("fixtures/classifier_cases.json").getJSONArray("cases")
        val failures = mutableListOf<String>()
        for (i in 0 until cases.length()) {
            val c = cases.getJSONObject(i)
            val classifier = Classifier(templates(c.optBoolean("verifiedOnly", false)))
            val messages = c.optJSONArray("messages")?.let { a -> (0 until a.length()).map { a.getString(it) } } ?: emptyList()
            val content = NotificationContent(
                packageName = c.optString("packageName", INSTAGRAM_PACKAGE),
                personalProfile = c.optBoolean("personalProfile", true),
                isGroupSummary = c.optBoolean("isGroupSummary", false),
                text = if (c.isNull("text")) null else c.getString("text"),
                bigText = if (c.has("bigText")) c.getString("bigText") else null,
                messages = messages,
            )
            val actual = classifier.classify(content).name
            if (actual != c.getString("expect")) failures += "${c.getString("id")}: expected ${c.getString("expect")}, got $actual"
        }
        assertTrue(failures.joinToString("\n"), failures.isEmpty())
    }
}

class StateCodecTest {
    /** Every state reached by the fuzzer survives a store round trip unchanged. */
    @Test
    fun roundTripsEveryFuzzedState() {
        var checked = 0
        for (seed in 1L..500L) {
            val rng = SplitMix64(seed)
            val h = Harness(RuntimeState(if (seed % 2 == 0L) Platform.IOS else Platform.ANDROID, "device-A", "boot-1")
                .copy(readiness = Readiness.READY), SimDevice(153, BrightnessMode.MANUAL))
            h.observer = { _, _, after, _ ->
                assertEquals(after, StateCodec.decode(StateCodec.encode(after)))
                checked++
            }
            repeat(30) {
                when (rng.int(4)) {
                    0 -> h.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "k", 1, Classification.REEL_SHARE, false)), it * 1000L)
                    1 -> h.dispatch(EventKind.NotificationRemoved("k", 1, RemovalReason.CLICK), it * 1000L)
                    2 -> h.dispatch(EventKind.InstagramEntryObserved, it * 1000L)
                    else -> h.dispatch(EventKind.OtherAppForegroundConfirmed, it * 1000L)
                }
            }
        }
        assertTrue(checked > 1000)
    }

    @Test
    fun invalidPersistedSettingsAreRejectedInsteadOfBeingClampedIntoUse() {
        val encoded = JSONObject(StateCodec.encode(RuntimeState(Platform.ANDROID, "device-A", "boot-1")))
        encoded.getJSONObject("settings").put("targetBrightness", 0.0)
        assertThrows(IllegalArgumentException::class.java) { StateCodec.decode(encoded.toString()) }

        encoded.getJSONObject("settings").put("targetBrightness", 0.15)
        encoded.getJSONObject("settings").put("iosValidityMs", 45_000.5)
        assertThrows(IllegalArgumentException::class.java) { StateCodec.decode(encoded.toString()) }
    }
}

class DiagnosticLogTest {
    private val day = 24L * 60 * 60 * 1000

    /** TC-SYS-004: whichever of 200 records / 7 days is reached first. */
    @Test
    fun countLimit() {
        val log = DiagnosticLog()
        for (i in 0 until 250) log.append(DiagnosticRecord("E$i", null, i.toLong()), i.toLong())
        assertEquals(200, log.records.size)
        assertEquals("E50", log.records.first().code)
    }

    @Test
    fun ageLimitBoundary() {
        val log = DiagnosticLog()
        log.append(DiagnosticRecord("old", null, 0), 0)
        log.append(DiagnosticRecord("edge", null, 1), 1)
        log.prune(7 * day + 1)
        assertEquals(listOf("edge"), log.records.map { it.code })
        assertNull(log.records.firstOrNull { it.code == "old" })
    }
}

class BrightnessTestRecoveryPolicyTest {
    private val original = BrightnessReading(153, BrightnessMode.MANUAL)
    private val snapshot = BrightnessTestSnapshot(original, "device-A", "boot-1", 38)

    @Test
    fun automaticRestoreOnlyAcceptsTheOwnedTargetOnTheSameInstallAndBoot() {
        assertEquals(
            BrightnessTestRestoreDecision.RESTORE,
            BrightnessTestRecoveryPolicy.decide(snapshot, BrightnessReading(38, BrightnessMode.MANUAL), "device-A", "boot-1"),
        )
        assertEquals(
            BrightnessTestRestoreDecision.REFUSE,
            BrightnessTestRecoveryPolicy.decide(snapshot, BrightnessReading(38, BrightnessMode.MANUAL), "other-device", "boot-1"),
        )
        assertEquals(
            BrightnessTestRestoreDecision.REFUSE,
            BrightnessTestRecoveryPolicy.decide(snapshot, BrightnessReading(38, BrightnessMode.MANUAL), "device-A", "boot-2"),
        )
    }

    @Test
    fun externalBrightnessChangeIsNeverOverwrittenAutomatically() {
        val changedByUser = BrightnessReading(90, BrightnessMode.MANUAL)
        assertEquals(
            BrightnessTestRestoreDecision.REFUSE,
            BrightnessTestRecoveryPolicy.decide(snapshot, changedByUser, "device-A", "boot-1"),
        )
        assertEquals(
            BrightnessTestRestoreDecision.RESTORE,
            BrightnessTestRecoveryPolicy.decide(snapshot, changedByUser, "device-A", "boot-2", manuallyApproved = true),
        )
    }

    @Test
    fun missingOwnershipOrTargetNeverAuthorizesAutomaticRestore() {
        val legacy = snapshot.copy(installationId = null, epoch = null, targetLevel = null)
        assertEquals(
            BrightnessTestRestoreDecision.REFUSE,
            BrightnessTestRecoveryPolicy.decide(legacy, BrightnessReading(38, BrightnessMode.MANUAL), "device-A", "boot-1"),
        )
        assertEquals(
            BrightnessTestRestoreDecision.REFUSE,
            BrightnessTestRecoveryPolicy.decide(snapshot.copy(targetLevel = null), BrightnessReading(38, BrightnessMode.MANUAL), "device-A", "boot-1"),
        )
    }

    @Test
    fun alreadyRestoredBaselineNeedsNoWriteEvenAfterRestart() {
        assertEquals(
            BrightnessTestRestoreDecision.ALREADY_RESTORED,
            BrightnessTestRecoveryPolicy.decide(snapshot, original, "device-A", "boot-2"),
        )
    }
}

private fun writeReplay(name: String, lines: List<String>) {
    val dir = File(System.getProperty("reeldim.replayOut") ?: "build/replay")
    dir.mkdirs()
    File(dir, name).writeText(lines.joinToString("\n") + "\n")
}
