package app.reeldim.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import app.reeldim.DimWidget
import app.reeldim.Prefs
import app.reeldim.R
import app.reeldim.WidgetLayout

/**
 * Chooses what each widget tile shows. [widgetId] null edits the layout every widget follows; otherwise that one widget's
 * own tiles, where "same as in the app" is one more choice. [columns] = 2 (small widget, 4 tiles) or 4 (medium, 8 tiles).
 */
@Composable
fun WidgetLayoutScreen(widgetId: Int?, columns: Int, onDone: () -> Unit) {
    val context = LocalContext.current
    val prefs = remember { Prefs(context) }
    val apps = remember { prefs.apps }
    val pro = remember { prefs.pro.hasPro(System.currentTimeMillis()) }
    var base by remember { mutableStateOf(prefs.widgetLayout) }
    var own by remember { mutableStateOf(widgetId?.let { prefs.widgetOverride(it) } ?: List(WidgetLayout.COUNT) { "follow" }) }
    var picking by rememberSaveable { mutableStateOf<Int?>(null) }

    val tiles = if (widgetId == null) WidgetLayout.COUNT else columns * 2
    val raw = if (widgetId == null) base else own
    val shown = WidgetLayout.items(if (widgetId == null) base else WidgetLayout.overlaid(base, own), tiles, apps.map { it.id }, pro)
    val isReset = if (widgetId == null) WidgetLayout.isDefault(base) else own.all { it == "follow" }

    fun labelOf(id: String) = apps.firstOrNull { it.id == id }?.label ?: id
    val away = stringResource(R.string.widget_away)
    val lock = if (pro) "" else "🔒 "
    val allName = stringResource(R.string.slot_all)
    val autoName = stringResource(R.string.slot_auto)
    val followName = stringResource(R.string.slot_follow)
    val emptyName = stringResource(R.string.slot_empty)
    val addName = stringResource(R.string.widget_add)
    val quietName = stringResource(R.string.home_title)
    fun nameOf(code: String) = when {
        code == "follow" -> followName
        code == "auto" -> autoName
        code == "all" -> allName
        code == "quiet" -> quietName
        code == "add" -> addName
        code == "empty" -> emptyName
        else -> labelOf(code.removePrefix("app:"))
    }
    fun tileText(code: String) = when {
        code == "all" -> "ALL"
        code == "quiet" -> lock + away
        code == "add" -> "+"
        code == "empty" -> ""
        else -> labelOf(code.removePrefix("app:"))
    }

    fun save(next: List<String>) {
        if (widgetId == null) { base = next; prefs.widgetLayout = next }
        else { own = next; prefs.setWidgetOverride(widgetId, next.takeIf { l -> l.any { it != "follow" } }) }
    }

    Page(stringResource(R.string.widget_layout_title)) {
        Text(stringResource(R.string.widget_layout_hint), style = MaterialTheme.typography.bodyMedium)
        Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
            shown.chunked(if (widgetId == null) 4 else columns).forEachIndexed { row, rowItems ->
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    rowItems.forEachIndexed { col, code ->
                        val index = row * (if (widgetId == null) 4 else columns) + col
                        val chosen = raw[index]
                        // The first four tiles are what the small widget shows.
                        val small = widgetId == null && index < 4
                        Surface(
                            shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceContainer,
                            border = if (small) BorderStroke(1.5.dp, MaterialTheme.colorScheme.primary) else null,
                            modifier = Modifier.weight(1f).heightIn(min = 84.dp).clickable { picking = index },
                        ) {
                            Column(Modifier.padding(6.dp), verticalArrangement = Arrangement.Center, horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(tileText(code), style = MaterialTheme.typography.titleSmall, maxLines = 2, overflow = TextOverflow.Ellipsis, textAlign = TextAlign.Center)
                                if (chosen != "auto") {
                                    Text(nameOf(chosen), style = MaterialTheme.typography.labelSmall, maxLines = 2, overflow = TextOverflow.Ellipsis,
                                        color = MaterialTheme.colorScheme.primary, textAlign = TextAlign.Center)
                                }
                            }
                        }
                    }
                }
            }
        }
        if (widgetId == null) Text(stringResource(R.string.widget_layout_small), style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(stringResource(R.string.widget_layout_hold), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        OutlinedButton(onClick = { save(if (widgetId == null) WidgetLayout.DEFAULT else List(WidgetLayout.COUNT) { "follow" }) },
            enabled = !isReset, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.widget_layout_reset))
        }
        Button(onClick = { DimWidget.refresh(context); onDone() }, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.left_dim_done))
        }
    }

    picking?.let { index ->
        val choices = (if (widgetId == null) emptyList() else listOf("follow")) + listOf("auto", "all", "quiet", "add", "empty")
        AlertDialog(
            onDismissRequest = { picking = null },
            title = { Text(stringResource(R.string.widget_slot_n, index + 1)) },
            text = {
                LazyColumn(Modifier.heightIn(max = 420.dp)) {
                    items(choices) { code -> ChoiceRow(nameOf(code), raw[index] == code) { save(raw.toMutableList().also { it[index] = code }); picking = null } }
                    if (apps.isNotEmpty()) {
                        item { Text(stringResource(R.string.slot_apps), style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(top = 12.dp, bottom = 4.dp)) }
                        items(apps) { app ->
                            val code = "app:${app.id}"
                            ChoiceRow(labelOf(app.id), raw[index] == code) { save(raw.toMutableList().also { it[index] = code }); picking = null }
                        }
                    }
                }
            },
            confirmButton = { TextButton(onClick = { picking = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
private fun ChoiceRow(name: String, selected: Boolean, onClick: () -> Unit) {
    Row(Modifier.fillMaxWidth().selectable(selected = selected, role = Role.RadioButton, onClick = onClick).padding(vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically) {
        RadioButton(selected = selected, onClick = null)
        Text(name, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(start = 12.dp))
    }
}
