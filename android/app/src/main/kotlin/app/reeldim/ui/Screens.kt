package app.reeldim.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import app.reeldim.AppMode
import app.reeldim.DimRule
import app.reeldim.MasterNote
import app.reeldim.Prefs
import app.reeldim.R
import app.reeldim.engine.InstalledApp
import kotlin.math.roundToInt

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun Page(title: String, content: @Composable () -> Unit) {
    Scaffold(topBar = { TopAppBar(title = { Text(title, fontWeight = FontWeight.SemiBold) }) }) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = padding.calculateTopPadding() + 4.dp,
                bottom = padding.calculateBottomPadding() + 32.dp),
        ) { item { Column(verticalArrangement = Arrangement.spacedBy(20.dp)) { content() } } }
    }
}

/** A grouped block: one surface, rows separated by dividers. */
@Composable
internal fun Group(footer: String? = null, rows: @Composable () -> Unit) {
    Column {
        Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.surfaceContainer, modifier = Modifier.fillMaxWidth()) {
            Column(Modifier.padding(horizontal = 16.dp)) { rows() }
        }
        footer?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 6.dp))
        }
    }
}

@Composable
internal fun Divider() = HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f))

@Composable
internal fun Line(label: String, value: String? = null, onClick: (() -> Unit)? = null, trailing: @Composable (() -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().heightIn(min = 52.dp)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        value?.let {
            Spacer(Modifier.width(12.dp))
            Text(
                it,
                style = MaterialTheme.typography.bodyLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                textAlign = TextAlign.End,
                modifier = Modifier.widthIn(max = 180.dp),
            )
        }
        trailing?.invoke()
    }
}

@Composable
fun HomeScreen(ui: Ui, actions: Actions) {
    var picking by rememberSaveable { mutableStateOf(false) }
    // The widget's "add" tile opens the app straight at the picker.
    LaunchedEffect(ui.openPicker) {
        if (ui.openPicker) { picking = true; actions.pickerShown() }
    }
    Page(stringResource(R.string.app_name)) {
        ui.leftDim?.let { auto -> LeftDimCard(auto, actions) }
        // Shown until both are true: the disclosure was agreed to and the service is on (in either order).
        if (!ui.serviceOn || !ui.consented) SetupCard(ui.consented, actions)
        val hasPro = ui.pro.hasPro(ui.now)
        val hasKeywordApps = hasPro && ui.apps.any { ui.appModes[it.id] == AppMode.KEYWORD }
        if (hasKeywordApps && (!ui.notifyServiceOn || !ui.notifyConsented)) {
            NotifySetupCard(ui.notifyConsented, actions)
        }
        ProRow(ui, actions)

        val note = DimRule.masterNote(ui.enabled, ui.apps.map { it.id }, ui.offIds)
        Group(footer = stringResource(when (note) {
            MasterNote.OFF -> R.string.enabled_footer_off
            MasterNote.NO_APP_ON -> R.string.enabled_footer_none
            MasterNote.NORMAL -> R.string.enabled_footer
        })) {
            Line(stringResource(R.string.enabled), trailing = { Switch(checked = ui.enabled, onCheckedChange = actions::setEnabled) })
        }

        Group {
            Text(stringResource(R.string.apps_title), style = MaterialTheme.typography.titleMedium,
                modifier = Modifier.padding(top = 14.dp, bottom = 4.dp))
            if (ui.apps.isEmpty()) {
                Text(stringResource(R.string.apps_empty), style = MaterialTheme.typography.bodyMedium,
                    color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(vertical = 8.dp))
            }
            ui.apps.forEach { app ->
                val label = ui.installed.firstOrNull { it.packageName == app.id }?.label ?: app.label
                // An app waiting for Pro reads as off: it is not dimming, and switching it on opens the paywall.
                val waiting = app.id in ui.gated
                val on = app.id !in ui.offIds && !waiting
                val mode = ui.appModes[app.id] ?: AppMode.OPEN
                val kws = ui.keywordsByApp[app.id].orEmpty()
                val subtitle = when (mode) {
                    AppMode.OPEN -> stringResource(R.string.mode_badge_open)
                    AppMode.KEYWORD -> when {
                        !ui.pro.hasPro(ui.now) -> stringResource(R.string.mode_badge_keyword_pro)
                        kws.isEmpty() -> stringResource(R.string.mode_badge_keyword_empty)
                        !ui.notifyServiceOn || !ui.notifyConsented -> stringResource(R.string.mode_badge_keyword_setup)
                        else -> stringResource(R.string.mode_badge_keyword_count, kws.size)
                    }
                    AppMode.AWAY -> when {
                        !ui.pro.hasPro(ui.now) -> stringResource(R.string.mode_badge_away_pro)
                        !ui.homeSet -> stringResource(R.string.mode_badge_away_setup)
                        else -> stringResource(R.string.mode_badge_away)
                    }
                }
                Row(Modifier.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                    Row(
                        Modifier.weight(1f).clickable { actions.editApp(app.id) }.padding(vertical = 2.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        AppIcon(app.id, label)
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                label,
                                style = MaterialTheme.typography.bodyLarge,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                color = if (on) Color.Unspecified else MaterialTheme.colorScheme.onSurfaceVariant,
                            )
                            Text(
                                subtitle,
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                    if (waiting) LockMark()
                    // The same switch as the widget tile: off keeps the app in the list but never dims it.
                    // With the master switch off the switches fade (as on the widget) but still work: each app's choice is kept.
                    Switch(checked = on, onCheckedChange = { actions.setAppOn(app.id, it) },
                        modifier = Modifier.alpha(if (ui.enabled) 1f else 0.22f).semantics { contentDescription = label })
                    val removeLabel = stringResource(R.string.apps_remove_cd, label)
                    TextButton(onClick = { actions.removeApp(app.id) }, modifier = Modifier.semantics { contentDescription = removeLabel }) {
                        Text(stringResource(R.string.apps_remove))
                    }
                }
            }
            OutlinedButton(
                onClick = { picking = true },
                enabled = ui.apps.size < Prefs.MAX_APPS,
                modifier = Modifier.padding(top = 4.dp, bottom = 14.dp),
            ) {
                Text(stringResource(R.string.apps_add))
            }
        }

        var strength by remember(ui.strength) { mutableStateOf(ui.strength.toFloat()) }
        val strengthLabel = stringResource(R.string.strength_title)
        val strengthValue = "${strength.roundToInt()}%"
        Group(footer = stringResource(R.string.strength_footer)) {
            Line(strengthLabel, strengthValue)
            Slider(
                value = strength,
                onValueChange = { strength = it; actions.previewStrength(it.roundToInt()) },
                onValueChangeFinished = { actions.setStrength(strength.roundToInt()) },
                valueRange = 1f..100f,
                modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp).semantics {
                    contentDescription = strengthLabel
                    stateDescription = strengthValue
                },
            )
        }

        HomeModeGroup(ui, actions)

        Group {
            Line(stringResource(R.string.widget_layout_title), onClick = actions::openWidgetLayout)
            Divider()
            Line(stringResource(R.string.privacy_policy), onClick = { actions.openWebsite("privacy") })
            Divider()
            Line(stringResource(R.string.support), onClick = { actions.openWebsite("support") })
        }
    }
    if (picking) {
        LaunchedEffect(Unit) { actions.loadInstalledApps() }
        AppPicker(ui, onDismiss = { picking = false }, onPick = { app ->
            picking = false
            actions.startAddApp(app)
        })
    }
}

/** Brightness 1.0.1 left behind; 1.1.0 holds no permission to write it, so the user puts it back once. */
@Composable
private fun LeftDimCard(auto: Boolean, actions: Actions) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.errorContainer, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.left_dim_title), style = MaterialTheme.typography.titleMedium)
            Text(stringResource(if (auto) R.string.left_dim_body_auto else R.string.left_dim_body),
                style = MaterialTheme.typography.bodyMedium)
            Button(onClick = actions::openDisplaySettings, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.left_dim_open))
            }
            TextButton(onClick = actions::dismissLeftDim) { Text(stringResource(R.string.left_dim_done)) }
        }
    }
}

/** The one thing to switch on. Before consent it leads to the disclosure; after, straight to Settings. */
@Composable
private fun SetupCard(consented: Boolean, actions: Actions) {
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.primaryContainer, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.setup_title), style = MaterialTheme.typography.titleMedium)
            Text(stringResource(if (consented) R.string.setup_body_settings else R.string.setup_body),
                style = MaterialTheme.typography.bodyMedium)
            Button(onClick = actions::turnOn, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(if (consented) R.string.setup_open_settings else R.string.setup_turn_on))
            }
        }
    }
}

/**
 * Prominent disclosure for the AccessibilityService API (Play policy): in the app, before Settings, on its own,
 * saying what is accessed, why, and how it is used, with an explicit Agree / Don't agree.
 */
@Composable
fun DisclosureScreen(actions: Actions) {
    Page(stringResource(R.string.disclosure_title)) {
        Text(stringResource(R.string.disclosure_intro), style = MaterialTheme.typography.bodyLarge)
        Group {
            listOf(
                R.string.disclosure_what_title to R.string.disclosure_what,
                R.string.disclosure_why_title to R.string.disclosure_why,
                R.string.disclosure_data_title to R.string.disclosure_data,
            ).forEachIndexed { i, (title, body) ->
                if (i > 0) Divider()
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(title), style = MaterialTheme.typography.titleSmall)
                    Text(stringResource(body), style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
        Text(stringResource(R.string.disclosure_later), style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Button(onClick = actions::agree, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.disclosure_agree))
        }
        OutlinedButton(onClick = actions::decline, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.disclosure_decline))
        }
    }
}

@Composable
private fun AppPicker(ui: Ui, onDismiss: () -> Unit, onPick: (InstalledApp) -> Unit) {
    val chosenIds = ui.apps.map { it.id }.toSet()
    val available = remember(ui.installed, chosenIds) { ui.installed.filter { it.packageName !in chosenIds } }
    var query by remember { mutableStateOf("") }
    val shown = remember(available, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) available else available.filter { it.label.lowercase().contains(q) || it.packageName.lowercase().contains(q) }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.picker_title)) },
        text = {
            Column {
                OutlinedTextField(value = query, onValueChange = { query = it }, singleLine = true,
                    label = { Text(stringResource(R.string.picker_search)) }, modifier = Modifier.fillMaxWidth())
                Spacer(Modifier.height(8.dp))
                if (shown.isEmpty()) {
                    Text(stringResource(if (query.isBlank()) R.string.picker_empty else R.string.picker_no_results),
                        style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(vertical = 16.dp))
                } else {
                    LazyColumn(Modifier.heightIn(max = 360.dp)) {
                        items(shown, key = { it.packageName }) { app ->
                            Row(
                                Modifier.fillMaxWidth().clickable { onPick(app) }.padding(vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                AppIcon(app.packageName, app.label, size = 36.dp)
                                Spacer(Modifier.width(10.dp))
                                Text(app.label, style = MaterialTheme.typography.bodyLarge, maxLines = 1)
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {},
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
