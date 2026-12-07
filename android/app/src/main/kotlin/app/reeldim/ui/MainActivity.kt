package app.reeldim.ui

import android.Manifest
import android.annotation.SuppressLint
import android.content.pm.ApplicationInfo
import android.content.Intent
import android.graphics.Color as AndroidColor
import android.os.Bundle
import android.provider.Settings
import android.view.WindowManager
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.BackHandler
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.core.net.toUri
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.lifecycle.lifecycleScope
import app.reeldim.AppMode
import app.reeldim.ChosenApp
import app.reeldim.DimService
import app.reeldim.BillingUi
import app.reeldim.DimWidget
import app.reeldim.HomeMode
import app.reeldim.KeywordNotificationListener
import app.reeldim.LeaveMode
import app.reeldim.Place
import app.reeldim.Prefs
import app.reeldim.ProBilling
import app.reeldim.ProState
import app.reeldim.R
import app.reeldim.TrialStore
import app.reeldim.engine.InstalledApp
import app.reeldim.engine.InstalledApps
import com.google.android.gms.location.LocationServices
import com.google.android.gms.location.Priority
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
    val pro: ProState,
    /** The time [pro] was judged at (trial days left and the lock state are relative to it). */
    val now: Long,
    /** Chosen apps that wait for Pro: shown with a lock, reading as off. */
    val gated: Set<String>,
    val billing: BillingUi,
    val paywall: Boolean,
    /** The app whose switch (or add) opened the paywall; the paywall can make it the free one. */
    val paywallApp: String?,
    /** One plain line under the paywall or home mode, or null. */
    val notice: Int?,
    /** 0 = none, 1 / 2 = the location disclosure before the foreground / background permission. */
    val locStep: Int,
    val homeSet: Boolean,
    /** Home is set and both location permissions are given, so the geofence is being watched. */
    val watching: Boolean,
    val placePicker: Boolean,
    /** Do Not Disturb access is granted (silent mode and Do Not Disturb need it). */
    val access: Boolean,
    /** The note on removing away mode completely is showing. */
    val offHint: Boolean,
    /** The "customize widget" screen is open. */
    val widgetLayout: Boolean,
    val homeModeScreen: Boolean,
    val settingsScreen: Boolean,
    val appModes: Map<String, AppMode>,
    val keywordsByApp: Map<String, List<String>>,
    val notifyServiceOn: Boolean,
    val notifyConsented: Boolean,
    val showNotifyDisclosure: Boolean,
    val editingApp: EditingApp?,
)

class MainActivity : ComponentActivity() {
    private lateinit var prefs: Prefs
    private var ui by mutableStateOf<Ui?>(null)
    private var showDisclosure = false
    private var installed: List<InstalledApp> = emptyList()
    private var openPicker = false
    private lateinit var billing: ProBilling
    private var billingUi = BillingUi()
    private var paywall = false
    private var paywallApp: String? = null
    private var notice: Int? = null
    private var locStep = 0
    private var placePicker = false
    private var offHint = false
    private var widgetLayout = false
    private var homeModeScreen = false
    private var settingsScreen = false
    private var showNotifyDisclosure = false
    private var editingApp: EditingApp? = null
    private var pendingProMode: AppMode? = null
    private var debugForceFree = false

    private fun isDebuggable(): Boolean = (applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE) != 0

    private val askLocation = registerForActivityResult(ActivityResultContracts.RequestMultiplePermissions()) {
        if (HomeMode.fineGranted(this)) fixHome() else { notice = R.string.home_denied; refresh() }
    }
    private val askAlways = registerForActivityResult(ActivityResultContracts.RequestPermission()) {
        HomeMode.sync(this)
        if (!HomeMode.alwaysGranted(this)) notice = R.string.home_denied
        refresh()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.auto(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT),
            navigationBarStyle = SystemBarStyle.auto(AndroidColor.TRANSPARENT, AndroidColor.TRANSPARENT),
        )
        prefs = Prefs(this)
        billing = ProBilling(this, prefs, { billingUi = it; refresh() }, { notice = it; refresh() })
        showDisclosure = savedInstanceState?.getBoolean(DISCLOSURE) ?: false
        paywall = savedInstanceState?.getBoolean(PAYWALL) ?: false
        paywallApp = savedInstanceState?.getString(PAYWALL_APP)
        locStep = savedInstanceState?.getInt(LOC_STEP) ?: 0
        placePicker = savedInstanceState?.getBoolean(PLACE_PICKER) ?: false
        offHint = savedInstanceState?.getBoolean(OFF_HINT) ?: false
        widgetLayout = savedInstanceState?.getBoolean(WIDGET_LAYOUT) ?: false
        homeModeScreen = savedInstanceState?.getBoolean(HOME_MODE_SCREEN) ?: false
        settingsScreen = savedInstanceState?.getBoolean(SETTINGS_SCREEN) ?: false
        openPicker = savedInstanceState?.getBoolean(OPEN_PICKER) ?: false
        notice = savedInstanceState?.getInt(NOTICE)?.takeIf { it != 0 }
        showNotifyDisclosure = savedInstanceState?.getBoolean(NOTIFY_DISCLOSURE) ?: false
        val editId = savedInstanceState?.getString(EDITING_APP_ID)
        val editLabel = savedInstanceState?.getString(EDITING_APP_LABEL)
        if (editId != null && editLabel != null) {
            editingApp = EditingApp(
                id = editId,
                label = editLabel,
                isNew = savedInstanceState.getBoolean(EDITING_APP_NEW, false),
                preferredMode = savedInstanceState.getString(EDITING_APP_MODE)?.let(AppMode::fromRaw),
                draftMode = savedInstanceState.getString(EDITING_APP_DRAFT_MODE)?.let(AppMode::fromRaw),
                draftKeywords = savedInstanceState.getStringArrayList(EDITING_APP_DRAFT_KEYWORDS)?.toList(),
                draftInput = savedInstanceState.getString(EDITING_APP_DRAFT_INPUT).orEmpty(),
            )
        }
        pendingProMode = savedInstanceState?.getString(PENDING_PRO_MODE)?.let(AppMode::fromRaw)
        if (savedInstanceState == null) {
            if (isDebuggable()) {
                debugForceFree = intent.getBooleanExtra(EXTRA_DEBUG_FORCE_FREE, false)
            }
            openPicker = intent.getBooleanExtra(DimWidget.EXTRA_ADD_APPS, false)
            intent.getStringExtra(DimWidget.EXTRA_PAYWALL_APP)?.let { paywall = true; paywallApp = it }
            if (intent.getBooleanExtra(DimWidget.EXTRA_PAYWALL, false)) paywall = true
        }
        // First launch after a (re)install: a trial that started before is still in Block Store, and it wins.
        TrialStore.read(this) { stored ->
            val local = prefs.pro.trialStartedAt
            if (stored != null && (local == null || stored < local)) { prefs.pro = prefs.pro.copy(trialStartedAt = stored); refresh() }
        }
        setContent {
            ReelDimTheme {
                val current = ui ?: return@ReelDimTheme
                if (current.showDisclosure) {
                    // Leaving the disclosure any other way than "Agree" is not consent (Play User Data policy).
                    BackHandler { actions.decline() }
                    DisclosureScreen(actions)
                } else if (current.showNotifyDisclosure) {
                    BackHandler { actions.declineNotify() }
                    NotificationDisclosureScreen(actions)
                } else if (current.locStep != 0) {
                    BackHandler { actions.locDecline() }
                    LocationDisclosureScreen(current.locStep, actions)
                } else if (current.paywall) {
                    BackHandler { actions.closePaywall() }
                    PaywallScreen(current, actions)
                } else if (current.editingApp != null) {
                    BackHandler { actions.closeAppMode() }
                    AppModeScreen(current, current.editingApp, actions)
                } else if (current.widgetLayout) {
                    BackHandler { actions.closeWidgetLayout() }
                    WidgetLayoutScreen(null, 4, onDone = actions::closeWidgetLayout)
                } else if (current.homeModeScreen) {
                    BackHandler { actions.closeHomeMode() }
                    HomeModeScreen(current, actions)
                } else if (current.settingsScreen) {
                    BackHandler { actions.closeSettings() }
                    SettingsScreen(current, actions)
                } else {
                    HomeScreen(current, actions)
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (isDebuggable() && intent.hasExtra(EXTRA_DEBUG_FORCE_FREE)) {
            debugForceFree = intent.getBooleanExtra(EXTRA_DEBUG_FORCE_FREE, false)
            refresh()
        }
        if (intent.getBooleanExtra(DimWidget.EXTRA_ADD_APPS, false)) {
            openPicker = true
            refresh()
        }
        intent.getStringExtra(DimWidget.EXTRA_PAYWALL_APP)?.let { showPaywall(it) }
        if (intent.getBooleanExtra(DimWidget.EXTRA_PAYWALL, false)) showPaywall(null)
    }

    override fun onSaveInstanceState(outState: Bundle) {
        super.onSaveInstanceState(outState)
        outState.putBoolean(DISCLOSURE, showDisclosure)
        outState.putBoolean(PAYWALL, paywall)
        outState.putString(PAYWALL_APP, paywallApp)
        outState.putInt(LOC_STEP, locStep)
        outState.putBoolean(PLACE_PICKER, placePicker)
        outState.putBoolean(OFF_HINT, offHint)
        outState.putBoolean(WIDGET_LAYOUT, widgetLayout)
        outState.putBoolean(HOME_MODE_SCREEN, homeModeScreen)
        outState.putBoolean(SETTINGS_SCREEN, settingsScreen)
        outState.putBoolean(OPEN_PICKER, openPicker)
        notice?.let { outState.putInt(NOTICE, it) }
        outState.putBoolean(NOTIFY_DISCLOSURE, showNotifyDisclosure)
        editingApp?.let {
            outState.putString(EDITING_APP_ID, it.id)
            outState.putString(EDITING_APP_LABEL, it.label)
            outState.putBoolean(EDITING_APP_NEW, it.isNew)
            it.preferredMode?.let { mode -> outState.putString(EDITING_APP_MODE, mode.raw) }
            it.draftMode?.let { mode -> outState.putString(EDITING_APP_DRAFT_MODE, mode.raw) }
            it.draftKeywords?.let { kws -> outState.putStringArrayList(EDITING_APP_DRAFT_KEYWORDS, ArrayList(kws)) }
            outState.putString(EDITING_APP_DRAFT_INPUT, it.draftInput)
        }
        pendingProMode?.let { outState.putString(PENDING_PRO_MODE, it.raw) }
    }

    override fun onResume() {
        super.onResume()
        // Every resume: a refund, or a purchase made on another phone, shows up here. Geofences are dropped on reboot.
        billing.refresh()
        HomeMode.sync(this)
        DimWidget.refresh(this)
        refresh()
    }

    override fun onDestroy() {
        billing.close()
        super.onDestroy()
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
        val forceFree = debugForceFree && isDebuggable()
        // A purchase went through (here, or on another phone): the paywall's job is done.
        if (paywall && !forceFree && prefs.pro.owned) return unlock()
        val now = System.currentTimeMillis()
        val shownPro = if (forceFree) prefs.pro.copy(owned = false, trialStartedAt = null) else prefs.pro
        val shownGated = if (forceFree) {
            val off = prefs.offIds
            val on = prefs.apps.map { it.id }.filter { it !in off }
            val proOnly = prefs.proOnlyIds()
            on.filter { shownPro.gated(on, it, now, proOnly) }.toSet()
        } else {
            prefs.gatedIds()
        }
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
            pro = shownPro,
            now = now,
            gated = shownGated,
            billing = billingUi,
            paywall = paywall,
            paywallApp = paywallApp,
            notice = notice,
            locStep = locStep,
            homeSet = prefs.home != null,
            watching = prefs.home != null && HomeMode.fineGranted(this) && HomeMode.alwaysGranted(this),
            placePicker = placePicker,
            access = HomeMode.accessGranted(this),
            offHint = offHint,
            widgetLayout = widgetLayout,
            homeModeScreen = homeModeScreen,
            settingsScreen = settingsScreen,
            appModes = prefs.appModes,
            keywordsByApp = prefs.keywordsByApp,
            notifyServiceOn = KeywordNotificationListener.isOn(this),
            notifyConsented = prefs.notifyConsented,
            showNotifyDisclosure = showNotifyDisclosure,
            editingApp = editingApp,
        )
    }

    private fun showPaywall(app: String?) {
        paywall = true
        paywallApp = app
        notice = null
        billing.refresh()
        refresh()
    }

    private fun closePaywall() {
        paywall = false
        paywallApp = null
        pendingProMode = null
        notice = null
        refresh()
    }

    /** The app that asked for Pro is switched on once Pro (or the free place) is there. */
    private fun unlock() {
        paywallApp?.let { prefs.setAppOn(it, true) }
        if (editingApp != null && pendingProMode != null && prefs.pro.hasPro(System.currentTimeMillis())) {
            editingApp = editingApp?.copy(preferredMode = pendingProMode)
        }
        pendingProMode = null
        closePaywall()
    }

    /** One fix of where the phone is now becomes home. Nothing else is read, and nothing is sent. */
    @SuppressLint("MissingPermission") // only called once the fine-location permission is granted
    private fun fixHome() {
        LocationServices.getFusedLocationProviderClient(this).getCurrentLocation(Priority.PRIORITY_HIGH_ACCURACY, null)
            .addOnSuccessListener { place ->
                if (place == null) {
                    notice = R.string.home_fix_failed
                } else {
                    HomeMode.setHome(this, place.latitude, place.longitude)
                    notice = null
                    if (!HomeMode.alwaysGranted(this)) locStep = 2
                }
                refresh()
            }
            .addOnFailureListener { notice = R.string.home_fix_failed; refresh() }
    }

    /** Shows the chosen level on this screen while the slider moves; the service is idle while MolReel is in front. */
    private fun preview(percent: Int?) {
        window.attributes = window.attributes.apply {
            screenBrightness = percent?.let { it / 100f } ?: WindowManager.LayoutParams.BRIGHTNESS_OVERRIDE_NONE
        }
    }

    private fun openNotifySettings() {
        val name = KeywordNotificationListener.component(this).flattenToString()
        val intent = Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS)
            .putExtra(":settings:fragment_args_key", name)
            .putExtra(":settings:show_fragment_args", Bundle().apply { putString(":settings:fragment_args_key", name) })
        runCatching { startActivity(intent) }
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

        override fun startAddApp(app: InstalledApp) {
            if (prefs.apps.size >= Prefs.MAX_APPS || prefs.apps.any { it.id == app.packageName }) return
            editingApp = EditingApp(id = app.packageName, label = app.label, isNew = true)
            refresh()
        }

        override fun editApp(id: String) {
            val chosen = prefs.apps.firstOrNull { it.id == id } ?: return
            val label = installed.firstOrNull { it.packageName == id }?.label ?: chosen.label
            editingApp = EditingApp(id = id, label = label, isNew = false)
            refresh()
        }

        override fun closeAppMode() {
            editingApp = null
            refresh()
        }

        override fun updateEditingDraft(mode: AppMode, keywords: List<String>, input: String) {
            val current = editingApp ?: return
            val clearedPreferred = if (current.preferredMode != null && current.preferredMode != mode) null else current.preferredMode
            if (current.preferredMode == clearedPreferred && current.draftMode == mode && current.draftKeywords == keywords && current.draftInput == input) {
                return
            }
            editingApp = current.copy(
                preferredMode = clearedPreferred,
                draftMode = mode,
                draftKeywords = keywords,
                draftInput = input,
            )
            refresh()
        }

        override fun saveAppMode(id: String, label: String, mode: AppMode, keywords: List<String>, isNew: Boolean) {
            if (mode.requiresPro && !prefs.pro.hasPro(System.currentTimeMillis())) {
                pendingProMode = mode
                showPaywall(null)
                return
            }
            if (isNew) {
                if (prefs.apps.size >= Prefs.MAX_APPS) {
                    editingApp = null
                    refresh()
                    return
                }
                prefs.apps = prefs.apps + ChosenApp(id, label)
            }
            prefs.setAppRule(id, mode, keywords)
            if (id in prefs.gatedIds()) {
                if (isNew) prefs.setAppOn(id, false)
                editingApp = null
                showPaywall(id)
                return
            }
            editingApp = null
            if (mode == AppMode.KEYWORD && (!prefs.notifyConsented || !KeywordNotificationListener.isOn(this@MainActivity))) {
                if (!prefs.notifyConsented) showNotifyDisclosure = true else openNotifySettings()
            }
            refresh()
        }

        override fun setAppOn(id: String, on: Boolean) {
            if (prefs.setAppOn(id, on)) refresh() else showPaywall(id)
        }

        override fun pickerShown() { openPicker = false; refresh() }

        override fun removeApp(id: String) { prefs.apps = prefs.apps.filterNot { it.id == id }; refresh() }

        override fun openDisplaySettings() {
            runCatching { startActivity(Intent(Settings.ACTION_DISPLAY_SETTINGS)) }
        }

        override fun dismissLeftDim() { prefs.leftDim = null; refresh() }

        override fun openPaywall() {
            pendingProMode = null
            showPaywall(null)
        }

        override fun openPaywallForMode(mode: AppMode) {
            pendingProMode = mode
            showPaywall(null)
        }

        override fun closePaywall() = this@MainActivity.closePaywall()

        override fun startTrial() {
            // Block Store first: a start from before a reinstall wins, so the week cannot be taken twice.
            TrialStore.read(this@MainActivity) { stored ->
                val pro = prefs.pro
                val now = System.currentTimeMillis()
                val earlier = listOfNotNull(stored, pro.trialStartedAt).minOrNull()
                if (earlier == null) {
                    prefs.pro = pro.copy(trialStartedAt = now)
                    TrialStore.write(this@MainActivity, now)
                    HomeMode.sync(this@MainActivity)
                    unlock()
                } else {
                    prefs.pro = pro.copy(trialStartedAt = earlier)
                    if (prefs.pro.hasPro(now)) unlock() else { notice = R.string.paywall_trial_used; refresh() }
                }
            }
        }

        override fun buy() = billing.buy(this@MainActivity)

        override fun restore() { notice = null; billing.restore() }

        override fun freeThisApp() {
            paywallApp?.let { prefs.makeFree(it) }
            closePaywall()
        }

        override fun setMuteOnLeave(on: Boolean) {
            prefs.pro = prefs.pro.copy(muteOnLeave = on)
            // The first time it is switched off, say how to remove the feature completely.
            if (!on && !prefs.offHintShown) { prefs.offHintShown = true; offHint = true }
            refresh()
        }

        override fun setLeaveMode(mode: LeaveMode) {
            prefs.pro = prefs.pro.copy(leaveMode = mode)
            if (HomeMode.needsAccess(mode) && !HomeMode.accessGranted(this@MainActivity)) openAccess()
            refresh()
        }

        override fun openAccess() {
            runCatching { startActivity(Intent(Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS)) }
        }

        override fun openAppSettings() {
            offHint = false
            runCatching { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, "package:$packageName".toUri())) }
            refresh()
        }

        override fun dismissOffHint() { offHint = false; refresh() }

        override fun openWidgetLayout() { widgetLayout = true; refresh() }

        override fun closeWidgetLayout() { widgetLayout = false; refresh() }

        override fun openHomeMode() { homeModeScreen = true; refresh() }

        override fun closeHomeMode() { homeModeScreen = false; refresh() }

        override fun openSettings() { settingsScreen = true; refresh() }

        override fun closeSettings() { settingsScreen = false; refresh() }

        override fun setRestoreOnArrive(on: Boolean) { prefs.pro = prefs.pro.copy(restoreOnArrive = on); refresh() }

        override fun pickPlace(open: Boolean) { placePicker = open; refresh() }

        override fun setPlace(place: Place) {
            prefs.pro = prefs.pro.copy(place = place)
            placePicker = false
            refresh()
        }

        override fun setHome() {
            notice = null
            if (HomeMode.fineGranted(this@MainActivity)) fixHome() else { locStep = 1; refresh() }
        }

        override fun locAgree() {
            val step = locStep
            locStep = 0
            refresh()
            if (step == 1) askLocation.launch(arrayOf(Manifest.permission.ACCESS_FINE_LOCATION, Manifest.permission.ACCESS_COARSE_LOCATION))
            else askAlways.launch(Manifest.permission.ACCESS_BACKGROUND_LOCATION)
        }

        override fun locDecline() { locStep = 0; notice = R.string.home_denied; refresh() }

        override fun openWebsite(section: String) {
            runCatching { startActivity(Intent(Intent.ACTION_VIEW, "https://molreel.pages.dev/#$section".toUri())) }
        }

        override fun turnOnNotify() {
            if (prefs.notifyConsented) openNotifySettings() else { showNotifyDisclosure = true; refresh() }
        }

        override fun agreeNotify() {
            prefs.notifyConsented = true
            showNotifyDisclosure = false
            refresh()
            if (!KeywordNotificationListener.isOn(this@MainActivity)) openNotifySettings()
        }

        override fun declineNotify() {
            showNotifyDisclosure = false
            refresh()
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
    fun startAddApp(app: InstalledApp)
    fun editApp(id: String)
    fun closeAppMode()
    fun updateEditingDraft(mode: AppMode, keywords: List<String>, input: String)
    fun saveAppMode(id: String, label: String, mode: AppMode, keywords: List<String>, isNew: Boolean)
    fun setAppOn(id: String, on: Boolean)
    fun pickerShown()
    fun removeApp(id: String)
    fun openDisplaySettings()
    fun dismissLeftDim()
    fun openWebsite(section: String)
    fun openPaywall()
    fun openPaywallForMode(mode: AppMode)
    fun closePaywall()
    fun startTrial()
    fun buy()
    fun restore()
    /** Make the app that opened the paywall the one free app. */
    fun freeThisApp()
    fun setMuteOnLeave(on: Boolean)
    fun setLeaveMode(mode: LeaveMode)
    fun openAccess()
    fun openAppSettings()
    fun dismissOffHint()
    fun openWidgetLayout()
    fun closeWidgetLayout()
    fun openHomeMode()
    fun closeHomeMode()
    fun openSettings()
    fun closeSettings()
    fun setRestoreOnArrive(on: Boolean)
    fun pickPlace(open: Boolean)
    fun setPlace(place: Place)
    /** "Use where I am now": walks through the two location steps, then saves one fix as home. */
    fun setHome()
    fun locAgree()
    fun locDecline()
    fun turnOnNotify()
    fun agreeNotify()
    fun declineNotify()
}

private const val DISCLOSURE = "disclosure"
private const val PAYWALL = "paywall"
private const val PAYWALL_APP = "paywallApp"
private const val LOC_STEP = "locStep"
private const val NOTIFY_DISCLOSURE = "notifyDisclosure"
private const val EDITING_APP_ID = "editingAppId"
private const val EDITING_APP_LABEL = "editingAppLabel"
private const val EDITING_APP_NEW = "editingAppNew"
private const val EDITING_APP_MODE = "editingAppMode"
private const val EDITING_APP_DRAFT_MODE = "editingAppDraftMode"
private const val EDITING_APP_DRAFT_KEYWORDS = "editingAppDraftKeywords"
private const val EDITING_APP_DRAFT_INPUT = "editingAppDraftInput"
private const val PLACE_PICKER = "placePicker"
private const val OFF_HINT = "offHint"
private const val WIDGET_LAYOUT = "widgetLayout"
private const val HOME_MODE_SCREEN = "homeModeScreen"
private const val SETTINGS_SCREEN = "settingsScreen"
private const val OPEN_PICKER = "openPicker"
private const val NOTICE = "notice"
private const val PENDING_PRO_MODE = "pendingProMode"
private const val EXTRA_DEBUG_FORCE_FREE = "app.reeldim.DEBUG_FORCE_FREE"
