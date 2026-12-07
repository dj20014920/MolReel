package app.reeldim.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.reeldim.DimWidget
import app.reeldim.Prefs
import app.reeldim.R
import app.reeldim.WidgetLayout

/**
 * Chooses what each widget tile shows. [widgetId] null edits the layout every widget follows; otherwise that one widget's
 * own tiles, where "same as in the app" is one more choice. [columns] = 2 (small widget, 4 tiles) or 4 (medium, 8 tiles).
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WidgetLayoutScreen(widgetId: Int?, columns: Int, onDone: () -> Unit) {
    val ios = MaterialTheme.ios
    val context = LocalContext.current
    val prefs = remember { Prefs(context) }
    val apps = remember { prefs.apps }
    val pro = remember { prefs.pro.hasPro(System.currentTimeMillis()) }
    var base by remember { mutableStateOf(prefs.widgetLayout) }
    var own by remember { mutableStateOf(widgetId?.let { prefs.widgetOverride(it) } ?: List(WidgetLayout.COUNT) { "follow" }) }
    var picking by rememberSaveable { mutableStateOf<Int?>(null) }

    val tiles = if (widgetId == null) WidgetLayout.COUNT else columns * 2
    val raw = if (widgetId == null) base else own
    val resolved = if (widgetId == null) base else WidgetLayout.overlaid(base, own)
    val isReset = if (widgetId == null) WidgetLayout.isDefault(base) else own.all { it == "follow" }

    fun labelOf(id: String) = apps.firstOrNull { it.id == id }?.label ?: id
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

    fun save(next: List<String>) {
        if (widgetId == null) {
            base = next
            prefs.widgetLayout = next
        } else {
            own = next
            prefs.setWidgetOverride(widgetId, next.takeIf { l -> l.any { it != "follow" } })
        }
    }

    val finishAction = {
        DimWidget.refresh(context)
        onDone()
    }

    IosPage(
        title = stringResource(R.string.widget_layout_title),
        onBack = finishAction,
        backCd = stringResource(R.string.left_dim_done),
    ) {
        if (widgetId == null) {
            val smallItems = WidgetLayout.items(resolved, 4, apps.map { it.id }, pro)
            IosCard(
                header = stringResource(R.string.widget_small_title),
                footer = stringResource(R.string.widget_layout_small),
            ) {
                Box(Modifier.fillMaxWidth().padding(vertical = 12.dp), contentAlignment = Alignment.Center) {
                    Box(Modifier.width(188.dp)) {
                        WidgetPreviewGrid(
                            items = smallItems,
                            columns = 2,
                            pro = pro,
                            labelOf = ::labelOf,
                            onSlotClick = { picking = it },
                        )
                    }
                }
            }

            val mediumItems = WidgetLayout.items(resolved, 8, apps.map { it.id }, pro)
            IosCard(
                header = stringResource(R.string.widget_medium_title),
                footer = stringResource(R.string.widget_layout_hint),
            ) {
                Box(Modifier.fillMaxWidth().padding(vertical = 12.dp)) {
                    WidgetPreviewGrid(
                        items = mediumItems,
                        columns = 4,
                        pro = pro,
                        labelOf = ::labelOf,
                        onSlotClick = { picking = it },
                    )
                }
            }
        } else {
            val items = WidgetLayout.items(resolved, tiles, apps.map { it.id }, pro)
            IosCard(
                header = stringResource(if (columns == 2) R.string.widget_small_title else R.string.widget_medium_title),
                footer = stringResource(R.string.widget_layout_hint),
            ) {
                Box(Modifier.fillMaxWidth().padding(vertical = 12.dp), contentAlignment = Alignment.Center) {
                    Box(if (columns == 2) Modifier.width(188.dp) else Modifier.fillMaxWidth()) {
                        WidgetPreviewGrid(
                            items = items,
                            columns = columns,
                            pro = pro,
                            labelOf = ::labelOf,
                            onSlotClick = { picking = it },
                        )
                    }
                }
            }
        }

        IosCard(footer = stringResource(R.string.widget_layout_hold)) {
            IosLine(
                label = stringResource(R.string.widget_layout_reset),
                labelColor = if (isReset) ios.tertiaryText else ios.lamp,
                onClick = if (isReset) null else {
                    { save(if (widgetId == null) WidgetLayout.DEFAULT else List(WidgetLayout.COUNT) { "follow" }) }
                },
            )
        }

        IosMetalButton(title = stringResource(R.string.left_dim_done), onClick = finishAction)
    }

    picking?.let { index ->
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        val systemChoices = (if (widgetId == null) emptyList() else listOf("follow")) + listOf("auto", "all", "quiet", "add", "empty")
        ModalBottomSheet(
            onDismissRequest = { picking = null },
            sheetState = sheetState,
            containerColor = ios.groupedBg,
            shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        ) {
            Column(Modifier.fillMaxWidth().navigationBarsPadding().padding(horizontal = 16.dp)) {
                Row(
                    modifier = Modifier.fillMaxWidth().padding(bottom = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        stringResource(R.string.widget_slot_n, index + 1),
                        fontSize = 18.sp,
                        fontWeight = FontWeight.Bold,
                        color = ios.primaryText,
                        modifier = Modifier.weight(1f).padding(start = 4.dp),
                    )
                    TextButton(onClick = { picking = null }) {
                        Text(stringResource(R.string.cancel), fontSize = 15.5.sp, color = ios.lamp)
                    }
                }
                LazyColumn(
                    verticalArrangement = Arrangement.spacedBy(16.dp),
                    contentPadding = PaddingValues(bottom = 24.dp),
                    modifier = Modifier.heightIn(max = 460.dp),
                ) {
                    item {
                        IosCard {
                            systemChoices.forEachIndexed { idx, code ->
                                if (idx > 0) IosDivider()
                                SlotChoiceRow(
                                    name = nameOf(code),
                                    selected = raw[index] == code,
                                    onClick = {
                                        save(raw.toMutableList().also { it[index] = code })
                                        picking = null
                                    },
                                )
                            }
                        }
                    }
                    if (apps.isNotEmpty()) {
                        item {
                            IosCard(header = stringResource(R.string.slot_apps)) {
                                apps.forEachIndexed { idx, app ->
                                    if (idx > 0) IosDivider()
                                    val code = "app:${app.id}"
                                    SlotChoiceRow(
                                        name = labelOf(app.id),
                                        selected = raw[index] == code,
                                        onClick = {
                                            save(raw.toMutableList().also { it[index] = code })
                                            picking = null
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun WidgetPreviewGrid(
    items: List<String>,
    columns: Int,
    pro: Boolean,
    labelOf: (String) -> String,
    onSlotClick: (Int) -> Unit,
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        items.chunked(columns).forEachIndexed { row, rowItems ->
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                rowItems.forEachIndexed { col, code ->
                    val index = row * columns + col
                    WidgetTileCell(
                        code = code,
                        number = index + 1,
                        pro = pro,
                        labelOf = labelOf,
                        modifier = Modifier.weight(1f),
                        onClick = { onSlotClick(index) },
                    )
                }
            }
        }
    }
}

@Composable
private fun WidgetTileCell(
    code: String,
    number: Int,
    pro: Boolean,
    labelOf: (String) -> String,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    val ios = MaterialTheme.ios
    val shape = RoundedCornerShape(14.dp)
    val outlined = code == "empty" || code == "add"
    val slotCd = stringResource(R.string.widget_slot_n, number)

    Box(
        modifier = modifier
            .aspectRatio(1f)
            .clip(shape)
            .background(if (outlined) Color.Transparent else ios.secondaryFill)
            .clickable(onClick = onClick)
            .semantics { contentDescription = slotCd },
    ) {
        if (outlined) {
            val strokeColor = ios.tertiaryText.copy(alpha = 0.35f)
            Canvas(Modifier.fillMaxSize()) {
                val strokeWidth = 1.dp.toPx()
                drawRoundRect(
                    color = strokeColor,
                    cornerRadius = CornerRadius(14.dp.toPx(), 14.dp.toPx()),
                    style = Stroke(
                        width = strokeWidth,
                        pathEffect = PathEffect.dashPathEffect(floatArrayOf(8f, 8f), 0f),
                    ),
                )
            }
        }
        Text(
            "$number",
            fontSize = 9.sp,
            fontWeight = FontWeight.SemiBold,
            color = ios.tertiaryText,
            modifier = Modifier.align(Alignment.TopStart).padding(6.dp),
        )
        Box(Modifier.fillMaxSize().padding(5.dp), contentAlignment = Alignment.Center) {
            when (code) {
                "all" -> Text(
                    "ALL",
                    fontSize = 15.sp,
                    fontWeight = FontWeight.ExtraBold,
                    color = ios.primaryText,
                    maxLines = 1,
                )
                "quiet" -> IosGlyph(
                    if (pro) IosSymbol.BellSlash else IosSymbol.Lock,
                    if (pro) ios.primaryText else ios.secondaryText,
                    size = 18.dp,
                )
                "add" -> IosGlyph(IosSymbol.Plus, ios.tertiaryText, size = 18.dp)
                "empty" -> Unit
                else -> {
                    val pkg = code.removePrefix("app:")
                    val name = labelOf(pkg)
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        AppIcon(pkg, name, size = 26.dp)
                        Text(
                            name,
                            fontSize = 9.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = ios.primaryText,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun SlotChoiceRow(name: String, selected: Boolean, onClick: () -> Unit) {
    val ios = MaterialTheme.ios
    Row(
        Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(onClick = onClick).padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Text(name, fontSize = 15.5.sp, color = ios.primaryText, modifier = Modifier.weight(1f))
        if (selected) IosGlyph(IosSymbol.Checkmark, ios.lamp, size = 18.dp)
    }
}
