import Foundation

// PaceOfAgingEngine.swift — Phase 3 Healthspan: Body Age, Pace of Aging (0.5x–3.0x), and What-If Simulator.
//
// Extends the transparent, published Gompertz all-cause-mortality hazard framework in `VitalityEngine` with:
//   1. Four additional wearable/activity healthspan signals (weekly HR Zone 1–3 min, weekly HR Zone 4–5 min,
//      weekly strength training min, and lean body mass %) alongside the 6 core `VitalityEngine` signals.
//   2. A rolling **Pace of Aging** multiplier clamped to [0.5, 3.0] (1.0x = aging at chronological pace,
//      < 1.0x = slower than chronological pace, > 1.0x = faster) combining the current 30-day composite
//      hazard state with the 30-day vs. 180-day hazard trend over signals present in both windows.
//   3. An interactive **What-If Simulator** projecting Body Age and Pace of Aging changes for habit deltas.
//
// STRICT NON-CLINICAL WELLNESS FRAMING:
//   This is an independent, on-device wellness trend estimate — NOT a medical device, clinical biological age,
//   diagnosis, or longevity guarantee. Published per-factor hazard ratios are deliberately conservative and
//   clamped, and Body Age is always presented with a ±5-year uncertainty band.
public enum PaceOfAgingEngine {

    // Gompertz mortality-rate doubling time ≈ 8 years (shared with VitalityEngine).
    public static let lnHazardPerYear: Double = VitalityEngine.lnHazardPerYear
    /// Correlation shrink applied across the expanded multi-factor log-hazard sum so co-moving signals
    /// (fitness, RHR, steps, HR zones, strength, lean mass) are not double-counted.
    public static let overlapShrink: Double = 0.70
    /// Minimum distinct factors required before emitting a Healthspan result (honesty gate).
    public static let minFactors: Int = 4
    /// Presentation uncertainty band around Body Age (years).
    public static let bandYears: Double = VitalityEngine.bandYears
    /// Hard clamps for Body Age (years).
    public static let minBodyAge: Double = VitalityEngine.minBodyAge
    public static let maxBodyAge: Double = VitalityEngine.maxBodyAge
    /// Hard clamps for Pace of Aging multiplier (1.0x = aging at chronological pace).
    public static let minPaceOfAging: Double = 0.5
    public static let maxPaceOfAging: Double = 3.0
    /// Vitality score slope around 50 (= typical for chronological age).
    public static let vitalityPerYear: Double = VitalityEngine.vitalityPerYear

    // Pace of Aging mapping weights:
    //   • State offset shifts baseline pace away from 1.0x based on current 30-day Δage (bodyAge − chronoAge).
    //     e.g., −8 years younger → 1.0 − 0.36 = 0.64x; +8 years older → 1.0 + 0.36 = 1.36x.
    //   • Trend offset reacts to the rolling 30-day minus 180-day hazard velocity across common factors.
    //     e.g., +3 years worsening vs. 180d baseline → +0.42x acceleration.
    static let paceStateSlopePerYear: Double = 0.045
    static let paceTrendSlopePerYear: Double = 0.14

    /// Non-clinical wellness disclaimer string shared across surfaces.
    public static let wellnessDisclaimer: String =
        "Wellness estimate only — not a clinical biological age, medical assessment, or diagnosis. " +
        "Derived on-device from population trend estimates with a ±5-year band."

    // MARK: - Types

    /// Expanded Healthspan inputs covering the 6 `VitalityEngine` signals plus 4 activity/body-composition
    /// signals aligned with WHOOP Healthspan's 9 parity dimensions (10 total optional signals, gated on `minFactors = 4`).
    public struct HealthspanInputs: Equatable, Sendable {
        public var chronoAge: Double
        public var restingHR: Double?               // bpm (ref: 65)
        public var vo2max: Double?                  // ml/kg/min
        public var expectedVO2max: Double?          // age/sex-expected ml/kg/min (ref for vo2max)
        public var sleepHours: Double?              // mean nightly sleep hours (ref: 7.5 ± 0.5)
        public var sleepConsistency: Double?        // 0–1 regularity (ref: 0.75)
        public var rmssd: Double?                   // ms, nocturnal HRV
        public var rmssdNorm: Double?               // age/sex-normative RMSSD ms (ref for rmssd)
        public var dailySteps: Double?              // mean daily steps (ref: 7,000)
        public var weeklyZone1to3Minutes: Double?   // moderate cardio min/week (ref: 150)
        public var weeklyZone4to5Minutes: Double?   // vigorous cardio min/week (ref: 75)
        public var weeklyStrengthMinutes: Double?   // resistance training min/week (ref: 60)
        public var leanBodyMassPct: Double?         // lean body mass percentage 0–100 (ref: 74%)

        public init(
            chronoAge: Double,
            restingHR: Double? = nil,
            vo2max: Double? = nil,
            expectedVO2max: Double? = nil,
            sleepHours: Double? = nil,
            sleepConsistency: Double? = nil,
            rmssd: Double? = nil,
            rmssdNorm: Double? = nil,
            dailySteps: Double? = nil,
            weeklyZone1to3Minutes: Double? = nil,
            weeklyZone4to5Minutes: Double? = nil,
            weeklyStrengthMinutes: Double? = nil,
            leanBodyMassPct: Double? = nil
        ) {
            self.chronoAge = chronoAge
            self.restingHR = restingHR
            self.vo2max = vo2max
            self.expectedVO2max = expectedVO2max
            self.sleepHours = sleepHours
            self.sleepConsistency = sleepConsistency
            self.rmssd = rmssd
            self.rmssdNorm = rmssdNorm
            self.dailySteps = dailySteps
            self.weeklyZone1to3Minutes = weeklyZone1to3Minutes
            self.weeklyZone4to5Minutes = weeklyZone4to5Minutes
            self.weeklyStrengthMinutes = weeklyStrengthMinutes
            self.leanBodyMassPct = leanBodyMassPct
        }

        /// Converts shared signals to `VitalityEngine.Inputs` for exact formula reuse.
        public var vitalityInputs: VitalityEngine.Inputs {
            VitalityEngine.Inputs(
                chronoAge: chronoAge,
                restingHR: restingHR,
                vo2max: vo2max,
                expectedVO2max: expectedVO2max,
                sleepHours: sleepHours,
                sleepConsistency: sleepConsistency,
                rmssd: rmssd,
                rmssdNorm: rmssdNorm,
                steps: dailySteps
            )
        }

        /// Returns a copy with `delta` habit adjustments applied and bounded to sensible physiological ranges.
        public func applying(_ delta: WhatIfDelta) -> HealthspanInputs {
            var next = self
            if let d = delta.restingHRDelta, d != 0 {
                let base = next.restingHR ?? 65.0
                next.restingHR = PaceOfAgingEngine.clamp(base + d, 30.0, 130.0)
            }
            if let d = delta.vo2maxDelta, d != 0, let exp = next.expectedVO2max, exp > 0 {
                let base = next.vo2max ?? exp
                next.vo2max = PaceOfAgingEngine.clamp(base + d, 10.0, 95.0)
            }
            if let d = delta.sleepHoursDelta, d != 0 {
                let base = next.sleepHours ?? 7.5
                next.sleepHours = PaceOfAgingEngine.clamp(base + d, 2.0, 14.0)
            }
            if let d = delta.sleepConsistencyDelta, d != 0 {
                let base = next.sleepConsistency ?? 0.75
                next.sleepConsistency = PaceOfAgingEngine.clamp(base + d, 0.0, 1.0)
            }
            if let d = delta.rmssdDelta, d != 0, let norm = next.rmssdNorm, norm > 0 {
                let base = next.rmssd ?? norm
                next.rmssd = PaceOfAgingEngine.clamp(base + d, 5.0, 250.0)
            }
            if let d = delta.dailyStepsDelta, d != 0 {
                let base = next.dailySteps ?? 7000.0
                next.dailySteps = max(0.0, base + d)
            }
            if let d = delta.weeklyZone1to3MinutesDelta, d != 0 {
                let base = next.weeklyZone1to3Minutes ?? 0.0
                next.weeklyZone1to3Minutes = PaceOfAgingEngine.clamp(base + d, 0.0, 1500.0)
            }
            if let d = delta.weeklyZone4to5MinutesDelta, d != 0 {
                let base = next.weeklyZone4to5Minutes ?? 0.0
                next.weeklyZone4to5Minutes = PaceOfAgingEngine.clamp(base + d, 0.0, 600.0)
            }
            if let d = delta.weeklyStrengthMinutesDelta, d != 0 {
                let base = next.weeklyStrengthMinutes ?? 0.0
                next.weeklyStrengthMinutes = PaceOfAgingEngine.clamp(base + d, 0.0, 600.0)
            }
            if let d = delta.leanBodyMassPctDelta, d != 0 {
                let base = next.leanBodyMassPct ?? 74.0
                next.leanBodyMassPct = PaceOfAgingEngine.clamp(base + d, 40.0, 95.0)
            }
            return next
        }
    }

    /// Per-factor signed wellness contribution.
    /// Negative `lnHazard` / `yearsImpact` = protective (younger); positive = aging burden (older).
    public struct Contribution: Equatable, Sendable, Identifiable {
        public let key: String
        public let label: String
        public let lnHazard: Double
        /// Approximate signed years offset after overlap shrinkage (`lnHazard * overlapShrink / lnHazardPerYear`).
        public let yearsImpact: Double
        public var id: String { key }

        public init(key: String, label: String, lnHazard: Double, yearsImpact: Double) {
            self.key = key
            self.label = label
            self.lnHazard = lnHazard
            self.yearsImpact = yearsImpact
        }
    }

    /// Qualitative band for the Pace of Aging multiplier (non-clinical wellness phrasing).
    public enum PaceCategory: String, Equatable, Sendable, CaseIterable {
        case slower       // < 0.90x
        case steady       // 0.90x ..< 1.10x
        case elevated     // 1.10x ..< 1.60x
        case accelerated  // >= 1.60x

        public var label: String {
            switch self {
            case .slower:      return "Slower Pace"
            case .steady:      return "Steady Pace"
            case .elevated:    return "Slightly Faster"
            case .accelerated: return "Faster Pace"
            }
        }
    }

    /// Full Healthspan output combining Body Age, Delta Years, Pace of Aging, and per-factor drivers.
    public struct HealthspanResult: Equatable, Sendable {
        public let bodyAge: Double                  // years, clamped [20, 90]
        public let chronoAge: Double                // years
        public let deltaYears: Double               // chronoAge − bodyAge (positive = younger)
        public let paceOfAging: Double              // clamped [0.5, 3.0] (1.0x = chronological pace)
        public let paceCategory: PaceCategory
        public let vitality: Double                 // 0–100 (50 = typical for chronological age)
        public let bandYears: Double                // ±years uncertainty band
        public let contributions: [Contribution]
        public let factorsUsed: Int
        public let trendDeltaYears: Double          // recent 30d − baseline 180d (+ve = worsened)
        public let hasBaselineComparison: Bool

        public init(
            bodyAge: Double,
            chronoAge: Double,
            deltaYears: Double,
            paceOfAging: Double,
            paceCategory: PaceCategory,
            vitality: Double,
            bandYears: Double,
            contributions: [Contribution],
            factorsUsed: Int,
            trendDeltaYears: Double,
            hasBaselineComparison: Bool
        ) {
            self.bodyAge = bodyAge
            self.chronoAge = chronoAge
            self.deltaYears = deltaYears
            self.paceOfAging = paceOfAging
            self.paceCategory = paceCategory
            self.vitality = vitality
            self.bandYears = bandYears
            self.contributions = contributions
            self.factorsUsed = factorsUsed
            self.trendDeltaYears = trendDeltaYears
            self.hasBaselineComparison = hasBaselineComparison
        }
    }

    /// Habit adjustments fed into `simulateWhatIf(base:delta:baseline180d:)`.
    public struct WhatIfDelta: Equatable, Sendable {
        public var restingHRDelta: Double?
        public var vo2maxDelta: Double?
        public var sleepHoursDelta: Double?
        public var sleepConsistencyDelta: Double?
        public var rmssdDelta: Double?
        public var dailyStepsDelta: Double?
        public var weeklyZone1to3MinutesDelta: Double?
        public var weeklyZone4to5MinutesDelta: Double?
        public var weeklyStrengthMinutesDelta: Double?
        public var leanBodyMassPctDelta: Double?

        public init(
            restingHRDelta: Double? = nil,
            vo2maxDelta: Double? = nil,
            sleepHoursDelta: Double? = nil,
            sleepConsistencyDelta: Double? = nil,
            rmssdDelta: Double? = nil,
            dailyStepsDelta: Double? = nil,
            weeklyZone1to3MinutesDelta: Double? = nil,
            weeklyZone4to5MinutesDelta: Double? = nil,
            weeklyStrengthMinutesDelta: Double? = nil,
            leanBodyMassPctDelta: Double? = nil
        ) {
            self.restingHRDelta = restingHRDelta
            self.vo2maxDelta = vo2maxDelta
            self.sleepHoursDelta = sleepHoursDelta
            self.sleepConsistencyDelta = sleepConsistencyDelta
            self.rmssdDelta = rmssdDelta
            self.dailyStepsDelta = dailyStepsDelta
            self.weeklyZone1to3MinutesDelta = weeklyZone1to3MinutesDelta
            self.weeklyZone4to5MinutesDelta = weeklyZone4to5MinutesDelta
            self.weeklyStrengthMinutesDelta = weeklyStrengthMinutesDelta
            self.leanBodyMassPctDelta = leanBodyMassPctDelta
        }

        /// Combine two deltas additively.
        public static func combine(_ deltas: [WhatIfDelta]) -> WhatIfDelta {
            func sum(_ keyPath: KeyPath<WhatIfDelta, Double?>) -> Double? {
                let vals = deltas.compactMap { $0[keyPath: keyPath] }
                return vals.isEmpty ? nil : vals.reduce(0, +)
            }
            return WhatIfDelta(
                restingHRDelta: sum(\.restingHRDelta),
                vo2maxDelta: sum(\.vo2maxDelta),
                sleepHoursDelta: sum(\.sleepHoursDelta),
                sleepConsistencyDelta: sum(\.sleepConsistencyDelta),
                rmssdDelta: sum(\.rmssdDelta),
                dailyStepsDelta: sum(\.dailyStepsDelta),
                weeklyZone1to3MinutesDelta: sum(\.weeklyZone1to3MinutesDelta),
                weeklyZone4to5MinutesDelta: sum(\.weeklyZone4to5MinutesDelta),
                weeklyStrengthMinutesDelta: sum(\.weeklyStrengthMinutesDelta),
                leanBodyMassPctDelta: sum(\.leanBodyMassPctDelta)
            )
        }

        public static let sleepPlus15Min = WhatIfDelta(sleepHoursDelta: 0.25)
        public static let sleepRegularityPlus10Pct = WhatIfDelta(sleepConsistencyDelta: 0.10)
        public static let stepsPlus2000 = WhatIfDelta(dailyStepsDelta: 2000.0)
        public static let strengthPlus60Min = WhatIfDelta(weeklyStrengthMinutesDelta: 60.0)
        public static let zone4to5Plus30Min = WhatIfDelta(weeklyZone4to5MinutesDelta: 30.0)
        public static let zone1to3Plus60Min = WhatIfDelta(weeklyZone1to3MinutesDelta: 60.0)
        public static let restingHRMinus3Bpm = WhatIfDelta(restingHRDelta: -3.0)
    }

    /// Projected comparison returned by `simulateWhatIf(base:delta:baseline180d:)`.
    public struct WhatIfResult: Equatable, Sendable {
        public let baseResult: HealthspanResult
        public let projectedResult: HealthspanResult
        /// `projected.bodyAge − base.bodyAge` (negative = younger / improved).
        public let bodyAgeDeltaYears: Double
        /// `projected.paceOfAging − base.paceOfAging` (negative = slower aging / improved).
        public let paceOfAgingDelta: Double
        /// `projected.vitality − base.vitality` (positive = higher wellness score).
        public let vitalityDelta: Double

        public init(
            baseResult: HealthspanResult,
            projectedResult: HealthspanResult,
            bodyAgeDeltaYears: Double,
            paceOfAgingDelta: Double,
            vitalityDelta: Double
        ) {
            self.baseResult = baseResult
            self.projectedResult = projectedResult
            self.bodyAgeDeltaYears = bodyAgeDeltaYears
            self.paceOfAgingDelta = paceOfAgingDelta
            self.vitalityDelta = vitalityDelta
        }
    }

    // MARK: - Math Helpers

    private static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double {
        min(hi, max(lo, v))
    }

    private static func makeContribution(key: String, label: String, lnHazard: Double) -> Contribution {
        let yearsImpact = (lnHazard * overlapShrink) / lnHazardPerYear
        return Contribution(key: key, label: label, lnHazard: lnHazard, yearsImpact: yearsImpact)
    }

    public static func paceCategory(for pace: Double) -> PaceCategory {
        if pace < 0.90 { return .slower }
        if pace < 1.10 { return .steady }
        if pace < 1.60 { return .elevated }
        return .accelerated
    }

    // MARK: - Contributions

    /// Compute per-factor signed log-hazard contributions for all signals present in `inputs`.
    /// The 6 core wearable signals delegate directly to `VitalityEngine.contributions(_:)` for exact parity.
    /// The 4 expanded Healthspan signals use conservative published cohort priors:
    ///   • Zone 1–3 moderate cardio: ref 150 min/week, clamped [0, 600]; strong protection up to ~375 min/wk.
    ///   • Zone 4–5 vigorous cardio: ref 75 min/week, clamped [0, 300]; strong protection up to ~187.5 min/wk.
    ///   • Strength training: ref 60 min/week, clamped [0, 180]; protection plateaus near ~132 min/wk.
    ///   • Lean body mass %: ref 74.0%, clamped [45, 92]; higher lean % lowers frailty/mortality hazard.
    public static func contributions(_ inputs: HealthspanInputs) -> [Contribution] {
        var out: [Contribution] = VitalityEngine.contributions(inputs.vitalityInputs).map {
            makeContribution(key: $0.key, label: $0.label, lnHazard: $0.lnHazard)
        }

        if let z13 = inputs.weeklyZone1to3Minutes {
            let clamped = clamp(z13, 0.0, 600.0)
            let lnH = clamp((150.0 - clamped) / 150.0, -1.5, 1.0) * 0.095
            out.append(makeContribution(key: "zone1to3", label: "HR Zones 1–3", lnHazard: lnH))
        }
        if let z45 = inputs.weeklyZone4to5Minutes {
            let clamped = clamp(z45, 0.0, 300.0)
            let lnH = clamp((75.0 - clamped) / 75.0, -1.5, 1.0) * 0.110
            out.append(makeContribution(key: "zone4to5", label: "HR Zones 4–5", lnHazard: lnH))
        }
        if let str = inputs.weeklyStrengthMinutes {
            let clamped = clamp(str, 0.0, 180.0)
            let lnH = clamp((60.0 - clamped) / 60.0, -1.2, 1.0) * 0.090
            out.append(makeContribution(key: "strength", label: "Strength training", lnHazard: lnH))
        }
        if let lbm = inputs.leanBodyMassPct {
            let clamped = clamp(lbm, 45.0, 92.0)
            let lnH = clamp((74.0 - clamped) / 10.0, -1.5, 2.0) * 0.085
            out.append(makeContribution(key: "lean_mass", label: "Lean body mass", lnHazard: lnH))
        }
        return out
    }

    // MARK: - Core Computation

    /// Compute Body Age, Delta Years (`chronoAge − bodyAge`), and Pace of Aging (`[0.5, 3.0]`).
    /// Returns `nil` if `chronoAge <= 0` or fewer than `minFactors` (4) signals are present in `recent30d`.
    /// When `baseline180d` is supplied, the rolling trend term compares only signals present in **both**
    /// windows so newly added sensors never create phantom Pace of Aging spikes.
    public static func computeHealthspan(
        recent30d: HealthspanInputs,
        baseline180d: HealthspanInputs? = nil
    ) -> HealthspanResult? {
        guard recent30d.chronoAge > 0 else { return nil }
        let recentContribs = contributions(recent30d)
        guard recentContribs.count >= minFactors else { return nil }

        let sumLn = recentContribs.reduce(0.0) { $0 + $1.lnHazard } * overlapShrink
        let unclampedDeltaAge = sumLn / lnHazardPerYear     // +ve = older than chronoAge
        let bodyAge = clamp(recent30d.chronoAge + unclampedDeltaAge, minBodyAge, maxBodyAge)
        let deltaYears = recent30d.chronoAge - bodyAge        // +ve = younger than chronoAge
        let vitality = clamp(50.0 + deltaYears * vitalityPerYear, 0.0, 100.0)

        // Compare rolling 30d vs 180d baseline over common factors only.
        var trendDeltaYears = 0.0
        var hasBaselineComparison = false
        if let baseline = baseline180d, baseline.chronoAge > 0 {
            let baselineContribs = contributions(baseline)
            let baseByKey = Dictionary(uniqueKeysWithValues: baselineContribs.map { ($0.key, $0.lnHazard) })
            let commonPairs = recentContribs.compactMap { c -> (Double, Double)? in
                guard let b = baseByKey[c.key] else { return nil }
                return (c.lnHazard, b)
            }
            if commonPairs.count >= minFactors {
                let commonDiffLn = commonPairs.reduce(0.0) { $0 + ($1.0 - $1.1) } * overlapShrink
                trendDeltaYears = commonDiffLn / lnHazardPerYear   // +ve = recent 30d worsened
                hasBaselineComparison = true
            }
        }

        let rawPace = 1.0 + unclampedDeltaAge * paceStateSlopePerYear + trendDeltaYears * paceTrendSlopePerYear
        let pace = clamp(rawPace, minPaceOfAging, maxPaceOfAging)

        return HealthspanResult(
            bodyAge: bodyAge,
            chronoAge: recent30d.chronoAge,
            deltaYears: deltaYears,
            paceOfAging: pace,
            paceCategory: paceCategory(for: pace),
            vitality: vitality,
            bandYears: bandYears,
            contributions: recentContribs,
            factorsUsed: recentContribs.count,
            trendDeltaYears: trendDeltaYears,
            hasBaselineComparison: hasBaselineComparison
        )
    }

    // MARK: - What-If Simulator

    /// Project how habit changes in `delta` shift Body Age, Pace of Aging, and Vitality relative to `base`.
    /// When `baseline180d` is omitted, `base` serves as the comparison baseline so Pace of Aging reflects
    /// the simulated shift from the user's current state.
    public static func simulateWhatIf(
        base: HealthspanInputs,
        delta: WhatIfDelta,
        baseline180d: HealthspanInputs? = nil
    ) -> WhatIfResult? {
        guard let baseResult = computeHealthspan(recent30d: base, baseline180d: baseline180d) else {
            return nil
        }
        let projectedInputs = base.applying(delta)
        let comparisonBaseline = baseline180d ?? base
        guard let projectedResult = computeHealthspan(recent30d: projectedInputs, baseline180d: comparisonBaseline) else {
            return nil
        }
        return WhatIfResult(
            baseResult: baseResult,
            projectedResult: projectedResult,
            bodyAgeDeltaYears: projectedResult.bodyAge - baseResult.bodyAge,
            paceOfAgingDelta: projectedResult.paceOfAging - baseResult.paceOfAging,
            vitalityDelta: projectedResult.vitality - baseResult.vitality
        )
    }
}
