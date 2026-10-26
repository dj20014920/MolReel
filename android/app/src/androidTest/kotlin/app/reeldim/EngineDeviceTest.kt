package app.reeldim

import android.content.ContextWrapper
import android.app.Notification
import android.app.Person
import android.database.sqlite.SQLiteException
import android.provider.Settings
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessReading
import app.reeldim.core.BrightnessTestSnapshot
import app.reeldim.core.Classification
import app.reeldim.core.DiagnosticRecord
import app.reeldim.core.EventKind
import app.reeldim.core.INSTAGRAM_PACKAGE
import app.reeldim.core.NO_TARGET
import app.reeldim.core.NotificationInfo
import app.reeldim.core.Readiness
import app.reeldim.core.ReelTemplate
import app.reeldim.core.RemovalReason
import app.reeldim.core.SettingsPatch
import app.reeldim.engine.Capability
import app.reeldim.engine.EnvironmentContext
import app.reeldim.engine.EnvironmentObservation
import app.reeldim.engine.Engine
import app.reeldim.notify.SenderEvidence
import app.reeldim.notify.SenderIdentity
import app.reeldim.notify.notificationSender
import java.io.File
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNotEquals
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith

/**
 * Engine + SQLite + real Settings.System on an Android device. Instagram events are injected because an
 * emulator cannot receive a real Instagram notification; that part stays a DEVICE gate (G0).
 */
@RunWith(AndroidJUnit4::class)
class EngineDeviceTest {
    private val instrumentation = InstrumentationRegistry.getInstrumentation()
    private val context = instrumentation.targetContext
    private val app = context.applicationContext as ReelDimApplication
    private val engine get() = app.engine

    private fun shell(cmd: String) {
        instrumentation.uiAutomation.executeShellCommand(cmd).close()
        Thread.sleep(150)
    }

    private fun level() = Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS)
    private fun mode() = Settings.System.getInt(context.contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE)

    @Before
    fun setUp() {
        shell("appops set ${context.packageName} WRITE_SETTINGS allow")
        shell("settings put system screen_brightness_mode 0")
        shell("settings put system screen_brightness 153")
        engine.dispatch(EventKind.RecoveryDismissed)
        engine.dispatch(EventKind.DataResetRequested)
        engine.dispatch(EventKind.CapabilityChanged(Readiness.READY, null))
    }

    private fun clickReel(e: Engine = engine, key: String = "k") {
        e.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, key, 1, Classification.REEL_SHARE, false)))
        e.dispatch(EventKind.NotificationRemoved(key, 1, RemovalReason.CLICK))
        e.dispatch(EventKind.InstagramEntryObserved)
    }

    @Test
    fun dimsOnEntryAndRestoresOnExit() {
        clickReel()
        assertEquals("DIMMED", engine.state().label)
        assertEquals(38, level())
        engine.dispatch(EventKind.OtherAppForegroundConfirmed)
        assertEquals("IDLE", engine.state().label)
        assertEquals(153, level())
    }

    @Test
    fun autoBrightnessIsSwitchedBackWithConsent() {
        shell("settings put system screen_brightness_mode 1")
        engine.dispatch(EventKind.SettingsChanged(SettingsPatch(androidTemporaryManualConsent = true)))
        clickReel()
        assertEquals(0, mode())
        assertEquals(38, level())
        engine.dispatch(EventKind.OtherAppForegroundConfirmed)
        assertEquals(1, mode())
        assertEquals(153, level())
    }

    @Test
    fun autoBrightnessWithoutConsentIsLeftAlone() {
        shell("settings put system screen_brightness_mode 1")
        clickReel()
        assertEquals("IDLE", engine.state().label)
        assertEquals(1, mode())
        assertEquals(153, level())
    }

    @Test
    fun userChangeIsKept() {
        clickReel()
        shell("settings put system screen_brightness 90")
        engine.dispatch(EventKind.ExternalSettingChangeObserved(engine.readBrightness()!!))
        assertEquals("USER_CONTROLLED", engine.state().label)
        engine.dispatch(EventKind.OtherAppForegroundConfirmed)
        assertEquals(90, level())
    }

    @Test
    fun revokedPermissionNeedsRecovery() {
        clickReel()
        shell("appops set ${context.packageName} WRITE_SETTINGS deny")
        engine.dispatch(EventKind.OtherAppForegroundConfirmed)
        assertEquals("RECOVERY_REQUIRED", engine.state().label)
        assertEquals(38, level())
        shell("appops set ${context.packageName} WRITE_SETTINGS allow")
        engine.dispatch(EventKind.ManualRestoreRequested)
        assertEquals("IDLE", engine.state().label)
        assertEquals(153, level())
    }

    @Test
    fun pendingBrightnessTestBlocksAutomaticSessionAndSurvivesReset() {
        assertTrue(engine.beginBrightnessTest(engine.readBrightness()!!))
        try {
            assertFalse(engine.beginBrightnessTest(engine.readBrightness()!!))
            clickReel()
            assertEquals(153, level())
            assertNull(engine.state().session)
            engine.dispatch(EventKind.DataResetRequested)
            val snapshot = engine.storage.testSnapshot()
            assertEquals(153, snapshot?.original?.level)
            assertEquals(engine.installationId, snapshot?.installationId)
            assertEquals(38, snapshot?.targetLevel)
        } finally {
            assertTrue(engine.restoreBrightnessTest())
        }
    }

    @Test
    fun resetWaitsForPreviewRecoveryBeforeClearingSettingsAndEvidence() {
        engine.dispatch(EventKind.SettingsChanged(SettingsPatch(targetBrightness = 0.2)))
        engine.storage.addTemplate(ReelTemplate("user-test", "en", "{*} sent a reel", verified = true))
        val original = engine.readBrightness()!!
        assertTrue(engine.beginBrightnessTest(original))
        engine.storage.recordRun(Capability.TEST_RUN, System.currentTimeMillis())

        engine.dispatch(EventKind.DataResetRequested)

        assertEquals(0.2, engine.state().settings.targetBrightness, 0.0001)
        assertEquals(1, engine.storage.templates().size)
        assertTrue(Capability.TEST_RUN in engine.storage.runs())
        assertEquals(original, engine.storage.testSnapshot()?.original)
        assertTrue(engine.restoreBrightnessTest())
        assertNull(engine.storage.testSnapshot())

        engine.dispatch(EventKind.DataResetRequested)
        assertEquals(0.15, engine.state().settings.targetBrightness, 0.0001)
        assertTrue(engine.storage.templates().isEmpty())
        assertTrue(Capability.TEST_RUN !in engine.storage.runs())
    }

    @Test
    fun unavailableInstallationIdentityDoesNotDiscardRecoveryOrPermitWrites() {
        // Keep the app's foreground watcher from independently finishing this seeded session.
        val engine = Engine(context)
        clickReel(engine)
        val originalState = engine.storage.loadState()
        val preview = BrightnessTestSnapshot(BrightnessReading(153, BrightnessMode.MANUAL), engine.installationId, "prior-boot", 38)
        engine.storage.setTestSnapshot(preview)
        val originalBody = engine.storage.readableDatabase.rawQuery("SELECT body FROM runtime WHERE id = 1", null).use {
            assertTrue(it.moveToFirst())
            it.getString(0)
        }
        val blockedDirectory = File(context.cacheDir, "blocked-identity-${System.nanoTime()}").apply { writeText("not a directory") }
        val blockedContext = object : ContextWrapper(context) {
            override fun getNoBackupFilesDir(): File = blockedDirectory
        }
        try {
            val unverified = Engine(blockedContext)
            assertFalse(unverified.hasReliableInstallationIdentity())
            assertTrue(unverified.persistenceUnavailable)
            unverified.dispatch(EventKind.CapabilityChanged(Readiness.UNSUPPORTED, "INSTALL_IDENTITY_UNAVAILABLE"))
            unverified.dispatch(EventKind.DataResetRequested)
            unverified.dispatch(EventKind.RecoveryDismissed)
            assertFalse(unverified.beginBrightnessTest(BrightnessReading(153, BrightnessMode.MANUAL)))
            assertFalse(unverified.restoreBrightnessTest(manuallyApproved = true))
            assertFalse(unverified.dismissBrightnessTest())
            assertFalse(unverified.removeTemplate("user-test"))
            assertEquals(Readiness.UNSUPPORTED, unverified.state().readiness)
            assertEquals(originalState, engine.storage.loadState())
            assertEquals(preview, engine.storage.testSnapshot())
            val actualBody = engine.storage.readableDatabase.rawQuery("SELECT body FROM runtime WHERE id = 1", null).use {
                assertTrue(it.moveToFirst())
                it.getString(0)
            }
            assertEquals(originalBody, actualBody)
            assertEquals(38, level())
            assertEquals(0, mode())
        } finally {
            blockedDirectory.delete()
            engine.dismissBrightnessTest()
            engine.dispatch(EventKind.OtherAppForegroundConfirmed)
            shell("settings put system screen_brightness_mode 0")
            shell("settings put system screen_brightness 153")
        }
    }

    @Test
    fun environmentChangeKeepsOldWordingAndRecoveryButInvalidatesSetupProof() {
        val originalEnvironment = EnvironmentContext(
            installationId = engine.installationId,
            osRelease = "test-release",
            osApi = 35,
            osBuildId = "test-build-a",
            osBuildIncremental = "a",
            appVersionName = "1.0.1",
            appVersionCode = 5,
            adapterVersion = 1,
            instagramVersionName = "test-instagram",
            instagramVersionCode = 1,
        )
        val updatedEnvironment = originalEnvironment.copy(appVersionCode = 6)
        val pattern = ReelTemplate("environment-test", "en", "{*} sent a reel", verified = true)
        engine.storage.writableDatabase.delete("environment_context", null, null)
        assertEquals(EnvironmentObservation.FIRST_SEEN, engine.storage.observeEnvironment(originalEnvironment))
        val originalGeneration = engine.storage.environmentProofGeneration(originalEnvironment)!!
        engine.storage.addTemplate(pattern, originalEnvironment, originalGeneration)
        engine.storage.recordRun(Capability.TEST_RUN, System.currentTimeMillis(), originalEnvironment, originalGeneration)
        assertTrue(engine.beginBrightnessTest(engine.readBrightness()!!))
        val recoverySnapshot = engine.storage.testSnapshot()

        assertEquals(EnvironmentObservation.CHANGED, engine.storage.observeEnvironment(updatedEnvironment))
        assertFalse(engine.storage.addTemplate(pattern.copy(id = "stale-registration"), originalEnvironment, originalGeneration))
        assertFalse(engine.storage.recordRun(Capability.TEST_RUN, System.currentTimeMillis(), originalEnvironment, originalGeneration))
        assertEquals(pattern.copy(verified = false), engine.storage.templates(updatedEnvironment).single())
        assertFalse(engine.storage.hasRun(Capability.TEST_RUN, updatedEnvironment))
        assertEquals(recoverySnapshot, engine.storage.testSnapshot())
        assertFalse(engine.storage.completeEnvironmentRevalidation(updatedEnvironment, requireTemplates = true))

        engine.storage.setTestSnapshot(null)
        val updatedGeneration = engine.storage.environmentProofGeneration(updatedEnvironment)!!
        engine.storage.addTemplate(pattern, updatedEnvironment, updatedGeneration)
        engine.storage.recordRun(Capability.TEST_RUN, System.currentTimeMillis(), updatedEnvironment, updatedGeneration)
        assertTrue(engine.storage.completeEnvironmentRevalidation(updatedEnvironment, requireTemplates = true))
        assertEquals(EnvironmentObservation.MATCH, engine.storage.observeEnvironment(updatedEnvironment))
    }

    @Test
    fun expiredDiagnosticRowsAreDeletedWhenHistoryIsRead() {
        val now = System.currentTimeMillis()
        engine.storage.transaction { db ->
            engine.storage.appendDiagnostic(db, DiagnosticRecord("EXPIRED", null, now - 8L * 24 * 60 * 60 * 1000))
        }

        assertTrue(engine.storage.diagnostics(now).isEmpty())
    }

    @Test
    fun failedBrightnessTestRestoreKeepsBaseline() {
        assertTrue(engine.beginBrightnessTest(engine.readBrightness()!!))
        shell("settings put system screen_brightness 38")
        shell("appops set ${context.packageName} WRITE_SETTINGS deny")
        try {
            assertFalse(engine.restoreBrightnessTest())
            assertEquals(153, engine.storage.testSnapshot()?.original?.level)
        } finally {
            shell("appops set ${context.packageName} WRITE_SETTINGS allow")
            assertTrue(engine.restoreBrightnessTest())
        }
        assertEquals(153, level())
        assertNull(engine.storage.testSnapshot())
    }

    @Test
    fun foreignBrightnessTestIsNeverRestored() {
        assertTrue(engine.beginBrightnessTest(engine.readBrightness()!!))
        val originalState = engine.state()
        val db = engine.storage.writableDatabase
        engine.storage.saveState(db, originalState.copy(installationId = "other-device"))
        shell("settings put system screen_brightness 38")
        try {
            assertFalse(engine.restoreBrightnessTest())
            assertEquals(38, level())
            assertNotNull(engine.storage.testSnapshot())
        } finally {
            engine.storage.saveState(db, originalState)
            engine.dismissBrightnessTest()
            shell("settings put system screen_brightness 153")
        }
    }

    @Test
    fun brightnessTestCannotOverlapAutomaticSession() {
        clickReel()
        assertFalse(engine.beginBrightnessTest(engine.readBrightness()!!))
        assertNull(engine.storage.testSnapshot())
        assertEquals(153, engine.state().session?.baseline?.level)
        engine.dispatch(EventKind.OtherAppForegroundConfirmed)
    }

    @Test
    fun externalBrightnessChangeWaitsForExplicitRestoreOrKeepChoice() {
        assertTrue(engine.beginBrightnessTest(engine.readBrightness()!!))
        shell("settings put system screen_brightness 90")
        assertFalse(engine.restoreBrightnessTest())
        assertEquals(90, level())
        assertNotNull(engine.storage.testSnapshot())

        assertTrue(engine.restoreBrightnessTest(manuallyApproved = true))
        assertEquals(153, level())
        assertNull(engine.storage.testSnapshot())
    }

    @Test
    fun snapshotFromAnotherBootIsPreservedUntilUserChoice() {
        val original = engine.readBrightness()!!
        assertTrue(engine.beginBrightnessTest(original))
        val snapshot = engine.storage.testSnapshot()!!
        engine.storage.setTestSnapshot(snapshot.copy(epoch = "prior-boot"))
        shell("settings put system screen_brightness 38")

        assertFalse(engine.restoreBrightnessTest())
        assertEquals(38, level())
        assertNotNull(engine.storage.testSnapshot())
        assertTrue(engine.restoreBrightnessTest(manuallyApproved = true))
        assertEquals(original, engine.readBrightness())
        assertNull(engine.storage.testSnapshot())
    }

    @Test
    fun diagnosticFailureRollsBackState() {
        val db = engine.storage.writableDatabase
        db.execSQL("CREATE TRIGGER reject_diagnostic BEFORE INSERT ON diagnostics BEGIN SELECT RAISE(ABORT, 'injected disk failure'); END")
        try {
            engine.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "k", 1, Classification.REEL_SHARE, false)))
            assertEquals("IDLE", engine.state().label)
            assertEquals(153, level())
        } finally {
            db.execSQL("DROP TRIGGER reject_diagnostic")
        }
    }

    @Test
    fun snapshotCommitFailureNeverWritesBrightness() {
        engine.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "k", 1, Classification.REEL_SHARE, false)))
        engine.dispatch(EventKind.NotificationRemoved("k", 1, RemovalReason.CLICK))
        assertEquals("WAITING_ENTRY", engine.state().label)
        val db = engine.storage.writableDatabase
        db.execSQL("CREATE TRIGGER reject_runtime BEFORE INSERT ON runtime BEGIN SELECT RAISE(ABORT, 'injected disk failure'); END")
        try {
            engine.dispatch(EventKind.InstagramEntryObserved)
            assertEquals(153, level())
            assertEquals("WAITING_ENTRY", engine.state().label)
        } finally {
            db.execSQL("DROP TRIGGER reject_runtime")
        }
    }

    @Test
    fun testSnapshotFailureIsReportedToCaller() {
        val db = engine.storage.writableDatabase
        db.execSQL("CREATE TRIGGER reject_test_snapshot BEFORE INSERT ON test_snapshot BEGIN SELECT RAISE(ABORT, 'injected disk failure'); END")
        try {
            assertThrows(SQLiteException::class.java) {
                engine.storage.setTestSnapshot(
                    BrightnessTestSnapshot(BrightnessReading(153, BrightnessMode.MANUAL), engine.installationId, "boot-test", 38),
                )
            }
        } finally {
            db.execSQL("DROP TRIGGER reject_test_snapshot")
        }
    }

    @Test
    @androidx.test.filters.SdkSuppress(minSdkVersion = 30)
    fun publicMessagingStyleAdapterRequiresKeyAndExplicitNonGroupEvidence() {
        val self = Person.Builder().setName("Me").setKey("local-self").build()
        val person = Person.Builder().setName("Jay").setKey("provider-1").build()
        val style = Notification.MessagingStyle(self).setGroupConversation(false)
            .addMessage("sent a reel", 1, person)
        val notification = Notification.Builder(context, "not-posted")
            .setSmallIcon(android.R.drawable.ic_dialog_info).setContentTitle("Jay").setStyle(style).build()
        val secret = ByteArray(32) { it.toByte() }
        assertNotNull(notificationSender(notification, true, secret))
        notification.extras.remove(Notification.EXTRA_IS_GROUP_CONVERSATION)
        assertNull(notificationSender(notification, true, secret))
        notification.extras.putString(Notification.EXTRA_IS_GROUP_CONVERSATION, "false")
        assertNull(notificationSender(notification, true, secret))
        notification.extras.putBoolean(Notification.EXTRA_IS_GROUP_CONVERSATION, true)
        assertNull(notificationSender(notification, true, secret))
    }

    @Test
    fun selectedScopePersistsInvalidatesOldCandidatesAndRejectsGenericBypass() {
        val original = engine.senderSelection()
        assertFalse(original.selectedOnly)
        val sender = SenderIdentity("a".repeat(64), "Consented test label")
        engine.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "old", 9, Classification.REEL_SHARE, false)))
        assertTrue(engine.state().hasCandidate)
        assertTrue(engine.changeSenderSelection(true, sender, original.generation))
        val selected = engine.senderSelection()
        assertNotEquals(original.generation, selected.generation)
        assertFalse(engine.state().hasCandidate)
        assertEquals(selected, Engine(context).senderSelection())
        assertFalse(engine.changeSenderSelection(false, null, original.generation))
        engine.dispatch(EventKind.NotificationRemoved("old", 9, RemovalReason.CLICK))
        assertNull(engine.state().session)
        engine.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "generic", 1, Classification.REEL_SHARE, false)))
        assertFalse(engine.state().hasCandidate)
        engine.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "fresh", 1, Classification.REEL_SHARE, false)),
            senderEvidence = SenderEvidence(sender, selected.generation))
        assertTrue(engine.state().hasCandidate)
        assertTrue(engine.changeSenderSelection(true, null, selected.generation))
        assertFalse(engine.state().hasCandidate)
        assertTrue(engine.senderSelection().selectedOnly)
        engine.dispatch(EventKind.DataResetRequested)
        assertFalse(engine.senderSelection().selectedOnly)
        assertNull(engine.senderSelection().sender)
    }

    @Test
    fun senderChangesCannotEraseActiveRecoveryOrPreview() {
        val selection = engine.senderSelection()
        assertTrue(engine.beginBrightnessTest(engine.readBrightness()!!))
        val preview = engine.testSnapshot()
        assertFalse(engine.changeSenderSelection(true, SenderIdentity("a".repeat(64), "Jay"), selection.generation))
        assertEquals(preview, engine.testSnapshot())
        assertTrue(engine.restoreBrightnessTest())
        clickReel()
        val before = engine.storage.loadState()
        assertFalse(engine.changeSenderSelection(true, null, selection.generation))
        assertEquals(before, engine.storage.loadState())
        assertEquals(38, level())
        engine.dispatch(EventKind.OtherAppForegroundConfirmed)
        assertEquals(153, level())
    }

    @Test
    fun malformedPersistedScopeNeverCoercesIntoAllSenders() {
        val original = engine.storage.senderSelection()
        for (sql in listOf("0.5", "'bad'", "2")) {
            engine.storage.writableDatabase.execSQL("UPDATE sender_selection SET selected_only = $sql WHERE id = 1")
            try {
                assertThrows(IllegalStateException::class.java) { engine.storage.senderSelection() }
                assertTrue(engine.senderSelection().selectedOnly)
                assertTrue(engine.persistenceUnavailable)
                assertEquals(153, level())
            } finally {
                engine.storage.transaction { db -> engine.storage.saveSenderSelection(db, original) }
            }
        }
    }

    @Test
    fun senderMutationFailureRollsBackBothScopeAndCandidates() {
        val selection = engine.senderSelection()
        engine.dispatch(EventKind.NotificationUpdated(NotificationInfo(INSTAGRAM_PACKAGE, true, "old", 1, Classification.REEL_SHARE, false)))
        val before = engine.storage.loadState()
        val db = engine.storage.writableDatabase
        db.execSQL("CREATE TRIGGER reject_sender_runtime BEFORE INSERT ON runtime BEGIN SELECT RAISE(ABORT, 'injected disk failure'); END")
        try {
            assertFalse(engine.changeSenderSelection(true, SenderIdentity("a".repeat(64), "Jay"), selection.generation))
            assertEquals(selection, engine.storage.senderSelection())
            assertEquals(before, engine.storage.loadState())
            assertEquals(153, level())
        } finally {
            db.execSQL("DROP TRIGGER reject_sender_runtime")
        }
    }

    @Test
    fun newProcessRestoresWhenInstagramIsGone() {
        clickReel()
        val restarted = Engine(context)
        restarted.dispatch(EventKind.TimeAdvanced, foregroundTargetAtStart = NO_TARGET)
        assertEquals("IDLE", restarted.state().label)
        assertEquals(153, level())
    }
}
