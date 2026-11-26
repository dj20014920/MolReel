package app.reeldim.ui

import android.content.Intent
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.core.net.toUri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.lifecycleScope
import app.reeldim.ChosenApp
import app.reeldim.DimService
import app.reeldim.DimWidget
import app.reeldim.Prefs
import app.reeldim.engine.InstalledApp
import app.reeldim.engine.InstalledApps
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

/** What the screen shows, rebuilt from [Prefs] and the accessibility state on every change. */
data class Ui(
    val serviceOn: Boolean,
    val consented: Boolean,
    val enabled: Boolean,
    val strength: Int,
    val apps: List<ChosenApp>,
    /** Chosen apps the user switched off (they stay in the list but do not dim). */
    val offIds: Set<String>,
    /** The widget's "add" tile asked for the app picker; cleared once it is shown. */
    val openPicker: Boolean,
    val installed: List<InstalledApp>,
    val showDisclosure: Boolean,
    /** 1.0.1 was updated while holding the screen dark: non-null while it still is; true if auto-brightness was on. */
    val leftDim: Boolean?,
)

class MainActivity : ComponentActivity() {
    private lateinit var prefs: Prefs
    private var ui by mutableStateOf<Ui?>(null)
    private var showDisclosure = false
    private var installed: List<InstalledApp> = emptyList()
    private var openPicker = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge()
        prefs = Prefs(this)
        showDisclosure = savedInstanceState?.getBoolean(DISCLOSURE) ?: false
        if (savedInstanceState == null) openPicker = intent.getBooleanExtra(DimWidget.EXTRA_ADD_APPS, false)
        setContent {
            ReelDimTheme {
                val current = ui ?: return@ReelDimTheme
                if (current.showDisclosure) {
                    // Leaving the disclosure any other way than "Agree" is not consent (Play User Data policy).
                    BackHandler { actions.decline() }
                    DisclosureScreen(actions)
                } else {
                    HomeScreen(current, actions)
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getBooleanExtra(DimWidget.EXTRA_ADD_APPS, false)) {
            openPicker = true
            refresh()
        }
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(DISCLOSURE, showDisclosure)
    }

    override fun onResume() {
        super.onResume()
        refresh()
    }

    override fun onPause() {
        // A slider drag that turned into a scroll never reports its end; never leave this screen at the preview.
        preview(null)
        super.onPause()
    }

    /**
     * True while the screen is still exactly where 1.0.1 left it (its manual dim level). Any change since then is
     * the user's own, so the reminder is dropped for good.
     */
    private fun leftDim(): Boolean? {
        val (dimLevel, wasAuto) = prefs.leftDim ?: return null
        val now = runCatching { Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS) }.getOrNull()
        val manual = runCatching { Settings.System.getInt(contentResolver, Settings.System.SCREEN_BRIGHTNESS_MODE) }.getOrNull() ==
            Settings.System.SCREEN_BRIGHTNESS_MODE_MANUAL
        if (!manual || now != dimLevel) {
            prefs.leftDim = null
            return null
        }
        return wasAuto
    }

    private fun refresh() {
        ui = Ui(
            serviceOn = DimService.isOn(this),
            consented = prefs.consented,
            enabled = prefs.enabled,
            strength = prefs.strength,
            apps = prefs.apps,
            offIds = prefs.offIds,
            openPicker = openPicker,
            installed = installed,
            showDisclosure = showDisclosure,
            leftDim = leftDim(),
        )
    }

    /** Shows the chosen level on this screen while the slider moves; the service is idle while MolReel is in front. */
    private fun preview(percent: Int?) {
        window.attributes = window.attributes.apply {
            screenBrightness = percent?.let { it / 100f } ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
    }

    /** Opens MolReel's own page in Settings › Accessibility where possible, else the accessibility list. */
    private fun openAccessibilitySettings() {
        val name = DimService.component(this).flattenToString()
        val details = Intent("android.settings.ACCESSIBILITY_DETAILS_SETTINGS").putExtra(Intent.EXTRA_COMPONENT_NAME, name)
        val list = Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS)
            .putExtra(":settings:fragment_args_key", name)
            .putExtra(":settings:show_fragment_args", Bundle().apply { putString(":settings:fragment_args_key", name) })
        if (runCatching { startActivity(details) }.isFailure) runCatching { startActivity(list) }
    }

    val actions = object : Actions {
        override fun turnOn() {
            if (prefs.consented) openAccessibilitySettings() else { showDisclosure = true; refresh() }
        }

        override fun agree() {
            prefs.consented = true
            showDisclosure = false
            refresh()
            if (!DimService.isOn(this@MainActivity)) openAccessibilitySettings()
        }

        override fun decline() {
            showDisclosure = false
            refresh()
        }

        override fun setEnabled(on: Boolean) { prefs.enabled = on; refresh() }

        override fun previewStrength(percent: Int) = preview(percent)

        override fun setStrength(percent: Int) { preview(null); prefs.strength = percent; refresh() }

        override fun loadInstalledApps() {
            lifecycleScope.launch {
                installed = withContext(Dispatchers.IO) { InstalledApps.launcherApps(this@MainActivity) }
                refresh()
            }
        }

        override fun addApps(apps: List<InstalledApp>) {
            prefs.apps = prefs.apps + apps.map { ChosenApp(it.packageName, it.label) }
            refresh()
        }

        override fun setAppOn(id: String, on: Boolean) { prefs.setAppOn(id, on); refresh() }

        override fun pickerShown() { openPicker = false; refresh() }

        override fun removeApp(id: String) { prefs.apps = prefs.apps.filterNot { it.id == id }; refresh() }

        override fun openDisplaySettings() {
            runCatching { startActivity(Intent(Settings.ACTION_DISPLAY_SETTINGS)) }
        }

        override fun dismissLeftDim() { prefs.leftDim = null; refresh() }

        override fun openWebsite(section: String) {
            runCatching { startActivity(Intent(Intent.ACTION_VIEW, "https://molreel.pages.dev/#$section".toUri())) }
        }
    }
}

interface Actions {
    fun turnOn()
    fun agree()
    fun decline()
    fun setEnabled(on: Boolean)
    fun previewStrength(percent: Int)
    fun setStrength(percent: Int)
    fun loadInstalledApps()
    fun addApps(apps: List<InstalledApp>)
    fun setAppOn(id: String, on: Boolean)
    fun pickerShown()
    fun removeApp(id: String)
    fun openDisplaySettings()
    fun dismissLeftDim()
    fun openWebsite(section: String)
}

private const val DISCLOSURE = "disclosure"
