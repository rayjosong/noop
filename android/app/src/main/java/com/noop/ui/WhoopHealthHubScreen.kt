package com.noop.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.compose.collectAsStateWithLifecycle
import com.noop.R
import com.noop.analytics.VitalityEngine
import java.util.Locale
import kotlin.math.roundToInt

private val HubChromeSurface = Color(0xFF0A0B0D)
private val HubCardSurface = Color(0xFF14161A)
private val HubControlSurface = Color(0xFF1C1F26)
private val HubBorder = Color(0xFF26282E)
private val HubTrack = Color(0xFF2C2C2E)
private val HubGreen = Color(0xFF00F19F)
private val HubYellow = Color(0xFFFFD700)
private val HubRed = Color(0xFFFF3B30)
private val HubBlue = Color(0xFF4A90E2)

/** Top-level segments hosted inside [WhoopHealthHubScreen]. */
enum class HealthHubTab {
    MONITOR,
    VITALITY,
    STRESS,
}

/**
 * Dedicated Health hub combining NOOP's existing Health Monitor ([HealthScreen]), on-device
 * Vitality / Body Age longevity lens, and Stress Monitor ([StressScreen]) behind a matte-dark
 * segmented switcher. On-device wellness estimates only — not medical advice.
 */
@Composable
fun WhoopHealthHubScreen(
    vm: AppViewModel,
    initialTab: HealthHubTab = HealthHubTab.MONITOR,
    onVitalClick: (String) -> Unit = {},
    onOpenLabBook: () -> Unit = {},
    onOpenFusedRecord: () -> Unit = {},
    onOpenSettings: () -> Unit = {},
    onBreathe: () -> Unit = {},
) {
    var activeTab by rememberSaveable { mutableStateOf(initialTab) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(Palette.surfaceBase),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .background(HubChromeSurface)
                .statusBarsPadding(),
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 16.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                HealthHubSegmentedSwitcher(
                    active = activeTab,
                    onSelect = { activeTab = it },
                    modifier = Modifier.fillMaxWidth(),
                )
            }
            HorizontalDivider(color = HubBorder, thickness = 1.dp)
        }

        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
        ) {
            when (activeTab) {
                HealthHubTab.MONITOR -> HealthScreen(
                    vm = vm,
                    onVitalClick = onVitalClick,
                    onOpenLabBook = onOpenLabBook,
                    onOpenFusedRecord = onOpenFusedRecord,
                    onOpenSettings = onOpenSettings,
                )
                HealthHubTab.VITALITY -> HealthHubVitalityTab(
                    vm = vm,
                    onVitalClick = onVitalClick,
                    onOpenSettings = onOpenSettings,
                )
                HealthHubTab.STRESS -> StressScreen(
                    vm = vm,
                    onBreathe = onBreathe,
                )
            }
        }
    }
}

@Composable
private fun HealthHubSegmentedSwitcher(
    active: HealthHubTab,
    onSelect: (HealthHubTab) -> Unit,
    modifier: Modifier = Modifier,
) {
    val segments = listOf(
        HealthHubTab.MONITOR to stringResource(R.string.nav_health),
        HealthHubTab.VITALITY to stringResource(R.string.today_card_vitality),
        HealthHubTab.STRESS to stringResource(R.string.nav_stress),
    )
    Row(
        modifier = modifier
            .clip(RoundedCornerShape(12.dp))
            .background(HubCardSurface)
            .border(1.dp, HubBorder, RoundedCornerShape(12.dp))
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        segments.forEach { (tab, label) ->
            val selected = tab == active
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(9.dp))
                    .background(if (selected) HubBorder else Color.Transparent)
                    .clickable { onSelect(tab) }
                    .padding(vertical = 8.dp, horizontal = 6.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label.uppercase(Locale.getDefault()),
                    style = NoopType.caption.copy(
                        fontSize = 11.sp,
                        letterSpacing = 1.0.sp,
                        fontWeight = if (selected) FontWeight.Bold else FontWeight.Medium,
                    ),
                    color = if (selected) Palette.textPrimary else Palette.textTertiary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun HealthHubVitalityTab(
    vm: AppViewModel,
    onVitalClick: (String) -> Unit,
    onOpenSettings: () -> Unit,
) {
    val context = LocalContext.current
    val profile = remember { ProfileStore.from(context.applicationContext) }
    val days by vm.recentDays.collectAsStateWithLifecycle()

    var vitality by remember { mutableStateOf<Double?>(null) }
    var bodyAge by remember { mutableStateOf<Double?>(null) }
    var fitnessAge by remember { mutableStateOf<Double?>(null) }
    var vo2max by remember { mutableStateOf<Double?>(null) }

    LaunchedEffect(days, vm.activeStrapId) {
        vitality = runCatching {
            vm.repo.latestMetricComputedUnion(vm.activeStrapId, "vitality")?.value
        }.getOrNull()
        bodyAge = runCatching {
            vm.repo.latestMetricComputedUnion(vm.activeStrapId, "body_age")?.value
        }.getOrNull()
        fitnessAge = runCatching {
            vm.repo.latestMetricComputedUnion(vm.activeStrapId, "fitness_age")?.value
        }.getOrNull()
        vo2max = runCatching {
            vm.repo.latestMetricComputedUnion(vm.activeStrapId, "vo2max_est")?.value
        }.getOrNull()
    }

    val contributions = remember(days, profile.age) {
        val last7 = days.takeLast(7)
        val nights = last7.mapNotNull { it.totalSleepMin }.map { it / 60.0 }.filter { it > 0 }
        val hrvs = last7.mapNotNull { it.avgHrv }
        val rhrs = last7.mapNotNull { it.restingHr }.map { it.toDouble() }
        val steps = last7.mapNotNull { it.steps }.map { it.toDouble() }
        fun mean(values: List<Double>): Double? = if (values.isEmpty()) null else values.average()
        fun median(values: List<Double>): Double? {
            if (values.isEmpty()) return null
            val sorted = values.sorted()
            val mid = sorted.size / 2
            return if (sorted.size % 2 == 1) sorted[mid] else (sorted[mid - 1] + sorted[mid]) / 2.0
        }
        VitalityEngine.contributions(
            VitalityEngine.Inputs(
                chronoAge = profile.age.toDouble(),
                restingHR = median(rhrs),
                sleepHours = mean(nights),
                sleepConsistency = VitalityEngine.sleepConsistency(nights),
                rmssd = median(hrvs),
                rmssdNorm = VitalityEngine.rmssdNorm(profile.age.toDouble()),
                steps = mean(steps),
            ),
        )
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .verticalScroll(rememberScrollState())
            .background(Palette.surfaceBase)
            .padding(horizontal = 16.dp, vertical = 16.dp),
        verticalArrangement = Arrangement.spacedBy(14.dp),
    ) {
        // Hero card: Vitality dial + Body Age readout
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(20.dp))
                .background(HubCardSurface)
                .border(1.dp, HubBorder, RoundedCornerShape(20.dp))
                .clickable { onVitalClick("vitality") }
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(18.dp),
            ) {
                Box(
                    modifier = Modifier.size(96.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    val v = vitality
                    val frac = ((v ?: 0.0) / 100.0).coerceIn(0.0, 1.0).toFloat()
                    val dialColor = when {
                        v == null -> HubTrack
                        v >= 67.0 -> HubGreen
                        v >= 34.0 -> HubYellow
                        else -> HubRed
                    }
                    Canvas(modifier = Modifier.fillMaxSize()) {
                        val strokePx = 9.dp.toPx()
                        val d = size.minDimension - strokePx
                        val topLeft = Offset((size.width - d) / 2f, (size.height - d) / 2f)
                        drawArc(
                            color = HubTrack,
                            startAngle = -90f,
                            sweepAngle = 360f,
                            useCenter = false,
                            topLeft = topLeft,
                            size = Size(d, d),
                            style = Stroke(width = strokePx, cap = StrokeCap.Round),
                        )
                        if (v != null) {
                            drawArc(
                                color = dialColor,
                                startAngle = -90f,
                                sweepAngle = (360f * frac).coerceAtLeast(4f),
                                useCenter = false,
                                topLeft = topLeft,
                                size = Size(d, d),
                                style = Stroke(width = strokePx, cap = StrokeCap.Round),
                            )
                        }
                    }
                    Text(
                        text = v?.roundToInt()?.toString() ?: "—",
                        style = NoopType.number(26f, weight = FontWeight.Bold),
                        color = Palette.textPrimary,
                    )
                }

                Column(
                    modifier = Modifier.weight(1f),
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(
                        text = stringResource(R.string.l10n_health_screen_vitality_be320b06).uppercase(Locale.getDefault()),
                        style = NoopType.caption.copy(letterSpacing = 1.4.sp, fontWeight = FontWeight.SemiBold),
                        color = Palette.textTertiary,
                    )
                    val bodyAgeNumber = bodyAge?.let { String.format(Locale.getDefault(), "%.0f", it) } ?: "—"
                    Text(
                        text = bodyAgeNumber,
                        style = NoopType.number(28f, weight = FontWeight.Bold),
                        color = Palette.textPrimary,
                    )
                    val ba = bodyAge
                    val deltaText = when {
                        ba == null || profile.age <= 0 -> stringResource(R.string.l10n_health_screen_out_of_100_da0953a8)
                        else -> String.format(Locale.getDefault(), "%+d", ba.roundToInt() - profile.age)
                    }
                    Text(
                        text = deltaText,
                        style = NoopType.caption,
                        color = Palette.textSecondary,
                    )
                }
            }
            Text(
                text = stringResource(R.string.l10n_health_screen_a_wellness_estimate_from_your_habits_d00f36de),
                style = NoopType.footnote,
                color = Palette.textTertiary,
            )
        }

        // Fitness Age & VO2 Max cards row
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            HubMetricTile(
                title = stringResource(R.string.today_card_fitness_age),
                value = fitnessAge?.let { String.format(Locale.getDefault(), "%.0f", it) } ?: "—",
                unit = "yrs",
                accent = HubBlue,
                onClick = { onVitalClick("fitness_age") },
                modifier = Modifier.weight(1f),
            )
            HubMetricTile(
                title = stringResource(R.string.today_card_vo2max),
                value = vo2max?.let { String.format(Locale.getDefault(), "%.1f", it) } ?: "—",
                unit = "est.",
                accent = HubGreen,
                onClick = { onVitalClick("vo2max_est") },
                modifier = Modifier.weight(1f),
            )
        }

        // Drivers card
        if (contributions.isNotEmpty()) {
            val sorted = contributions.sortedBy { it.lnHazard }
            val best = sorted.firstOrNull()
            val worst = sorted.lastOrNull()
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(18.dp))
                    .background(HubCardSurface)
                    .border(1.dp, HubBorder, RoundedCornerShape(18.dp))
                    .padding(16.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    text = stringResource(R.string.l10n_health_screen_drives_your_fitness_age_9d0d1219).uppercase(Locale.getDefault()),
                    style = NoopType.caption.copy(letterSpacing = 1.4.sp, fontWeight = FontWeight.SemiBold),
                    color = Palette.textTertiary,
                )
                if (best != null && best.lnHazard < 0.0) {
                    Text(
                        text = stringResource(R.string.l10n_health_screen_helping_most_best_label_edee8773, best.label),
                        style = NoopType.caption,
                        color = HubGreen,
                    )
                }
                if (worst != null && worst.lnHazard > 0.0) {
                    Text(
                        text = stringResource(R.string.l10n_health_screen_holding_you_back_worst_label_863a1809, worst.label),
                        style = NoopType.caption,
                        color = HubYellow,
                    )
                }
                sorted.forEachIndexed { idx, item ->
                    if (idx > 0) {
                        HorizontalDivider(color = HubBorder, thickness = 1.dp)
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        val dotColor = when {
                            item.lnHazard < -0.02 -> HubGreen
                            item.lnHazard > 0.04 -> HubRed
                            else -> HubYellow
                        }
                        Box(
                            modifier = Modifier
                                .size(8.dp)
                                .clip(CircleShape)
                                .background(dotColor),
                        )
                        Text(
                            text = item.label,
                            style = NoopType.body,
                            color = Palette.textPrimary,
                            modifier = Modifier.weight(1f),
                        )
                        val impactText = String.format(Locale.getDefault(), "%+.2f", item.lnHazard)
                        Text(
                            text = impactText,
                            style = NoopType.number(12f, weight = FontWeight.Medium),
                            color = Palette.textSecondary,
                        )
                    }
                }
            }
        }

        // Profile shortcut row when profile age isn't configured yet
        if (profile.age <= 0) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(14.dp))
                    .background(HubControlSurface)
                    .border(1.dp, HubBorder, RoundedCornerShape(14.dp))
                    .clickable(onClick = onOpenSettings)
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = stringResource(R.string.nav_settings),
                    style = NoopType.body,
                    color = Palette.textPrimary,
                    modifier = Modifier.weight(1f),
                )
                Icon(
                    Icons.AutoMirrored.Filled.KeyboardArrowRight,
                    contentDescription = null,
                    tint = Palette.textTertiary,
                    modifier = Modifier.size(18.dp),
                )
            }
        }

        Spacer(Modifier.height(BottomBarStyleStore.barHeightForContent() + 24.dp))
    }
}

@Composable
private fun HubMetricTile(
    title: String,
    value: String,
    unit: String,
    accent: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(18.dp))
            .background(HubCardSurface)
            .border(1.dp, HubBorder, RoundedCornerShape(18.dp))
            .clickable(onClick = onClick)
            .padding(14.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Text(
            text = title.uppercase(Locale.getDefault()),
            style = NoopType.caption.copy(letterSpacing = 1.0.sp, fontWeight = FontWeight.SemiBold),
            color = Palette.textTertiary,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
        Row(
            verticalAlignment = Alignment.Bottom,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Text(
                text = value,
                style = NoopType.number(24f, weight = FontWeight.Bold),
                color = accent,
            )
            Text(
                text = unit,
                style = NoopType.caption,
                color = Palette.textTertiary,
                modifier = Modifier.padding(bottom = 3.dp),
            )
        }
    }
}
