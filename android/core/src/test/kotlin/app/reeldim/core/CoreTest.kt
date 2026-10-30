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
        assertEquals("ON_TARGET_EXIT", c.getString("restorePolicy"))
        assertTrue(c.isNull("scheduledRestoreAfterMs"))
        assertEquals(ios.getInt("notificationValidityMs"), settings.iosValidityMs)
        assertEquals(c.getInt("bannerVisibleMs"), settings.bannerVisibleMs)
        val configuredTargets = c.getJSONArray("targets")
        assertEquals(configuredTargets.length(), settings.targets.size)
        assertEquals(configuredTargets.getJSONObject(0).getString("id"), settings.targets[0].id)
        assertEquals(configuredTargets.getJSONObject(0).getBoolean("verifiedWording"), settings.targets[0].verifiedWording)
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
        assertEquals(v.getDouble("bannerVisibleMsMin"), SettingsValidation.BANNER_MIN_MS, 0.0)
        assertEquals(v.getDouble("bannerVisibleMsMax"), SettingsValidation.BANNER_MAX_MS, 0.0)
        assertEquals(v.getInt("maxTargets"), SettingsValidation.MAX_TARGETS)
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

    /** Mirrors the iOS regression: a dim read part-way through the fade keeps the original level to restore. */
    @Test
    fun bannerDimReadMidFadeKeepsTheOriginalBrightnessThroughTheTapAndExit() {
        val ig = Target(INSTAGRAM_TARGET_ID, label = "Instagram", entry = true, notification = true)
        var state = RuntimeState(Platform.IOS, "device-A", "boot-1", settings = Settings(targets = listOf(ig)),
            readiness = Readiness.READY, readinessReason = null)
        fun apply(kind: EventKind, at: Long) { state = reduce(state, Event(kind, at, "boot-1", "device-A")).state }

        apply(EventKind.TargetNotificationObserved(INSTAGRAM_TARGET_ID), 0)
        val sessionId = requireNotNull(state.session).sessionId
        apply(EventKind.BrightnessObserved(sessionId, ReadPurpose.DIM, BrightnessReading(4_500)), 1)
        val dim = requireNotNull(state.session?.opId)
        apply(EventKind.SnapshotPersisted(dim), 2)
        apply(EventKind.OperationIssued(dim), 3)
        apply(EventKind.OperationVerified(dim, BrightnessReading(2_000)), 2_200)
        assertEquals(SessionState.DIMMED, state.session?.state)

        apply(EventKind.TargetEntryObserved(INSTAGRAM_TARGET_ID), 3_400)
        assertEquals(sessionId, state.session?.sessionId)
        apply(EventKind.TargetExitObserved(INSTAGRAM_TARGET_ID), 60_000)
        apply(EventKind.BrightnessObserved(sessionId, ReadPurpose.RESTORE, BrightnessReading(1_500)), 60_001)
        assertEquals(OpType.RESTORE, state.journal.last().type)
        assertEquals(4_500, state.journal.last().patch.level)
    }

    /** Mirrors the iOS regression: Auto-Brightness drift after the dim is not the user's change. */
    @Test
    fun exitAfterAutoBrightnessDriftStillRestores() {
        for ((exitReading, restoredTo) in listOf(2_000 to 3_000, 2_500 to 3_000, 1_100 to 3_000,
            2_600 to null, 4_000 to null, 800 to null)) {
            val target = Target("app.chat", label = "Chat", entry = true)
            var state = RuntimeState(Platform.IOS, "device-A", "boot-1", settings = Settings(targets = listOf(target)),
                readiness = Readiness.READY, readinessReason = null)
            fun apply(kind: EventKind, at: Long) { state = reduce(state, Event(kind, at, "boot-1", "device-A")).state }

            apply(EventKind.TargetEntryObserved("app.chat"), 0)
            val sessionId = requireNotNull(state.session).sessionId
            apply(EventKind.BrightnessObserved(sessionId, ReadPurpose.DIM, BrightnessReading(3_000)), 1)
            val dim = requireNotNull(state.session?.opId)
            apply(EventKind.SnapshotPersisted(dim), 2)
            apply(EventKind.OperationIssued(dim), 3)
            apply(EventKind.OperationVerified(dim, BrightnessReading(1_500)), 1_000)
            apply(EventKind.TargetExitObserved("app.chat"), 8_000)
            apply(EventKind.BrightnessObserved(sessionId, ReadPurpose.RESTORE, BrightnessReading(exitReading)), 8_001)
            if (restoredTo != null) {
                assertEquals("$exitReading", OpType.RESTORE, state.journal.last().type)
                assertEquals("$exitReading", restoredTo, state.journal.last().patch.level)
            } else {
                assertEquals("$exitReading", OpType.DIM, state.journal.last().type)
                assertNull("$exitReading", state.session)
            }
        }
    }

    @Test
    fun genericNotificationWindowsUseExactGenerationsAndEndIndependently() {
        val target = Target("app.chat", label = "Chat", notification = true)
        val harness = Harness(
            RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
                .copy(settings = Settings(targets = listOf(target), bannerVisibleMs = 1_000)),
            SimDevice(153, BrightnessMode.MANUAL),
        )
        fun posted(key: String, generation: Int) = EventKind.NotificationUpdated(
            NotificationInfo("app.chat", true, key, generation, Classification.NOT_REQUIRED, false, "app.chat"),
        )

        harness.dispatch(posted("k1", 4), at = 0)
        val firstId = harness.state.notificationWindows.single().windowId
        harness.dispatch(posted("k2", 9), at = 100)
        val secondId = harness.state.notificationWindows.last().windowId
        assertEquals(2, harness.state.notificationWindows.size)
        assertEquals(SessionState.DIMMED, harness.state.session?.state)

        harness.dispatch(EventKind.NotificationRemoved("k1", 3, RemovalReason.CANCEL, "app.chat"), at = 200)
        assertEquals(setOf(firstId, secondId), harness.state.notificationWindows.map { it.windowId }.toSet())
        harness.dispatch(EventKind.NotificationRemoved("k1", 4, RemovalReason.CANCEL, "app.chat"), at = 300)
        assertEquals(listOf(secondId), harness.state.notificationWindows.map { it.windowId })
        assertEquals(SessionState.DIMMED, harness.state.session?.state)

        harness.dispatch(EventKind.TimeAdvanced, at = 1_101)
        assertNull(harness.state.session)
        assertTrue(harness.state.notificationWindows.isEmpty())
        assertEquals(listOf("BRIGHTNESS 38", "BRIGHTNESS 153"), harness.writes)
    }

    @Test
    fun overlappingWindowTokenSharesTheOpenDimOperation() {
        val target = Target("app.chat", label = "Chat", notification = true)
        val harness = Harness(
            RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
                .copy(settings = Settings(targets = listOf(target))),
            SimDevice(153, BrightnessMode.MANUAL),
        )
        harness.policy.dimWrite = WriteOutcome.HOLD_BEFORE_ISSUE
        fun posted(key: String) = EventKind.NotificationUpdated(
            NotificationInfo("app.chat", true, key, 1, Classification.NOT_REQUIRED, false, "app.chat"),
        )

        harness.dispatch(posted("first"), at = 0)
        assertEquals(SessionState.PREPARING, harness.state.session?.state)
        assertTrue(harness.hasHeldOperation)
        harness.dispatch(posted("second"), at = 100)
        val opIds = harness.state.notificationWindows.map { it.operationId }.toSet()
        assertEquals(1, opIds.size)
        assertTrue(opIds.single() != null)

        harness.release(WriteOutcome.NORMAL)
        assertEquals(SessionState.DIMMED, harness.state.session?.state)
        assertEquals(listOf("BRIGHTNESS 38"), harness.writes)
    }

    @Test
    fun notificationWindowOverflowIsBoundedAndCannotBeEndedEarly() {
        val target = Target("app.chat", label = "Chat", notification = true)
        val harness = Harness(
            RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
                .copy(settings = Settings(targets = listOf(target), bannerVisibleMs = 1_000)),
            SimDevice(153, BrightnessMode.MANUAL),
        )
        fun posted(index: Int) = EventKind.NotificationUpdated(
            NotificationInfo("app.chat", true, "k-$index", index, Classification.NOT_REQUIRED, false, "app.chat"),
        )

        repeat(MAX_NOTIFICATION_WINDOWS + 1) { index -> harness.dispatch(posted(index), at = index.toLong()) }

        assertEquals(MAX_NOTIFICATION_WINDOWS + 1, harness.state.notificationWindows.size)
        assertEquals(MAX_NOTIFICATION_WINDOWS, harness.state.notificationWindows.count { !it.overflow })
        val overflow = harness.state.notificationWindows.single { it.overflow }
        assertEquals("overflow:app.chat", overflow.windowId)
        assertEquals(1_128L, overflow.deadlineAt)

        // Overflow deliberately does not retain per-notification keys, so a removal cannot end it early.
        harness.dispatch(EventKind.NotificationRemoved("k-$MAX_NOTIFICATION_WINDOWS", MAX_NOTIFICATION_WINDOWS,
            RemovalReason.CANCEL, "app.chat"), at = 500)
        assertTrue(harness.state.notificationWindows.any { it.windowId == overflow.windowId })

        harness.dispatch(EventKind.TimeAdvanced, at = overflow.deadlineAt)
        assertTrue(harness.state.notificationWindows.isEmpty())
    }

    @Test
    fun partialNotificationDimRestoresOnceWithoutRetryingTheLiveWindow() {
        val target = Target("app.chat", label = "Chat", notification = true)
        val state = RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
            .copy(settings = Settings(targets = listOf(target), androidTemporaryManualConsent = true))
        val harness = Harness(state, SimDevice(153, BrightnessMode.AUTO))
        harness.policy.dimWrite = WriteOutcome.MODE_ONLY

        harness.dispatch(EventKind.NotificationUpdated(
            NotificationInfo("app.chat", true, "k1", 1, Classification.NOT_REQUIRED, false, "app.chat"),
        ), at = 0)

        assertNull(harness.state.session)
        assertEquals(1, harness.state.notificationWindows.size)
        assertTrue(harness.state.notificationDimSuppressed)
        assertEquals(listOf("MODE MANUAL", "MODE AUTO"), harness.writes)
    }

    @Test
    fun entryHoldOutlivesTheNotificationWindow() {
        val target = Target("ios.chat", label = "Chat", entry = true, notification = true)
        val harness = Harness(
            RuntimeState(Platform.IOS, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
                .copy(settings = Settings(targets = listOf(target), bannerVisibleMs = 1_000)),
            SimDevice(6_000, null),
        )
        harness.dispatch(EventKind.TargetNotificationObserved("ios.chat"), at = 0)
        val windowId = harness.state.notificationWindows.single().windowId
        harness.dispatch(EventKind.TargetEntryObserved("ios.chat"), at = 100)
        assertEquals("ios.chat", harness.state.entryHoldTarget)
        assertEquals(SessionTrigger.ENTRY, harness.state.session?.startedBy)

        harness.dispatch(EventKind.NotificationWindowLeaseEnded(windowId), at = 200)
        assertEquals(SessionState.DIMMED, harness.state.session?.state)
        assertTrue(harness.state.notificationWindows.isEmpty())
        harness.dispatch(EventKind.TargetExitObserved("ios.chat"), at = 300)
        assertNull(harness.state.session)
        assertEquals(listOf("BRIGHTNESS 1500", "BRIGHTNESS 6000"), harness.writes)
    }

    /** iPhone 12 Pro, 2026-10-30: banner tapped, app left before the banner time; the exit itself restores. */
    @Test
    fun leavingAnAppOpenedFromItsBannerRestoresBeforeTheBannerTime() {
        val target = Target("ios.chat", label = "Chat", entry = true, notification = true)
        val harness = Harness(
            RuntimeState(Platform.IOS, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
                .copy(settings = Settings(targets = listOf(target), bannerVisibleMs = 7_000)),
            SimDevice(6_000, null),
        )
        harness.dispatch(EventKind.TargetNotificationObserved("ios.chat"), at = 0)
        harness.dispatch(EventKind.TargetEntryObserved("ios.chat"), at = 3_000)
        assertTrue(harness.state.notificationWindows.isEmpty())
        harness.dispatch(EventKind.TargetExitObserved("ios.chat"), at = 5_000)
        assertNull(harness.state.session)
        assertEquals(listOf("BRIGHTNESS 1500", "BRIGHTNESS 6000"), harness.writes)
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

    @Test
    fun schemaThreeMigratesAnActiveSchemaTwoNotificationSessionToOneLease() {
        val target = Target("app.chat", label = "Chat", notification = true)
        val state = RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY, readinessReason = null)
            .copy(settings = Settings(targets = listOf(target)), session = Session(
                sessionId = "old-session", state = SessionState.DIMMED, configRevision = 1, targetLevel = 38,
                startedAt = 0, trigger = "hmac-key", baseline = BrightnessReading(153, BrightnessMode.MANUAL),
                applied = Patch(level = 38), own = Ownership(level = true, mode = false), stage = null, opId = null,
                waitingDeadline = null, cleanupRequested = false, resetRequested = false,
                targetId = "app.chat", startedBy = SessionTrigger.NOTIFICATION,
                notificationKey = "hmac-key", restoreDeadline = 3_000,
            ))
        val oldBody = JSONObject(StateCodec.encode(state))
        oldBody.remove("notificationWindows")
        oldBody.remove("entryHoldTarget")
        oldBody.remove("notificationDimSuppressed")
        oldBody.getJSONObject("session").remove("notificationWindowId")

        val migrated = StateCodec.decode(oldBody.toString(), schema = 2)
        assertEquals(listOf("legacy:old-session"), migrated.notificationWindows.map { it.windowId })
        assertEquals("app.chat", migrated.notificationWindows.single().targetId)
        assertNull(migrated.notificationWindows.single().generation)
        assertEquals("old-session", migrated.notificationWindows.single().legacySessionId)
        assertEquals("legacy:old-session", migrated.session?.notificationWindowId)
        assertTrue(StateCodec.accepts(1))
        assertTrue(StateCodec.accepts(2))
        assertTrue(StateCodec.accepts(3))
        assertFalse(StateCodec.accepts(4))
    }

    @Test
    fun schemaThreeDoesNotResurrectAnEndedEntryHold() {
        val target = Target("app.chat", label = "Chat", notification = true)
        val current = RuntimeState(Platform.ANDROID, "device-A", "boot-1", readiness = Readiness.READY,
            readinessReason = null, foregroundTarget = "app.chat", foregroundObservedAt = 100)
            .copy(settings = Settings(targets = listOf(target)), session = Session(
                sessionId = "legacy-click", state = SessionState.PREPARING, configRevision = 1, targetLevel = 38,
                startedAt = 100, trigger = "old-click", baseline = null, applied = Patch(),
                own = Ownership(level = false, mode = false), stage = Stage.READING, opId = null,
                waitingDeadline = null, cleanupRequested = false, resetRequested = false,
                targetId = "app.chat", startedBy = SessionTrigger.LEGACY_CLICK,
            ))
        val roundTrip = StateCodec.decode(StateCodec.encode(current), schema = 3)
        assertNull(roundTrip.entryHoldTarget)
        assertTrue(roundTrip.notificationWindows.isEmpty())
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
