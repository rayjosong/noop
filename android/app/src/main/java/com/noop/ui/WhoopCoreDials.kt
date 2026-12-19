package com.noop.ui

import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import java.util.Locale
import kotlin.math.roundToInt

/** Neutral dark-mode dial track colour for the 3-up core dial row. */
val WhoopDialTrackDark: Color = Color(0xFF2C2C2E)

/** Flat traffic-light recovery arc colour matching `DarkTokens` recovery stops. */
fun whoopRecoveryArcColor(score: Double): Color = when {
    score >= 67.0 -> DarkTokens.recovery100 // #00F19F
    score >= 34.0 -> DarkTokens.recovery055 // #FFD700
    else -> DarkTokens.recovery000          // #FF3B30
}

/**
 * Reusable 3-up core dial row rendering **SLEEP**, **RECOVERY**, and **STRAIN** as equal-width
 * circular dials on a flat `#2C2C2E` track (light-adapted in light mode).
 *
 * Uses flat zone-coloured arcs with no glow or blur:
 * - Sleep: `#FFFFFF` (dark) / `Palette.textPrimary` (light)
 * - Recovery: `#00F19F` (67–100), `#FFD700` (34–66), `#FF3B30` (0–33)
 * - Strain: `#4A90E2`
 *
 * Respects Reduce Motion via [rememberPoseStill] and suppresses near-zero round-cap dots.
 */
@Composable
fun WhoopCoreDialsRow(
    sleepPercent: Double?,
    recoveryPercent: Double?,
    strainScore: Double?,
    modifier: Modifier = Modifier,
    strainMax: Double = 21.0,
    sleepLabel: String = "SLEEP",
    recoveryLabel: String = "RECOVERY",
    strainLabel: String = "STRAIN",
    dialDiameter: Dp = 92.dp,
    strokeWidth: Dp = 7.dp,
    onSleepClick: (() -> Unit)? = null,
    onRecoveryClick: (() -> Unit)? = null,
    onStrainClick: (() -> Unit)? = null,
) {
    val validSleep = sleepPercent?.takeIf { it.isFinite() }?.coerceIn(0.0, 100.0)
    val validRecovery = recoveryPercent?.takeIf { it.isFinite() }?.coerceIn(0.0, 100.0)
    val validMax = if (strainMax.isFinite() && strainMax > 0.0) strainMax else 21.0
    val validStrain = strainScore?.takeIf { it.isFinite() }?.coerceIn(0.0, validMax)

    val trackColor = if (Palette.isLight) Palette.textPrimary.copy(alpha = 0.12f) else WhoopDialTrackDark
    val sleepArcColor = if (Palette.isLight) Palette.textPrimary else Color(0xFFFFFFFF)
    val recoveryArcColor = validRecovery?.let { whoopRecoveryArcColor(it) } ?: trackColor
    val strainArcColor = DarkTokens.strain033 // #4A90E2

    val sleepText = validSleep?.let { "${it.roundToInt()}%" } ?: "--"
    val recoveryText = validRecovery?.let { "${it.roundToInt()}%" } ?: "--"
    val strainText = validStrain?.let {
        if (validMax <= 21.0) String.format(Locale.US, "%.1f", it) else it.roundToInt().toString()
    } ?: "--"

    Row(
        modifier = modifier.fillMaxWidth(),
        horizontalArrangement = Arrangement.spacedBy(Metrics.space8),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        WhoopCoreDial(
            label = sleepLabel,
            valueText = sleepText,
            fraction = ((validSleep ?: 0.0) / 100.0).toFloat(),
            arcColor = sleepArcColor,
            trackColor = trackColor,
            diameter = dialDiameter,
            strokeWidth = strokeWidth,
            onClick = onSleepClick,
            modifier = Modifier.weight(1f),
        )
        WhoopCoreDial(
            label = recoveryLabel,
            valueText = recoveryText,
            fraction = ((validRecovery ?: 0.0) / 100.0).toFloat(),
            arcColor = recoveryArcColor,
            trackColor = trackColor,
            diameter = dialDiameter,
            strokeWidth = strokeWidth,
            onClick = onRecoveryClick,
            modifier = Modifier.weight(1f),
        )
        WhoopCoreDial(
            label = strainLabel,
            valueText = strainText,
            fraction = ((validStrain ?: 0.0) / validMax).toFloat(),
            arcColor = strainArcColor,
            trackColor = trackColor,
            diameter = dialDiameter,
            strokeWidth = strokeWidth,
            onClick = onStrainClick,
            modifier = Modifier.weight(1f),
        )
    }
}

/** Single circular dial used by [WhoopCoreDialsRow]. */
@Composable
fun WhoopCoreDial(
    label: String,
    valueText: String,
    fraction: Float,
    arcColor: Color,
    modifier: Modifier = Modifier,
    diameter: Dp = 92.dp,
    strokeWidth: Dp = 7.dp,
    trackColor: Color = if (Palette.isLight) Palette.textPrimary.copy(alpha = 0.12f) else WhoopDialTrackDark,
    onClick: (() -> Unit)? = null,
) {
    val target = fraction.coerceIn(0f, 1f)
    val renderStill = rememberPoseStill()
    val animFraction: Float = if (renderStill) {
        target
    } else {
        var started by remember { mutableStateOf(false) }
        LaunchedEffect(Unit) { started = true }
        animateFloatAsState(
            targetValue = if (started) target else 0f,
            animationSpec = spring(dampingRatio = 0.86f, stiffness = Spring.StiffnessMediumLow),
        ).value
    }

    val numberSp = (diameter.value * 0.25f).coerceIn(16f, 28f)
    val valueColor = Palette.textPrimary
    val uppercaseLabel = label.uppercase(Locale.US)

    val containerModifier = modifier
        .semantics(mergeDescendants = true) {}
        .let { base ->
            if (onClick != null) {
                base.clickable(role = Role.Button, onClick = onClick)
            } else {
                base
            }
        }
        .padding(vertical = Metrics.space4)

    Column(
        modifier = containerModifier,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(Metrics.space8),
    ) {
        Box(
            modifier = Modifier.size(diameter),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .drawWithCache {
                        val stroke = strokeWidth.toPx()
                        val inset = stroke / 2f
                        val d = minOf(size.width, size.height)
                        val arcSize = Size(d - stroke, d - stroke)
                        val topLeft = Offset((size.width - d) / 2f + inset, (size.height - d) / 2f + inset)
                        val trackStroke = Stroke(width = stroke, cap = StrokeCap.Round)
                        onDrawBehind {
                            drawArc(
                                color = trackColor,
                                startAngle = 0f,
                                sweepAngle = 360f,
                                useCenter = false,
                                topLeft = topLeft,
                                size = arcSize,
                                style = trackStroke,
                            )
                        }
                    }
                    .drawBehind {
                        if (animFraction > 0.001f) {
                            val stroke = strokeWidth.toPx()
                            val inset = stroke / 2f
                            val d = minOf(size.width, size.height)
                            val arcSize = Size(d - stroke, d - stroke)
                            val topLeft = Offset((size.width - d) / 2f + inset, (size.height - d) / 2f + inset)
                            val sweep = animFraction.coerceIn(0f, 1f) * 360f
                            drawArc(
                                color = arcColor,
                                startAngle = -90f,
                                sweepAngle = sweep,
                                useCenter = false,
                                topLeft = topLeft,
                                size = arcSize,
                                style = Stroke(width = stroke, cap = StrokeCap.Round),
                            )
                        }
                    },
            )
            Text(
                text = valueText,
                style = NoopType.display(numberSp).copy(color = valueColor),
                textAlign = TextAlign.Center,
                maxLines = 1,
                softWrap = false,
            )
        }
        Text(
            text = uppercaseLabel,
            style = NoopType.overline,
            color = Palette.textSecondary,
            textAlign = TextAlign.Center,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
