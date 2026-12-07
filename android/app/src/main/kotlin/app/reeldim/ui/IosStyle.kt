package app.reeldim.ui

import androidx.compose.animation.animateColorAsState
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateDpAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBarDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.graphics.vector.PathParser
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlin.math.roundToInt

internal enum class IosSymbol {
    ChevronRight,
    BackChevron,
    Gear,
    Plus,
    Sparkles,
    Lock,
    Walk,
    Checkmark,
    CloseCircle,
    MoreDots,
    Grid,
    Bell,
    Home,
    BellSlash,
    Shield,
    Info,
    Warning,
}

// Balanced 24x24 SF-Symbols-proportioned vector path strings.
private const val PATH_GEAR =
    "M19.43,12.98c0.04,-0.32 0.07,-0.64 0.07,-0.98s-0.03,-0.66 -0.07,-0.98l2.11,-1.65" +
        "c0.19,-0.15 0.24,-0.42 0.12,-0.64l-2,-3.46c-0.12,-0.22 -0.39,-0.3 -0.61,-0.22l-2.49,1" +
        "c-0.52,-0.4 -1.08,-0.73 -1.69,-0.98l-0.38,-2.65C14.46,2.18 14.25,2 14,2h-4" +
        "c-0.25,0 -0.46,0.18 -0.49,0.42l-0.38,2.65c-0.61,0.25 -1.17,0.59 -1.69,0.98l-2.49,-1" +
        "c-0.23,-0.09 -0.49,0 -0.61,0.22l-2,3.46c-0.13,0.22 -0.07,0.49 0.12,0.64l2.11,1.65" +
        "c-0.04,0.32 -0.07,0.65 -0.07,0.98s0.03,0.66 0.07,0.98l-2.11,1.65" +
        "c-0.19,0.15 -0.24,0.42 -0.12,0.64l2,3.46c0.12,0.22 0.39,0.3 0.61,0.22l2.49,-1" +
        "c0.52,0.4 1.08,0.73 1.69,0.98l0.38,2.65c0.03,0.24 0.24,0.42 0.49,0.42h4" +
        "c0.25,0 0.46,-0.18 0.49,-0.42l0.38,-2.65c0.61,-0.25 1.17,-0.59 1.69,-0.98l2.49,1" +
        "c0.23,0.09 0.49,0 0.61,-0.22l2,-3.46c0.12,-0.22 0.07,-0.49 -0.12,-0.64l-2.11,-1.65z" +
        "M12,15.5c-1.93,0 -3.5,-1.57 -3.5,-3.5s1.57,-3.5 3.5,-3.5s3.5,1.57 3.5,3.5s-1.57,3.5 -3.5,3.5z"

private const val PATH_WALK =
    "M13.5,5.5c1.1,0 2,-0.9 2,-2s-0.9,-2 -2,-2s-2,0.9 -2,2s0.9,2 2,2z" +
        "M9.8,8.9L7,23h2.1l1.8,-8l2.1,2v6h2v-7.5l-2.1,-2l0.6,-3C14.8,12 16.8,13 19,13v-2" +
        "c-1.9,0 -3.5,-1 -4.3,-2.4l-1,-1.6c-0.4,-0.6 -1,-1 -1.7,-1c-0.3,0 -0.5,0.1 -0.8,0.1L6,8.3V13h2V9.6l1.8,-0.7z"

private const val PATH_BELL =
    "M12,22c1.1,0 2,-0.9 2,-2h-4c0,1.1 0.9,2 2,2z" +
        "M18,16v-5c0,-3.07 -1.63,-5.64 -4.5,-6.32V4c0,-0.83 -0.67,-1.5 -1.5,-1.5S10.5,3.17 10.5,4v0.68" +
        "C7.64,5.36 6,7.92 6,11v5l-2,2v1h16v-1l-2,-2z"

private const val PATH_BELL_SLASH =
    "M20,18.69L7.84,6.14L5.27,3.49L4,4.76l2.8,2.8v0.01C6.29,8.65 6,9.83 6,11v5l-2,2v1h14.73l2,2L22,19.72l-2,-1.03z" +
        "M12,22c1.11,0 2,-0.89 2,-2h-4c0,1.11 0.89,2 2,2z" +
        "M18,14.68V11c0,-3.08 -1.64,-5.64 -4.5,-6.32V4c0,-0.83 -0.67,-1.5 -1.5,-1.5S10.5,3.17 10.5,4v0.68" +
        "c-0.48,0.11 -0.94,0.28 -1.36,0.48L18,14.68z"

private const val PATH_LOCK =
    "M18,8h-1V6c0,-2.76 -2.24,-5 -5,-5S7,3.24 7,6v2H6c-1.1,0 -2,0.9 -2,2v10c0,1.1 0.9,2 2,2h12c1.1,0 2,-0.9 2,-2V10" +
        "c0,-1.1 -0.9,-2 -2,-2zM9,6c0,-1.66 1.34,-3 3,-3s3,1.34 3,3v2H9V6z"

private const val PATH_SHIELD =
    "M12,2L4,5.2v5.9c0,5.25 3.4,10.16 8,11.4c4.6,-1.24 8,-6.15 8,-11.4V5.2L12,2z" +
        "M10.75,15.2l-3.35,-3.35l1.3,-1.3l2.05,2.05l4.75,-4.75l1.3,1.3l-6.05,6.05z"

private const val PATH_HOME =
    "M12,3.1L3.5,10.3c-0.3,0.25 -0.5,0.65 -0.5,1.05V20c0,0.83 0.67,1.5 1.5,1.5h4.5v-6h6v6h4.5c0.83,0 1.5,-0.67 1.5,-1.5v-8.65" +
        "c0,-0.4 -0.2,-0.8 -0.5,-1.05L12,3.1z"

private const val PATH_GRID =
    "M4,4h6.5v6.5H4V4zM13.5,4H20v6.5h-6.5V4zM4,13.5h6.5V20H4V13.5zM13.5,13.5H20V20h-6.5V13.5z"

private const val PATH_SPARKLES =
    "M10.5,2.5L12.15,7.85L17.5,9.5L12.15,11.15L10.5,16.5L8.85,11.15L3.5,9.5L8.85,7.85L10.5,2.5z" +
        "M18.5,14L19.4,16.6L22,17.5L19.4,18.4L18.5,21L17.6,18.4L15,17.5L17.6,16.6L18.5,14z"

private val parsedPaths: Map<String, Path> by lazy {
    listOf(
        PATH_GEAR,
        PATH_WALK,
        PATH_BELL,
        PATH_BELL_SLASH,
        PATH_LOCK,
        PATH_SHIELD,
        PATH_HOME,
        PATH_GRID,
        PATH_SPARKLES,
    ).associateWith { PathParser().parsePathString(it).toPath() }
}

@Composable
internal fun IosGlyph(
    symbol: IosSymbol,
    tint: Color,
    size: Dp = 20.dp,
    modifier: Modifier = Modifier,
) {
    Canvas(modifier.size(size)) {
        val w = this.size.width
        val h = this.size.height
        val pathString = when (symbol) {
            IosSymbol.Gear -> PATH_GEAR
            IosSymbol.Walk -> PATH_WALK
            IosSymbol.Bell -> PATH_BELL
            IosSymbol.BellSlash -> PATH_BELL_SLASH
            IosSymbol.Lock -> PATH_LOCK
            IosSymbol.Shield -> PATH_SHIELD
            IosSymbol.Home -> PATH_HOME
            IosSymbol.Grid -> PATH_GRID
            IosSymbol.Sparkles -> PATH_SPARKLES
            else -> null
        }
        if (pathString != null) {
            scale(scaleX = w / 24f, scaleY = h / 24f, pivot = Offset.Zero) {
                drawPath(parsedPaths.getValue(pathString), color = tint)
            }
            return@Canvas
        }

        val stroke = Stroke(width = w * 0.095f, cap = StrokeCap.Round, join = StrokeJoin.Round)
        when (symbol) {
            IosSymbol.ChevronRight -> {
                val p = Path().apply {
                    moveTo(w * 0.36f, h * 0.24f)
                    lineTo(w * 0.64f, h * 0.50f)
                    lineTo(w * 0.36f, h * 0.76f)
                }
                drawPath(p, tint, style = Stroke(width = w * 0.115f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            IosSymbol.BackChevron -> {
                val p = Path().apply {
                    moveTo(w * 0.62f, h * 0.22f)
                    lineTo(w * 0.34f, h * 0.50f)
                    lineTo(w * 0.62f, h * 0.78f)
                }
                drawPath(p, tint, style = Stroke(width = w * 0.115f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            IosSymbol.Plus -> {
                val sw = w * 0.115f
                drawLine(tint, Offset(w * 0.23f, h * 0.5f), Offset(w * 0.77f, h * 0.5f), sw, StrokeCap.Round)
                drawLine(tint, Offset(w * 0.5f, h * 0.23f), Offset(w * 0.5f, h * 0.77f), sw, StrokeCap.Round)
            }
            IosSymbol.Checkmark -> {
                val p = Path().apply {
                    moveTo(w * 0.20f, h * 0.53f)
                    lineTo(w * 0.42f, h * 0.75f)
                    lineTo(w * 0.80f, h * 0.28f)
                }
                drawPath(p, tint, style = Stroke(width = w * 0.115f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            IosSymbol.CloseCircle -> {
                drawCircle(tint.copy(alpha = 0.22f), radius = w * 0.41f, center = Offset(w * 0.5f, h * 0.5f))
                val sw = w * 0.095f
                drawLine(tint, Offset(w * 0.36f, h * 0.36f), Offset(w * 0.64f, h * 0.64f), sw, StrokeCap.Round)
                drawLine(tint, Offset(w * 0.64f, h * 0.36f), Offset(w * 0.36f, h * 0.64f), sw, StrokeCap.Round)
            }
            IosSymbol.MoreDots -> {
                val r = w * 0.075f
                val cy = h * 0.5f
                drawCircle(tint, r, Offset(w * 0.24f, cy))
                drawCircle(tint, r, Offset(w * 0.50f, cy))
                drawCircle(tint, r, Offset(w * 0.76f, cy))
            }
            IosSymbol.Info -> {
                drawCircle(tint, radius = w * 0.37f, center = Offset(w * 0.5f, h * 0.5f), style = stroke)
                drawCircle(tint, radius = w * 0.055f, center = Offset(w * 0.5f, h * 0.34f))
                drawLine(tint, Offset(w * 0.5f, h * 0.46f), Offset(w * 0.5f, h * 0.68f), stroke.width, StrokeCap.Round)
            }
            IosSymbol.Warning -> {
                val p = Path().apply {
                    moveTo(w * 0.50f, h * 0.18f)
                    lineTo(w * 0.84f, h * 0.79f)
                    lineTo(w * 0.16f, h * 0.79f)
                    close()
                }
                drawPath(p, tint, style = stroke)
                drawLine(tint, Offset(w * 0.5f, h * 0.41f), Offset(w * 0.5f, h * 0.58f), stroke.width, StrokeCap.Round)
                drawCircle(tint, radius = w * 0.05f, center = Offset(w * 0.5f, h * 0.68f))
            }
            else -> Unit
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun IosPage(
    title: String,
    onBack: (() -> Unit)? = null,
    leadingText: String? = null,
    backCd: String = "",
    trailingAction: @Composable (() -> Unit)? = null,
    content: @Composable () -> Unit,
) {
    val ios = MaterialTheme.ios
    Scaffold(
        containerColor = ios.groupedBg,
        topBar = {
            CenterAlignedTopAppBar(
                colors = TopAppBarDefaults.topAppBarColors(
                    containerColor = ios.groupedBg,
                    scrolledContainerColor = ios.groupedBg,
                    titleContentColor = ios.primaryText,
                ),
                title = {
                    if (title.isNotEmpty()) {
                        Text(
                            title,
                            fontSize = 17.sp,
                            fontWeight = FontWeight.SemiBold,
                            color = ios.primaryText,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                },
                navigationIcon = {
                    if (onBack != null && leadingText != null) {
                        TextButton(onClick = onBack, modifier = Modifier.padding(start = 4.dp)) {
                            Text(leadingText, fontSize = 16.sp, fontWeight = FontWeight.Medium, color = ios.lamp)
                        }
                    } else if (onBack != null) {
                        IosCircleButton(onClick = onBack, contentDesc = backCd, modifier = Modifier.padding(start = 8.dp)) {
                            IosGlyph(IosSymbol.BackChevron, ios.primaryText, size = 19.dp)
                        }
                    }
                },
                actions = {
                    if (trailingAction != null) {
                        Box(Modifier.padding(end = 8.dp)) { trailingAction() }
                    }
                },
            )
        },
    ) { padding ->
        LazyColumn(
            modifier = Modifier.fillMaxSize(),
            contentPadding = PaddingValues(
                start = 16.dp,
                end = 16.dp,
                top = padding.calculateTopPadding() + 6.dp,
                bottom = padding.calculateBottomPadding() + 32.dp,
            ),
        ) {
            item {
                Column(verticalArrangement = Arrangement.spacedBy(16.dp)) {
                    content()
                }
            }
        }
    }
}

@Composable
internal fun IosCircleButton(
    onClick: () -> Unit,
    contentDesc: String = "",
    modifier: Modifier = Modifier,
    icon: @Composable () -> Unit,
) {
    val ios = MaterialTheme.ios
    Surface(
        onClick = onClick,
        shape = CircleShape,
        color = ios.cardBg,
        border = if (ios.isDark) BorderStroke(0.5.dp, ios.cardBorder) else null,
        shadowElevation = if (ios.isDark) 0.dp else 2.dp,
        modifier = modifier
            .size(38.dp)
            .then(if (contentDesc.isNotEmpty()) Modifier.semantics { contentDescription = contentDesc } else Modifier),
    ) {
        Box(contentAlignment = Alignment.Center) { icon() }
    }
}

@Composable
internal fun IosCard(
    header: String? = null,
    footer: String? = null,
    rows: @Composable () -> Unit,
) {
    val ios = MaterialTheme.ios
    Column {
        header?.let {
            Text(
                it,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium,
                color = ios.secondaryText,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, bottom = 6.dp),
            )
        }
        Surface(
            shape = RoundedCornerShape(24.dp),
            color = ios.cardBg,
            border = if (ios.isDark) BorderStroke(0.5.dp, ios.cardBorder) else null,
            modifier = Modifier.fillMaxWidth(),
        ) {
            Column(Modifier.padding(horizontal = 16.dp)) { rows() }
        }
        footer?.let {
            Text(
                it,
                fontSize = 12.5.sp,
                lineHeight = 17.sp,
                color = ios.secondaryText,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 7.dp),
            )
        }
    }
}

@Composable
internal fun Group(header: String? = null, footer: String? = null, rows: @Composable () -> Unit) =
    IosCard(header = header, footer = footer, rows = rows)

@Composable
internal fun IosDivider(startIndent: Dp = 0.dp) =
    HorizontalDivider(
        modifier = Modifier.padding(start = startIndent),
        thickness = 0.5.dp,
        color = MaterialTheme.ios.separator,
    )

@Composable
internal fun Divider() = IosDivider()

@Composable
internal fun IosLine(
    label: String,
    value: String? = null,
    labelColor: Color = Color.Unspecified,
    leading: (@Composable () -> Unit)? = null,
    trailing: (@Composable () -> Unit)? = null,
    showChevron: Boolean = false,
    onClick: (() -> Unit)? = null,
) {
    val ios = MaterialTheme.ios
    Row(
        Modifier
            .fillMaxWidth()
            .heightIn(min = 50.dp)
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (leading != null) {
            leading()
            Spacer(Modifier.width(12.dp))
        }
        Text(
            label,
            fontSize = 16.sp,
            color = if (labelColor == Color.Unspecified) ios.primaryText else labelColor,
            modifier = Modifier.weight(1f),
        )
        value?.let {
            Spacer(Modifier.width(10.dp))
            Text(
                it,
                fontSize = 15.sp,
                color = ios.secondaryText,
                textAlign = TextAlign.End,
                modifier = Modifier.widthIn(max = 170.dp),
            )
        }
        if (trailing != null) {
            Spacer(Modifier.width(8.dp))
            trailing()
        }
        if (showChevron) {
            Spacer(Modifier.width(6.dp))
            IosGlyph(IosSymbol.ChevronRight, ios.tertiaryText, size = 16.dp)
        }
    }
}

@Composable
internal fun Line(
    label: String,
    value: String? = null,
    onClick: (() -> Unit)? = null,
    trailing: @Composable (() -> Unit)? = null,
) = IosLine(
    label = label,
    value = value,
    trailing = trailing,
    showChevron = onClick != null && trailing == null,
    onClick = onClick,
)

/** iOS 26/27 style pill toggle switch with a wider horizontal capsule thumb. */
@Composable
internal fun IosSwitch(
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit,
    modifier: Modifier = Modifier,
    enabled: Boolean = true,
) {
    val ios = MaterialTheme.ios
    val trackColor by animateColorAsState(
        targetValue = if (checked) ios.lamp else ios.tertiaryFill,
        animationSpec = spring(stiffness = Spring.StiffnessMediumLow),
        label = "switchTrack",
    )
    val thumbOffset by animateDpAsState(
        targetValue = if (checked) 21.dp else 3.dp,
        animationSpec = spring(stiffness = Spring.StiffnessMedium, dampingRatio = 0.8f),
        label = "switchThumb",
    )
    val thumbShape = RoundedCornerShape(12.dp)
    Box(
        modifier = modifier
            .size(width = 58.dp, height = 30.dp)
            .clip(RoundedCornerShape(15.dp))
            .background(trackColor)
            .toggleable(
                value = checked,
                enabled = enabled,
                role = Role.Switch,
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onValueChange = onCheckedChange,
            ),
        contentAlignment = Alignment.CenterStart,
    ) {
        Box(
            Modifier
                .offset(x = thumbOffset)
                .size(width = 34.dp, height = 24.dp)
                .shadow(2.dp, thumbShape)
                .clip(thumbShape)
                .background(Color.White),
        )
    }
}

/** Balanced frosted-amber glass primary CTA matching iOS MetalActionButton without blotchy diagonal banding. */
@Composable
internal fun IosMetalButton(
    title: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    modifier: Modifier = Modifier,
) {
    val ios = MaterialTheme.ios
    val shape = RoundedCornerShape(16.dp)
    val fillBrush = if (ios.isDark) {
        Brush.verticalGradient(listOf(Color(0xFF3A342C), Color(0xFF2D2821), Color(0xFF24201A)))
    } else {
        Brush.verticalGradient(listOf(Color(0xFFFFFEFC), Color(0xFFFBF6EE), Color(0xFFF3E8D8)))
    }
    val rimBrush = if (ios.isDark) {
        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.24f), Color.White.copy(alpha = 0.06f)))
    } else {
        Brush.verticalGradient(listOf(Color.White, Color(0x2E9A5B0B)))
    }
    Surface(
        shape = shape,
        color = ios.cardBg,
        shadowElevation = if (enabled && !ios.isDark) 3.dp else 0.dp,
        modifier = modifier
            .fillMaxWidth()
            .heightIn(min = 52.dp)
            .alpha(if (enabled) 1f else 0.45f),
    ) {
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 52.dp)
                .background(fillBrush)
                .border(1.dp, rimBrush, shape)
                .clickable(enabled = enabled, onClick = onClick)
                .padding(horizontal = 18.dp, vertical = 14.dp),
            contentAlignment = Alignment.Center,
        ) {
            Text(title, fontSize = 16.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
        }
    }
}

@Composable
internal fun IosSecondaryButton(
    title: String,
    onClick: () -> Unit,
    enabled: Boolean = true,
    destructive: Boolean = false,
    modifier: Modifier = Modifier,
) {
    val ios = MaterialTheme.ios
    val shape = RoundedCornerShape(16.dp)
    Surface(
        onClick = onClick,
        enabled = enabled,
        shape = shape,
        color = ios.cardBg,
        border = BorderStroke(0.8.dp, ios.separator),
        modifier = modifier.fillMaxWidth().heightIn(min = 50.dp).alpha(if (enabled) 1f else 0.45f),
    ) {
        Box(contentAlignment = Alignment.Center, modifier = Modifier.padding(horizontal = 18.dp, vertical = 14.dp)) {
            Text(
                title,
                fontSize = 15.5.sp,
                fontWeight = FontWeight.Medium,
                color = if (destructive) ios.destructive else ios.primaryText,
            )
        }
    }
}

/** Frosted empty-state app picker card matching iOS AppPickerCard. */
@Composable
internal fun IosAppPickerCard(
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    val ios = MaterialTheme.ios
    val shape = RoundedCornerShape(22.dp)
    val fillBrush = if (ios.isDark) {
        Brush.verticalGradient(listOf(Color(0xFF282520), Color(0xFF1F1E1C), Color(0xFF1C1C1E)))
    } else {
        Brush.verticalGradient(listOf(Color(0xFFFFFFFF), Color(0xFFFCF9F4), Color(0xFFF6EFE4)))
    }
    val rimBrush = if (ios.isDark) {
        Brush.verticalGradient(listOf(Color.White.copy(alpha = 0.22f), Color.White.copy(alpha = 0.06f)))
    } else {
        Brush.verticalGradient(listOf(Color.White, Color(0x229A5B0B)))
    }
    val badgeShape = RoundedCornerShape(11.dp)
    val badgeBrush = if (ios.isDark) {
        Brush.verticalGradient(listOf(Color(0xFFE8B25E), Color(0xFFB37422)))
    } else {
        Brush.verticalGradient(listOf(Color(0xFFD6933A), Color(0xFF9A5B0B)))
    }

    Surface(
        shape = shape,
        color = ios.cardBg,
        shadowElevation = if (ios.isDark) 0.dp else 3.dp,
        modifier = Modifier.fillMaxWidth(),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(fillBrush)
                .border(1.dp, rimBrush, shape)
                .clickable(onClick = onClick)
                .padding(horizontal = 14.dp, vertical = 14.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Surface(
                shape = badgeShape,
                color = ios.lamp,
                shadowElevation = if (ios.isDark) 0.dp else 2.dp,
                modifier = Modifier.size(36.dp),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(badgeBrush)
                        .border(0.8.dp, Color.White.copy(alpha = 0.55f), badgeShape),
                    contentAlignment = Alignment.Center,
                ) {
                    IosGlyph(IosSymbol.Plus, Color.White, size = 18.dp)
                }
            }
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(title, fontSize = 15.5.sp, fontWeight = FontWeight.SemiBold, color = ios.primaryText)
                Text(subtitle, fontSize = 12.5.sp, color = ios.secondaryText, maxLines = 2, overflow = TextOverflow.Ellipsis)
            }
            Spacer(Modifier.width(8.dp))
            IosGlyph(IosSymbol.ChevronRight, ios.tertiaryText, size = 16.dp)
        }
    }
}

/** Brightness control row with percentage readout, -/+ stepper pill, and zero-gap continuous iOS slider. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
internal fun IosSliderRow(
    title: String,
    value: Float,
    onPreview: (Float) -> Unit,
    onCommit: (Int) -> Unit,
) {
    val ios = MaterialTheme.ios
    val percent = value.roundToInt().coerceIn(1, 100)
    val valueText = "$percent%"
    Column(Modifier.fillMaxWidth().padding(top = 12.dp, bottom = 10.dp)) {
        Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
            Text(title, fontSize = 16.sp, color = ios.primaryText, modifier = Modifier.weight(1f))
            Text(valueText, fontSize = 15.sp, color = ios.secondaryText)
            Spacer(Modifier.width(10.dp))
            Row(
                modifier = Modifier
                    .clip(RoundedCornerShape(14.dp))
                    .background(ios.secondaryFill),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier
                        .clickable {
                            val next = (percent - 5).coerceIn(1, 100)
                            onPreview(next.toFloat())
                            onCommit(next)
                        }
                        .padding(horizontal = 13.dp, vertical = 5.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("-", fontSize = 17.sp, fontWeight = FontWeight.Medium, color = ios.primaryText)
                }
                Box(Modifier.width(0.8.dp).height(16.dp).background(ios.separator))
                Box(
                    modifier = Modifier
                        .clickable {
                            val next = (percent + 5).coerceIn(1, 100)
                            onPreview(next.toFloat())
                            onCommit(next)
                        }
                        .padding(horizontal = 13.dp, vertical = 5.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text("+", fontSize = 17.sp, fontWeight = FontWeight.Medium, color = ios.primaryText)
                }
            }
        }
        Spacer(Modifier.height(6.dp))
        val activeColor = ios.lamp
        val inactiveColor = ios.tertiaryFill
        val thumbShape = RoundedCornerShape(11.dp)
        Slider(
            value = value,
            onValueChange = onPreview,
            onValueChangeFinished = { onCommit(value.roundToInt().coerceIn(1, 100)) },
            valueRange = 1f..100f,
            colors = SliderDefaults.colors(
                thumbColor = Color.White,
                activeTrackColor = activeColor,
                inactiveTrackColor = inactiveColor,
            ),
            thumb = {
                Box(
                    Modifier
                        .size(width = 30.dp, height = 22.dp)
                        .shadow(3.dp, thumbShape)
                        .clip(thumbShape)
                        .background(Color.White)
                        .border(0.5.dp, Color.Black.copy(alpha = 0.08f), thumbShape),
                )
            },
            track = { state ->
                val span = (state.valueRange.endInclusive - state.valueRange.start).coerceAtLeast(1f)
                val fraction = ((state.value - state.valueRange.start) / span).coerceIn(0f, 1f)
                Canvas(Modifier.fillMaxWidth().height(5.dp)) {
                    val radius = CornerRadius(size.height / 2f, size.height / 2f)
                    drawRoundRect(color = inactiveColor, cornerRadius = radius)
                    val activeWidth = (size.width * fraction).coerceAtLeast(0f)
                    if (activeWidth > 0f) {
                        drawRoundRect(
                            color = activeColor,
                            size = Size(width = activeWidth, height = size.height),
                            cornerRadius = radius,
                        )
                    }
                }
            },
            modifier = Modifier.fillMaxWidth().semantics {
                contentDescription = title
                stateDescription = valueText
            },
        )
    }
}

/** iOS segmented control pill with sliding/elevated selected white segment. */
@Composable
internal fun <T> IosSegmentedControl(
    options: List<Pair<T, String>>,
    selected: T,
    onSelect: (T) -> Unit,
    modifier: Modifier = Modifier,
) {
    val ios = MaterialTheme.ios
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(11.dp))
            .background(ios.secondaryFill)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        options.forEach { (item, label) ->
            val active = item == selected
            Box(
                modifier = Modifier
                    .weight(1f)
                    .height(34.dp)
                    .then(
                        if (active) Modifier.shadow(if (ios.isDark) 0.dp else 2.dp, RoundedCornerShape(9.dp))
                        else Modifier,
                    )
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (active) (if (ios.isDark) Color(0xFF636366) else Color.White) else Color.Transparent)
                    .clickable { onSelect(item) },
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    label,
                    fontSize = 13.5.sp,
                    fontWeight = if (active) FontWeight.SemiBold else FontWeight.Medium,
                    color = if (active) ios.primaryText else ios.secondaryText,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}
