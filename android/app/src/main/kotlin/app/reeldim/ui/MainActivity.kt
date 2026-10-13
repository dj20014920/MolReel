package app.reeldim.ui

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.core.net.toUri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.lifecycleScope
import app.reeldim.R
import app.reeldim.ReelDimApplication
import app.reeldim.core.BrightnessMode
import app.reeldim.core.BrightnessTestSnapshot
import app.reeldim.core.DiagnosticRecord
import app.reeldim.core.EventKind
import app.reeldim.core.Levels
import app.reeldim.core.Platform
import app.reeldim.core.ReelTemplate
import app.reeldim.core.RuntimeState
import app.reeldim.core.SettingsPatch
import app.reeldim.engine.Capability
import app.reeldim.engine.Requirement
import app.reeldim.notify.RecentNotifications
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

enum class Screen { HOME, SETUP, WORDING, HISTORY }

/** Everything the screens show, rebuilt from the engine and store whenever something changes. */
data class UiState(
    val state: RuntimeState,
    val missing: List<Requirement>,
    val templates: List<ReelTemplate>,
    val recent: List<RecentNotifications.Item>,
    val diagnostics: List<DiagnosticRecord>,
    val currentRaw: Int?,
    val testSnapshot: BrightnessTestSnapshot?,
    val testRunning: Boolean,
    val confirmBrightnessPreview: Boolean,
    val message: Int?,
)

class MainActivity : ComponentActivity() {
    private val engine get() = (application as ReelDimApplication).engine
    private var ui by mutableStateOf<UiState?>(null)
    private var screen by mutableStateOf(Screen.HOME)
    private var testRunning = false
    private var confirmBrightnessPreview = false
    private var message: Int? = null
    private val onEngine: (RuntimeState) -> Unit = { runOnUiThread { refresh() } }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        intent?.getStringExtra("screen")?.let { runCatching { screen = Screen.valueOf(it) } }
        setContent {
            ReelDimTheme {
                val current = ui ?: return@ReelDimTheme
                BackHandler(enabled = screen != Screen.HOME) { screen = Screen.HOME }
                when (screen) {
                    Screen.HOME -> HomeScreen(current, actions)
                    Screen.SETUP -> SetupScreen(current, actions) { screen = Screen.HOME }
                    Screen.WORDING -> WordingScreen(current, actions) { screen = Screen.SETUP }
                    Screen.HISTORY -> HistoryScreen(current) { screen = Screen.HOME }
                }
                BrightnessPreviewDialog(current.confirmBrightnessPreview, actions)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        engine.addListener(onEngine)
        if (!testRunning) undoInterruptedTest()
        Capability.refresh(this, engine)
        refresh()
    }

    override fun onPause() {
        engine.removeListener(onEngine)
        super.onPause()
    }

    private fun refresh() {
        ui = UiState(
            state = engine.state(),
            missing = Capability.missing(this, engine),
            templates = engine.storage.templates(),
            recent = RecentNotifications.snapshot(),
            diagnostics = engine.storage.diagnostics(),
            currentRaw = engine.readBrightness()?.level,
            testSnapshot = engine.storage.testSnapshot(),
            testRunning = testRunning,
            confirmBrightnessPreview = confirmBrightnessPreview,
            message = message,
        )
    }

    val actions = object : Actions {
        override fun setEnabled(on: Boolean) {
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(enabled = on)))
        }

        override fun setTarget(percent: Int) {
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(targetBrightness = percent / 100.0)))
        }

        override fun setAutoConsent(on: Boolean) {
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(androidTemporaryManualConsent = on)))
        }

        override fun manualRestore() {
            if (engine.storage.testSnapshot() != null) {
                if (!engine.restoreBrightnessTest(manuallyApproved = true)) message = R.string.msg_not_back
                Capability.refresh(this@MainActivity, engine)
                refresh()
                return
            }
            engine.dispatch(EventKind.ManualRestoreRequested)
        }

        override fun keepCurrent() {
            if (engine.storage.testSnapshot() != null) {
                engine.dismissBrightnessTest()
                Capability.refresh(this@MainActivity, engine)
            } else {
                engine.dispatch(EventKind.RecoveryDismissed)
            }
            refresh()
        }

        override fun resetData() {
            engine.dispatch(EventKind.DataResetRequested)
        }

        override fun open(target: Screen) {
            screen = target
            refresh()
        }

        override fun openSystemSettings(r: Requirement) {
            val intent = when (r) {
                Requirement.NOTIFICATION_ACCESS -> Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                Requirement.WRITE_SETTINGS -> Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, "package:$packageName".toUri())
                Requirement.USAGE_ACCESS -> Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                Requirement.INSTAGRAM -> Intent(Intent.ACTION_VIEW, "market://details?id=com.instagram.android".toUri())
                else -> return
            }
            runCatching { startActivity(intent) }
        }

        override fun openWebsite(section: String) {
            val intent = Intent(Intent.ACTION_VIEW, "https://molreel.pages.dev/#$section".toUri())
            if (runCatching { startActivity(intent) }.isFailure) {
                message = R.string.msg_browser_unavailable
                refresh()
            }
        }

        override fun registerWording(item: RecentNotifications.Item) {
            val pattern = RecentNotifications.template(item) ?: return
            val language = if (pattern.any { it in '가'..'힣' }) "ko" else "en"
            engine.storage.addTemplate(ReelTemplate("user-${pattern.hashCode().toUInt()}", language, pattern, verified = true))
            Capability.refresh(this@MainActivity, engine)
            refresh()
        }

        override fun removeWording(id: String) {
            engine.storage.removeTemplate(id)
            Capability.refresh(this@MainActivity, engine)
            refresh()
        }

        override fun dismissMessage() {
            message = null
            refresh()
        }

        override fun runBrightnessTest() {
            if (testRunning || confirmBrightnessPreview) return
            confirmBrightnessPreview = true
            refresh()
        }

        override fun confirmBrightnessPreview() {
            confirmBrightnessPreview = false
            refresh()
            if (testRunning) return
            lifecycleScope.launch { brightnessTest() }
        }

        override fun cancelBrightnessPreview() {
            confirmBrightnessPreview = false
            refresh()
        }
    }

    /**
     * Save the current value, request the target, put the original back and confirm by reading (01 §7.3).
     * Separate from the Instagram integration; it only proves this phone accepts the write.
     */
    private suspend fun brightnessTest() {
        val access = engine.brightnessAccess()
        val original = access.read() ?: return
        val state = engine.state()
        val target = minOf(original.level, Levels.target(state.settings, Platform.ANDROID))
        if (original.level > target && original.mode == BrightnessMode.AUTO && !state.settings.androidTemporaryManualConsent) {
            message = R.string.msg_need_consent
            refresh()
            return
        }
        testRunning = true
        refresh()
        try {
            if (!engine.beginBrightnessTest(original)) return
            Capability.refresh(this, engine)
            if (original.level > target) {
                if (original.mode == BrightnessMode.AUTO) access.writeMode(BrightnessMode.MANUAL)
                access.writeLevel(target)
            }
            val dimmed = access.read()
            val expectedMode = if (original.level > target) BrightnessMode.MANUAL else original.mode
            val dimVerified = dimmed != null && dimmed.level == target && dimmed.mode == expectedMode
            refresh()
            delay(3_000)
            if (!engine.restoreBrightnessTest()) {
                message = R.string.msg_not_back
            } else if (dimVerified) {
                engine.storage.recordRun(Capability.TEST_RUN, System.currentTimeMillis())
            } else {
                message = R.string.msg_write_failed
            }
        } catch (cancelled: CancellationException) {
            undoInterruptedTest()
            throw cancelled
        } catch (_: Exception) {
            message = R.string.msg_write_failed
            undoInterruptedTest()
        } finally {
            testRunning = false
            Capability.refresh(this, engine)
            refresh()
        }
    }

    private fun undoInterruptedTest() {
        if (runCatching { engine.restoreBrightnessTest() }.getOrDefault(false).not()) {
            message = R.string.msg_not_back
        }
    }
}

interface Actions {
    fun setEnabled(on: Boolean)
    fun setTarget(percent: Int)
    fun setAutoConsent(on: Boolean)
    fun manualRestore()
    fun keepCurrent()
    fun resetData()
    fun open(target: Screen)
    fun openSystemSettings(r: Requirement)
    fun openWebsite(section: String)
    fun registerWording(item: RecentNotifications.Item)
    fun removeWording(id: String)
    fun dismissMessage()
    fun runBrightnessTest()
    fun confirmBrightnessPreview()
    fun cancelBrightnessPreview()
}
