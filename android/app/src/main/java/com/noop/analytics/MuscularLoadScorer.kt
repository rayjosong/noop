package com.noop.analytics

import com.noop.data.LiftMuscle
import com.noop.protocol.RawImuSample
import kotlin.math.max
import kotlin.math.min
import kotlin.math.pow
import kotlin.math.round
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * MuscularLoadScorer.kt — IMU-assisted muscular load, blended strain & progression helpers.
 *
 * Value-for-value Kotlin parity twin of `StrandAnalytics.MuscularLoadScorer`.
 * Complements [LiftMetrics] (manual arithmetic) and [StrainScorer] (cardiovascular HR load) with:
 *   1. Mechanical tonnage, bodyweight-normalized load, and RPE intensity scaling.
 *   2. IMU kinematic load from raw 6-axis strap accelerometer/gyroscope samples.
 *   3. Muscular Strain on NOOP's 0–100 Effort axis and WHOOP's 0–21 axis using the exact same
 *      logarithmic curve as [StrainScorer.trimpToStrain].
 *   4. Blended Cardiovascular + Muscular Strain computed additively in pre-log TRIMP space.
 *   5. Strength Progression helpers: Epley & Brzycki 1RM estimates, PR detection, and fractional
 *      weekly set volume per [LiftMuscle].
 *
 * PURE, deterministic, offline.
 */
object MuscularLoadScorer {

    // ---- Constants ----

    /** Log-map denominator for muscular load, matching [StrainScorer.strainDenominator]. */
    const val muscularLoadDenominator: Double = StrainScorer.strainDenominator

    /** Default RPE intensity multiplier applied when a working set has no RPE rating. */
    const val defaultRpeFactor: Double = 0.75

    /** Base intercept and slope for `rpeFactor = 0.40 + 0.06 * clamp(rpe, 1, 10)`. */
    const val rpeFactorBase: Double = 0.40
    const val rpeFactorSlope: Double = 0.06

    /** Conversion factor from bodyweight-normalized, RPE-weighted reps into pre-log load units. */
    const val mechanicalToLoadScale: Double = 1.0

    /** Conversion factor from IMU kinematic load index into pre-log load units. */
    const val imuToLoadScale: Double = 0.25

    /** Minimum dynamic acceleration (g) required to register a rep peak. */
    const val minRepPeakAccelG: Double = 0.15

    /** Hysteresis fraction of [minRepPeakAccelG] below which the detector re-arms for the next rep. */
    const val repRearmFraction: Double = 0.30

    /** Minimum time between consecutive detected rep peaks (seconds). */
    const val minRepSeparationSec: Double = 0.65

    /** Minimum number of IMU samples required for kinematic analysis. */
    const val minImuSamples: Int = 4

    /** Maximum rep count accepted by both Epley and Brzycki 1RM formulas. */
    const val oneRepMaxRepCeiling: Int = LiftMetrics.oneRepMaxRepCeiling

    /** Default fraction of bodyweight moved for bodyweight exercises. */
    const val defaultBodyweightFactor: Double = 0.70

    // ---- Input / Output Types ----

    data class SetInput(
        val exercise: String,
        val reps: Int,
        val weightKg: Double = 0.0,
        val rpe: Double? = null,
        val isWarmup: Boolean = false,
        val isBodyweight: Boolean = false,
        val bodyweightFactor: Double = defaultBodyweightFactor,
        val primaryMuscle: LiftMuscle? = null,
        val secondaryMuscles: List<LiftMuscle> = emptyList(),
        val durationSec: Double? = null,
        val imuSamples: List<RawImuSample> = emptyList(),
        val imuSampleRateHz: Int = 100,
    )

    data class MechanicalLoadResult(
        val tonnageKg: Double,
        val externalTonnageKg: Double,
        val bodyweightNormalizedLoad: Double,
        val meanRpeIntensityFactor: Double,
        val relativeLoadScore: Double,
        val workingSets: Int,
        val totalReps: Int,
    )

    data class ImuKinematicLoad(
        val sampleCount: Int,
        val durationSec: Double,
        val rmsAccelG: Double,
        val concentricImpulseGs: Double,
        val estimatedReps: Int,
        val velocityLossProxy: Double,
        val kinematicLoad: Double,
    ) {
        companion object {
            val EMPTY = ImuKinematicLoad(
                sampleCount = 0,
                durationSec = 0.0,
                rmsAccelG = 0.0,
                concentricImpulseGs = 0.0,
                estimatedReps = 0,
                velocityLossProxy = 0.0,
                kinematicLoad = 0.0,
            )
        }
    }

    data class MuscularStrainScore(
        val muscularEffort: Double,
        val whoopMuscularStrain: Double,
        val rawLoadUnits: Double,
        val mechanicalLoad: MechanicalLoadResult,
        val imuLoad: ImuKinematicLoad,
    )

    data class BlendedStrainResult(
        val cardioEffort: Double,
        val muscularEffort: Double,
        val blendedEffort: Double,
        val whoopBlendedStrain: Double,
        val cardioShare: Double,
        val muscularShare: Double,
    )

    data class HistoricalLiftEntry(
        val exercise: String,
        val ts: Long,
        val weightKg: Double,
        val reps: Int,
        val isWarmup: Boolean = false,
    )

    data class PerformanceRecord(
        val exercise: String,
        val ts: Long,
        val weightKg: Double,
        val reps: Int,
        val estimatedOneRepMaxKg: Double?,
        val setVolumeKg: Double,
        val isWeightPR: Boolean,
        val isOneRepMaxPR: Boolean,
        val isVolumePR: Boolean,
    )

    data class WeeklySetEntry(
        val ts: Long,
        val primaryMuscle: LiftMuscle?,
        val secondaryMuscles: List<LiftMuscle> = emptyList(),
        val isWarmup: Boolean = false,
        val reps: Int? = null,
    )

    // ---- Scale Helpers ----

    /** Convert a 0–100 Effort value to WHOOP's 0–21 Strain axis, rounded to 2 dp. */
    fun whoopStrainValue(effort: Double): Double {
        val clamped = min(max(effort, 0.0), StrainScorer.maxStrain)
        val scaled = clamped * (StrainScorer.whoopMaxStrain / StrainScorer.maxStrain)
        return round2(scaled)
    }

    /** Map RPE (1–10) to a monotonic intensity multiplier in [0.46, 1.00]. */
    fun rpeIntensityFactor(rpe: Double?): Double {
        if (rpe == null || !rpe.isFinite()) return defaultRpeFactor
        val clamped = min(max(rpe, 1.0), 10.0)
        return rpeFactorBase + rpeFactorSlope * clamped
    }

    // ---- 1. Mechanical Tonnage & Relative Intensity ----

    fun mechanicalLoad(sets: List<SetInput>, bodyweightKg: Double): MechanicalLoadResult {
        val validBw = if (bodyweightKg > 0.0 && bodyweightKg.isFinite()) bodyweightKg else 0.0
        var tonnage = 0.0
        var externalTonnage = 0.0
        var relativeScore = 0.0
        var factorSum = 0.0
        var workingSets = 0
        var totalReps = 0

        for (s in sets) {
            if (s.isWarmup || s.reps <= 0) continue
            val extWeight = max(0.0, if (s.weightKg.isFinite()) s.weightKg else 0.0)
            val bwFactor = min(
                max(if (s.bodyweightFactor.isFinite()) s.bodyweightFactor else defaultBodyweightFactor, 0.0),
                1.5,
            )
            val effectiveWeight = if (s.isBodyweight) extWeight + validBw * bwFactor else extWeight
            if (effectiveWeight <= 0.0) continue

            val repsDouble = s.reps.toDouble()
            val rpeFactor = rpeIntensityFactor(s.rpe)
            val setTonnage = effectiveWeight * repsDouble

            tonnage += setTonnage
            externalTonnage += extWeight * repsDouble
            factorSum += rpeFactor
            workingSets += 1
            totalReps += s.reps

            relativeScore += if (validBw > 0.0) {
                (setTonnage / validBw) * rpeFactor
            } else {
                (setTonnage / 75.0) * rpeFactor
            }
        }

        val bwNormalized = if (validBw > 0.0) tonnage / validBw else 0.0
        val meanFactor = if (workingSets > 0) factorSum / workingSets.toDouble() else 0.0

        return MechanicalLoadResult(
            tonnageKg = round2(tonnage),
            externalTonnageKg = round2(externalTonnage),
            bodyweightNormalizedLoad = round2(bwNormalized),
            meanRpeIntensityFactor = round4(meanFactor),
            relativeLoadScore = round2(relativeScore),
            workingSets = workingSets,
            totalReps = totalReps,
        )
    }

    // ---- 2. IMU Kinematic Load ----

    fun imuKinematicLoad(samples: List<RawImuSample>, sampleRateHz: Int): ImuKinematicLoad {
        val n = samples.size
        if (n < minImuSamples || sampleRateHz <= 0) return ImuKinematicLoad.EMPTY

        val dt = 1.0 / sampleRateHz.toDouble()
        val durationSec = n.toDouble() * dt

        val amag = DoubleArray(n)
        var sumMag = 0.0
        for (i in 0 until n) {
            val s = samples[i]
            val m = sqrt(s.ax * s.ax + s.ay * s.ay + s.az * s.az)
            amag[i] = m
            sumMag += m
        }
        val meanMag = sumMag / n.toDouble()

        val ac = DoubleArray(n)
        var sumSq = 0.0
        for (i in 0 until n) {
            val d = amag[i] - meanMag
            ac[i] = d
            sumSq += d * d
        }
        val rmsAccelG = sqrt(sumSq / n.toDouble())

        val win = max(1, min(9, sampleRateHz / 20))
        val smoothed = DoubleArray(n)
        if (win <= 1) {
            ac.copyInto(smoothed)
        } else {
            val half = win / 2
            for (i in 0 until n) {
                val lo = max(0, i - half)
                val hi = min(n - 1, i + half)
                var acc = 0.0
                for (j in lo..hi) acc += ac[j]
                smoothed[i] = acc / (hi - lo + 1).toDouble()
            }
        }

        val impulseThreshold = minRepPeakAccelG * 0.25
        var concentricImpulse = 0.0
        for (v in smoothed) {
            if (v > impulseThreshold) {
                concentricImpulse += (v - impulseThreshold) * dt
            }
        }

        val minSepSamples = max(1, (minRepSeparationSec * sampleRateHz.toDouble()).roundToInt())
        val rearmThreshold = minRepPeakAccelG * repRearmFraction
        val repPeaks = ArrayList<Double>()
        var armed = true
        var inPeak = false
        var currentPeakVal = 0.0
        var currentPeakIdx = 0
        var lastAcceptedIdx = -minSepSamples - 1

        for (i in 0 until n) {
            val v = smoothed[i]
            if (armed) {
                if (v >= minRepPeakAccelG) {
                    if (!inPeak) {
                        inPeak = true
                        currentPeakVal = v
                        currentPeakIdx = i
                    } else if (v > currentPeakVal) {
                        currentPeakVal = v
                        currentPeakIdx = i
                    }
                } else if (inPeak && v <= rearmThreshold) {
                    if (currentPeakIdx - lastAcceptedIdx >= minSepSamples) {
                        repPeaks.add(currentPeakVal)
                        lastAcceptedIdx = currentPeakIdx
                    }
                    inPeak = false
                    armed = false
                }
            }
            if (v <= rearmThreshold) {
                armed = true
            }
        }
        if (inPeak && (currentPeakIdx - lastAcceptedIdx >= minSepSamples)) {
            repPeaks.add(currentPeakVal)
        }

        val velocityLoss = if (repPeaks.size >= 2) {
            val k = max(1, repPeaks.size / 3)
            var earlySum = 0.0
            for (i in 0 until k) earlySum += repPeaks[i]
            val earlyMean = earlySum / k.toDouble()

            var lateSum = 0.0
            for (i in (repPeaks.size - k) until repPeaks.size) lateSum += repPeaks[i]
            val lateMean = lateSum / k.toDouble()

            if (earlyMean > 0.0) {
                min(max((earlyMean - lateMean) / earlyMean, 0.0), 1.0)
            } else {
                0.0
            }
        } else {
            0.0
        }

        val kinematicLoad = (concentricImpulse * 10.0) + (rmsAccelG * durationSec * 2.0)

        return ImuKinematicLoad(
            sampleCount = n,
            durationSec = round2(durationSec),
            rmsAccelG = round4(rmsAccelG),
            concentricImpulseGs = round4(concentricImpulse),
            estimatedReps = repPeaks.size,
            velocityLossProxy = round4(velocityLoss),
            kinematicLoad = round4(kinematicLoad),
        )
    }

    fun aggregateImuLoad(sets: List<SetInput>): ImuKinematicLoad {
        var totalSamples = 0
        var totalDuration = 0.0
        var weightedRmsSq = 0.0
        var totalImpulse = 0.0
        var totalReps = 0
        var lossWeightedSum = 0.0
        var lossWeightTotal = 0.0
        var totalKinematic = 0.0

        for (s in sets) {
            if (s.isWarmup) continue
            val load = imuKinematicLoad(s.imuSamples, s.imuSampleRateHz)
            if (load.sampleCount <= 0) continue
            totalSamples += load.sampleCount
            totalDuration += load.durationSec
            weightedRmsSq += load.rmsAccelG * load.rmsAccelG * load.sampleCount.toDouble()
            totalImpulse += load.concentricImpulseGs
            totalReps += load.estimatedReps
            if (load.estimatedReps >= 2) {
                val w = load.estimatedReps.toDouble()
                lossWeightedSum += load.velocityLossProxy * w
                lossWeightTotal += w
            }
            totalKinematic += load.kinematicLoad
        }

        if (totalSamples <= 0) return ImuKinematicLoad.EMPTY
        return ImuKinematicLoad(
            sampleCount = totalSamples,
            durationSec = round2(totalDuration),
            rmsAccelG = round4(sqrt(weightedRmsSq / totalSamples.toDouble())),
            concentricImpulseGs = round4(totalImpulse),
            estimatedReps = totalReps,
            velocityLossProxy = if (lossWeightTotal > 0.0) round4(lossWeightedSum / lossWeightTotal) else 0.0,
            kinematicLoad = round4(totalKinematic),
        )
    }

    // ---- 3. Muscular Strain (0–100 Effort / 0–21 WHOOP) ----

    fun muscularStrain(sets: List<SetInput>, bodyweightKg: Double): MuscularStrainScore {
        val mech = mechanicalLoad(sets, bodyweightKg)
        val imu = aggregateImuLoad(sets)

        val rawLoad = max(0.0, mech.relativeLoadScore * mechanicalToLoadScale + imu.kinematicLoad * imuToLoadScale)
        val effort = min(StrainScorer.maxStrain, StrainScorer.trimpToStrain(rawLoad, muscularLoadDenominator))
        val whoop = whoopStrainValue(effort)

        return MuscularStrainScore(
            muscularEffort = round2(effort),
            whoopMuscularStrain = whoop,
            rawLoadUnits = round2(rawLoad),
            mechanicalLoad = mech,
            imuLoad = imu,
        )
    }

    // ---- 4. Blended Cardiovascular + Muscular Strain ----

    fun effortToLoadUnits(effort: Double, denominator: Double = StrainScorer.strainDenominator): Double {
        val clamped = min(max(if (effort.isFinite()) effort else 0.0, 0.0), StrainScorer.maxStrain)
        if (clamped <= 0.0 || denominator <= 1.0) return 0.0
        return denominator.pow(clamped / StrainScorer.maxStrain) - 1.0
    }

    fun blendedStrain(cardioEffort: Double, muscularEffort: Double): BlendedStrainResult {
        val c = min(max(if (cardioEffort.isFinite()) cardioEffort else 0.0, 0.0), StrainScorer.maxStrain)
        val m = min(max(if (muscularEffort.isFinite()) muscularEffort else 0.0, 0.0), StrainScorer.maxStrain)

        val cUnits = effortToLoadUnits(c)
        val mUnits = effortToLoadUnits(m)
        val totalUnits = cUnits + mUnits

        val blended = min(
            StrainScorer.maxStrain,
            StrainScorer.trimpToStrain(totalUnits, StrainScorer.strainDenominator),
        )
        val cardioShare = if (totalUnits > 0.0) round4(cUnits / totalUnits) else 0.0
        val muscularShare = if (totalUnits > 0.0) round4(mUnits / totalUnits) else 0.0

        return BlendedStrainResult(
            cardioEffort = round2(c),
            muscularEffort = round2(m),
            blendedEffort = round2(blended),
            whoopBlendedStrain = whoopStrainValue(blended),
            cardioShare = cardioShare,
            muscularShare = muscularShare,
        )
    }

    // ---- 5. Strength Progression Helpers ----

    fun estimatedOneRepMaxEpley(weightKg: Double, reps: Int): Double? {
        if (weightKg <= 0.0 || !weightKg.isFinite() || reps <= 0 || reps > oneRepMaxRepCeiling) return null
        if (reps <= 1) return weightKg
        return weightKg * (1.0 + reps.toDouble() / 30.0)
    }

    fun estimatedOneRepMaxBrzycki(weightKg: Double, reps: Int): Double? {
        if (weightKg <= 0.0 || !weightKg.isFinite() || reps <= 0 || reps > oneRepMaxRepCeiling) return null
        if (reps <= 1) return weightKg
        return weightKg * (36.0 / (37.0 - reps.toDouble()))
    }

    fun detectPersonalRecords(entries: List<HistoricalLiftEntry>): List<PerformanceRecord> {
        val sorted = entries
            .filter { !it.isWarmup && it.weightKg > 0.0 && it.weightKg.isFinite() && it.reps > 0 }
            .sortedWith(compareBy({ it.ts }, { it.exercise.lowercase() }))

        val bestWeight = HashMap<String, Double>()
        val best1RM = HashMap<String, Double>()
        val bestVolume = HashMap<String, Double>()
        val records = ArrayList<PerformanceRecord>()

        for (e in sorted) {
            val trimmed = e.exercise.trim()
            if (trimmed.isEmpty()) continue
            val key = trimmed.lowercase()
            val setVol = e.weightKg * e.reps.toDouble()
            val e1rm = estimatedOneRepMaxEpley(e.weightKg, e.reps)

            val prevWeight = bestWeight[key]
            val prev1RM = best1RM[key]
            val prevVolume = bestVolume[key]

            val isWeightPR = prevWeight == null || e.weightKg > prevWeight
            val is1RMPR = if (e1rm != null) (prev1RM == null || e1rm > prev1RM) else false
            val isVolumePR = prevVolume == null || setVol > prevVolume

            if (isWeightPR) bestWeight[key] = e.weightKg
            if (is1RMPR && e1rm != null) best1RM[key] = e1rm
            if (isVolumePR) bestVolume[key] = setVol

            if (isWeightPR || is1RMPR || isVolumePR) {
                records.add(
                    PerformanceRecord(
                        exercise = trimmed,
                        ts = e.ts,
                        weightKg = e.weightKg,
                        reps = e.reps,
                        estimatedOneRepMaxKg = e1rm?.let { round2(it) },
                        setVolumeKg = round2(setVol),
                        isWeightPR = isWeightPR,
                        isOneRepMaxPR = is1RMPR,
                        isVolumePR = isVolumePR,
                    ),
                )
            }
        }
        return records
    }

    fun weeklyMuscleVolume(
        entries: List<WeeklySetEntry>,
        windowStartTs: Long? = null,
        windowEndTs: Long? = null,
    ): Map<LiftMuscle, Double> {
        val counts = LinkedHashMap<LiftMuscle, Double>()
        for (e in entries) {
            if (e.isWarmup || !LiftMetrics.isPerformed(e.reps)) continue
            if (windowStartTs != null && e.ts < windowStartTs) continue
            if (windowEndTs != null && e.ts > windowEndTs) continue

            val seenSecondary = HashSet<LiftMuscle>()
            e.primaryMuscle?.let { primary ->
                counts[primary] = (counts[primary] ?: 0.0) + LiftMuscle.directSetCredit
                seenSecondary.add(primary)
            }
            for (m in e.secondaryMuscles) {
                if (seenSecondary.add(m)) {
                    counts[m] = (counts[m] ?: 0.0) + LiftMuscle.indirectSetCredit
                }
            }
        }
        return counts
    }

    // ---- Rounding Helpers ----

    private fun round2(value: Double): Double = round(value * 100.0) / 100.0
    private fun round4(value: Double): Double = round(value * 10_000.0) / 10_000.0
}
