package com.noop.analytics

import kotlin.math.abs
import kotlin.math.ceil
import kotlin.math.floor
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/*
 * Spo2Estimator.kt — experimental on-device Beer-Lambert AC/DC ratio-of-ratios SpO2 estimator.
 *
 * Value-for-value Kotlin parity twin of StrandAnalytics/Spo2Estimator.swift.
 * NO clinical validation, NO device I/O, and NO claim that raw optical channels on any strap are
 * wavelength-calibrated (see docs/WHOOP_PARITY_PLAN.md §1.3).
 */
object Spo2Estimator {

    /** Hard output clamp bounds (% SpO2). */
    const val MIN_SPO2_PCT: Double = 70.0
    const val MAX_SPO2_PCT: Double = 100.0

    /** One dual-wavelength PPG observation with optional motion magnitude sample for stillness gating. */
    data class Sample(
        val ts: Double,
        val red: Double,
        val ir: Double,
        val motionMagnitude: Double? = null,
    )

    /** How the pulsatile AC component is measured inside a mean-centered window. */
    enum class AcMethod {
        RMS,
        PEAK_TO_PEAK,
    }

    /** Empirical Beer-Lambert quadratic calibration: `SpO2 = a - b*R - c*R^2`. */
    data class Calibration(
        val a: Double,
        val b: Double,
        val c: Double,
    ) {
        /** Apply the quadratic curve and clamp to `[MIN_SPO2_PCT, MAX_SPO2_PCT]`. */
        fun estimate(ratio: Double): Double {
            val raw = a - b * ratio - c * ratio * ratio
            return min(max(raw, MIN_SPO2_PCT), MAX_SPO2_PCT)
        }

        companion object {
            /**
             * Experimental default curve inspired by textbook Red/IR reflectance oximetry
             * (R ≈ 0.50 → ~98%, R ≈ 0.63 → ~95%, R ≈ 0.82 → ~90%). NOT clinically calibrated.
             */
            val EXPERIMENTAL_DEFAULT = Calibration(a = 110.0, b = 22.0, c = 3.0)
        }
    }

    /** Tuning and gating parameters for window evaluation and nightly aggregation. */
    class Config(
        windowSize: Int = 128,
        windowStride: Int = 64,
        minValidSamples: Int = 32,
        val maxMotionMagnitude: Double = 0.15,
        val minDc: Double = 100.0,
        val saturationThreshold: Double = 260_000.0,
        val minPerfusionIndex: Double = 0.002,
        val minRatio: Double = 0.3,
        val maxRatio: Double = 2.0,
        minValidWindowsForNight: Int = 3,
        val maxIqrForGoodQuality: Double = 3.0,
        val acMethod: AcMethod = AcMethod.RMS,
        val calibration: Calibration = Calibration.EXPERIMENTAL_DEFAULT,
    ) {
        val windowSize: Int = max(windowSize, 4)
        val windowStride: Int = max(windowStride, 1)
        val minValidSamples: Int = min(max(minValidSamples, 4), this.windowSize)
        val minValidWindowsForNight: Int = max(minValidWindowsForNight, 1)
    }

    /** Reason a single window was excluded from the nightly aggregate. */
    enum class WindowRejection {
        INSUFFICIENT_SAMPLES,
        NON_FINITE,
        HIGH_MOTION,
        SATURATED,
        LOW_DC,
        LOW_PERFUSION,
        RATIO_OUT_OF_RANGE,
    }

    /** Diagnostic + derived output for a single PPG window. */
    data class WindowResult(
        val startTs: Double,
        val endTs: Double,
        val acRed: Double = 0.0,
        val dcRed: Double = 0.0,
        val acIr: Double = 0.0,
        val dcIr: Double = 0.0,
        val perfusionIndex: Double = 0.0,
        val ratioOfRatios: Double = 0.0,
        val spo2Pct: Double = 0.0,
        val rejection: WindowRejection?,
    ) {
        val isValid: Boolean get() = rejection == null
    }

    /** Night-level quality label — every case is explicitly experimental. */
    enum class QualityFlag {
        EXPERIMENTAL_INSUFFICIENT_DATA,
        EXPERIMENTAL_LOW_CONSISTENCY,
        EXPERIMENTAL_MODERATE,
        EXPERIMENTAL_GOOD,
    }

    /** Aggregated nightly SpO2 summary over all evaluated windows. */
    data class NightSummary(
        val medianPct: Double?,
        val iqrPct: Double?,
        val validWindowCount: Int,
        val rejectedWindowCount: Int,
        val rejectionCounts: Map<WindowRejection, Int>,
        val medianPerfusionIndex: Double?,
        val medianRatio: Double?,
        val quality: QualityFlag,
        val isExperimental: Boolean = true,
        val windows: List<WindowResult>,
    )

    /** Evaluate a single window of `(ts, red, ir, motionMagnitude?)` samples. */
    fun evaluateWindow(samples: List<Sample>, config: Config = Config()): WindowResult {
        val startTs = samples.firstOrNull()?.ts ?: 0.0
        val endTs = samples.lastOrNull()?.ts ?: startTs

        if (samples.size < config.minValidSamples) {
            return WindowResult(startTs = startTs, endTs = endTs, rejection = WindowRejection.INSUFFICIENT_SAMPLES)
        }

        var sumRed = 0.0
        var sumIr = 0.0
        for (s in samples) {
            if (!s.ts.isFinite() || !s.red.isFinite() || !s.ir.isFinite()) {
                return WindowResult(startTs = startTs, endTs = endTs, rejection = WindowRejection.NON_FINITE)
            }
            val m = s.motionMagnitude
            if (m != null) {
                if (!m.isFinite()) {
                    return WindowResult(startTs = startTs, endTs = endTs, rejection = WindowRejection.NON_FINITE)
                }
                if (abs(m) > config.maxMotionMagnitude) {
                    return WindowResult(startTs = startTs, endTs = endTs, rejection = WindowRejection.HIGH_MOTION)
                }
            }
            if (s.red >= config.saturationThreshold || s.ir >= config.saturationThreshold) {
                return WindowResult(startTs = startTs, endTs = endTs, rejection = WindowRejection.SATURATED)
            }
            sumRed += s.red
            sumIr += s.ir
        }

        val n = samples.size.toDouble()
        val dcRed = sumRed / n
        val dcIr = sumIr / n

        if (dcRed < config.minDc || dcIr < config.minDc) {
            return WindowResult(
                startTs = startTs,
                endTs = endTs,
                dcRed = dcRed,
                dcIr = dcIr,
                rejection = WindowRejection.LOW_DC,
            )
        }

        val acRed = computeAc(samples, mean = dcRed, method = config.acMethod, isRed = true)
        val acIr = computeAc(samples, mean = dcIr, method = config.acMethod, isRed = false)

        val piRed = acRed / dcRed
        val piIr = acIr / dcIr

        if (!piIr.isFinite() || !piRed.isFinite() || piIr < config.minPerfusionIndex || piRed <= 0.0) {
            return WindowResult(
                startTs = startTs,
                endTs = endTs,
                acRed = acRed,
                dcRed = dcRed,
                acIr = acIr,
                dcIr = dcIr,
                perfusionIndex = if (piIr.isFinite()) piIr else 0.0,
                rejection = WindowRejection.LOW_PERFUSION,
            )
        }

        val ratio = piRed / piIr
        if (!ratio.isFinite() || ratio < config.minRatio || ratio > config.maxRatio) {
            return WindowResult(
                startTs = startTs,
                endTs = endTs,
                acRed = acRed,
                dcRed = dcRed,
                acIr = acIr,
                dcIr = dcIr,
                perfusionIndex = piIr,
                ratioOfRatios = if (ratio.isFinite()) ratio else 0.0,
                rejection = WindowRejection.RATIO_OUT_OF_RANGE,
            )
        }

        val spo2 = config.calibration.estimate(ratio)
        return WindowResult(
            startTs = startTs,
            endTs = endTs,
            acRed = acRed,
            dcRed = dcRed,
            acIr = acIr,
            dcIr = dcIr,
            perfusionIndex = piIr,
            ratioOfRatios = ratio,
            spo2Pct = spo2,
            rejection = null,
        )
    }

    /** Slide a window over `samples` and return nightly median, IQR, valid window count, and quality flag. */
    fun estimateNight(samples: List<Sample>, config: Config = Config()): NightSummary {
        val windows = ArrayList<WindowResult>()
        if (samples.size >= config.windowSize) {
            var start = 0
            while (start + config.windowSize <= samples.size) {
                windows.add(evaluateWindow(samples.subList(start, start + config.windowSize), config))
                start += config.windowStride
            }
        } else if (samples.isNotEmpty()) {
            windows.add(evaluateWindow(samples, config))
        }

        val validSpo2 = ArrayList<Double>()
        val validPi = ArrayList<Double>()
        val validRatio = ArrayList<Double>()
        val rejectionCounts = LinkedHashMap<WindowRejection, Int>()
        var rejectedCount = 0

        for (w in windows) {
            val reason = w.rejection
            if (reason != null) {
                rejectedCount += 1
                rejectionCounts[reason] = (rejectionCounts[reason] ?: 0) + 1
            } else {
                validSpo2.add(w.spo2Pct)
                validPi.add(w.perfusionIndex)
                validRatio.add(w.ratioOfRatios)
            }
        }

        if (validSpo2.isEmpty()) {
            return NightSummary(
                medianPct = null,
                iqrPct = null,
                validWindowCount = 0,
                rejectedWindowCount = rejectedCount,
                rejectionCounts = rejectionCounts,
                medianPerfusionIndex = null,
                medianRatio = null,
                quality = QualityFlag.EXPERIMENTAL_INSUFFICIENT_DATA,
                isExperimental = true,
                windows = windows,
            )
        }

        val sortedSpo2 = validSpo2.sorted()
        val medianPct = quantile(sortedSpo2, 0.5)
        val q1 = quantile(sortedSpo2, 0.25)
        val q3 = quantile(sortedSpo2, 0.75)
        val iqrPct = q3 - q1

        val medianPi = quantile(validPi.sorted(), 0.5)
        val medianR = quantile(validRatio.sorted(), 0.5)

        val quality = classifyQuality(
            validCount = validSpo2.size,
            rejectedCount = rejectedCount,
            iqrPct = iqrPct,
            config = config,
        )

        return NightSummary(
            medianPct = medianPct,
            iqrPct = iqrPct,
            validWindowCount = validSpo2.size,
            rejectedWindowCount = rejectedCount,
            rejectionCounts = rejectionCounts,
            medianPerfusionIndex = medianPi,
            medianRatio = medianR,
            quality = quality,
            isExperimental = true,
            windows = windows,
        )
    }

    /** Solve `a - b*R - c*R^2 = targetPct` for the positive physiological root `R`. */
    fun ratioForTargetSpo2(
        targetPct: Double,
        calibration: Calibration = Calibration.EXPERIMENTAL_DEFAULT,
    ): Double? {
        if (calibration.c == 0.0) {
            if (calibration.b == 0.0) return null
            val r = (calibration.a - targetPct) / calibration.b
            return if (r > 0.0 && r.isFinite()) r else null
        }
        val disc = calibration.b * calibration.b - 4.0 * calibration.c * (targetPct - calibration.a)
        if (disc < 0.0) return null
        val sqrtDisc = sqrt(disc)
        val r1 = (-calibration.b + sqrtDisc) / (2.0 * calibration.c)
        val r2 = (-calibration.b - sqrtDisc) / (2.0 * calibration.c)
        return listOf(r1, r2).filter { it > 0.0 && it.isFinite() }.minOrNull()
    }

    private fun computeAc(
        samples: List<Sample>,
        mean: Double,
        method: AcMethod,
        isRed: Boolean,
    ): Double = when (method) {
        AcMethod.RMS -> {
            var sumSq = 0.0
            for (s in samples) {
                val d = (if (isRed) s.red else s.ir) - mean
                sumSq += d * d
            }
            sqrt(sumSq / samples.size.toDouble())
        }
        AcMethod.PEAK_TO_PEAK -> {
            var lo = Double.POSITIVE_INFINITY
            var hi = Double.NEGATIVE_INFINITY
            for (s in samples) {
                val d = (if (isRed) s.red else s.ir) - mean
                if (d < lo) lo = d
                if (d > hi) hi = d
            }
            hi - lo
        }
    }

    /** Type-7 linear-interpolated quantile on a pre-sorted, non-empty list (`p` in `0.0..1.0`). */
    internal fun quantile(sorted: List<Double>, p: Double): Double {
        if (sorted.isEmpty()) return 0.0
        if (sorted.size == 1) return sorted[0]
        val clampedP = p.coerceIn(0.0, 1.0)
        val index = clampedP * (sorted.size - 1).toDouble()
        val lower = floor(index).toInt()
        val upper = ceil(index).toInt()
        if (lower == upper) return sorted[lower]
        val weight = index - lower.toDouble()
        return sorted[lower] + (sorted[upper] - sorted[lower]) * weight
    }

    private fun classifyQuality(
        validCount: Int,
        rejectedCount: Int,
        iqrPct: Double,
        config: Config,
    ): QualityFlag {
        if (validCount < config.minValidWindowsForNight) {
            return QualityFlag.EXPERIMENTAL_INSUFFICIENT_DATA
        }
        if (iqrPct > config.maxIqrForGoodQuality) {
            return QualityFlag.EXPERIMENTAL_LOW_CONSISTENCY
        }
        val total = validCount + rejectedCount
        val validFraction = if (total > 0) validCount.toDouble() / total.toDouble() else 0.0
        return if (validFraction >= 0.6 && iqrPct <= config.maxIqrForGoodQuality * 0.5) {
            QualityFlag.EXPERIMENTAL_GOOD
        } else {
            QualityFlag.EXPERIMENTAL_MODERATE
        }
    }
}
