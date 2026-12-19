package com.noop.analytics

import kotlin.math.ceil
import kotlin.math.floor

/*
 * SleepPlannerEngine.kt — dynamic nightly Sleep Planner + Smart Wake evaluator.
 *
 * Value-for-value Kotlin mirror of StrandAnalytics/SleepPlannerEngine.swift.
 * Keep every constant, clamp, rounding rule, and wrap-around window rule
 * byte-identical to Swift so both platforms compute the same plan and wake decision.
 */

/** Daily sleep-goal mode matching WHOOP's Peak / Perform / Get By planner tiers. */
enum class SleepGoalMode(
    val fraction: Double,
    val percentInt: Int,
    val label: String,
) {
    /** 100% of tonight's calculated sleep need. */
    PEAK(1.00, 100, "Peak"),

    /** 85% of tonight's calculated sleep need. */
    PERFORM(0.85, 85, "Perform"),

    /** 70% of tonight's calculated sleep need. */
    GET_BY(0.70, 70, "Get By"),
}

/** Complete nightly sleep plan returned by [SleepPlannerEngine.computePlan]. */
data class SleepPlan(
    /** Goal mode applied to compute [targetSleepMinutes]. */
    val goalMode: SleepGoalMode,
    /** Clamped baseline personal sleep need (minutes). */
    val baselineNeedMinutes: Double,
    /** Extra sleep added from daytime cardiovascular/muscular Effort (minutes, >= 0). */
    val strainAdjustmentMinutes: Double,
    /** Debt repayment added tonight, capped at [SleepPlannerEngine.MAX_REPAYABLE_DEBT_MIN] (minutes, >= 0). */
    val repayableDebtMinutes: Double,
    /** Nap credit subtracted tonight, capped at [SleepPlannerEngine.MAX_NAP_CREDIT_MIN] (minutes, >= 0). */
    val napCreditMinutes: Double,
    /** Total nightly sleep need after clamping (minutes). */
    val totalNeedMinutes: Double,
    /** Asleep minutes targeted for the selected [goalMode]. */
    val targetSleepMinutes: Double,
    /** Assumed sleep latency used to derive bedtime (minutes). */
    val sleepLatencyMinutes: Double,
    /** Assumed sleep efficiency (0.50..1.00) used to derive time in bed. */
    val sleepEfficiency: Double,
    /** Total time-in-bed duration required to reach [targetSleepMinutes] (minutes). */
    val timeInBedMinutes: Double,
    /** Recommended bedtime as minute of day in `0..<1440`. */
    val recommendedBedtimeMin: Int,
    /** Recommended wake time as minute of day in `0..<1440`. */
    val recommendedWakeMin: Int,
    /** Suggested wind-down cue time as minute of day in `0..<1440`. */
    val windDownMin: Int,
)

/** Dynamic wake policy evaluated overnight by [SleepPlannerEngine.evaluateSmartWake]. */
sealed class SmartWakeMode {
    /** Buzz only at the fixed scheduled wake time. */
    data object ExactTime : SmartWakeMode()

    /** Trigger early once accumulated sleep meets the target inside `[earliestMin, latestMin)`. */
    data class SleepGoalMet(val earliestMin: Int, val latestMin: Int) : SmartWakeMode()

    /** Trigger early during Light or Awake inside the last [windowMinutes] before [latestMin]. */
    data class LightSleepWindow(val windowMinutes: Int, val latestMin: Int) : SmartWakeMode()

    /** Trigger early once provisional overnight recovery reaches [targetRecovery] inside `[earliestMin, latestMin)`. */
    data class InTheGreen(
        val targetRecovery: Double,
        val earliestMin: Int,
        val latestMin: Int,
    ) : SmartWakeMode()
}

/** Sleep stage input for smart-wake evaluation (dependency-free mirror of hypnogram stages). */
enum class SmartWakeStage {
    AWAKE,
    LIGHT,
    DEEP,
    REM,
    UNKNOWN;

    companion object {
        /** Normalize a raw segment stage string (e.g. `"wake"`, `"awake"`, `"light"`, `"deep"`, `"rem"`). */
        fun from(raw: String): SmartWakeStage {
            val s = raw.trim().lowercase()
            return when (s) {
                "wake", "awake" -> AWAKE
                "light" -> LIGHT
                "deep" -> DEEP
                "rem" -> REM
                else -> UNKNOWN
            }
        }
    }
}

/** Decision emitted by [SleepPlannerEngine.evaluateSmartWake]. */
sealed class SmartWakeDecision {
    /** Keep sleeping; re-evaluate on the next check. */
    data object Wait : SmartWakeDecision()

    /** Wake the wearer now via haptic buzz for the given [reason]. */
    data class TriggerNow(val reason: String) : SmartWakeDecision()

    /** At or past the hard ceiling; rely on / fire the exact fail-safe alarm. */
    data object FallbackExactTime : SmartWakeDecision()
}

object SleepPlannerEngine {

    // ── Tuning constants (mirrored verbatim from Swift SleepPlannerEngine.swift) ──

    const val MINUTES_PER_DAY: Int = 1440

    /** Default personal baseline sleep need (minutes) — mirrors [RestScorer.defaultSleepNeedHours] (8 h). */
    const val DEFAULT_BASELINE_NEED_MIN: Double = 480.0
    const val MIN_BASELINE_NEED_MIN: Double = 360.0   // 6 h
    const val MAX_BASELINE_NEED_MIN: Double = 600.0   // 10 h

    /** Effort (0–100) threshold below which no extra recovery sleep is added. */
    const val STRAIN_THRESHOLD_EFFORT: Double = 20.0
    /** Maximum extra sleep added for a maximal (Effort = 100) day (minutes). */
    const val MAX_STRAIN_ADJUSTMENT_MIN: Double = 60.0

    /** Maximum sleep debt repaid in a single planned night (minutes). */
    const val MAX_REPAYABLE_DEBT_MIN: Double = 120.0
    /** Maximum daytime nap duration credited against main-night need (minutes). */
    const val MAX_NAP_CREDIT_MIN: Double = 90.0

    /** Overall clamp on nightly sleep need after adding strain/debt and subtracting naps. */
    const val MIN_NIGHTLY_NEED_MIN: Double = 360.0    // 6 h
    const val MAX_NIGHTLY_NEED_MIN: Double = 660.0    // 11 h

    /** Default sleep-onset latency (minutes) and post-onset efficiency used for time-in-bed. */
    const val DEFAULT_SLEEP_LATENCY_MIN: Double = 15.0
    const val MIN_SLEEP_LATENCY_MIN: Double = 0.0
    const val MAX_SLEEP_LATENCY_MIN: Double = 90.0
    const val DEFAULT_SLEEP_EFFICIENCY: Double = 0.95
    const val MIN_SLEEP_EFFICIENCY: Double = 0.50
    const val MAX_SLEEP_EFFICIENCY: Double = 1.00

    /** Default evening wind-down lead before recommended bedtime (minutes). */
    const val DEFAULT_WIND_DOWN_LEAD_MIN: Double = 30.0

    /** Provisional Recovery % threshold for "In the Green". */
    const val DEFAULT_GREEN_RECOVERY_THRESHOLD: Double = 67.0

    /** Maximum allowed width for [SmartWakeMode.LightSleepWindow] (minutes). */
    const val MAX_LIGHT_SLEEP_WINDOW_MIN: Int = 180

    /** Post-latest grace window (minutes) treated as at/past the hard alarm ceiling on the 24 h clock. */
    const val POST_LATEST_GRACE_MIN: Int = 120

    private const val MAX_EFFORT: Double = 100.0

    // ── Sleep Planner ──

    /**
     * Extra sleep need (minutes) attributed to daytime Effort (0–100 scale).
     *
     * Returns 0 for Effort <= [STRAIN_THRESHOLD_EFFORT] (20), ramping linearly to
     * [MAX_STRAIN_ADJUSTMENT_MIN] (60 min) at Effort = 100.
     */
    fun strainAdjustment(dayEffort: Double): Double {
        val clamped = dayEffort.coerceIn(0.0, MAX_EFFORT)
        if (clamped <= STRAIN_THRESHOLD_EFFORT) return 0.0
        val span = MAX_EFFORT - STRAIN_THRESHOLD_EFFORT
        return round1(MAX_STRAIN_ADJUSTMENT_MIN * ((clamped - STRAIN_THRESHOLD_EFFORT) / span))
    }

    /**
     * Compute a nightly sleep plan anchored to the desired wake time.
     *
     * Matches Swift `SleepPlannerEngine.computePlan` value-for-value.
     */
    fun computePlan(
        wakeMinuteOfDay: Int,
        goalMode: SleepGoalMode = SleepGoalMode.PEAK,
        baselineNeedMinutes: Double = DEFAULT_BASELINE_NEED_MIN,
        dayEffort: Double = 0.0,
        sleepDebtMin: Double = 0.0,
        napMinutes: Double = 0.0,
        sleepLatencyMinutes: Double = DEFAULT_SLEEP_LATENCY_MIN,
        sleepEfficiency: Double = DEFAULT_SLEEP_EFFICIENCY,
        windDownLeadMinutes: Double = DEFAULT_WIND_DOWN_LEAD_MIN,
    ): SleepPlan {
        val baseline = round1(baselineNeedMinutes.coerceIn(MIN_BASELINE_NEED_MIN, MAX_BASELINE_NEED_MIN))
        val strainAdj = strainAdjustment(dayEffort)
        val debt = round1(sleepDebtMin.coerceIn(0.0, MAX_REPAYABLE_DEBT_MIN))
        val napCredit = round1(napMinutes.coerceIn(0.0, MAX_NAP_CREDIT_MIN))

        val rawNeed = baseline + strainAdj + debt - napCredit
        val totalNeed = round1(rawNeed.coerceIn(MIN_NIGHTLY_NEED_MIN, MAX_NIGHTLY_NEED_MIN))
        val targetSleep = round1(totalNeed * goalMode.fraction)

        val latency = round1(sleepLatencyMinutes.coerceIn(MIN_SLEEP_LATENCY_MIN, MAX_SLEEP_LATENCY_MIN))
        val efficiency = sleepEfficiency.coerceIn(MIN_SLEEP_EFFICIENCY, MAX_SLEEP_EFFICIENCY)
        val timeInBed = round1((targetSleep / efficiency) + latency)

        val wakeMin = wrapMinuteOfDay(wakeMinuteOfDay)
        val bedMin = wrapMinuteOfDay(wakeMin - roundHalfAwayFromZero(timeInBed).toInt())
        val leadMin = roundHalfAwayFromZero(windDownLeadMinutes.coerceAtLeast(0.0)).toInt()
        val windDown = wrapMinuteOfDay(bedMin - leadMin)

        return SleepPlan(
            goalMode = goalMode,
            baselineNeedMinutes = baseline,
            strainAdjustmentMinutes = strainAdj,
            repayableDebtMinutes = debt,
            napCreditMinutes = napCredit,
            totalNeedMinutes = totalNeed,
            targetSleepMinutes = targetSleep,
            sleepLatencyMinutes = latency,
            sleepEfficiency = efficiency,
            timeInBedMinutes = timeInBed,
            recommendedBedtimeMin = bedMin,
            recommendedWakeMin = wakeMin,
            windDownMin = windDown,
        )
    }

    // ── Dynamic Smart Wake Evaluator ──

    /**
     * Evaluate whether an overnight smart alarm should wait, trigger immediately, or fall back
     * to the exact firmware wake ceiling.
     *
     * Matches Swift `SleepPlannerEngine.evaluateSmartWake` value-for-value.
     */
    fun evaluateSmartWake(
        currentMinuteOfDay: Int,
        accumulatedSleepMinutes: Double,
        targetSleepMinutes: Double,
        currentStage: SmartWakeStage,
        provisionalRecovery: Double?,
        mode: SmartWakeMode,
        scheduledWakeMin: Int? = null,
    ): SmartWakeDecision {
        val current = wrapMinuteOfDay(currentMinuteOfDay)
        val slept = accumulatedSleepMinutes.coerceAtLeast(0.0)
        val target = targetSleepMinutes.coerceAtLeast(0.0)

        return when (mode) {
            is SmartWakeMode.ExactTime -> {
                val wake = scheduledWakeMin ?: return SmartWakeDecision.Wait
                if (isAtOrPastCeiling(current = current, ceiling = wake)) {
                    SmartWakeDecision.FallbackExactTime
                } else {
                    SmartWakeDecision.Wait
                }
            }

            is SmartWakeMode.SleepGoalMet -> {
                val earliest = wrapMinuteOfDay(mode.earliestMin)
                val latest = wrapMinuteOfDay(mode.latestMin)
                if (isAtOrPastCeiling(current = current, ceiling = latest)) {
                    return SmartWakeDecision.FallbackExactTime
                }
                if (isInsideWindow(current = current, earliest = earliest, latest = latest) &&
                    target > 0.0 && slept >= target
                ) {
                    SmartWakeDecision.TriggerNow("Sleep goal reached")
                } else {
                    SmartWakeDecision.Wait
                }
            }

            is SmartWakeMode.LightSleepWindow -> {
                val latest = wrapMinuteOfDay(mode.latestMin)
                val span = mode.windowMinutes.coerceIn(0, MAX_LIGHT_SLEEP_WINDOW_MIN)
                val earliest = wrapMinuteOfDay(latest - span)
                if (isAtOrPastCeiling(current = current, ceiling = latest)) {
                    return SmartWakeDecision.FallbackExactTime
                }
                if (isInsideWindow(current = current, earliest = earliest, latest = latest) &&
                    (currentStage == SmartWakeStage.LIGHT || currentStage == SmartWakeStage.AWAKE)
                ) {
                    val stageLabel = if (currentStage == SmartWakeStage.AWAKE) "Awake" else "Light sleep"
                    SmartWakeDecision.TriggerNow("$stageLabel in wake window")
                } else {
                    SmartWakeDecision.Wait
                }
            }

            is SmartWakeMode.InTheGreen -> {
                val earliest = wrapMinuteOfDay(mode.earliestMin)
                val latest = wrapMinuteOfDay(mode.latestMin)
                val goal = mode.targetRecovery.coerceIn(0.0, 100.0)
                if (isAtOrPastCeiling(current = current, ceiling = latest)) {
                    return SmartWakeDecision.FallbackExactTime
                }
                if (isInsideWindow(current = current, earliest = earliest, latest = latest) &&
                    provisionalRecovery != null && provisionalRecovery >= goal
                ) {
                    val pct = roundHalfAwayFromZero(provisionalRecovery).toInt()
                    SmartWakeDecision.TriggerNow("In the green ($pct%)")
                } else {
                    SmartWakeDecision.Wait
                }
            }
        }
    }

    // ── Formatting & Clock Helpers ──

    /** Wrap any integer minute value into `0..<1440`. */
    fun wrapMinuteOfDay(minute: Int): Int {
        val r = minute % MINUTES_PER_DAY
        return if (r < 0) r + MINUTES_PER_DAY else r
    }

    /** Forward circular distance in minutes from [start] to [end] in `0..<1440`. */
    fun forwardMinutes(start: Int, end: Int): Int = wrapMinuteOfDay(end - start)

    /** Format a minute of day as locale-free 24-hour `"HH:MM"`. */
    fun formatClock(minuteOfDay: Int): String {
        val m = wrapMinuteOfDay(minuteOfDay)
        val hh = (m / 60).toString().padStart(2, '0')
        val mm = (m % 60).toString().padStart(2, '0')
        return "$hh:$mm"
    }

    /** Format a duration in minutes as `"Xh Ym"` (or `"Ym"` if under one hour). */
    fun formatDuration(minutes: Double): String {
        val total = roundHalfAwayFromZero(minutes).toInt().coerceAtLeast(0)
        val h = total / 60
        val m = total % 60
        return when {
            h == 0 -> "${m}m"
            m == 0 -> "${h}h"
            else -> "${h}h ${m}m"
        }
    }

    // ── Internal helpers ──

    internal fun isAtOrPastCeiling(current: Int, ceiling: Int): Boolean =
        forwardMinutes(start = wrapMinuteOfDay(ceiling), end = wrapMinuteOfDay(current)) < POST_LATEST_GRACE_MIN

    internal fun isInsideWindow(current: Int, earliest: Int, latest: Int): Boolean {
        val span = forwardMinutes(start = earliest, end = latest)
        if (span <= 0) return false
        val elapsed = forwardMinutes(start = earliest, end = current)
        return elapsed < span
    }

    /** Round half-away-from-zero to match Swift `Double.rounded(.toNearestOrAwayFromZero)`. */
    internal fun roundHalfAwayFromZero(v: Double): Double =
        if (v < 0.0) ceil(v - 0.5) else floor(v + 0.5)

    /** Round to 1 decimal place using half-away-from-zero semantics. */
    internal fun round1(v: Double): Double = roundHalfAwayFromZero(v * 10.0) / 10.0
}
