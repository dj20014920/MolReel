package app.reeldim.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.reeldim.AppMode
import app.reeldim.DimRule
import app.reeldim.MasterNote
import app.reeldim.Prefs
import app.reeldim.R
import app.reeldim.engine.InstalledApp

@Composable
fun HomeScreen(ui: Ui, actions: Actions) {
    var picking by rememberSaveable { mutableStateOf(false) }
    LaunchedEffect(ui.openPicker) {
        if (ui.openPicker) {
            picking = true
            actions.pickerShown()
        }
    }
    val ios = MaterialTheme.ios
    val hasPro = ui.pro.hasPro(ui.now)
    val hasKeywordApps = hasPro && ui.apps.any { ui.appModes[it.id] == AppMode.KEYWORD }

    IosPage(
        title = stringResource(R.string.app_name),
        trailingAction = {
            IosCircleButton(
                onClick = actions::openSettings,
                contentDesc = stringResource(R.string.settings_title),
            ) {
                IosGlyph(IosSymbol.Gear, ios.primaryText, size = 19.dp)
            }
        },
    ) {
        ui.leftDim?.let { auto -> LeftDimCard(auto, actions) }
        if (!ui.serviceOn || !ui.consented) SetupCard(ui.consented, actions)
        if (hasKeywordApps && (!ui.notifyServiceOn || !ui.notifyConsented)) {
            NotifySetupCard(ui.notifyConsented, actions)
        }

        if (ui.apps.isEmpty()) {
            IosAppPickerCard(
                title = stringResource(R.string.picker_title),
                subtitle = stringResource(R.string.apps_empty),
                onClick = { picking = true },
            )
        } else {
            val note = DimRule.masterNote(ui.enabled, ui.apps.map { it.id }, ui.offIds)
            IosCard(
                footer = stringResource(
                    when (note) {
                        MasterNote.OFF -> R.string.enabled_footer_off
                        MasterNote.NO_APP_ON -> R.string.enabled_footer_none
                        MasterNote.NORMAL -> R.string.enabled_footer
                    },
                ),
            ) {
                IosLine(
                    label = stringResource(R.string.enabled),
                    trailing = { IosSwitch(checked = ui.enabled, onCheckedChange = actions::setEnabled) },
                )
            }

            IosCard(header = stringResource(R.string.apps_title)) {
                ui.apps.forEachIndexed { idx, app ->
                    if (idx > 0) IosDivider(startIndent = 44.dp)
                    AppTargetRow(ui = ui, app = app, actions = actions)
                }
                if (ui.apps.size < Prefs.MAX_APPS) {
                    IosDivider(startIndent = 44.dp)
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(min = 50.dp)
                            .clickable { picking = true }
                            .padding(vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(32.dp)
                                .clip(RoundedCornerShape(8.dp))
                                .background(ios.lampSoft),
                            contentAlignment = Alignment.Center,
                        ) {
                            IosGlyph(IosSymbol.Plus, ios.lamp, size = 18.dp)
                        }
                        Spacer(Modifier.width(12.dp))
                        Text(
                            stringResource(R.string.apps_add),
                            fontSize = 15.5.sp,
                            fontWeight = FontWeight.Medium,
                            color = ios.lamp,
                        )
                    }
                }
            }
        }

        ProAndHomeCard(ui, actions)

        var strength by remember(ui.strength) { mutableStateOf(ui.strength.toFloat()) }
        IosCard(footer = stringResource(R.string.strength_footer)) {
            IosSliderRow(
                title = stringResource(R.string.strength_title),
                value = strength,
                onPreview = {
                    strength = it
                    actions.previewStrength(it.toInt().coerceIn(1, 100))
                },
                onCommit = { committed ->
                    strength = committed.toFloat()
                    actions.setStrength(committed)
                },
            )
        }
    }

    if (picking) {
        LaunchedEffect(Unit) { actions.loadInstalledApps() }
        AppPicker(
            ui = ui,
            onDismiss = { picking = false },
            onPick = { app ->
                picking = false
                actions.startAddApp(app)
            },
        )
    }
}

@Composable
private fun AppTargetRow(ui: Ui, app: app.reeldim.ChosenApp, actions: Actions) {
    val ios = MaterialTheme.ios
    val label = ui.installed.firstOrNull { it.packageName == app.id }?.label ?: app.label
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
    var menuExpanded by remember { mutableStateOf(false) }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(min = 56.dp)
            .padding(vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = Modifier
                .weight(1f)
                .clickable { actions.editApp(app.id) }
                .padding(vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            AppIcon(app.id, label, size = 32.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    label,
                    fontSize = 15.5.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    color = if (on) ios.primaryText else ios.secondaryText,
                )
                Text(
                    subtitle,
                    fontSize = 12.5.sp,
                    color = ios.secondaryText,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
        if (waiting) LockMark()
        IosSwitch(
            checked = on,
            onCheckedChange = { actions.setAppOn(app.id, it) },
            modifier = Modifier
                .alpha(if (ui.enabled) 1f else 0.28f)
                .semantics { contentDescription = label },
        )
        Box {
            val removeCd = stringResource(R.string.apps_remove_cd, label)
            Box(
                modifier = Modifier
                    .padding(start = 4.dp)
                    .size(34.dp)
                    .clip(CircleShape)
                    .clickable { menuExpanded = true }
                    .semantics { contentDescription = removeCd },
                contentAlignment = Alignment.Center,
            ) {
                IosGlyph(IosSymbol.MoreDots, ios.tertiaryText, size = 18.dp)
            }
            DropdownMenu(
                expanded = menuExpanded,
                onDismissRequest = { menuExpanded = false },
                containerColor = ios.cardBg,
            ) {
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.app_mode_question), color = ios.primaryText) },
                    onClick = {
                        menuExpanded = false
                        actions.editApp(app.id)
                    },
                )
                DropdownMenuItem(
                    text = { Text(stringResource(R.string.apps_remove), color = ios.destructive) },
                    onClick = {
                        menuExpanded = false
                        actions.removeApp(app.id)
                    },
                )
            }
        }
    }
}

@Composable
fun SettingsScreen(ui: Ui, actions: Actions) {
    val ios = MaterialTheme.ios
    IosPage(
        title = stringResource(R.string.settings_title),
        onBack = actions::closeSettings,
        backCd = stringResource(R.string.cancel),
    ) {
        IosCard {
            IosLine(
                label = stringResource(R.string.privacy_policy),
                showChevron = true,
                onClick = { actions.openWebsite("privacy") },
            )
            IosDivider()
            IosLine(
                label = stringResource(R.string.support),
                showChevron = true,
                onClick = { actions.openWebsite("support") },
            )
        }
        IosCard {
            IosLine(
                label = stringResource(R.string.widget_layout_title),
                showChevron = true,
                onClick = actions::openWidgetLayout,
            )
        }
        IosCard(
            footer = ui.notice?.let { stringResource(it) },
        ) {
            IosLine(
                label = stringResource(R.string.paywall_restore),
                labelColor = ios.lamp,
                onClick = actions::restore,
            )
        }
    }
}

/** Brightness 1.0.1 left behind; 1.1.0 holds no permission to write it, so the user puts it back once. */
@Composable
private fun LeftDimCard(auto: Boolean, actions: Actions) {
    val ios = MaterialTheme.ios
    IosCard {
        Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(34.dp).clip(CircleShape).background(ios.destructive.copy(alpha = 0.14f)),
                    contentAlignment = Alignment.Center,
                ) {
                    IosGlyph(IosSymbol.Warning, ios.destructive, size = 18.dp)
                }
                Spacer(Modifier.width(10.dp))
                Text(stringResource(R.string.left_dim_title), fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
            }
            Text(
                stringResource(if (auto) R.string.left_dim_body_auto else R.string.left_dim_body),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = ios.secondaryText,
            )
            IosMetalButton(title = stringResource(R.string.left_dim_open), onClick = actions::openDisplaySettings)
            TextButton(onClick = actions::dismissLeftDim, modifier = Modifier.align(Alignment.CenterHorizontally)) {
                Text(stringResource(R.string.left_dim_done), color = ios.lamp)
            }
        }
    }
}

/** The one thing to switch on. Before consent it leads to the disclosure; after, straight to Settings. */
@Composable
private fun SetupCard(consented: Boolean, actions: Actions) {
    val ios = MaterialTheme.ios
    IosCard {
        Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(34.dp).clip(CircleShape).background(ios.lampSoft),
                    contentAlignment = Alignment.Center,
                ) {
                    IosGlyph(IosSymbol.Shield, ios.lamp, size = 18.dp)
                }
                Spacer(Modifier.width(10.dp))
                Text(stringResource(R.string.setup_title), fontSize = 16.5.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
            }
            Text(
                stringResource(if (consented) R.string.setup_body_settings else R.string.setup_body),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = ios.secondaryText,
            )
            IosMetalButton(
                title = stringResource(if (consented) R.string.setup_open_settings else R.string.setup_turn_on),
                onClick = actions::turnOn,
            )
        }
    }
}

/**
 * Prominent disclosure for the AccessibilityService API (Play policy): in the app, before Settings, on its own,
 * saying what is accessed, why, and how it is used, with an explicit Agree / Don't agree.
 */
@Composable
fun DisclosureScreen(actions: Actions) {
    val ios = MaterialTheme.ios
    IosPage(
        title = stringResource(R.string.disclosure_title),
        onBack = actions::decline,
        backCd = stringResource(R.string.disclosure_decline),
    ) {
        Text(
            stringResource(R.string.disclosure_intro),
            fontSize = 15.5.sp,
            lineHeight = 22.sp,
            color = ios.primaryText,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        IosCard {
            listOf(
                R.string.disclosure_what_title to R.string.disclosure_what,
                R.string.disclosure_why_title to R.string.disclosure_why,
                R.string.disclosure_data_title to R.string.disclosure_data,
            ).forEachIndexed { i, (title, body) ->
                if (i > 0) IosDivider()
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(title), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
                    Text(stringResource(body), fontSize = 14.sp, lineHeight = 20.sp, color = ios.secondaryText)
                }
            }
        }
        Text(
            stringResource(R.string.disclosure_later),
            fontSize = 12.5.sp,
            lineHeight = 17.sp,
            color = ios.secondaryText,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        IosMetalButton(title = stringResource(R.string.disclosure_agree), onClick = actions::agree)
        IosSecondaryButton(title = stringResource(R.string.disclosure_decline), onClick = actions::decline)
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
private fun AppPicker(ui: Ui, onDismiss: () -> Unit, onPick: (InstalledApp) -> Unit) {
    val ios = MaterialTheme.ios
    val chosenIds = ui.apps.map { it.id }.toSet()
    val available = remember(ui.installed, chosenIds) { ui.installed.filter { it.packageName !in chosenIds } }
    var query by remember { mutableStateOf("") }
    val shown = remember(available, query) {
        val q = query.trim().lowercase()
        if (q.isEmpty()) available else available.filter { it.label.lowercase().contains(q) || it.packageName.lowercase().contains(q) }
    }
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = ios.groupedBg,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(horizontal = 16.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth().padding(bottom = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    stringResource(R.string.picker_title),
                    fontSize = 18.sp,
                    fontWeight = FontWeight.Bold,
                    color = ios.primaryText,
                    modifier = Modifier.weight(1f).padding(start = 4.dp),
                )
                TextButton(onClick = onDismiss) {
                    Text(stringResource(R.string.cancel), fontSize = 15.5.sp, color = ios.lamp)
                }
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(ios.secondaryFill)
                    .padding(horizontal = 14.dp, vertical = 11.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                BasicTextField(
                    value = query,
                    onValueChange = { query = it },
                    singleLine = true,
                    textStyle = TextStyle(fontSize = 15.5.sp, color = ios.primaryText),
                    cursorBrush = SolidColor(ios.lamp),
                    modifier = Modifier.fillMaxWidth(),
                    decorationBox = { inner ->
                        if (query.isEmpty()) {
                            Text(stringResource(R.string.picker_search), fontSize = 15.5.sp, color = ios.tertiaryText)
                        }
                        inner()
                    },
                )
            }
            Spacer(Modifier.height(14.dp))
            if (shown.isEmpty()) {
                IosCard {
                    Text(
                        stringResource(if (query.isBlank()) R.string.picker_empty else R.string.picker_no_results),
                        fontSize = 14.5.sp,
                        color = ios.secondaryText,
                        modifier = Modifier.padding(vertical = 20.dp),
                    )
                }
                Spacer(Modifier.height(24.dp))
            } else {
                Surface(
                    shape = RoundedCornerShape(22.dp),
                    color = ios.cardBg,
                    modifier = Modifier.fillMaxWidth().heightIn(max = 440.dp),
                ) {
                    LazyColumn(contentPadding = PaddingValues(horizontal = 16.dp, vertical = 4.dp)) {
                        itemsIndexed(shown, key = { _, app -> app.packageName }) { idx, app ->
                            if (idx > 0) IosDivider(startIndent = 46.dp)
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clickable { onPick(app) }
                                    .padding(vertical = 10.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                AppIcon(app.packageName, app.label, size = 34.dp)
                                Spacer(Modifier.width(12.dp))
                                Text(
                                    app.label,
                                    fontSize = 16.sp,
                                    color = ios.primaryText,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f),
                                )
                                IosGlyph(IosSymbol.ChevronRight, ios.tertiaryText, size = 15.dp)
                            }
                        }
                    }
                }
                Spacer(Modifier.height(24.dp))
            }
        }
    }
}
