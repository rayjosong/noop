package com.noop.analytics

// PaceOfAgingEngine.kt — Phase 3 Healthspan: Body Age, Pace of Aging (0.5x–3.0x), and What-If Simulator.
// Value-for-value mirror of Packages/StrandAnalytics/Sources/StrandAnalytics/PaceOfAgingEngine.swift.
//
// Extends the transparent, published Gompertz all-cause-mortality hazard framework in `VitalityEngine` with:
//   1. Four additional wearable/activity healthspan signals (weekly HR Zone 1–3 min, weekly HR Zone 4–5 min,
//      weekly strength training min, and lean body mass %) alongside the 6 core `VitalityEngine` signals.
//   2. A rolling Pace of Aging multiplier clamped to [0.5, 3.0] (1.0x = aging at chronological pace,
//      < 1.0x = slower than chronological pace, > 1.0x = faster) combining the current 30-day composite
//      hazard state with the 30-day vs. 180-day hazard trend over signals present in both windows.
//   3. An interactive What-If Simulator projecting Body Age and Pace of Aging changes for habit deltas.
//
// STRICT NON-CLINICAL WELLNESS FRAMING:
//   This is an independent, on-device wellness trend estimate — NOT a medical device, clinical biological age,
//   diagnosis, or longevity guarantee.
object PaceOfAgingEngine {

    const val lnHazardPerYear = 0.6931471805599453 / 8.0   // ln(2)/8 ≈ 0.0866
    const val overlapShrink = 0.70
    const val minFactors = 4
    const val bandYears = VitalityEngine.bandYears
    const val minBodyAge = VitalityEngine.minBodyAge
    const val maxBodyAge = VitalityEngine.maxBodyAge
    const val minPaceOfAging = 0.5
    const val maxPaceOfAging = 3.0
    const val vitalityPerYear = 2.5

    private const val paceStateSlopePerYear = 0.045
    private const val paceTrendSlopePerYear = 0.14

    const val wellnessDisclaimer =
        "Wellness estimate only — not a clinical biological age, medical assessment, or diagnosis. " +
            "Derived on-device from population trend estimates with a ±5-year band."

    data class HealthspanInputs(
        val chronoAge: Double,
        val restingHR: Double? = null,
        val vo2max: Double? = null,
        val expectedVO2max: Double? = null,
        val sleepHours: Double? = null,
        val sleepConsistency: Double? = null,
        val rmssd: Double? = null,
        val rmssdNorm: Double? = null,
        val dailySteps: Double? = null,
        val weeklyZone1to3Minutes: Double? = null,
        val weeklyZone4to5Minutes: Double? = null,
        val weeklyStrengthMinutes: Double? = null,
        val leanBodyMassPct: Double? = null,
    ) {
        val vitalityInputs: VitalityEngine.Inputs
            get() = VitalityEngine.Inputs(
                chronoAge = chronoAge,
                restingHR = restingHR,
                vo2max = vo2max,
                expectedVO2max = expectedVO2max,
                sleepHours = sleepHours,
                sleepConsistency = sleepConsistency,
                rmssd = rmssd,
                rmssdNorm = rmssdNorm,
                steps = dailySteps,
            )

        fun applying(delta: WhatIfDelta): HealthspanInputs {
            var next = this
            delta.restingHRDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(restingHR = ((next.restingHR ?: 65.0) + d).coerceIn(30.0, 130.0))
            }
            val exp = next.expectedVO2max
            if (exp != null && exp > 0.0) {
                delta.vo2maxDelta?.takeIf { it != 0.0 }?.let { d ->
                    next = next.copy(vo2max = ((next.vo2max ?: exp) + d).coerceIn(10.0, 95.0))
                }
            }
            delta.sleepHoursDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(sleepHours = ((next.sleepHours ?: 7.5) + d).coerceIn(2.0, 14.0))
            }
            delta.sleepConsistencyDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(sleepConsistency = ((next.sleepConsistency ?: 0.75) + d).coerceIn(0.0, 1.0))
            }
            val norm = next.rmssdNorm
            if (norm != null && norm > 0.0) {
                delta.rmssdDelta?.takeIf { it != 0.0 }?.let { d ->
                    next = next.copy(rmssd = ((next.rmssd ?: norm) + d).coerceIn(5.0, 250.0))
                }
            }
            delta.dailyStepsDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(dailySteps = maxOf(0.0, (next.dailySteps ?: 7000.0) + d))
            }
            delta.weeklyZone1to3MinutesDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(weeklyZone1to3Minutes = ((next.weeklyZone1to3Minutes ?: 0.0) + d).coerceIn(0.0, 1500.0))
            }
            delta.weeklyZone4to5MinutesDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(weeklyZone4to5Minutes = ((next.weeklyZone4to5Minutes ?: 0.0) + d).coerceIn(0.0, 600.0))
            }
            delta.weeklyStrengthMinutesDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(weeklyStrengthMinutes = ((next.weeklyStrengthMinutes ?: 0.0) + d).coerceIn(0.0, 600.0))
            }
            delta.leanBodyMassPctDelta?.takeIf { it != 0.0 }?.let { d ->
                next = next.copy(leanBodyMassPct = ((next.leanBodyMassPct ?: 74.0) + d).coerceIn(40.0, 95.0))
            }
            return next
        }
    }

    data class Contribution(
        val key: String,
        val label: String,
        val lnHazard: Double,
        val yearsImpact: Double,
    )

    enum class PaceCategory(val label: String) {
        SLOWER("Slower Pace"),
        STEADY("Steady Pace"),
        ELEVATED("Slightly Faster"),
        ACCELERATED("Faster Pace"),
    }

    data class HealthspanResult(
        val bodyAge: Double,
        val chronoAge: Double,
        val deltaYears: Double,
        val paceOfAging: Double,
        val paceCategory: PaceCategory,
        val vitality: Double,
        val bandYears: Double,
        val contributions: List<Contribution>,
        val factorsUsed: Int,
        val trendDeltaYears: Double,
        val hasBaselineComparison: Boolean,
    )

    data class WhatIfDelta(
        val restingHRDelta: Double? = null,
        val vo2maxDelta: Double? = null,
        val sleepHoursDelta: Double? = null,
        val sleepConsistencyDelta: Double? = null,
        val rmssdDelta: Double? = null,
        val dailyStepsDelta: Double? = null,
        val weeklyZone1to3MinutesDelta: Double? = null,
        val weeklyZone4to5MinutesDelta: Double? = null,
        val weeklyStrengthMinutesDelta: Double? = null,
        val leanBodyMassPctDelta: Double? = null,
    ) {
        companion object {
            fun combine(deltas: List<WhatIfDelta>): WhatIfDelta {
                fun sum(selector: (WhatIfDelta) -> Double?): Double? {
                    val vals = deltas.mapNotNull(selector)
                    return if (vals.isEmpty()) null else vals.sum()
                }
                return WhatIfDelta(
                    restingHRDelta = sum { it.restingHRDelta },
                    vo2maxDelta = sum { it.vo2maxDelta },
                    sleepHoursDelta = sum { it.sleepHoursDelta },
                    sleepConsistencyDelta = sum { it.sleepConsistencyDelta },
                    rmssdDelta = sum { it.rmssdDelta },
                    dailyStepsDelta = sum { it.dailyStepsDelta },
                    weeklyZone1to3MinutesDelta = sum { it.weeklyZone1to3MinutesDelta },
                    weeklyZone4to5MinutesDelta = sum { it.weeklyZone4to5MinutesDelta },
                    weeklyStrengthMinutesDelta = sum { it.weeklyStrengthMinutesDelta },
                    leanBodyMassPctDelta = sum { it.leanBodyMassPctDelta },
                )
            }

            val sleepPlus15Min = WhatIfDelta(sleepHoursDelta = 0.25)
            val sleepRegularityPlus10Pct = WhatIfDelta(sleepConsistencyDelta = 0.10)
            val stepsPlus2000 = WhatIfDelta(dailyStepsDelta = 2000.0)
            val strengthPlus60Min = WhatIfDelta(weeklyStrengthMinutesDelta = 60.0)
            val zone4to5Plus30Min = WhatIfDelta(weeklyZone4to5MinutesDelta = 30.0)
            val zone1to3Plus60Min = WhatIfDelta(weeklyZone1to3MinutesDelta = 60.0)
            val restingHRMinus3Bpm = WhatIfDelta(restingHRDelta = -3.0)
        }
    }

    data class WhatIfResult(
        val baseResult: HealthspanResult,
        val projectedResult: HealthspanResult,
        val bodyAgeDeltaYears: Double,
        val paceOfAgingDelta: Double,
        val vitalityDelta: Double,
    )

    private fun makeContribution(key: String, label: String, lnHazard: Double): Contribution {
        val yearsImpact = (lnHazard * overlapShrink) / lnHazardPerYear
        return Contribution(key = key, label = label, lnHazard = lnHazard, yearsImpact = yearsImpact)
    }

    fun paceCategory(pace: Double): PaceCategory = when {
        pace < 0.90 -> PaceCategory.SLOWER
        pace < 1.10 -> PaceCategory.STEADY
        pace < 1.60 -> PaceCategory.ELEVATED
        else -> PaceCategory.ACCELERATED
    }

    fun contributions(inputs: HealthspanInputs): List<Contribution> {
        val out = ArrayList<Contribution>()
        for (c in VitalityEngine.contributions(inputs.vitalityInputs)) {
            out.add(makeContribution(c.key, c.label, c.lnHazard))
        }
        inputs.weeklyZone1to3Minutes?.let { z13 ->
            val clamped = z13.coerceIn(0.0, 600.0)
            val lnH = ((150.0 - clamped) / 150.0).coerceIn(-1.5, 1.0) * 0.095
            out.add(makeContribution("zone1to3", "HR Zones 1–3", lnH))
        }
        inputs.weeklyZone4to5Minutes?.let { z45 ->
            val clamped = z45.coerceIn(0.0, 300.0)
            val lnH = ((75.0 - clamped) / 75.0).coerceIn(-1.5, 1.0) * 0.110
            out.add(makeContribution("zone4to5", "HR Zones 4–5", lnH))
        }
        inputs.weeklyStrengthMinutes?.let { str ->
            val clamped = str.coerceIn(0.0, 180.0)
            val lnH = ((60.0 - clamped) / 60.0).coerceIn(-1.2, 1.0) * 0.090
            out.add(makeContribution("strength", "Strength training", lnH))
        }
        inputs.leanBodyMassPct?.let { lbm ->
            val clamped = lbm.coerceIn(45.0, 92.0)
            val lnH = ((74.0 - clamped) / 10.0).coerceIn(-1.5, 2.0) * 0.085
            out.add(makeContribution("lean_mass", "Lean body mass", lnH))
        }
        return out
    }

    fun computeHealthspan(
        recent30d: HealthspanInputs,
        baseline180d: HealthspanInputs? = null,
    ): HealthspanResult? {
        if (recent30d.chronoAge <= 0.0) return null
        val recentContribs = contributions(recent30d)
        if (recentContribs.size < minFactors) return null

        val sumLn = recentContribs.sumOf { it.lnHazard } * overlapShrink
        val unclampedDeltaAge = sumLn / lnHazardPerYear
        val bodyAge = (recent30d.chronoAge + unclampedDeltaAge).coerceIn(minBodyAge, maxBodyAge)
        val deltaYears = recent30d.chronoAge - bodyAge
        val vitality = (50.0 + deltaYears * vitalityPerYear).coerceIn(0.0, 100.0)

        var trendDeltaYears = 0.0
        var hasBaselineComparison = false
        if (baseline180d != null && baseline180d.chronoAge > 0.0) {
            val baseByKey = contributions(baseline180d).associate { it.key to it.lnHazard }
            val commonPairs = recentContribs.mapNotNull { c ->
                val b = baseByKey[c.key] ?: return@mapNotNull null
                c.lnHazard to b
            }
            if (commonPairs.size >= minFactors) {
                val commonDiffLn = commonPairs.sumOf { it.first - it.second } * overlapShrink
                trendDeltaYears = commonDiffLn / lnHazardPerYear
                hasBaselineComparison = true
            }
        }

        val rawPace = 1.0 + unclampedDeltaAge * paceStateSlopePerYear + trendDeltaYears * paceTrendSlopePerYear
        val pace = rawPace.coerceIn(minPaceOfAging, maxPaceOfAging)

        return HealthspanResult(
            bodyAge = bodyAge,
            chronoAge = recent30d.chronoAge,
            deltaYears = deltaYears,
            paceOfAging = pace,
            paceCategory = paceCategory(pace),
            vitality = vitality,
            bandYears = bandYears,
            contributions = recentContribs,
            factorsUsed = recentContribs.size,
            trendDeltaYears = trendDeltaYears,
            hasBaselineComparison = hasBaselineComparison,
        )
    }

    fun simulateWhatIf(
        base: HealthspanInputs,
        delta: WhatIfDelta,
        baseline180d: HealthspanInputs? = null,
    ): WhatIfResult? {
        val baseResult = computeHealthspan(recent30d = base, baseline180d = baseline180d) ?: return null
        val projectedInputs = base.applying(delta)
        val comparisonBaseline = baseline180d ?: base
        val projectedResult = computeHealthspan(recent30d = projectedInputs, baseline180d = comparisonBaseline)
            ?: return null
        return WhatIfResult(
            baseResult = baseResult,
            projectedResult = projectedResult,
            bodyAgeDeltaYears = projectedResult.bodyAge - baseResult.bodyAge,
            paceOfAgingDelta = projectedResult.paceOfAging - baseResult.paceOfAging,
            vitalityDelta = projectedResult.vitality - baseResult.vitality,
        )
    }
}
