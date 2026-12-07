package app.reeldim.ui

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
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.reeldim.AppMode
import app.reeldim.KeywordMatcher
import app.reeldim.R

data class EditingApp(
    val id: String,
    val label: String,
    val isNew: Boolean,
    val preferredMode: AppMode? = null,
    val draftMode: AppMode? = null,
    val draftKeywords: List<String>? = null,
    val draftInput: String = "",
)

@Composable
internal fun NotifySetupCard(consented: Boolean, actions: Actions) {
    val ios = MaterialTheme.ios
    IosCard {
        Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    Modifier.size(34.dp).clip(CircleShape).background(ios.lampSoft),
                    contentAlignment = Alignment.Center,
                ) {
                    IosGlyph(IosSymbol.Bell, ios.lamp, size = 18.dp)
                }
                Spacer(Modifier.width(10.dp))
                Text(
                    stringResource(R.string.notify_setup_title),
                    fontSize = 16.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    color = ios.primaryText,
                )
            }
            Text(
                stringResource(if (consented) R.string.notify_setup_body_settings else R.string.notify_setup_body),
                fontSize = 14.sp,
                lineHeight = 20.sp,
                color = ios.secondaryText,
            )
            IosMetalButton(
                title = stringResource(if (consented) R.string.setup_open_settings else R.string.notify_turn_on),
                onClick = actions::turnOnNotify,
            )
        }
    }
}

@Composable
fun AppModeScreen(ui: Ui, editing: EditingApp, actions: Actions) {
    val ios = MaterialTheme.ios
    val unlocked = ui.pro.hasPro(ui.now)
    var selectedMode by remember(editing.id) {
        mutableStateOf(
            editing.preferredMode
                ?: editing.draftMode
                ?: if (editing.isNew) AppMode.OPEN else ui.appModes[editing.id] ?: AppMode.OPEN,
        )
    }
    var draftKeywords by remember(editing.id) {
        mutableStateOf(editing.draftKeywords ?: if (editing.isNew) emptyList() else ui.keywordsByApp[editing.id].orEmpty())
    }
    var draft by remember(editing.id) { mutableStateOf(editing.draftInput) }
    LaunchedEffect(editing.preferredMode, unlocked) {
        if (unlocked && editing.preferredMode != null) {
            selectedMode = editing.preferredMode
            actions.updateEditingDraft(editing.preferredMode, draftKeywords, draft)
        }
    }
    LaunchedEffect(selectedMode, draftKeywords, draft) {
        actions.updateEditingDraft(selectedMode, draftKeywords, draft)
    }

    val finalKeywords = remember(draftKeywords, draft) {
        if (draft.isBlank()) draftKeywords else KeywordMatcher.clean(draftKeywords + draft)
    }

    IosPage(
        title = stringResource(R.string.app_mode_question),
        onBack = actions::closeAppMode,
        backCd = stringResource(R.string.cancel),
    ) {
        IosCard {
            Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                AppIcon(editing.id, editing.label, size = 44.dp)
                Spacer(Modifier.width(12.dp))
                Text(editing.label, fontSize = 17.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText, maxLines = 1)
            }
        }

        IosCard {
            ModeOptionRow(
                selected = selectedMode == AppMode.OPEN,
                title = stringResource(R.string.app_mode_open_title),
                body = stringResource(R.string.app_mode_open_body),
                locked = false,
                onClick = { selectedMode = AppMode.OPEN },
            )
            IosDivider()
            ModeOptionRow(
                selected = selectedMode == AppMode.KEYWORD,
                title = stringResource(R.string.app_mode_keyword_title),
                body = stringResource(R.string.app_mode_keyword_body),
                locked = !unlocked,
                onClick = {
                    if (unlocked) selectedMode = AppMode.KEYWORD else actions.openPaywallForMode(AppMode.KEYWORD)
                },
            )
            IosDivider()
            ModeOptionRow(
                selected = selectedMode == AppMode.AWAY,
                title = stringResource(R.string.app_mode_away_title),
                body = stringResource(R.string.app_mode_away_body),
                locked = !unlocked,
                onClick = {
                    if (unlocked) selectedMode = AppMode.AWAY else actions.openPaywallForMode(AppMode.AWAY)
                },
            )
        }

        if (selectedMode == AppMode.KEYWORD && unlocked) {
            if (!ui.notifyServiceOn || !ui.notifyConsented) {
                NotifySetupCard(ui.notifyConsented, actions)
            }

            IosCard(
                header = stringResource(R.string.keyword_list_title),
                footer = stringResource(R.string.app_mode_keyword_footer),
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .clip(RoundedCornerShape(12.dp))
                            .background(ios.secondaryFill)
                            .padding(horizontal = 14.dp, vertical = 12.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        BasicTextField(
                            value = draft,
                            onValueChange = { draft = it },
                            singleLine = true,
                            textStyle = TextStyle(fontSize = 15.5.sp, color = ios.primaryText),
                            cursorBrush = SolidColor(ios.lamp),
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                            keyboardActions = KeyboardActions(onDone = {
                                if (draft.isNotBlank() && draftKeywords.size < KeywordMatcher.MAX_KEYWORDS) {
                                    draftKeywords = KeywordMatcher.clean(draftKeywords + draft)
                                    draft = ""
                                }
                            }),
                            modifier = Modifier.fillMaxWidth(),
                            decorationBox = { inner ->
                                if (draft.isEmpty()) {
                                    Text(stringResource(R.string.keyword_input_hint), fontSize = 15.5.sp, color = ios.tertiaryText)
                                }
                                inner()
                            },
                        )
                    }
                    Spacer(Modifier.width(8.dp))
                    val canAddKw = draft.isNotBlank() && draftKeywords.size < KeywordMatcher.MAX_KEYWORDS
                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(12.dp))
                            .background(if (canAddKw) ios.lamp else ios.tertiaryFill)
                            .clickable(enabled = canAddKw) {
                                draftKeywords = KeywordMatcher.clean(draftKeywords + draft)
                                draft = ""
                            }
                            .padding(horizontal = 16.dp, vertical = 12.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            stringResource(R.string.picker_add),
                            fontSize = 14.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = if (canAddKw) (if (ios.isDark) Color.Black else Color.White) else ios.tertiaryText,
                        )
                    }
                }
                if (draftKeywords.isEmpty()) {
                    Text(
                        stringResource(R.string.keyword_empty),
                        fontSize = 14.sp,
                        color = ios.secondaryText,
                        modifier = Modifier.padding(bottom = 14.dp),
                    )
                } else {
                    draftKeywords.forEach { kw ->
                        IosDivider()
                        Row(
                            Modifier.fillMaxWidth().heightIn(min = 48.dp).padding(vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(kw, fontSize = 15.5.sp, color = ios.primaryText, modifier = Modifier.weight(1f))
                            val removeCd = stringResource(R.string.apps_remove_cd, kw)
                            Box(
                                modifier = Modifier
                                    .size(34.dp)
                                    .clip(CircleShape)
                                    .clickable {
                                        draftKeywords = draftKeywords.filterNot { it.equals(kw, ignoreCase = true) }
                                    }
                                    .semantics { contentDescription = removeCd },
                                contentAlignment = Alignment.Center,
                            ) {
                                IosGlyph(IosSymbol.CloseCircle, ios.tertiaryText, size = 20.dp)
                            }
                        }
                    }
                }
            }
        }

        if (selectedMode == AppMode.AWAY && unlocked && !ui.homeSet) {
            IosCard {
                Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(stringResource(R.string.app_mode_away_need_home), fontSize = 14.sp, lineHeight = 20.sp, color = ios.secondaryText)
                    IosMetalButton(title = stringResource(R.string.home_set), onClick = actions::setHome)
                }
            }
        }

        if (selectedMode.requiresPro && !unlocked) {
            IosCard {
                Column(Modifier.padding(vertical = 16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        stringResource(
                            if (selectedMode == AppMode.KEYWORD) R.string.app_mode_keyword_pro_note else R.string.app_mode_away_pro_note,
                        ),
                        fontSize = 14.5.sp,
                        color = ios.primaryText,
                    )
                    if (selectedMode == AppMode.KEYWORD && draftKeywords.isNotEmpty()) {
                        Text(draftKeywords.joinToString(", "), fontSize = 12.5.sp, color = ios.secondaryText)
                    }
                    IosMetalButton(title = stringResource(R.string.pro_name), onClick = { actions.openPaywallForMode(selectedMode) })
                }
            }
        }

        val canSave = selectedMode != AppMode.KEYWORD || !unlocked || finalKeywords.isNotEmpty()
        IosMetalButton(
            title = stringResource(if (editing.isNew) R.string.picker_add else R.string.app_mode_save),
            enabled = canSave,
            onClick = {
                if (selectedMode.requiresPro && !unlocked) {
                    actions.openPaywallForMode(selectedMode)
                } else {
                    actions.saveAppMode(editing.id, editing.label, selectedMode, finalKeywords, editing.isNew)
                }
            },
        )
        IosSecondaryButton(title = stringResource(R.string.cancel), onClick = actions::closeAppMode)
    }
}

@Composable
private fun ModeOptionRow(
    selected: Boolean,
    title: String,
    body: String,
    locked: Boolean,
    onClick: () -> Unit,
) {
    val ios = MaterialTheme.ios
    Row(
        Modifier
            .fillMaxWidth()
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(3.dp)) {
            Text(title, fontSize = 15.5.sp, fontWeight = FontWeight.Medium, color = ios.primaryText)
            Text(body, fontSize = 12.5.sp, lineHeight = 17.sp, color = ios.secondaryText)
        }
        Spacer(Modifier.width(12.dp))
        when {
            locked -> LockMark()
            selected -> IosGlyph(IosSymbol.Checkmark, ios.lamp, size = 18.dp)
            else -> Spacer(Modifier.size(18.dp))
        }
    }
}

@Composable
fun NotificationDisclosureScreen(actions: Actions) {
    val ios = MaterialTheme.ios
    IosPage(
        title = stringResource(R.string.notify_disclosure_title),
        onBack = actions::declineNotify,
        backCd = stringResource(R.string.disclosure_decline),
    ) {
        Text(
            stringResource(R.string.notify_disclosure_intro),
            fontSize = 15.5.sp,
            lineHeight = 22.sp,
            color = ios.primaryText,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        IosCard {
            listOf(
                R.string.notify_disclosure_what_title to R.string.notify_disclosure_what,
                R.string.notify_disclosure_why_title to R.string.notify_disclosure_why,
                R.string.notify_disclosure_data_title to R.string.notify_disclosure_data,
            ).forEachIndexed { i, (title, body) ->
                if (i > 0) IosDivider()
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(title), fontSize = 15.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
                    Text(stringResource(body), fontSize = 14.sp, lineHeight = 20.sp, color = ios.secondaryText)
                }
            }
        }
        Text(
            stringResource(R.string.notify_disclosure_later),
            fontSize = 12.5.sp,
            lineHeight = 17.sp,
            color = ios.secondaryText,
            modifier = Modifier.padding(horizontal = 4.dp),
        )
        IosMetalButton(title = stringResource(R.string.disclosure_agree), onClick = actions::agreeNotify)
        IosSecondaryButton(title = stringResource(R.string.disclosure_decline), onClick = actions::declineNotify)
    }
}
