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
import app.reeldim.core.INSTAGRAM_TARGET
import app.reeldim.core.INSTAGRAM_TARGET_ID
import app.reeldim.core.Levels
import app.reeldim.core.NO_TARGET
import app.reeldim.core.Platform
import app.reeldim.core.RecoveryResolution
import app.reeldim.core.ReelTemplate
import app.reeldim.core.RuntimeState
import app.reeldim.core.SessionState
import app.reeldim.core.SettingsPatch
import app.reeldim.core.SettingsValidation
import app.reeldim.core.Target
import app.reeldim.engine.Capability
import app.reeldim.engine.AndroidEnvironmentContext
import app.reeldim.engine.EnvironmentObservation
import app.reeldim.engine.MonitoringService
import app.reeldim.engine.InstalledApp
import app.reeldim.engine.InstalledApps
import app.reeldim.engine.Requirement
import app.reeldim.notify.RecentNotifications
import app.reeldim.notify.SenderIdentity
import app.reeldim.notify.SenderSelection
import app.reeldim.core.Classifier
import app.reeldim.core.Classification
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

enum class Screen { HOME, TARGETS, SETUP, WORDING, SENDERS, HISTORY }

/** Everything the screens show, rebuilt from the engine and store whenever something changes. */
data class UiState(
    val state: RuntimeState,
    val missing: List<Requirement>,
    val templates: List<ReelTemplate>,
    val senderSelection: SenderSelection,
    val installedApps: List<InstalledApp>,
    val recent: List<RecentNotifications.Item>,
    val diagnostics: List<DiagnosticRecord>,
    val currentRaw: Int?,
    val testSnapshot: BrightnessTestSnapshot?,
    val persistenceUnavailable: Boolean,
    val testRunning: Boolean,
    val confirmBrightnessPreview: Boolean,
    val message: Int?,
)

class MainActivity : ComponentActivity() {
    private val engine get() = (application as ReelDimApplication).engine
    private var ui by mutableStateOf<UiState?>(null)
    private var screen by mutableStateOf(Screen.HOME)
    private var autoOpenTargetPicker = false
    private var testRunning = false
    private var confirmBrightnessPreview = false
    private var message: Int? = null
    private var installedApps: List<InstalledApp> = emptyList()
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
                    Screen.TARGETS -> TargetsScreen(
                        ui = current,
                        actions = actions,
                        onBack = { screen = Screen.HOME },
                        autoOpenPicker = autoOpenTargetPicker,
                        onAutoPickerConsumed = { autoOpenTargetPicker = false },
                    )
                    Screen.SETUP -> SetupScreen(current, actions) { screen = Screen.HOME }
                    Screen.WORDING -> WordingScreen(current, actions) { screen = Screen.SETUP }
                    Screen.SENDERS -> SenderScreen(current, actions) { screen = Screen.HOME }
                    Screen.HISTORY -> HistoryScreen(current) { screen = Screen.HOME }
                }
                BrightnessPreviewDialog(current.confirmBrightnessPreview, actions)
                MessageDialog(current.message, actions::dismissMessage)
            }
        }
    }

    override fun onResume() {
        super.onResume()
        engine.addListener(onEngine)
        // Reels was folded into "when opened": tapping any Instagram notification opens Instagram, which dims anyway.
        if (engine.state().settings.targets.any { it.verifiedWording }) {
            updateTargets { list -> list.map { if (it.verifiedWording) it.copy(entry = true, verifiedWording = false) else it } }
        }
        if (!testRunning) {
            undoInterruptedTest()
            // MolReel being in front is an exit observation even when Usage Access is unavailable.
            // The engine settles an unconfirmed session on this reading (RecoveryResolution).
            engine.dispatch(EventKind.OtherAppForegroundConfirmed, foregroundTargetAtStart = NO_TARGET)
            if (engine.state().session?.state == SessionState.RECOVERY_REQUIRED) {
                // The restore did not take either: never leave dimming blocked behind a question.
                engine.dispatch(EventKind.RecoveryDismissed)
                message = R.string.msg_not_back
            }
        }
        startMonitoringIfWanted()
        refresh()
    }

    private fun startMonitoringIfWanted() {
        val state = engine.state()
        if (state.settings.enabled && state.settings.targets.any { it.entry || it.notification || it.verifiedWording }) {
            if (!MonitoringService.start(this)) message = R.string.msg_monitoring_failed
        }
    }

    override fun onPause() {
        engine.removeListener(onEngine)
        super.onPause()
    }

    private fun refresh() {
        val observation = Capability.refresh(this, engine)
        if (observation == EnvironmentObservation.CHANGED || observation == EnvironmentObservation.LEGACY_UNVERIFIABLE) {
            RecentNotifications.clear()
        }
        val missing = Capability.missing(this, engine)
        val state = engine.state()
        val environment = AndroidEnvironmentContext.capture(this, engine.installationId)
        ui = UiState(
            state = state,
            missing = missing,
            templates = engine.templates(environment),
            senderSelection = engine.senderSelection(),
            installedApps = installedApps,
            recent = RecentNotifications.snapshot(),
            diagnostics = engine.diagnostics(),
            currentRaw = engine.readBrightness()?.level,
            testSnapshot = engine.testSnapshot(),
            persistenceUnavailable = engine.persistenceUnavailable,
            testRunning = testRunning,
            confirmBrightnessPreview = confirmBrightnessPreview,
            message = message,
        )
    }

    val actions = object : Actions {
        override fun setEnabled(on: Boolean) {
            if (engine.persistenceUnavailable) return
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(enabled = on)))
            if (on) startMonitoringIfWanted()
        }

        override fun setTarget(percent: Int) {
            if (engine.persistenceUnavailable) return
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(targetBrightness = percent / 100.0)))
        }

        override fun setAutoConsent(on: Boolean) {
            if (engine.persistenceUnavailable) return
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(androidTemporaryManualConsent = on)))
        }

        override fun setSelectedOnly(on: Boolean) {
            val selection = engine.senderSelection()
            changeSenderSelection(on, selection.sender, selection.generation)
        }

        override fun selectSender(item: RecentNotifications.Item) {
            val environment = AndroidEnvironmentContext.capture(this@MainActivity, engine.installationId) ?: return
            val selection = engine.senderSelection()
            val sender = item.senderIdentity ?: return
            if (item !in RecentNotifications.snapshot() || item.environmentKey != environment.key() ||
                item.proofGeneration != engine.environmentProofGeneration(environment) || item.selectionGeneration != selection.generation ||
                Classifier(engine.templates(environment).filter { it.verified }).classify(item.content) != Classification.REEL_SHARE
            ) {
                message = R.string.msg_environment_changed
                refresh()
                return
            }
            changeSenderSelection(true, sender, selection.generation)
        }

        override fun removeSender() {
            val selection = engine.senderSelection()
            // Stay fail-closed if selected-only was active; removing a person never silently enables everyone.
            changeSenderSelection(selection.selectedOnly, null, selection.generation)
        }

        override fun manualRestore() {
            val preview = engine.testSnapshot()
            if (engine.persistenceUnavailable) {
                message = R.string.msg_storage_unavailable
                refresh()
                return
            }
            if (preview != null) {
                if (!engine.restoreBrightnessTest(manuallyApproved = true)) {
                    message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.msg_not_back
                }
                Capability.refresh(this@MainActivity, engine)
                refresh()
                return
            }
            engine.dispatch(EventKind.ManualRestoreRequested)
        }

        override fun resetData() {
            if (engine.testSnapshot() != null) undoInterruptedTest()
            if (engine.persistenceUnavailable) {
                message = R.string.msg_storage_unavailable
                refresh()
                return
            }
            RecentNotifications.clear()
            engine.dispatch(EventKind.DataResetRequested)
            refresh()
        }

        override fun open(target: Screen) {
            if (target == Screen.TARGETS) {
                lifecycleScope.launch {
                    installedApps = withContext(Dispatchers.IO) { InstalledApps.launcherApps(this@MainActivity) }
                    refresh()
                }
            }
            if (target != Screen.TARGETS) autoOpenTargetPicker = false
            screen = target
            refresh()
        }

        override fun openTargetPicker() {
            lifecycleScope.launch {
                installedApps = withContext(Dispatchers.IO) { InstalledApps.launcherApps(this@MainActivity) }
                autoOpenTargetPicker = true
                screen = Screen.TARGETS
                refresh()
            }
        }

        override fun refreshInstalledApps() {
            lifecycleScope.launch {
                installedApps = withContext(Dispatchers.IO) { InstalledApps.launcherApps(this@MainActivity) }
                refresh()
            }
        }

        override fun addTargets(apps: List<InstalledApp>, triggers: TargetTriggers) {
            autoOpenTargetPicker = false
            updateTargets { current ->
                val known = current.map { it.id }.toSet()
                current + apps.distinctBy { it.packageName }.filter { it.packageName !in known }
                    .map { triggers.apply(Target(it.packageName, it.label)) }
                    // An app left with nothing on would never dim.
                    .filterNot { TargetTriggers.of(it).isEmpty }
            }
            if (Capability.missing(this@MainActivity, engine).any { it != Requirement.MONITORING }) screen = Screen.SETUP
        }

        override fun removeTarget(id: String) = updateTargets { list -> list.filterNot { it.id == id } }

        override fun setTriggers(id: String, triggers: TargetTriggers) = updateTargets { list ->
            list.map { if (it.id == id) triggers.apply(it) else it }
        }

        override fun setBannerVisible(ms: Int) {
            if (engine.persistenceUnavailable) return
            engine.dispatch(EventKind.SettingsChanged(SettingsPatch(bannerVisibleMs = ms.toDouble())))
            refresh()
        }

        override fun openSystemSettings(r: Requirement) {
            val intent = when (r) {
                Requirement.NOTIFICATION_ACCESS -> Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
                Requirement.WRITE_SETTINGS -> Intent(Settings.ACTION_MANAGE_WRITE_SETTINGS, "package:$packageName".toUri())
                Requirement.USAGE_ACCESS -> Intent(Settings.ACTION_USAGE_ACCESS_SETTINGS)
                Requirement.MONITORING -> {
                    if (!MonitoringService.start(this@MainActivity)) message = R.string.msg_monitoring_failed
                    refresh()
                    return
                }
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
            val observation = Capability.refresh(this@MainActivity, engine)
            if (engine.persistenceUnavailable) {
                message = R.string.msg_storage_unavailable
                refresh()
                return
            }
            if (observation == EnvironmentObservation.CHANGED || observation == EnvironmentObservation.LEGACY_UNVERIFIABLE) {
                RecentNotifications.clear()
                message = R.string.msg_environment_changed
                refresh()
                return
            }
            val environment = AndroidEnvironmentContext.capture(this@MainActivity, engine.installationId)
            if (environment == null) {
                message = R.string.msg_environment_unavailable
                refresh()
                return
            }
            val proofGeneration = engine.environmentProofGeneration(environment)
            if (proofGeneration == null) {
                message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.msg_environment_unavailable
                refresh()
                return
            }
            if (item !in RecentNotifications.snapshot() || item.environmentKey != environment.key() ||
                item.proofGeneration != proofGeneration
            ) {
                message = R.string.msg_environment_changed
                refresh()
                return
            }
            val pattern = RecentNotifications.template(item) ?: return
            val language = if (pattern.any { it in '가'..'힣' }) "ko" else "en"
            if (!engine.addTemplate(ReelTemplate("user-${pattern.hashCode().toUInt()}", language, pattern, verified = true), environment, proofGeneration)) {
                message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.msg_environment_changed
                refresh()
                return
            }
            Capability.refresh(this@MainActivity, engine)
            refresh()
        }

        override fun removeWording(id: String) {
            if (!engine.removeTemplate(id)) {
                message = R.string.msg_storage_unavailable
                refresh()
                return
            }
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

    private fun updateTargets(transform: (List<Target>) -> List<Target>) {
        if (engine.persistenceUnavailable) return
        val next = transform(engine.state().settings.targets).sortedBy { it.id }
        if (next.size > SettingsValidation.MAX_TARGETS) {
            message = R.string.targets_limit
            refresh()
            return
        }
        engine.dispatch(EventKind.SettingsChanged(SettingsPatch(targets = next)))
        startMonitoringIfWanted()
        refresh()
    }

    private fun changeSenderSelection(selectedOnly: Boolean, sender: SenderIdentity?, generation: String) {
        if (!engine.changeSenderSelection(selectedOnly, sender, generation)) {
            message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.sender_change_blocked
        } else {
            RecentNotifications.clear()
        }
        refresh()
    }

    /**
     * Save the current value, request the target, put the original back and confirm by reading (01 §7.3).
     * Separate from the Instagram integration; it only proves this phone accepts the write.
     */
    private suspend fun brightnessTest() {
        Capability.refresh(this, engine)
        if (engine.persistenceUnavailable) {
            message = R.string.msg_storage_unavailable
            refresh()
            return
        }
        val environmentAtStart = AndroidEnvironmentContext.capture(this, engine.installationId)
        if (environmentAtStart == null) {
            message = R.string.msg_environment_unavailable
            refresh()
            return
        }
        val proofGenerationAtStart = engine.environmentProofGeneration(environmentAtStart)
        if (proofGenerationAtStart == null) {
            message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.msg_environment_unavailable
            refresh()
            return
        }
        val access = engine.brightnessAccess()
        val original = access.read()
        if (original == null) {
            message = R.string.msg_read_failed
            refresh()
            return
        }
        if (original.level !in 0..255 || original.mode == null) {
            message = R.string.msg_read_failed
            refresh()
            return
        }
        val state = engine.state()
        val target = minOf(original.level, Levels.target(state.settings, Platform.ANDROID))
        if (original.level <= target) {
            message = R.string.msg_test_too_dim
            refresh()
            return
        }
        if (original.level > target && original.mode == BrightnessMode.AUTO && !state.settings.androidTemporaryManualConsent) {
            message = R.string.msg_need_consent
            refresh()
            return
        }
        if (!engine.beginBrightnessTest(original)) {
            message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.msg_test_busy
            refresh()
            return
        }
        testRunning = true
        refresh()
        try {
            Capability.refresh(this, engine)
            if (engine.persistenceUnavailable) {
                message = R.string.msg_storage_unavailable
                undoInterruptedTest()
                return
            }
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
                undoInterruptedTest()
            } else if (dimVerified) {
                val environmentAtEnd = AndroidEnvironmentContext.capture(this, engine.installationId)
                if (environmentAtEnd == null) {
                    message = R.string.msg_environment_unavailable
                } else {
                    val proofGenerationAtEnd = engine.environmentProofGeneration(environmentAtEnd)
                    if (engine.persistenceUnavailable) {
                        message = R.string.msg_storage_unavailable
                    } else if (environmentAtEnd != environmentAtStart || proofGenerationAtEnd != proofGenerationAtStart) {
                        message = R.string.msg_environment_changed
                    } else if (!engine.recordBrightnessTestRun(System.currentTimeMillis(), environmentAtStart, proofGenerationAtStart)) {
                        message = if (engine.persistenceUnavailable) R.string.msg_storage_unavailable else R.string.msg_environment_changed
                    }
                }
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

    /**
     * An unfinished brightness check is settled without asking: still at the check's dim → put the saved value back;
     * anything else (already back, or the user's own change) → keep it.
     */
    private fun undoInterruptedTest() {
        if (runCatching { engine.restoreBrightnessTest() }.getOrDefault(false)) return
        if (engine.persistenceUnavailable) {
            message = R.string.msg_storage_unavailable
            return
        }
        val snapshot = engine.testSnapshot() ?: return
        val stillDim = RecoveryResolution.checkStillDimmed(snapshot, engine.readBrightness())
        if (stillDim && engine.restoreBrightnessTest(manuallyApproved = true)) return
        engine.dismissBrightnessTest()
        if (stillDim) message = R.string.msg_not_back
    }
}

interface Actions {
    fun setEnabled(on: Boolean)
    fun setTarget(percent: Int)
    fun setAutoConsent(on: Boolean)
    fun refreshInstalledApps()
    fun addTargets(apps: List<InstalledApp>, triggers: TargetTriggers)
    fun removeTarget(id: String)
    fun setTriggers(id: String, triggers: TargetTriggers)
    fun setBannerVisible(ms: Int)
    fun setSelectedOnly(on: Boolean)
    fun selectSender(item: RecentNotifications.Item)
    fun removeSender()
    fun manualRestore()
    fun resetData()
    fun open(target: Screen)
    fun openTargetPicker()
    fun openSystemSettings(r: Requirement)
    fun openWebsite(section: String)
    fun registerWording(item: RecentNotifications.Item)
    fun removeWording(id: String)
    fun dismissMessage()
    fun runBrightnessTest()
    fun confirmBrightnessPreview()
    fun cancelBrightnessPreview()
}
