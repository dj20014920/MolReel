package app.reeldim.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import app.reeldim.R
import app.reeldim.core.INSTAGRAM_TARGET_ID
import app.reeldim.core.Target
import app.reeldim.engine.InstalledApp
import kotlin.math.roundToInt

/**
 * One list, two switches per app. Instagram additionally exposes the legacy reel-wording preset; the three
 * modes are mutually exclusive because `verifiedWording` conflicts with the generic triggers.
 */
@Composable
fun TargetsScreen(ui: UiState, actions: Actions, onBack: () -> Unit) {
    var picking by remember { mutableStateOf(false) }
    val targets = ui.state.settings.targets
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
                TargetRow(target, actions)
            }
        }
        OutlinedButton(onClick = { picking = true }) {
            Text(stringResource(R.string.targets_add))
        }
        if (targets.any { it.notification }) {
            BannerWindow(ui.state.settings.bannerVisibleMs, actions)
        }
    }
    if (picking) {
        TargetPicker(ui, onDismiss = { picking = false }, onAdd = { apps ->
            actions.addTargets(apps)
            picking = false
        })
    }
}

@Composable
private fun TargetRow(target: Target, actions: Actions) {
    Column(Modifier.padding(vertical = 10.dp), verticalArrangement = Arrangement.spacedBy(2.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Monogram(target.label)
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(target.label, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
                Text(target.id, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            TextButton(onClick = { actions.removeTarget(target.id) }) {
                Text(stringResource(R.string.delete))
            }
        }
        ToggleRow(stringResource(R.string.targets_entry), target.entry) {
            actions.setTargetEntry(target.id, it)
        }
        ToggleRow(stringResource(R.string.targets_notification), target.notification) {
            actions.setTargetNotification(target.id, it)
        }
        if (target.id == INSTAGRAM_TARGET_ID) {
            ToggleRow(stringResource(R.string.targets_verified), target.verifiedWording) {
                actions.setTargetVerified(target.id, it)
            }
            Text(
                stringResource(R.string.targets_verified_detail),
                style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
            )
        }
    }
}

@Composable
private fun ToggleRow(label: String, checked: Boolean, onChange: (Boolean) -> Unit) {
    Row(Modifier.fillMaxWidth().padding(vertical = 2.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.weight(1f))
        Switch(checked = checked, onCheckedChange = onChange)
    }
}

/** A letter avatar instead of shipping an icon-loading dependency for one list. */
@Composable
private fun Monogram(label: String) {
    Text(
        label.trim().take(1).uppercase().ifEmpty { "?" },
        style = MaterialTheme.typography.titleMedium,
        modifier = Modifier.size(36.dp),
    )
}

@Composable
private fun BannerWindow(currentMs: Int, actions: Actions) {
    var value by remember(currentMs) { mutableStateOf((currentMs / 1000f).coerceIn(1f, 8f)) }
    Group(footer = stringResource(R.string.targets_banner_footer)) {
        Column(Modifier.padding(vertical = 8.dp)) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Text(
                    stringResource(R.string.targets_banner),
                    style = MaterialTheme.typography.bodyLarge,
                    modifier = Modifier.weight(1f),
                )
                Text(stringResource(R.string.targets_banner_value, value.roundToInt()), color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Slider(
                value = value,
                onValueChange = { value = it },
                onValueChangeFinished = { actions.setBannerVisible((value * 1000).roundToInt()) },
                valueRange = 1f..8f,
                steps = 27,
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
                if (shown.isEmpty()) {
                    Text(
                        stringResource(R.string.targets_picker_empty),
                        style = MaterialTheme.typography.bodyMedium,
                        modifier = Modifier.padding(vertical = 16.dp),
                    )
                } else {
                    LazyColumn(Modifier.heightIn(max = 360.dp)) {
                        items(shown, key = { it.packageName }) { app ->
                            val checked = app.packageName in chosen
                            Row(
                                Modifier.fillMaxWidth().padding(vertical = 2.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Checkbox(
                                    checked = checked,
                                    onCheckedChange = { on ->
                                        chosen = if (on) chosen + app.packageName else chosen - app.packageName
                                    },
                                )
                                Column(Modifier.weight(1f)) {
                                    Text(app.label, style = MaterialTheme.typography.bodyLarge)
                                    Text(
                                        app.packageName,
                                        style = MaterialTheme.typography.bodySmall,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    )
                                }
                            }
                        }
                    }
                }
            }
        },
        confirmButton = {
            TextButton(
                onClick = { onAdd(shown.filter { it.packageName in chosen }) },
                enabled = chosen.isNotEmpty(),
            ) { Text(stringResource(R.string.targets_picker_add)) }
        },
        dismissButton = { TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) } },
    )
}
