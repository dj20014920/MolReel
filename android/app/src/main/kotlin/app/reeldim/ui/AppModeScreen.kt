package app.reeldim.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.Button
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.RadioButton
import androidx.compose.material3.Surface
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.unit.dp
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
    Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.primaryContainer, modifier = Modifier.fillMaxWidth()) {
        Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
            Text(stringResource(R.string.notify_setup_title), style = MaterialTheme.typography.titleMedium)
            Text(
                stringResource(if (consented) R.string.notify_setup_body_settings else R.string.notify_setup_body),
                style = MaterialTheme.typography.bodyMedium,
            )
            Button(onClick = actions::turnOnNotify, modifier = Modifier.fillMaxWidth()) {
                Text(stringResource(if (consented) R.string.setup_open_settings else R.string.notify_turn_on))
            }
        }
    }
}

@Composable
fun AppModeScreen(ui: Ui, editing: EditingApp, actions: Actions) {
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

    Page(stringResource(R.string.app_mode_question)) {
        Group {
            Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                AppIcon(editing.id, editing.label)
                Spacer(Modifier.width(12.dp))
                Text(editing.label, style = MaterialTheme.typography.titleMedium, fontWeight = FontWeight.SemiBold, maxLines = 1)
            }
        }

        Group {
            ModeOptionRow(
                selected = selectedMode == AppMode.OPEN,
                title = stringResource(R.string.app_mode_open_title),
                body = stringResource(R.string.app_mode_open_body),
                locked = false,
                onClick = { selectedMode = AppMode.OPEN },
            )
            Divider()
            ModeOptionRow(
                selected = selectedMode == AppMode.KEYWORD,
                title = stringResource(R.string.app_mode_keyword_title),
                body = stringResource(R.string.app_mode_keyword_body),
                locked = !unlocked,
                onClick = {
                    if (unlocked) selectedMode = AppMode.KEYWORD else actions.openPaywallForMode(AppMode.KEYWORD)
                },
            )
            Divider()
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

            Group(footer = stringResource(R.string.app_mode_keyword_footer)) {
                Text(
                    stringResource(R.string.keyword_list_title),
                    style = MaterialTheme.typography.titleMedium,
                    modifier = Modifier.padding(top = 14.dp, bottom = 8.dp),
                )
                Row(Modifier.fillMaxWidth().padding(bottom = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                    OutlinedTextField(
                        value = draft,
                        onValueChange = { draft = it },
                        singleLine = true,
                        label = { Text(stringResource(R.string.keyword_input_hint)) },
                        keyboardOptions = KeyboardOptions(imeAction = ImeAction.Done),
                        keyboardActions = KeyboardActions(onDone = {
                            if (draft.isNotBlank() && draftKeywords.size < KeywordMatcher.MAX_KEYWORDS) {
                                draftKeywords = KeywordMatcher.clean(draftKeywords + draft)
                                draft = ""
                            }
                        }),
                        modifier = Modifier.weight(1f),
                    )
                    Spacer(Modifier.width(8.dp))
                    Button(
                        onClick = {
                            draftKeywords = KeywordMatcher.clean(draftKeywords + draft)
                            draft = ""
                        },
                        enabled = draft.isNotBlank() && draftKeywords.size < KeywordMatcher.MAX_KEYWORDS,
                    ) {
                        Text(stringResource(R.string.picker_add))
                    }
                }
                if (draftKeywords.isEmpty()) {
                    Text(
                        stringResource(R.string.keyword_empty),
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.padding(bottom = 14.dp),
                    )
                } else {
                    draftKeywords.forEachIndexed { index, kw ->
                        if (index > 0) Divider()
                        Row(Modifier.fillMaxWidth().padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text(kw, style = MaterialTheme.typography.bodyLarge, modifier = Modifier.weight(1f))
                            val removeCd = stringResource(R.string.apps_remove_cd, kw)
                            TextButton(
                                onClick = { draftKeywords = draftKeywords.filterNot { it.equals(kw, ignoreCase = true) } },
                                modifier = Modifier.semantics { contentDescription = removeCd },
                            ) {
                                Text(stringResource(R.string.apps_remove))
                            }
                        }
                    }
                }
            }
        }

        if (selectedMode == AppMode.AWAY && unlocked && !ui.homeSet) {
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.secondaryContainer, modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(stringResource(R.string.app_mode_away_need_home), style = MaterialTheme.typography.bodyMedium)
                    Button(onClick = actions::setHome, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.home_set))
                    }
                }
            }
        }

        if (selectedMode.requiresPro && !unlocked) {
            Surface(shape = RoundedCornerShape(16.dp), color = MaterialTheme.colorScheme.secondaryContainer, modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.padding(16.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    Text(
                        stringResource(
                            if (selectedMode == AppMode.KEYWORD) R.string.app_mode_keyword_pro_note else R.string.app_mode_away_pro_note,
                        ),
                        style = MaterialTheme.typography.bodyMedium,
                    )
                    if (selectedMode == AppMode.KEYWORD && draftKeywords.isNotEmpty()) {
                        Text(
                            draftKeywords.joinToString(", "),
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                    Button(onClick = { actions.openPaywallForMode(selectedMode) }, modifier = Modifier.fillMaxWidth()) {
                        Text(stringResource(R.string.pro_name))
                    }
                }
            }
        }

        val canSave = selectedMode != AppMode.KEYWORD || !unlocked || finalKeywords.isNotEmpty()
        Button(
            onClick = {
                if (selectedMode.requiresPro && !unlocked) {
                    actions.openPaywallForMode(selectedMode)
                } else {
                    actions.saveAppMode(editing.id, editing.label, selectedMode, finalKeywords, editing.isNew)
                }
            },
            enabled = canSave,
            modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp),
        ) {
            Text(stringResource(if (editing.isNew) R.string.picker_add else R.string.app_mode_save))
        }
        OutlinedButton(onClick = actions::closeAppMode, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.cancel))
        }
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
    Row(
        Modifier.fillMaxWidth()
            .selectable(selected = selected, role = Role.RadioButton, onClick = onClick)
            .padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        RadioButton(selected = selected, onClick = null)
        Column(Modifier.weight(1f).padding(start = 12.dp)) {
            Text(title, style = MaterialTheme.typography.bodyLarge, fontWeight = FontWeight.Medium)
            Text(body, style = MaterialTheme.typography.bodySmall, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        if (locked) LockMark()
    }
}

@Composable
fun NotificationDisclosureScreen(actions: Actions) {
    Page(stringResource(R.string.notify_disclosure_title)) {
        Text(stringResource(R.string.notify_disclosure_intro), style = MaterialTheme.typography.bodyLarge)
        Group {
            listOf(
                R.string.notify_disclosure_what_title to R.string.notify_disclosure_what,
                R.string.notify_disclosure_why_title to R.string.notify_disclosure_why,
                R.string.notify_disclosure_data_title to R.string.notify_disclosure_data,
            ).forEachIndexed { i, (title, body) ->
                if (i > 0) Divider()
                Column(Modifier.padding(vertical = 14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
                    Text(stringResource(title), style = MaterialTheme.typography.titleSmall)
                    Text(stringResource(body), style = MaterialTheme.typography.bodyMedium)
                }
            }
        }
        Text(
            stringResource(R.string.notify_disclosure_later),
            style = MaterialTheme.typography.bodySmall,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
        )
        Button(onClick = actions::agreeNotify, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.disclosure_agree))
        }
        OutlinedButton(onClick = actions::declineNotify, modifier = Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
            Text(stringResource(R.string.disclosure_decline))
        }
    }
}
