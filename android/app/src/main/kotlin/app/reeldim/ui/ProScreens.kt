package app.reeldim.ui

import android.text.format.DateUtils
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.selection.selectable
import androidx.compose.ui.Alignment
import androidx.compose.ui.semantics.Role
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.unit.dp
import app.reeldim.AppMode
import app.reeldim.HomeEvent
import app.reeldim.HomeMode
import app.reeldim.LeaveMode
import app.reeldim.Place
import app.reeldim.R

/** A small lock for an app or a group that waits for Pro. */
@Composable
internal fun LockMark() {
    val cd = stringResource(R.string.locked_cd)
    Text("🔒", modifier = Modifier.padding(end = 8.dp).semantics { contentDescription = cd })
}

/** The one Pro row on the home screen: trial days left, trial over, never tried, or owned. */
@Composable
internal fun ProRow(ui: Ui, actions: Actions) {
    val daysLeft = ui.pro.trialDaysLeft(ui.now)
    val (title, sub) = when {
        ui.pro.owned -> R.string.pro_row_owned to null
        daysLeft != null -> null to R.string.pro_row_trial_sub
        ui.pro.trialUsed -> R.string.pro_row_ended to R.string.pro_row_ended_sub
        else -> R.string.pro_name to R.string.pro_row_try_sub
    }
    Group {
        Column(
            Modifier.fillMaxWidth().heightIn(min = 52.dp).padding(vertical = 8.dp)
                .then(if (ui.pro.owned) Modifier else Modifier.clickable { actions.openPaywall() }),
        ) {
            Text(if (title != null) stringResource(title) else stringResource(R.string.pro_row_trial, daysLeft!!),
                style = MaterialTheme.typography.bodyLarge)
            sub?.let {
                Text(stringResource(it), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        }
    }
}

/** What Pro adds, how the free week works, and the one purchase. Terms come before the trial button. */
@Composable
fun PaywallScreen(ui: Ui, actions: Actions) {
    Page(stringResource(R.string.pro_name)) {
        Group {
            listOf(R.string.paywall_perk_apps, R.string.paywall_perk_keyword, R.string.paywall_perk_away, R.string.paywall_perk_sound).forEachIndexed { i, perk ->
                if (i > 0) Divider()
                Text(stringResource(perk), style = MaterialTheme.typography.bodyLarge, modifier = Modifier.padding(vertical = 14.dp))
            }
        }
        if (!ui.pro.trialUsed) {
            Text(stringResource(R.string.paywall_trial_terms), style = MaterialTheme.typography.bodyMedium)
            Button(onClick = actions::startTrial, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
                Text(stringResource(R.string.paywall_trial_button))
            }
        }
        ui.notice?.let { Text(stringResource(it), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.primary) }
        if (ui.billing.pending) Text(stringResource(R.string.paywall_pending), style = MaterialTheme.typography.bodyMedium)
        if (ui.billing.unavailable) {
            Text(stringResource(R.string.paywall_unavailable), style = MaterialTheme.typography.bodyMedium)
            OutlinedButton(onClick = actions::restore, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
                Text(stringResource(R.string.paywall_retry))
            }
        } else {
            val price = ui.billing.price
            val buyText = if (price != null) stringResource(R.string.paywall_buy, price) else stringResource(R.string.paywall_checking)
            val buyModifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)
            // The free week comes first when it is still there; buying is then the quiet option.
            if (ui.pro.trialUsed) Button(onClick = actions::buy, enabled = price != null, modifier = buyModifier) { Text(buyText) }
            else OutlinedButton(onClick = actions::buy, enabled = price != null, modifier = buyModifier) { Text(buyText) }
            OutlinedButton(onClick = actions::restore, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
                Text(stringResource(R.string.paywall_restore))
            }
        }
        if (ui.paywallApp != null && !(ui.appModes[ui.paywallApp]?.requiresPro ?: false)) {
            TextButton(onClick = actions::freeThisApp, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.paywall_free_app)) }
        }
        TextButton(onClick = actions::closePaywall, modifier = Modifier.fillMaxWidth()) { Text(stringResource(R.string.paywall_close)) }
    }
}

/**
 * Prominent disclosure for location, before each of the two permission steps (Play User Data and Background Location
 * policies): what is read, why, that it is used in the background (step 2), and that it never leaves the phone.
 */
@Composable
fun LocationDisclosureScreen(step: Int, actions: Actions) {
    val (what, why, data) = if (step == 1) {
        Triple(R.string.loc1_what, R.string.loc1_why, R.string.loc1_data)
    } else {
        Triple(R.string.loc2_what, R.string.loc2_why, R.string.loc2_data)
    }
    Page(stringResource(R.string.loc_title)) {
        Text(stringResource(R.string.loc_step, step), style = MaterialTheme.typography.labelLarge, color = MaterialTheme.colorScheme.primary)
        Group {
            listOf(R.string.disclosure_what_title to what, R.string.disclosure_why_title to why, R.string.disclosure_data_title to data)
                .forEachIndexed { i, (title, body) ->
                    if (i > 0) Divider()
                    Column(Modifier.padding(vertical = 14.dp)) {
                        Text(stringResource(title), style = MaterialTheme.typography.titleSmall)
                        Text(stringResource(body), style = MaterialTheme.typography.bodyMedium)
                    }
                }
        }
        Text(stringResource(R.string.loc_later), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Button(onClick = actions::locAgree, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) { Text(stringResource(R.string.disclosure_agree)) }
        OutlinedButton(onClick = actions::locDecline, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) { Text(stringResource(R.string.disclosure_decline)) }
    }
}

private fun modeText(mode: LeaveMode) = when (mode) {
    LeaveMode.SOUND -> R.string.mode_sound_title to R.string.mode_sound_body
    LeaveMode.SILENT -> R.string.mode_silent_title to R.string.mode_silent_body
    LeaveMode.VIBRATE -> R.string.mode_vibrate_title to R.string.mode_vibrate_body
    LeaveMode.DND -> R.string.mode_dnd_title to R.string.mode_dnd_body
}

/** Settings group "Away mode". Without Pro it is shown with a lock, and every tap opens the paywall. */
@Composable
internal fun HomeModeGroup(ui: Ui, actions: Actions) {
    val context = LocalContext.current
    val pro = ui.pro
    val unlocked = pro.hasPro(ui.now)
    val place = stringResource(when (pro.place) {
        Place.HOME -> R.string.home_place_home
        Place.AWAY -> R.string.home_place_away
        Place.UNKNOWN -> R.string.home_place_unknown
    })
    val last = pro.lastEvent?.let { event ->
        val at = DateUtils.formatDateTime(context, pro.lastEventAt ?: 0L,
            DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_ALL)
        stringResource(when (event) {
            HomeEvent.LEFT -> R.string.home_event_left
            HomeEvent.LEFT_MUTED -> R.string.home_event_left_muted
            HomeEvent.LEFT_SILENT -> R.string.home_event_left_silent
            HomeEvent.LEFT_VIBRATE -> R.string.home_event_left_vibrate
            HomeEvent.LEFT_DND -> R.string.home_event_left_dnd
            HomeEvent.ARRIVED -> R.string.home_event_arrived
            HomeEvent.ARRIVED_RESTORED -> R.string.home_event_arrived_restored
        }, at)
    }
    // Locked: one tap target for the whole group.
    val gate: ((Boolean) -> Unit) -> (Boolean) -> Unit = { change -> { v -> if (unlocked) change(v) else actions.openPaywall() } }
    val quiet = unlocked && pro.muteOnLeave
    Group(footer = stringResource(R.string.home_footer)) {
        Line(stringResource(R.string.home_title), trailing = { if (!unlocked) LockMark() },
            onClick = if (unlocked) null else actions::openPaywall)
        Divider()
        Line(stringResource(R.string.home_place), place, onClick = { if (unlocked) actions.pickPlace(true) else actions.openPaywall() })
        Text(
            stringResource(R.string.home_per_app_note),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(bottom = 12.dp),
        )
        Divider()
        Line(stringResource(R.string.home_mute), trailing = { Switch(checked = quiet, onCheckedChange = gate(actions::setMuteOnLeave)) })
        if (!quiet) {
            Text(stringResource(R.string.home_quiet_explain), style = MaterialTheme.typography.bodySmall,
                color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(bottom = 12.dp))
        } else {
            Text(stringResource(R.string.home_how), style = MaterialTheme.typography.titleSmall, modifier = Modifier.padding(top = 4.dp))
            LeaveMode.entries.forEach { mode ->
                val (title, body) = modeText(mode)
                Row(Modifier.fillMaxWidth().selectable(selected = pro.leaveMode == mode, role = Role.RadioButton) { actions.setLeaveMode(mode) }
                    .padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                    RadioButton(selected = pro.leaveMode == mode, onClick = null)
                    Column(Modifier.padding(start = 12.dp)) {
                        Text(stringResource(title), style = MaterialTheme.typography.bodyLarge)
                        Text(stringResource(body), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
            if (HomeMode.needsAccess(pro.leaveMode) && !ui.access) {
                Text(stringResource(R.string.home_need_access), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.error,
                    modifier = Modifier.padding(top = 6.dp))
                TextButton(onClick = actions::openAccess) { Text(stringResource(R.string.home_open_settings)) }
            }
            Divider()
            Line(stringResource(R.string.home_restore), trailing = {
                Switch(checked = pro.restoreOnArrive, onCheckedChange = gate(actions::setRestoreOnArrive))
            })
        }
        Divider()
        Line(stringResource(R.string.home_set),
            stringResource(when {
                !ui.homeSet -> R.string.home_status_none
                ui.watching -> R.string.home_status_on
                else -> R.string.home_status_no_always
            }),
            onClick = { if (unlocked) actions.setHome() else actions.openPaywall() })
        last?.let {
            Divider()
            Text(it, style = MaterialTheme.typography.bodyMedium, modifier = Modifier.padding(vertical = 14.dp))
        }
        ui.notice?.let {
            Divider()
            Text(stringResource(it), style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(vertical = 14.dp))
        }
    }
    if (unlocked) {
        Column(Modifier.padding(horizontal = 16.dp)) {
            Text(stringResource(R.string.home_remove_how), style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
            TextButton(onClick = actions::openAppSettings) { Text(stringResource(R.string.home_open_settings)) }
        }
    }
    if (ui.offHint) {
        AlertDialog(
            onDismissRequest = actions::dismissOffHint,
            title = { Text(stringResource(R.string.home_title)) },
            text = { Text(stringResource(R.string.home_remove_how)) },
            confirmButton = { TextButton(onClick = actions::openAppSettings) { Text(stringResource(R.string.home_open_settings)) } },
            dismissButton = { TextButton(onClick = actions::dismissOffHint) { Text(stringResource(R.string.paywall_close)) } },
        )
    }
    if (ui.placePicker) {
        AlertDialog(
            onDismissRequest = { actions.pickPlace(false) },
            title = { Text(stringResource(R.string.home_place_title)) },
            confirmButton = { TextButton(onClick = { actions.setPlace(Place.HOME) }) { Text(stringResource(R.string.home_place_home)) } },
            dismissButton = { TextButton(onClick = { actions.setPlace(Place.AWAY) }) { Text(stringResource(R.string.home_place_away)) } },
        )
    }
}
