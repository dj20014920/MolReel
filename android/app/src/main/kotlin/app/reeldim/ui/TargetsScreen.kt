package app.reeldim.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.selection.selectable
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import app.reeldim.R
import app.reeldim.core.INSTAGRAM_TARGET_ID
import app.reeldim.core.SettingsValidation
import app.reeldim.core.Target
import app.reeldim.engine.InstalledApp
import kotlin.math.roundToInt

/**
 * One list, one mode choice per app. Instagram additionally exposes the legacy reel-wording preset; the
 * modes are mutually exclusive because `verifiedWording` conflicts with the generic triggers.
 */
@Composable
fun TargetsScreen(
    ui: UiState,
    actions: Actions,
    onBack: () -> Unit,
    autoOpenPicker: Boolean = false,
    onAutoPickerConsumed: () -> Unit = {},
) {
    var picking by remember { mutableStateOf(false) }
    var selectedApps by remember { mutableStateOf<List<InstalledApp>>(emptyList()) }
    val targets = ui.state.settings.targets
    LaunchedEffect(autoOpenPicker) {
        if (autoOpenPicker) {
            picking = true
            onAutoPickerConsumed()
        }
    }
    Page(stringResource(R.string.targets_title), onBack) {
        Text(stringResource(R.string.targets_footer), style = MaterialTheme.typography.bodyMedium)
        Group {
            if (targets.isEmpty()) {
                Text(
                    stringResource(R.string.targets_empty),
                    style = MaterialTheme.typography.bodyMedium,
                    modifier = Modifier.padding(vertical = 16.dp),
                )
            }
            targets.forEachIndexed { index, target ->
                if (index > 0) HorizontalDivider()
                val label = ui.installedApps.firstOrNull { it.packageName == target.id }?.label ?: target.label
                TargetRow(target.copy(label = label), actions)
            }
        }
        OutlinedButton(onClick = { picking = true }) { Text(stringResource(R.string.targets_add)) }
        if (targets.any { it.notification }) {
            BannerWindow(ui.state.settings.bannerVisibleMs, actions)
        }
    }
    if (picking) {
        TargetPicker(ui, onDismiss = { picking = false }, onAdd = { apps ->
            selectedApps = apps
            picking = false
        })
    }
    if (selectedApps.isNotEmpty()) {
        ModeDialog(
            title = selectedApps.joinToString(", ") { it.label },
            initial = TargetMode.ENTRY,
            modes = listOf(TargetMode.NOTIFICATION, TargetMode.ENTRY, TargetMode.BOTH),
            onDismiss = { selectedApps = emptyList() },
            onApply = { mode -> actions.addTargets(selectedApps, mode); selectedApps = emptyList() },
        )
    }
}

@Composable
private fun TargetRow(target: Target, actions: Actions) {
    var choosingMode by remember(target.id) { mutableStateOf(false) }
    Column(Modifier.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            AppIcon(target.id, target.label)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(target.label, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium, maxLines = 1)
                Text(modeSummary(target), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            val removeLabel = stringResource(R.string.targets_remove_app, target.label)
            TextButton(
                onClick = { actions.removeTarget(target.id) },
                modifier = Modifier.semantics { contentDescription = removeLabel },
            ) { Text(stringResource(R.string.delete)) }
        }
        TextButton(onClick = { choosingMode = true }) { Text(stringResource(TargetMode.of(target).title)) }
    }
    if (choosingMode) {
        ModeDialog(target.label, TargetMode.of(target),
            TargetMode.entries.filter { it != TargetMode.LEGACY || target.id == INSTAGRAM_TARGET_ID },
            onDismiss = { choosingMode = false },
            onApply = { actions.setTargetMode(target.id, it); choosingMode = false })
    }
}

@Composable
private fun modeSummary(target: Target): String = stringResource(TargetMode.of(target).title)

@Composable
private fun ModeDialog(title: String, initial: TargetMode, modes: List<TargetMode>, onDismiss: () -> Unit, onApply: (TargetMode) -> Unit) {
    var selected by remember(initial) { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            Column {
                Text(stringResource(R.string.targets_choose_when), style = MaterialTheme.typography.titleMedium)
                modes.forEach { mode ->
                    Row(Modifier.fillMaxWidth().heightIn(min = 52.dp)
                        .selectable(selected == mode, role = Role.RadioButton, onClick = { selected = mode }),
                        verticalAlignment = Alignment.CenterVertically) {
                        RadioButton(selected = selected == mode, onClick = null)
                        Text(stringResource(mode.title))
                    }
                }
            }
        },
        confirmButton = { TextButton(onClick = { onApply(selected) }) { Text(stringResource(R.string.targets_apply_mode)) } },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}

@Composable
private fun BannerWindow(currentMs: Int, actions: Actions) {
    var value by remember(currentMs) { mutableStateOf((currentMs / 1000f).coerceIn(1f, 8f)) }
    val label = stringResource(R.string.targets_banner)
    val current = stringResource(R.string.targets_banner_value, value.roundToInt())
    Group(footer = stringResource(R.string.targets_banner_footer)) {
        Column(Modifier.padding(vertical = 8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                Text(current, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Slider(
                value = value,
                onValueChange = { value = it },
                onValueChangeFinished = { actions.setBannerVisible((value * 1000).roundToInt()) },
                valueRange = 1f..8f,
                steps = 6,
                modifier = Modifier.fillMaxWidth().semantics {
                    contentDescription = label
                    stateDescription = current
                },
            )
        }
    }
}

@Composable
private fun TargetPicker(ui: UiState, onDismiss: () -> Unit, onAdd: (List<InstalledApp>) -> Unit) {
    val selectedIds = ui.state.settings.targets.map { it.id }.toSet()
    val available = remember(ui.installedApps, selectedIds) {
        ui.installedApps.filter { it.packageName !in selectedIds }
    }
    val remaining = (SettingsValidation.MAX_TARGETS - selectedIds.size).coerceAtLeast(0)
    var query by remember { mutableStateOf("") }
    var chosen by remember { mutableStateOf(setOf<String>()) }
    val shown = remember(available, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) available
        else available.filter { it.label.lowercase().contains(q) || it.packageName.lowercase().contains(q) }
    }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.targets_picker_title)) },
        text = {
            Column {
                OutlinedTextField(
                    value = query,
                    onValueChange = { query = it },
                    label = { Text(stringResource(R.string.targets_picker_search)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )
                Spacer(Modifier.height(8.dp))
                if (remaining == 0) {
                    Text(
                        stringResource(R.string.targets_limit),
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.padding(vertical = 8.dp),
                    )
                }
                if (shown.isEmpty()) {
                    Text(
                        stringResource(if (query.isBlank()) R.string.targets_picker_empty else R.string.targets_no_results),
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.padding(vertical = 16.dp),
                    )
                } else {
                    LazyColumn(Modifier.heightIn(max = 360.dp)) {
                        items(shown, key = { it.packageName }) { app ->
                            val checked = app.packageName in chosen
                            val enabled = checked || chosen.size < remaining
                            Row(
                                Modifier.fillMaxWidth()
                                    .toggleable(
                                        value = checked,
                                        enabled = enabled,
                                        role = Role.Checkbox,
                                        onValueChange = { on ->
                                            chosen = if (on) chosen + app.packageName else chosen - app.packageName
                                        },
                                    )
                                    .padding(vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Checkbox(checked = checked, onCheckedChange = null, enabled = enabled)
                                Spacer(Modifier.width(8.dp))
                                AppIcon(app.packageName, app.label, size = 36.dp)
                                Spacer(Modifier.width(10.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(app.label, style = MaterialTheme.typography.bodyLarge, maxLines = 1)
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                onClick = { onAdd(available.filter { it.packageName in chosen }) },
                enabled = chosen.isNotEmpty(),
            ) { Text(stringResource(R.string.targets_picker_add)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
