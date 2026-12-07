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
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.fillMaxSize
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
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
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
import kotlin.math.cos
import kotlin.math.roundToInt
import kotlin.math.sin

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
        val stroke = Stroke(width = w * 0.095f, cap = StrokeCap.Round, join = StrokeJoin.Round)
        when (symbol) {
            IosSymbol.ChevronRight -> drawChevron(tint, w, h, right = true)
            IosSymbol.BackChevron -> drawChevron(tint, w, h, right = false)
            IosSymbol.Plus -> {
                val sw = w * 0.11f
                drawLine(tint, Offset(w * 0.24f, h * 0.5f), Offset(w * 0.76f, h * 0.5f), sw, StrokeCap.Round)
                drawLine(tint, Offset(w * 0.5f, h * 0.24f), Offset(w * 0.5f, h * 0.76f), sw, StrokeCap.Round)
            }
            IosSymbol.Checkmark -> {
                val p = Path().apply {
                    moveTo(w * 0.20f, h * 0.53f)
                    lineTo(w * 0.42f, h * 0.75f)
                    lineTo(w * 0.80f, h * 0.28f)
                }
                drawPath(p, tint, style = Stroke(width = w * 0.11f, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            IosSymbol.Gear -> {
                val c = Offset(w * 0.5f, h * 0.5f)
                val sw = w * 0.09f
                drawCircle(tint, radius = w * 0.22f, center = c, style = Stroke(sw))
                drawCircle(tint, radius = w * 0.075f, center = c)
                for (i in 0 until 8) {
                    val a = Math.toRadians(i * 45.0)
                    val inner = w * 0.27f
                    val outer = w * 0.39f
                    drawLine(
                        tint,
                        Offset(c.x + (inner * cos(a)).toFloat(), c.y + (inner * sin(a)).toFloat()),
                        Offset(c.x + (outer * cos(a)).toFloat(), c.y + (outer * sin(a)).toFloat()),
                        strokeWidth = w * 0.11f,
                        cap = StrokeCap.Round,
                    )
                }
            }
            IosSymbol.Sparkles -> {
                drawStar(tint, Offset(w * 0.44f, h * 0.52f), w * 0.30f)
                drawStar(tint, Offset(w * 0.77f, h * 0.23f), w * 0.13f)
            }
            IosSymbol.Lock -> {
                drawArc(
                    tint,
                    startAngle = 180f,
                    sweepAngle = 180f,
                    useCenter = false,
                    topLeft = Offset(w * 0.31f, h * 0.14f),
                    size = Size(w * 0.38f, h * 0.36f),
                    style = Stroke(width = w * 0.095f, cap = StrokeCap.Round),
                )
                drawRoundRect(
                    tint,
                    topLeft = Offset(w * 0.22f, h * 0.44f),
                    size = Size(w * 0.56f, h * 0.42f),
                    cornerRadius = androidx.compose.ui.geometry.CornerRadius(w * 0.10f, w * 0.10f),
                )
            }
            IosSymbol.Walk -> {
                val sw = w * 0.095f
                drawCircle(tint, radius = w * 0.085f, center = Offset(w * 0.54f, h * 0.19f))
                val torso = Path().apply {
                    moveTo(w * 0.52f, h * 0.30f)
                    lineTo(w * 0.47f, h * 0.56f)
                    lineTo(w * 0.34f, h * 0.84f)
                    moveTo(w * 0.47f, h * 0.56f)
                    lineTo(w * 0.65f, h * 0.84f)
                    moveTo(w * 0.32f, h * 0.46f)
                    lineTo(w * 0.51f, h * 0.36f)
                    lineTo(w * 0.69f, h * 0.48f)
                }
                drawPath(torso, tint, style = Stroke(sw, cap = StrokeCap.Round, join = StrokeJoin.Round))
            }
            IosSymbol.CloseCircle -> {
                drawCircle(tint.copy(alpha = 0.20f), radius = w * 0.40f, center = Offset(w * 0.5f, h * 0.5f))
                val x = Stroke(width = w * 0.095f, cap = StrokeCap.Round)
                drawLine(tint, Offset(w * 0.36f, h * 0.36f), Offset(w * 0.64f, h * 0.64f), x.width, StrokeCap.Round)
                drawLine(tint, Offset(w * 0.64f, h * 0.36f), Offset(w * 0.36f, h * 0.64f), x.width, StrokeCap.Round)
            }
            IosSymbol.MoreDots -> {
                val r = w * 0.075f
                val cy = h * 0.5f
                drawCircle(tint, r, Offset(w * 0.25f, cy))
                drawCircle(tint, r, Offset(w * 0.50f, cy))
                drawCircle(tint, r, Offset(w * 0.75f, cy))
            }
            IosSymbol.Grid -> {
                val pad = w * 0.17f
                val tile = w * 0.27f
                val gap = w * 0.12f
                val cr = androidx.compose.ui.geometry.CornerRadius(w * 0.07f, w * 0.07f)
                listOf(
                    Offset(pad, pad),
                    Offset(pad + tile + gap, pad),
                    Offset(pad, pad + tile + gap),
                    Offset(pad + tile + gap, pad + tile + gap),
                ).forEach { pos ->
                    drawRoundRect(tint, topLeft = pos, size = Size(tile, tile), cornerRadius = cr, style = stroke)
                }
            }
            IosSymbol.Bell, IosSymbol.BellSlash -> {
                val p = Path().apply {
                    moveTo(w * 0.24f, h * 0.68f)
                    lineTo(w * 0.76f, h * 0.68f)
                    lineTo(w * 0.70f, h * 0.58f)
                    lineTo(w * 0.70f, h * 0.42f)
                    cubicTo(w * 0.70f, h * 0.24f, w * 0.60f, h * 0.18f, w * 0.50f, h * 0.18f)
                    cubicTo(w * 0.40f, h * 0.18f, w * 0.30f, h * 0.24f, w * 0.30f, h * 0.42f)
                    lineTo(w * 0.30f, h * 0.58f)
                    close()
                }
                drawPath(p, tint, style = stroke)
                drawArc(
                    tint,
                    startAngle = 0f,
                    sweepAngle = 180f,
                    useCenter = false,
                    topLeft = Offset(w * 0.40f, h * 0.66f),
                    size = Size(w * 0.20f, h * 0.16f),
                    style = stroke,
                )
                if (symbol == IosSymbol.BellSlash) {
                    drawLine(tint, Offset(w * 0.20f, h * 0.20f), Offset(w * 0.80f, h * 0.80f), w * 0.10f, StrokeCap.Round)
                }
            }
            IosSymbol.Home -> {
                val p = Path().apply {
                    moveTo(w * 0.17f, h * 0.46f)
                    lineTo(w * 0.50f, h * 0.19f)
                    lineTo(w * 0.83f, h * 0.46f)
                    moveTo(w * 0.27f, h * 0.39f)
                    lineTo(w * 0.27f, h * 0.80f)
                    lineTo(w * 0.73f, h * 0.80f)
                    lineTo(w * 0.73f, h * 0.39f)
                }
                drawPath(p, tint, style = stroke)
            }
            IosSymbol.Shield -> {
                val p = Path().apply {
                    moveTo(w * 0.50f, h * 0.15f)
                    lineTo(w * 0.80f, h * 0.27f)
                    lineTo(w * 0.78f, h * 0.55f)
                    cubicTo(w * 0.76f, h * 0.72f, w * 0.62f, h * 0.82f, w * 0.50f, h * 0.86f)
                    cubicTo(w * 0.38f, h * 0.82f, w * 0.24f, h * 0.72f, w * 0.22f, h * 0.55f)
                    lineTo(w * 0.20f, h * 0.27f)
                    close()
                }
                drawPath(p, tint, style = stroke)
            }
            IosSymbol.Info -> {
                drawCircle(tint, radius = w * 0.36f, center = Offset(w * 0.5f, h * 0.5f), style = stroke)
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
        }
    }
}

private fun DrawScope.drawChevron(tint: Color, w: Float, h: Float, right: Boolean) {
    val p = Path().apply {
        if (right) {
            moveTo(w * 0.36f, h * 0.24f)
            lineTo(w * 0.64f, h * 0.50f)
            lineTo(w * 0.36f, h * 0.76f)
        } else {
            moveTo(w * 0.62f, h * 0.22f)
            lineTo(w * 0.34f, h * 0.50f)
            lineTo(w * 0.62f, h * 0.78f)
        }
    }
    drawPath(p, tint, style = Stroke(width = w * 0.11f, cap = StrokeCap.Round, join = StrokeJoin.Round))
}

private fun DrawScope.drawStar(tint: Color, c: Offset, r: Float) {
    val p = Path().apply {
        moveTo(c.x, c.y - r)
        quadraticTo(c.x, c.y, c.x + r, c.y)
        quadraticTo(c.x, c.y, c.x, c.y + r)
        quadraticTo(c.x, c.y, c.x - r, c.y)
        quadraticTo(c.x, c.y, c.x, c.y - r)
        close()
    }
    drawPath(p, tint)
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
                            Text(leadingText, fontSize = 16.sp, color = ios.primaryText)
                        }
                    } else if (onBack != null) {
                        IosCircleButton(onClick = onBack, contentDesc = backCd, modifier = Modifier.padding(start = 8.dp)) {
                            IosGlyph(IosSymbol.BackChevron, ios.primaryText, size = 20.dp)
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
        border = BorderStroke(0.5.dp, ios.cardBorder),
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
            shape = RoundedCornerShape(22.dp),
            color = ios.cardBg,
            border = BorderStroke(0.5.dp, ios.cardBorder),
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

/** Clean iOS-style animated pill toggle switch matching UIKit UISwitch proportions. */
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
        targetValue = if (checked) 22.dp else 2.dp,
        animationSpec = spring(stiffness = Spring.StiffnessMedium, dampingRatio = 0.8f),
        label = "switchThumb",
    )
    Box(
        modifier = modifier
            .size(width = 50.dp, height = 30.dp)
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
                .size(26.dp)
                .shadow(2.dp, CircleShape)
                .clip(CircleShape)
                .background(Color.White),
        )
    }
}

/** Metallic translucent glass primary CTA matching iOS MetalActionButton. */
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
        Brush.linearGradient(
            listOf(Color(0xFF3A3A3E), ios.lamp.copy(alpha = 0.28f), Color(0xFF28282B), Color(0xFF343438)),
        )
    } else {
        Brush.linearGradient(
            listOf(Color.White.copy(alpha = 0.94f), ios.lamp.copy(alpha = 0.22f), Color(0xFFE6E6EC), Color.White.copy(alpha = 0.85f)),
        )
    }
    val rimBrush = if (ios.isDark) {
        Brush.linearGradient(listOf(Color.White.copy(alpha = 0.30f), Color.White.copy(alpha = 0.08f)))
    } else {
        Brush.linearGradient(listOf(Color.White, Color.Black.copy(alpha = 0.12f)))
    }
    Surface(
        shape = shape,
        color = ios.cardBg,
        shadowElevation = if (enabled && !ios.isDark) 4.dp else 0.dp,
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

/** Metallic empty-state app picker card matching iOS AppPickerCard. */
@Composable
internal fun IosAppPickerCard(
    title: String,
    subtitle: String,
    onClick: () -> Unit,
) {
    val ios = MaterialTheme.ios
    val shape = RoundedCornerShape(20.dp)
    val fillBrush = if (ios.isDark) {
        Brush.linearGradient(listOf(Color(0xFF2C2C2E), ios.lamp.copy(alpha = 0.22f), Color(0xFF1C1C1E)))
    } else {
        Brush.linearGradient(listOf(Color.White.copy(alpha = 0.96f), ios.lamp.copy(alpha = 0.14f), Color(0xFFEAEAEF), Color.White.copy(alpha = 0.85f)))
    }
    val rimBrush = if (ios.isDark) {
        Brush.linearGradient(listOf(Color.White.copy(alpha = 0.28f), Color.White.copy(alpha = 0.08f)))
    } else {
        Brush.linearGradient(listOf(Color.White, Color.Black.copy(alpha = 0.10f)))
    }
    val badgeShape = RoundedCornerShape(11.dp)
    val badgeBrush = Brush.linearGradient(listOf(Color.White.copy(alpha = 0.85f), ios.lamp.copy(alpha = 0.65f), Color.Gray.copy(alpha = 0.35f)))

    Surface(
        shape = shape,
        color = ios.cardBg,
        shadowElevation = if (ios.isDark) 0.dp else 4.dp,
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
                color = ios.cardBg,
                shadowElevation = if (ios.isDark) 0.dp else 2.dp,
                modifier = Modifier.size(34.dp),
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxSize()
                        .background(badgeBrush)
                        .border(1.dp, Color.White.copy(alpha = 0.75f), badgeShape),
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

/** Brightness control row with percentage readout, -/+ stepper pill, and iOS white-thumb slider. */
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
        val sliderColors = SliderDefaults.colors(
            thumbColor = Color.White,
            activeTrackColor = ios.lamp,
            inactiveTrackColor = ios.tertiaryFill,
        )
        Slider(
            value = value,
            onValueChange = onPreview,
            onValueChangeFinished = { onCommit(value.roundToInt().coerceIn(1, 100)) },
            valueRange = 1f..100f,
            colors = sliderColors,
            thumb = {
                Box(
                    Modifier
                        .size(width = 28.dp, height = 22.dp)
                        .shadow(3.dp, RoundedCornerShape(11.dp))
                        .clip(RoundedCornerShape(11.dp))
                        .background(Color.White)
                        .border(0.5.dp, Color.Black.copy(alpha = 0.08f), RoundedCornerShape(11.dp)),
                )
            },
            track = { state ->
                SliderDefaults.Track(
                    sliderState = state,
                    colors = sliderColors,
                    drawStopIndicator = null,
                    modifier = Modifier.height(5.dp),
                )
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
