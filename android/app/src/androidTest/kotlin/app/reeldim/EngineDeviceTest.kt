package app.reeldim

import android.database.sqlite.SQLiteException
import android.provider.Settings
import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessReading
import app.reeldim.core.BrightnessTestSnapshot
import app.reeldim.core.Classification
import app.reeldim.core.EventKind
import app.reeldim.core.INSTAGRAM_PACKAGE
import app.reeldim.core.NotificationInfo
import app.reeldim.core.Readiness
import app.reeldim.core.RemovalReason
import app.reeldim.core.SettingsPatch
import app.reeldim.engine.Engine
import org.junit.Assert.assertEquals
import org.junit.Assert.assertThrows
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNull
import org.junit.Assert.assertNotNull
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
    fun newProcessRestoresWhenInstagramIsGone() {
        clickReel()
        val restarted = Engine(context)
        restarted.dispatch(EventKind.TimeAdvanced, instagramForegroundAtStart = false)
        assertEquals("IDLE", restarted.state().label)
        assertEquals(153, level())
    }
}
