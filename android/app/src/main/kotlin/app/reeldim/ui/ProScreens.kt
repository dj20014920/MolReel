package app.reeldim.ui

import android.text.format.DateUtils
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.reeldim.AppMode
import app.reeldim.HomeEvent
import app.reeldim.HomeMode
import app.reeldim.LeaveMode
import app.reeldim.Place
import app.reeldim.R

/** A crisp vector lock badge for Pro-only features when unlocked Pro is absent. */
@Composable
internal fun LockMark() {
    val ios = MaterialTheme.ios
    val cd = stringResource(R.string.locked_cd)
    Box(Modifier.padding(end = 6.dp).semantics { contentDescription = cd }) {
        IosGlyph(IosSymbol.Lock, ios.secondaryText, size = 15.dp)
    }
}

/** Combined Home card matching iOS ProSection: trial/upgrade row + Away mode navigation row. */
@Composable
internal fun ProAndHomeCard(ui: Ui, actions: Actions) {
    val ios = MaterialTheme.ios
    val unlocked = ui.pro.hasPro(ui.now)
    val daysLeft = ui.pro.trialDaysLeft(ui.now)
    val placeLabel = stringResource(
        when (ui.pro.place) {
            Place.HOME -> R.string.home_place_home
            Place.AWAY -> R.string.home_place_away
            Place.UNKNOWN -> R.string.home_place_unknown
        },
    )
    val hasAnyAwayApp = ui.apps.any { ui.appModes[it.id] == AppMode.AWAY }

    IosCard {
        if (!ui.pro.owned) {
            val (title, sub) = when {
                daysLeft != null -> stringResource(R.string.pro_row_trial, daysLeft) to stringResource(R.string.pro_row_trial_sub)
                ui.pro.trialUsed -> stringResource(R.string.pro_row_ended) to stringResource(R.string.pro_row_ended_sub)
                else -> stringResource(R.string.pro_name) to stringResource(R.string.pro_row_try_sub)
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 54.dp)
                    .clickable(onClick = actions::openPaywall)
                    .padding(vertical = 9.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                IosGlyph(IosSymbol.Sparkles, ios.lamp, size = 21.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                    Text(title, fontSize = 15.5.sp, fontWeight = FontWeight.Medium, color = ios.primaryText)
                    Text(sub, fontSize = 12.5.sp, color = ios.secondaryText)
                }
                Spacer(Modifier.width(8.dp))
                IosGlyph(IosSymbol.ChevronRight, ios.tertiaryText, size = 16.dp)
            }
            IosDivider(startIndent = 33.dp)
        }

        IosLine(
            label = stringResource(R.string.home_title),
            value = when {
                !unlocked -> null
                ui.pro.muteOnLeave || hasAnyAwayApp || ui.pro.place != Place.UNKNOWN -> placeLabel
                else -> null
            },
            leading = { IosGlyph(IosSymbol.Walk, ios.lamp, size = 21.dp) },
            trailing = if (!unlocked) {
                { LockMark() }
            } else {
                null
            },
            showChevron = true,
            onClick = { if (unlocked) actions.openHomeMode() else actions.openPaywall() },
        )
    }
}

/** Dedicated Going-Out / Away mode screen matching iOS HomeModeView. */
@Composable
fun HomeModeScreen(ui: Ui, actions: Actions) {
    val ios = MaterialTheme.ios
    val context = LocalContext.current
    val pro = ui.pro
    val unlocked = pro.hasPro(ui.now)
    val last = pro.lastEvent?.let { event ->
        val at = DateUtils.formatDateTime(
            context,
            pro.lastEventAt ?: 0L,
            DateUtils.FORMAT_SHOW_TIME or DateUtils.FORMAT_SHOW_DATE or DateUtils.FORMAT_ABBREV_ALL,
        )
        stringResource(
            when (event) {
                HomeEvent.LEFT -> R.string.home_event_left
                HomeEvent.LEFT_MUTED -> R.string.home_event_left_muted
                HomeEvent.LEFT_SILENT -> R.string.home_event_left_silent
                HomeEvent.LEFT_VIBRATE -> R.string.home_event_left_vibrate
                HomeEvent.LEFT_DND -> R.string.home_event_left_dnd
                HomeEvent.ARRIVED -> R.string.home_event_arrived
                HomeEvent.ARRIVED_RESTORED -> R.string.home_event_arrived_restored
            },
            at,
        )
    }
    val quiet = unlocked && pro.muteOnLeave

    IosPage(
        title = stringResource(R.string.home_title),
        onBack = actions::closeHomeMode,
        backCd = stringResource(R.string.cancel),
    ) {
        val placeOptions = buildList {
            if (pro.place == Place.UNKNOWN) add(Place.UNKNOWN to stringResource(R.string.home_place_unknown))
            add(Place.HOME to stringResource(R.string.home_place_home))
            add(Place.AWAY to stringResource(R.string.home_place_away))
        }
        IosCard(
            header = stringResource(R.string.home_place),
            footer = last ?: stringResource(R.string.home_per_app_note),
        ) {
            Box(Modifier.padding(vertical = 12.dp)) {
                IosSegmentedControl(
                    options = placeOptions,
                    selected = pro.place,
                    onSelect = { place -> if (unlocked) actions.setPlace(place) else actions.openPaywall() },
                )
            }
        }

        val gate: ((Boolean) -> Unit) -> (Boolean) -> Unit = { change -> { v -> if (unlocked) change(v) else actions.openPaywall() } }
        IosCard(footer = if (!quiet) stringResource(R.string.home_quiet_explain) else null) {
            IosLine(
                label = stringResource(R.string.home_mute),
                trailing = { IosSwitch(checked = quiet, onCheckedChange = gate(actions::setMuteOnLeave)) },
            )
            if (quiet) {
                IosDivider()
                Text(
                    stringResource(R.string.home_how),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                    color = ios.secondaryText,
                    modifier = Modifier.padding(top = 12.dp, bottom = 4.dp),
                )
                LeaveMode.entries.forEachIndexed { idx, mode ->
                    if (idx > 0) IosDivider()
                    val (title, body) = modeText(mode)
                    val selected = pro.leaveMode == mode
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .selectable(selected = selected, role = Role.RadioButton) { actions.setLeaveMode(mode) }
                            .padding(vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(stringResource(title), fontSize = 15.5.sp, color = ios.primaryText)
                            Text(stringResource(body), fontSize = 12.5.sp, lineHeight = 17.sp, color = ios.secondaryText)
                        }
                        Spacer(Modifier.width(12.dp))
                        if (selected) IosGlyph(IosSymbol.Checkmark, ios.lamp, size = 18.dp) else Spacer(Modifier.size(18.dp))
                    }
                }
                if (HomeMode.needsAccess(pro.leaveMode) && !ui.access) {
                    IosDivider()
                    Column(Modifier.padding(vertical = 12.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                        Text(stringResource(R.string.home_need_access), fontSize = 13.5.sp, color = ios.destructive)
                        Text(
                            stringResource(R.string.home_open_settings),
                            fontSize = 14.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = ios.lamp,
                            modifier = Modifier.clickable(onClick = actions::openAccess).padding(vertical = 4.dp),
                        )
                    }
                }
                IosDivider()
                IosLine(
                    label = stringResource(R.string.home_restore),
                    trailing = { IosSwitch(checked = pro.restoreOnArrive, onCheckedChange = gate(actions::setRestoreOnArrive)) },
                )
            }
        }

        IosCard(
            footer = stringResource(R.string.home_footer),
        ) {
            IosLine(
                label = stringResource(R.string.home_set),
                value = stringResource(
                    when {
                        !ui.homeSet -> R.string.home_status_none
                        ui.watching -> R.string.home_status_on
                        else -> R.string.home_status_no_always
                    },
                ),
                showChevron = true,
                onClick = { if (unlocked) actions.setHome() else actions.openPaywall() },
            )
            ui.notice?.let { noticeRes ->
                IosDivider()
                Text(
                    stringResource(noticeRes),
                    fontSize = 14.sp,
                    color = ios.lamp,
                    modifier = Modifier.padding(vertical = 12.dp),
                )
            }
        }

        IosCard {
            Row(Modifier.padding(vertical = 14.dp), verticalAlignment = Alignment.Top) {
                IosGlyph(IosSymbol.Info, ios.secondaryText, size = 17.dp, modifier = Modifier.padding(top = 2.dp))
                Spacer(Modifier.width(10.dp))
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(stringResource(R.string.home_remove_how), fontSize = 13.sp, lineHeight = 18.sp, color = ios.secondaryText)
                    Text(
                        stringResource(R.string.home_open_settings),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                        color = ios.lamp,
                        modifier = Modifier.clickable(onClick = actions::openAppSettings).padding(vertical = 2.dp),
                    )
                }
            }
        }
    }

    if (ui.offHint) {
        AlertDialog(
            onDismissRequest = actions::dismissOffHint,
            containerColor = ios.cardBg,
            title = { Text(stringResource(R.string.home_title), color = ios.primaryText) },
            text = { Text(stringResource(R.string.home_remove_how), color = ios.secondaryText) },
            confirmButton = { TextButton(onClick = actions::openAppSettings) { Text(stringResource(R.string.home_open_settings), color = ios.lamp) } },
            dismissButton = { TextButton(onClick = actions::dismissOffHint) { Text(stringResource(R.string.paywall_close), color = ios.secondaryText) } },
        )
    }
}

/** What Pro adds, how the free week works, and the one purchase. Terms come before the trial button. */
@Composable
fun PaywallScreen(ui: Ui, actions: Actions) {
    val ios = MaterialTheme.ios
    val perks = listOf(
        IosSymbol.Grid to R.string.paywall_perk_apps,
        IosSymbol.Bell to R.string.paywall_perk_keyword,
        IosSymbol.Home to R.string.paywall_perk_away,
        IosSymbol.BellSlash to R.string.paywall_perk_sound,
    )
    IosPage(
        title = "",
        leadingText = stringResource(R.string.paywall_close),
        onBack = actions::closePaywall,
        backCd = stringResource(R.string.paywall_close),
    ) {
        Column(Modifier.padding(horizontal = 4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            Text(stringResource(R.string.pro_name), fontSize = 30.sp, fontWeight = FontWeight.Bold, color = ios.primaryText)
        }
        IosCard {
            perks.forEachIndexed { i, (glyph, perkRes) ->
                if (i > 0) IosDivider(startIndent = 38.dp)
                Row(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 14.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    IosGlyph(glyph, ios.lamp, size = 22.dp)
                    Spacer(Modifier.width(14.dp))
                    Text(stringResource(perkRes), fontSize = 15.5.sp, lineHeight = 21.sp, color = ios.primaryText, modifier = Modifier.weight(1f))
                }
            }
        }
        if (!ui.pro.trialUsed) {
            Text(
                stringResource(R.string.paywall_trial_terms),
                fontSize = 12.5.sp,
                lineHeight = 18.sp,
                color = ios.secondaryText,
                modifier = Modifier.padding(horizontal = 4.dp),
            )
            IosMetalButton(title = stringResource(R.string.paywall_trial_button), onClick = actions::startTrial)
        }
        ui.notice?.let {
            Text(stringResource(it), fontSize = 14.sp, color = ios.lamp, modifier = Modifier.padding(horizontal = 4.dp))
        }
        if (ui.billing.pending) {
            Text(stringResource(R.string.paywall_pending), fontSize = 14.sp, color = ios.secondaryText, modifier = Modifier.padding(horizontal = 4.dp))
        }
        if (ui.billing.unavailable) {
            Text(stringResource(R.string.paywall_unavailable), fontSize = 13.5.sp, color = ios.secondaryText, modifier = Modifier.padding(horizontal = 4.dp))
            IosSecondaryButton(title = stringResource(R.string.paywall_retry), onClick = actions::restore)
        } else {
            val price = ui.billing.price
            val buyText = if (price != null) stringResource(R.string.paywall_buy, price) else stringResource(R.string.paywall_checking)
            if (ui.pro.trialUsed) {
                IosMetalButton(title = buyText, enabled = price != null, onClick = actions::buy)
            } else {
                IosSecondaryButton(title = buyText, enabled = price != null, onClick = actions::buy)
            }
            IosSecondaryButton(title = stringResource(R.string.paywall_restore), onClick = actions::restore)
        }
        if (ui.paywallApp != null && !(ui.appModes[ui.paywallApp]?.requiresPro ?: false)) {
            TextButton(onClick = actions::freeThisApp, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(R.string.paywall_free_app), color = ios.lamp)
            }
        }
        TextButton(onClick = { actions.openWebsite("privacy") }, modifier = Modifier.fillMaxWidth()) {
            Text(stringResource(R.string.privacy_policy), fontSize = 13.sp, color = ios.secondaryText)
        }
    }
}

/**
 * Prominent disclosure for location, before each of the two permission steps (Play User Data and Background Location
 * policies): what is read, why, that it is used in the background (step 2), and that it never leaves the phone.
 */
@Composable
fun LocationDisclosureScreen(step: Int, actions: Actions) {
    val ios = MaterialTheme.ios
    val (what, why, data) = if (step == 1) {
        Triple(R.string.loc1_what, R.string.loc1_why, R.string.loc1_data)
    } else {
        Triple(R.string.loc2_what, R.string.loc2_why, R.string.loc2_data)
    }
    IosPage(
        title = stringResource(R.string.loc_title),
        onBack = actions::locDecline,
        backCd = stringResource(R.string.disclosure_decline),
    ) {
        Box(
            modifier = Modifier
                .clip(RoundedCornerShape(10.dp))
                .background(ios.lampSoft)
                .padding(horizontal = 12.dp, vertical = 6.dp),
        ) {
            Text(
                stringResource(R.string.loc_step, step),
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
                color = ios.lamp,
            )
        }
        IosCard {
            listOf(R.string.disclosure_what_title to what, R.string.disclosure_why_title to why, R.string.disclosure_data_title to data)
                .forEachIndexed { i, (title, body) ->
                    if (i > 0) IosDivider()
                    Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                        Text(stringResource(title), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
                        Text(stringResource(body), fontSize = 14.sp, lineHeight = 20.sp, color = ios.secondaryText)
                    }
                }
        }
        Text(
            stringResource(R.string.loc_later),
            fontSize = 12.5.sp,
            lineHeight = 17.sp,
            color = ios.secondaryText,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        IosMetalButton(title = stringResource(R.string.disclosure_agree), onClick = actions::locAgree)
        IosSecondaryButton(title = stringResource(R.string.disclosure_decline), onClick = actions::locDecline)
    }
}

private fun modeText(mode: LeaveMode) = when (mode) {
    LeaveMode.SOUND -> R.string.mode_sound_title to R.string.mode_sound_body
    LeaveMode.SILENT -> R.string.mode_silent_title to R.string.mode_silent_body
    LeaveMode.VIBRATE -> R.string.mode_vibrate_title to R.string.mode_vibrate_body
    LeaveMode.DND -> R.string.mode_dnd_title to R.string.mode_dnd_body
}
