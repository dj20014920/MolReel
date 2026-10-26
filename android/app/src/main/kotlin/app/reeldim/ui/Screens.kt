package app.reeldim.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.res.pluralStringResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.unit.dp
import app.reeldim.R
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.graphics.vector.path
import app.reeldim.core.Readiness
import app.reeldim.core.RuntimeState
import app.reeldim.core.SessionState
import app.reeldim.core.BrightnessTestSnapshot
import app.reeldim.engine.Requirement
import java.text.DateFormat
import java.util.Date
import kotlin.math.roundToInt

/** Standard back arrow drawn as a path, so no icon library is pulled in for one glyph. */
private val BackArrow = ImageVector.Builder("back", 24.dp, 24.dp, 24f, 24f).path(
    stroke = SolidColor(androidx.compose.ui.graphics.Color.Black), strokeLineWidth = 2f, strokeLineCap = StrokeCap.Round,
) {
    moveTo(20f, 12f); lineTo(4f, 12f)
    moveTo(10f, 6f); lineTo(4f, 12f); lineTo(10f, 18f)
}.build()

private fun rawToPercent(raw: Int) = (raw * 100f / 255f).roundToInt()

private fun targetPercent(s: RuntimeState) = (s.settings.targetBrightness * 100).roundToInt()

private fun returnPercent(s: RuntimeState, testSnapshot: BrightnessTestSnapshot? = null): Int? {
    val session = s.session
    if (session != null) {
        val base = session.baseline ?: return null
        if (session.applied.level == null && session.state != SessionState.RECOVERY_REQUIRED) return null
        return rawToPercent(base.level)
    }
    val original = testSnapshot?.takeIf { it.installationId == s.installationId }?.original ?: return null
    return original.level.takeIf { it in 0..255 }?.let(::rawToPercent)
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun Page(title: String, onBack: (() -> Unit)?, content: @Composable () -> Unit) {
    Scaffold(topBar = {
        TopAppBar(
            title = { Text(title, fontWeight = FontWeight.SemiBold) },
            navigationIcon = {
                if (onBack != null) {
                    IconButton(onClick = onBack) { Icon(BackArrow, contentDescription = stringResource(R.string.back)) }
                }
            },
        )
    }) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = padding.calculateTopPadding() + 4.dp, bottom = padding.calculateBottomPadding() + 32.dp),
            verticalArrangement = Arrangement.spacedBy(20.dp),
        ) { item { Column(verticalArrangement = Arrangement.spacedBy(20.dp)) { content() } } }
    }
}

/** A grouped block: one surface, rows separated by dividers. Groups differ by content, not decoration. */
@Composable
internal fun Group(footer: String? = null, rows: @Composable () -> Unit) {
    Column {
        Surface(
            shape = RoundedCornerShape(16.dp),
            color = MaterialTheme.colorScheme.surfaceContainer,
            modifier = Modifier.fillMaxWidth(),
        ) { Column(Modifier.padding(horizontal = 16.dp)) { rows() } }
        footer?.let {
            Text(it, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 6.dp))
        }
    }
}

@Composable
private fun Row2(label: String, value: String? = null, onClick: (() -> Unit)? = null, trailing: @Composable (() -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier).padding(vertical = 14.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(label, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
        value?.let { Text(it, style = MaterialTheme.typography.bodyLarge, color = MaterialTheme.colorScheme.onSurfaceVariant) }
        trailing?.invoke()
    }
}

@Composable
internal fun Divider() = HorizontalDivider(color = MaterialTheme.colorScheme.outlineVariant.copy(alpha = 0.6f))

/** Readiness by shape and words, never by color alone (01 §9). */
@Composable
private fun ReadinessMark(readiness: Readiness) {
    val ink = MaterialTheme.colorScheme.onSurface
    Canvas(Modifier.size(12.dp)) {
        val r = size.minDimension / 2
        when (readiness) {
            Readiness.READY -> drawCircle(ink, r)
            Readiness.NEEDS_SETUP -> drawCircle(ink, r - 1.dp.toPx(), style = Stroke(1.5.dp.toPx()))
            Readiness.DEGRADED -> {
                drawCircle(ink, r - 1.dp.toPx(), style = Stroke(1.5.dp.toPx()))
                drawArc(ink, 90f, 180f, true)
            }
            Readiness.UNSUPPORTED -> {
                drawLine(ink, center.copy(x = 0f, y = 0f), center.copy(x = size.width, y = size.height), 1.5.dp.toPx())
                drawLine(ink, center.copy(x = size.width, y = 0f), center.copy(x = 0f, y = size.height), 1.5.dp.toPx())
            }
        }
    }
}

@Composable
private fun readinessText(r: Readiness, missing: Int) = when (r) {
    Readiness.READY -> stringResource(R.string.readiness_ready)
    Readiness.NEEDS_SETUP ->
        if (missing > 0) pluralStringResource(R.plurals.readiness_steps_left, missing, missing) else stringResource(R.string.readiness_check)
    Readiness.DEGRADED -> stringResource(R.string.readiness_recheck)
    Readiness.UNSUPPORTED -> stringResource(R.string.readiness_unsupported)
}

@Composable
fun statusSentence(s: RuntimeState): String {
    val target = targetPercent(s)
    if (!s.settings.enabled && s.session == null) return stringResource(R.string.status_off)
    s.session?.let { session ->
        val base = session.baseline?.let { rawToPercent(it.level) }
        return when (session.state) {
            SessionState.DIMMED ->
                if (base != null) stringResource(R.string.status_dimmed, base) else stringResource(R.string.status_dimmed_unknown)
            SessionState.USER_CONTROLLED -> stringResource(R.string.status_user_controlled)
            SessionState.BYPASSED -> stringResource(R.string.status_bypassed, target)
            SessionState.WAITING_ENTRY -> stringResource(R.string.status_waiting)
            SessionState.PREPARING -> stringResource(R.string.status_preparing)
            SessionState.RESTORING -> stringResource(R.string.status_restoring)
            SessionState.RECOVERY_REQUIRED -> stringResource(R.string.status_recovery)
        }
    }
    if (s.readiness != Readiness.READY) return stringResource(R.string.status_not_ready)
    if (s.androidCandidates.isNotEmpty()) return stringResource(R.string.status_armed, target)
    return stringResource(R.string.status_idle, target)
}

@Composable
fun HomeScreen(ui: UiState, actions: Actions) {
    val s = ui.state
    var confirmReset by remember { mutableStateOf(false) }
    var targetSlider by remember(s.settings.targetBrightness) { mutableStateOf(targetPercent(s).toFloat()) }
    Page(stringResource(R.string.app_name), onBack = null) {
        if (ui.persistenceUnavailable) {
            Group {
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.storage_unavailable_title), style = MaterialTheme.typography.titleMedium)
                    Text(stringResource(R.string.storage_unavailable_body), style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
        if (s.session?.state == SessionState.RECOVERY_REQUIRED || ui.testSnapshot != null) {
            val restore = returnPercent(s, ui.testSnapshot)
            Group {
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.recovery_title), style = MaterialTheme.typography.titleMedium)
                    Text(stringResource(if (ui.testSnapshot != null && restore == null) R.string.recovery_unavailable else R.string.recovery_body),
                        style = MaterialTheme.typography.bodyMedium)
                }
                Divider()
                restore?.let {
                    Row2(stringResource(R.string.recovery_restore_to, it), onClick = actions::manualRestore)
                    Divider()
                }
                Row2(stringResource(R.string.recovery_keep), onClick = actions::keepCurrent)
            }
        }
        Group {
            Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
                LightRuler(targetPercent(s), ui.currentRaw?.let(::rawToPercent), returnPercent(s, ui.testSnapshot))
                Text(statusSentence(s), style = MaterialTheme.typography.bodyMedium)
            }
        }
        Group(footer = stringResource(R.string.footer_click_signal)) {
            Row2(stringResource(R.string.auto_dim), trailing = {
                Switch(checked = s.settings.enabled, enabled = !ui.persistenceUnavailable, onCheckedChange = actions::setEnabled)
            })
            Divider()
            Row2(stringResource(R.string.targets_count, s.settings.targets.size), onClick = { actions.open(Screen.TARGETS) })
            Divider()
            Row2(stringResource(R.string.sender_scope),
                stringResource(if (ui.senderSelection.selectedOnly) R.string.sender_selected_only else R.string.sender_all),
                onClick = { actions.open(Screen.SENDERS) })
            Divider()
            Row2(stringResource(R.string.setup), onClick = { actions.open(Screen.SETUP) }, trailing = {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    ReadinessMark(s.readiness)
                    Spacer(Modifier.width(6.dp))
                    Text(readinessText(s.readiness, ui.missing.size), color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            })
            Divider()
            Row2(stringResource(R.string.target_brightness), trailing = {
                val lower = stringResource(R.string.target_lower)
                val raise = stringResource(R.string.target_raise)
                Row(verticalAlignment = Alignment.CenterVertically) {
                    TextButton(enabled = !ui.persistenceUnavailable, onClick = { actions.setTarget((targetPercent(s) - 1).coerceAtLeast(1)) },
                        modifier = Modifier.semantics { contentDescription = lower }) { Text("−", style = MaterialTheme.typography.titleLarge) }
                    Text("${targetPercent(s)}%", color = MaterialTheme.colorScheme.onSurfaceVariant)
                    TextButton(enabled = !ui.persistenceUnavailable, onClick = { actions.setTarget((targetPercent(s) + 1).coerceAtMost(100)) },
                        modifier = Modifier.semantics { contentDescription = raise }) { Text("+", style = MaterialTheme.typography.titleLarge) }
                }
            })
            val targetDescription = stringResource(R.string.target_brightness)
            Slider(
                value = targetSlider,
                onValueChange = { targetSlider = it },
                onValueChangeFinished = { actions.setTarget(targetSlider.roundToInt()) },
                valueRange = 1f..100f,
                steps = 98,
                enabled = !ui.persistenceUnavailable,
                modifier = Modifier.fillMaxWidth().semantics { contentDescription = targetDescription },
            )
            Divider()
            Row2(stringResource(R.string.restore_when), stringResource(R.string.restore_when_value))
        }
        Group(footer = stringResource(R.string.footer_auto_mode)) {
            Row2(stringResource(R.string.auto_mode_consent), trailing = {
                Switch(checked = s.settings.androidTemporaryManualConsent, enabled = !ui.persistenceUnavailable,
                    onCheckedChange = actions::setAutoConsent)
            })
        }
        Group(footer = returnPercent(s, ui.testSnapshot)?.let { stringResource(R.string.footer_saved, it) } ?: stringResource(R.string.footer_no_saved)) {
            Row2(stringResource(if (ui.testRunning) R.string.testing else R.string.brightness_test),
                onClick = if (ui.testRunning || ui.persistenceUnavailable) null else actions::runBrightnessTest)
            Divider()
            Row2(stringResource(R.string.manual_restore), onClick = if (!ui.persistenceUnavailable && returnPercent(s, ui.testSnapshot) != null) actions::manualRestore else null)
        }
        Group {
            Row2(stringResource(R.string.history), onClick = { actions.open(Screen.HISTORY) })
        }
        Group {
            Row2(stringResource(R.string.privacy_policy), onClick = { actions.openWebsite("privacy") })
            Divider()
            Row2(stringResource(R.string.support), onClick = { actions.openWebsite("support") })
        }
        Group(footer = stringResource(R.string.footer_reset)) {
            Row2(stringResource(R.string.reset), onClick = if (ui.persistenceUnavailable) null else ({ confirmReset = true }))
        }
    }
    if (confirmReset) {
        AlertDialog(
            onDismissRequest = { confirmReset = false },
            title = { Text(stringResource(R.string.reset_confirm)) },
            confirmButton = { TextButton(onClick = { confirmReset = false; actions.resetData() }) { Text(stringResource(R.string.erase)) } },
            dismissButton = { TextButton(onClick = { confirmReset = false }) { Text(stringResource(R.string.cancel)) } },
        )
    }
    ui.message?.let { text ->
        AlertDialog(
            onDismissRequest = actions::dismissMessage,
            text = { Text(stringResource(text)) },
            confirmButton = { TextButton(onClick = actions::dismissMessage) { Text(stringResource(R.string.ok)) } },
        )
    }
}

@Composable
fun BrightnessPreviewDialog(show: Boolean, actions: Actions) {
    if (!show) return
    AlertDialog(
        onDismissRequest = actions::cancelBrightnessPreview,
        title = { Text(stringResource(R.string.preview_confirm_title)) },
        text = { Text(stringResource(R.string.preview_confirm_body)) },
        confirmButton = {
            TextButton(onClick = actions::confirmBrightnessPreview) { Text(stringResource(R.string.preview_confirm_start)) }
        },
        dismissButton = {
            TextButton(onClick = actions::cancelBrightnessPreview) { Text(stringResource(R.string.cancel)) }
        },
    )
}

/** Setup really is a sequence, so its steps are numbered. */
@Composable
fun SetupScreen(ui: UiState, actions: Actions, onBack: () -> Unit) {
    val steps = buildList {
        add(Triple(Requirement.TARGETS, R.string.step_targets, R.string.step_targets_detail))
        addAll(listOf(
        Triple(Requirement.NOTIFICATION_ACCESS, R.string.step_notification, R.string.step_notification_detail),
        Triple(Requirement.WRITE_SETTINGS, R.string.step_write, R.string.step_write_detail),
        Triple(Requirement.USAGE_ACCESS, R.string.step_usage, R.string.step_usage_detail),
        ))
        if (ui.state.settings.targets.any { it.verifiedWording }) {
            add(Triple(Requirement.VERIFIED_WORDING, R.string.step_wording, R.string.step_wording_detail))
        }
        if (ui.senderSelection.selectedOnly) {
            add(Triple(Requirement.SENDER_SELECTION, R.string.sender_scope, R.string.sender_intro))
        }
        add(Triple(Requirement.BRIGHTNESS_TEST, R.string.brightness_test, R.string.step_test_detail))
        if (Requirement.ENVIRONMENT_REVALIDATION in ui.missing) {
            add(Triple(Requirement.ENVIRONMENT_REVALIDATION, R.string.step_environment, R.string.step_environment_revalidation_detail))
        }
        if (Requirement.ENVIRONMENT_CONTEXT in ui.missing) {
            add(Triple(Requirement.ENVIRONMENT_CONTEXT, R.string.step_environment, R.string.step_environment_unavailable_detail))
        }
    }
    Page(stringResource(R.string.setup), onBack) {
        if (ui.persistenceUnavailable) {
            Group {
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.storage_unavailable_title), style = MaterialTheme.typography.titleMedium)
                    Text(stringResource(R.string.storage_unavailable_body), style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
        if (ui.state.readinessReason == "BOOT_IDENTITY_UNAVAILABLE") {
            Text(stringResource(R.string.boot_identity_unavailable), style = MaterialTheme.typography.bodyMedium)
        }
        if (ui.state.readinessReason == "INSTALL_IDENTITY_UNAVAILABLE") {
            Text(stringResource(R.string.install_identity_unavailable), style = MaterialTheme.typography.bodyMedium)
        }
        if (ui.state.readinessReason == "NOTIFICATION_KEY_UNAVAILABLE") {
            Text(stringResource(R.string.notification_key_unavailable), style = MaterialTheme.typography.bodyMedium)
        }
        if (ui.state.readinessReason == "USAGE_QUERY_FAILED") {
            Text(stringResource(R.string.usage_query_failed), style = MaterialTheme.typography.bodyMedium)
        }
        if (ui.state.readinessReason == "ENVIRONMENT_REVALIDATION_REQUIRED") {
            Text(stringResource(R.string.environment_revalidation_required), style = MaterialTheme.typography.bodyMedium)
        }
        if (ui.state.readinessReason == "ENVIRONMENT_CONTEXT_UNAVAILABLE") {
            Text(stringResource(R.string.environment_context_unavailable), style = MaterialTheme.typography.bodyMedium)
        }
        steps.forEachIndexed { i, (req, title, detail) ->
            val done = req !in ui.missing
            Group {
                Row(Modifier.padding(vertical = 14.dp), verticalAlignment = Alignment.Top) {
                    Text("${i + 1}", style = MaterialTheme.typography.titleMedium, modifier = Modifier.width(28.dp))
                    Column(verticalArrangement = Arrangement.spacedBy(6.dp), modifier = Modifier.weight(1f)) {
                        Text(stringResource(title), style = MaterialTheme.typography.titleMedium)
                        Text(stringResource(detail), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            ReadinessMark(if (done) Readiness.READY else Readiness.NEEDS_SETUP)
                            Spacer(Modifier.width(6.dp))
                            Text(stringResource(if (done) R.string.done else R.string.not_yet), style = MaterialTheme.typography.bodyMedium)
                        }
                        if (!done) {
                            when (req) {
                                Requirement.TARGETS -> OutlinedButton(onClick = { actions.open(Screen.TARGETS) }) { Text(stringResource(R.string.targets_title)) }
                                Requirement.SENDER_SELECTION -> OutlinedButton(onClick = { actions.open(Screen.SENDERS) }) { Text(stringResource(R.string.sender_choose)) }
                                Requirement.VERIFIED_WORDING -> OutlinedButton(onClick = { actions.open(Screen.WORDING) }) { Text(stringResource(R.string.register_wording)) }
                                Requirement.ENVIRONMENT_REVALIDATION -> OutlinedButton(onClick = { actions.open(Screen.WORDING) }) { Text(stringResource(R.string.register_wording)) }
                                Requirement.BRIGHTNESS_TEST -> OutlinedButton(onClick = actions::runBrightnessTest) { Text(stringResource(R.string.check_now)) }
                                Requirement.ENVIRONMENT_CONTEXT -> Unit
                                else -> OutlinedButton(onClick = { actions.openSystemSettings(req) }) { Text(stringResource(R.string.open_settings)) }
                            }
                        }
                    }
                }
            }
        }
        if (ui.missing.isEmpty() && ui.state.readiness == Readiness.DEGRADED &&
            ui.state.readinessReason == "LISTENER_DISCONNECTED") {
            Text(stringResource(R.string.listener_disconnected),
                style = MaterialTheme.typography.bodyMedium)
        }
    }
}

@Composable
fun WordingScreen(ui: UiState, actions: Actions, onBack: () -> Unit) {
    Page(stringResource(R.string.wording_title), onBack) {
        Text(stringResource(R.string.wording_intro),
            style = MaterialTheme.typography.bodyMedium)
        if (ui.templates.any { !it.verified }) {
            Text(stringResource(R.string.wording_revalidation_required),
                style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Group(footer = if (ui.recent.isEmpty()) stringResource(R.string.wording_empty) else null) {
            ui.recent.forEachIndexed { i, item ->
                if (i > 0) Divider()
                val pattern = app.reeldim.notify.RecentNotifications.template(item)
                Column(Modifier.padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(item.content.messages.lastOrNull() ?: item.content.bigText ?: item.content.text ?: stringResource(R.string.wording_no_content),
                        style = MaterialTheme.typography.bodyLarge)
                    if (pattern != null) {
                        Text(stringResource(R.string.wording_will_save, pattern.replace("{*}", stringResource(R.string.wording_sender))), style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                        OutlinedButton(onClick = { actions.registerWording(item) }) { Text(stringResource(R.string.wording_register)) }
                    } else {
                        Text(stringResource(R.string.wording_no_sender), style = MaterialTheme.typography.bodyMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
        if (ui.templates.isNotEmpty()) {
            Text(stringResource(R.string.wording_registered), style = MaterialTheme.typography.titleMedium)
            Group {
                ui.templates.forEachIndexed { i, t ->
                    if (i > 0) Divider()
                    Column(Modifier.padding(vertical = 4.dp)) {
                        Row2(t.pattern.replace("{*}", stringResource(R.string.wording_sender)), trailing = {
                            TextButton(onClick = { actions.removeWording(t.id) }) { Text(stringResource(R.string.delete)) }
                        })
                        if (!t.verified) Text(stringResource(R.string.wording_needs_reverification),
                            style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
    }
}

@Composable
fun SenderScreen(ui: UiState, actions: Actions, onBack: () -> Unit) {
    var confirm by remember { mutableStateOf<app.reeldim.notify.RecentNotifications.Item?>(null) }
    val editable = !ui.persistenceUnavailable && !ui.testRunning && ui.testSnapshot == null && ui.state.session == null
    val eligible = ui.recent.filter { item ->
        item.senderIdentity != null && item.selectionGeneration == ui.senderSelection.generation &&
            app.reeldim.core.Classifier(ui.templates.filter { it.verified }).classify(item.content) == app.reeldim.core.Classification.REEL_SHARE
    }.distinctBy { it.senderIdentity }
    Page(stringResource(R.string.sender_scope), onBack) {
        Group(footer = stringResource(R.string.sender_intro)) {
            Row2(stringResource(R.string.sender_selected_only), trailing = {
                Switch(checked = ui.senderSelection.selectedOnly, enabled = editable, onCheckedChange = actions::setSelectedOnly)
            })
            Divider()
            Row2(stringResource(R.string.sender_current_scope), stringResource(
                if (ui.senderSelection.selectedOnly) R.string.sender_selected_only else R.string.sender_all))
            ui.senderSelection.sender?.let { sender ->
                Divider()
                Row2(sender.label, sender.digest.take(8))
                TextButton(enabled = editable, onClick = actions::removeSender) { Text(stringResource(R.string.sender_remove)) }
            }
        }
        Text(stringResource(R.string.sender_limits), style = MaterialTheme.typography.bodyMedium)
        if (!editable) Text(stringResource(R.string.sender_change_blocked), style = MaterialTheme.typography.bodyMedium)
        Text(stringResource(R.string.sender_choose), style = MaterialTheme.typography.titleMedium)
        if (eligible.isEmpty()) Text(stringResource(R.string.sender_empty), style = MaterialTheme.typography.bodyMedium)
        else Group {
            eligible.forEachIndexed { index, item ->
                if (index > 0) Divider()
                val sender = requireNotNull(item.senderIdentity)
                Row2(sender.label, sender.digest.take(8), onClick = if (editable) ({ confirm = item }) else null)
            }
        }
    }
    confirm?.let { item ->
        AlertDialog(
            onDismissRequest = { confirm = null },
            title = { Text(stringResource(R.string.sender_confirm, item.senderIdentity!!.label)) },
            text = { Text(stringResource(R.string.sender_consent)) },
            confirmButton = { TextButton(onClick = { confirm = null; actions.selectSender(item) }) { Text(stringResource(R.string.sender_use)) } },
            dismissButton = { TextButton(onClick = { confirm = null }) { Text(stringResource(R.string.cancel)) } },
        )
    }
}

@Composable
fun HistoryScreen(ui: UiState, onBack: () -> Unit) {
    val rows = ui.diagnostics.mapNotNull { r -> outcomeTitle(r.code)?.let { r to it } }
    Page(stringResource(R.string.history), onBack) {
        if (rows.isEmpty()) {
            Text(stringResource(R.string.history_empty),
                color = MaterialTheme.colorScheme.onSurfaceVariant)
        } else {
            Group {
                val format = DateFormat.getDateTimeInstance(DateFormat.MEDIUM, DateFormat.MEDIUM)
                rows.forEachIndexed { i, (record, title) ->
                    if (i > 0) Divider()
                    Column(Modifier.padding(vertical = 12.dp)) {
                        Text(stringResource(title), style = MaterialTheme.typography.bodyLarge)
                        Text(format.format(Date(record.wallClockMs)), style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
    }
}

/** Results stay separate — applied, not applied, not restored — so a miss is never shown as success (FR-16). */
fun outcomeTitle(code: String): Int? = when (code) {
    "CANDIDATE_RECORDED" -> R.string.o_candidate
    "CLICK_ACCEPTED" -> R.string.o_click
    "ENTRY_DIM_ACCEPTED" -> R.string.o_entry
    "NOTIFICATION_DIM_ACCEPTED" -> R.string.o_notification
    "BANNER_HIDDEN" -> R.string.o_banner
    "NOTIFICATION_CLICK_PROMOTED" -> R.string.o_notification_click
    "TARGET_NOT_CONFIGURED" -> R.string.o_target_missing
    "DIM_APPLIED" -> R.string.o_dimmed
    "BYPASSED_ALREADY_AT_OR_BELOW_TARGET" -> R.string.o_bypassed
    "RESTORED" -> R.string.o_restored
    "MANUAL_RESTORE_DONE" -> R.string.o_manual_restored
    "RESTORE_SKIPPED_EXTERNAL_CHANGE" -> R.string.o_user_kept
    "RESTORE_SUPERSEDED_BY_EXTERNAL_CHANGE" -> R.string.o_superseded
    "ENTRY_NOT_CONFIRMED" -> R.string.o_entry_missing
    "CLICK_NOT_REEL_CANDIDATE" -> R.string.o_not_reel
    "NOTIFICATION_NOT_REEL_UNKNOWN" -> R.string.o_unknown
    "NOTIFICATION_GROUP_AMBIGUOUS" -> R.string.o_grouped
    "CLICK_IGNORED_NOT_READY", "CANDIDATE_IGNORED_NOT_READY" -> R.string.o_not_ready
    "AUTO_MODE_CONSENT_REQUIRED" -> R.string.o_consent
    "BRIGHTNESS_READ_FAILED" -> R.string.o_read_failed
    "SNAPSHOT_PERSIST_FAILED" -> R.string.o_persist_failed
    "DIM_FAILED_NO_EFFECT", "DIM_NO_EFFECT_OBSERVED" -> R.string.o_dim_failed
    "DIM_PARTIAL" -> R.string.o_partial
    "RESTORE_FAILED", "RESTORE_NOT_EFFECTIVE" -> R.string.o_restore_failed
    "OPERATION_INDETERMINATE", "OPERATION_RESULT_TIMEOUT" -> R.string.o_indeterminate
    "PROCESS_RESTART_DURING_OPERATION" -> R.string.o_process_restart
    "REBOOT_WITH_OPEN_SESSION" -> R.string.o_reboot
    "RECOVERY_DISMISSED_BY_USER" -> R.string.o_dismissed
    "DATA_RESET_DONE" -> R.string.o_reset
    else -> null
}
