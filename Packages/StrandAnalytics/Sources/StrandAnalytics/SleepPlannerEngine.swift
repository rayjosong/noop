import Foundation

// SleepPlannerEngine.swift — dynamic nightly Sleep Planner + Smart Wake evaluator.
//
// Pure, deterministic, DB-free analytics engine mirrored value-for-value in Kotlin
// (`android/app/src/main/java/com/noop/analytics/SleepPlannerEngine.kt`).
//
// Planning model (wellness / scheduling guidance, not a clinical claim):
//   • Nightly Sleep Need = clamp(baselineNeed + strainAdjustment(dayEffort)
//                                + repayableDebt − napCredit,
//                                minNightlyNeedMin, maxNightlyNeedMin)
//   • Target Sleep       = round1(nightlyNeed × goalMode.fraction)
//   • Time in Bed        = round1((targetSleep / efficiency) + sleepLatency)
//   • Recommended Bed    = wrapMinuteOfDay(wakeMinuteOfDay − rounded(timeInBed))
//   • Wind-Down          = wrapMinuteOfDay(recommendedBed − rounded(windDownLead))
//
// Smart Wake evaluator keeps the strap firmware alarm as the hard fail-safe at
// `latestMin` (or `scheduledWakeMin` for `.exactTime`), returning `.fallbackExactTime`
// at/past that ceiling even if the sleep goal, light-sleep stage, or recovery target
// has not been reached.

/// Daily sleep-goal mode matching WHOOP's Peak / Perform / Get By planner tiers.
public enum SleepGoalMode: String, CaseIterable, Equatable, Sendable, Codable {
    /// 100% of tonight's calculated sleep need.
    case peak
    /// 85% of tonight's calculated sleep need.
    case perform
    /// 70% of tonight's calculated sleep need.
    case getBy

    /// Share of calculated nightly sleep need targeted by this mode.
    public var fraction: Double {
        switch self {
        case .peak:    return 1.00
        case .perform: return 0.85
        case .getBy:   return 0.70
        }
    }

    /// Whole-number percentage (100 / 85 / 70) for labels.
    public var percentInt: Int {
        switch self {
        case .peak:    return 100
        case .perform: return 85
        case .getBy:   return 70
        }
    }

    /// Short user-facing display label.
    public var label: String {
        switch self {
        case .peak:    return "Peak"
        case .perform: return "Perform"
        case .getBy:   return "Get By"
        }
    }
}

/// Complete nightly sleep plan returned by `SleepPlannerEngine.computePlan`.
public struct SleepPlan: Equatable, Sendable {
    /// Goal mode applied to compute `targetSleepMinutes`.
    public let goalMode: SleepGoalMode
    /// Clamped baseline personal sleep need (minutes).
    public let baselineNeedMinutes: Double
    /// Extra sleep added from daytime cardiovascular/muscular Effort (minutes, ≥ 0).
    public let strainAdjustmentMinutes: Double
    /// Debt repayment added tonight, capped at `maxRepayableDebtMin` (minutes, ≥ 0).
    public let repayableDebtMinutes: Double
    /// Nap credit subtracted tonight, capped at `maxNapCreditMin` (minutes, ≥ 0).
    public let napCreditMinutes: Double
    /// Total nightly sleep need after clamping (minutes).
    public let totalNeedMinutes: Double
    /// Asleep minutes targeted for the selected `goalMode`.
    public let targetSleepMinutes: Double
    /// Assumed sleep latency used to derive bedtime (minutes).
    public let sleepLatencyMinutes: Double
    /// Assumed sleep efficiency (0.50–1.00) used to derive time in bed.
    public let sleepEfficiency: Double
    /// Total time-in-bed duration required to reach `targetSleepMinutes` (minutes).
    public let timeInBedMinutes: Double
    /// Recommended bedtime as minute of day in `0..<1440`.
    public let recommendedBedtimeMin: Int
    /// Recommended wake time as minute of day in `0..<1440`.
    public let recommendedWakeMin: Int
    /// Suggested wind-down cue time as minute of day in `0..<1440`.
    public let windDownMin: Int

    public init(
        goalMode: SleepGoalMode,
        baselineNeedMinutes: Double,
        strainAdjustmentMinutes: Double,
        repayableDebtMinutes: Double,
        napCreditMinutes: Double,
        totalNeedMinutes: Double,
        targetSleepMinutes: Double,
        sleepLatencyMinutes: Double,
        sleepEfficiency: Double,
        timeInBedMinutes: Double,
        recommendedBedtimeMin: Int,
        recommendedWakeMin: Int,
        windDownMin: Int
    ) {
        self.goalMode = goalMode
        self.baselineNeedMinutes = baselineNeedMinutes
        self.strainAdjustmentMinutes = strainAdjustmentMinutes
        self.repayableDebtMinutes = repayableDebtMinutes
        self.napCreditMinutes = napCreditMinutes
        self.totalNeedMinutes = totalNeedMinutes
        self.targetSleepMinutes = targetSleepMinutes
        self.sleepLatencyMinutes = sleepLatencyMinutes
        self.sleepEfficiency = sleepEfficiency
        self.timeInBedMinutes = timeInBedMinutes
        self.recommendedBedtimeMin = recommendedBedtimeMin
        self.recommendedWakeMin = recommendedWakeMin
        self.windDownMin = windDownMin
    }
}

/// Dynamic wake policy evaluated overnight by `SleepPlannerEngine.evaluateSmartWake`.
public enum SmartWakeMode: Equatable, Sendable {
    /// Buzz only at the fixed scheduled wake time.
    case exactTime
    /// Trigger early once accumulated sleep meets the target inside `[earliestMin, latestMin)`.
    case sleepGoalMet(earliestMin: Int, latestMin: Int)
    /// Trigger early during Light or Awake inside the last `windowMinutes` before `latestMin`.
    case lightSleepWindow(windowMinutes: Int, latestMin: Int)
    /// Trigger early once provisional overnight recovery reaches `targetRecovery` inside `[earliestMin, latestMin)`.
    case inTheGreen(targetRecovery: Double, earliestMin: Int, latestMin: Int)
}

/// Sleep stage input for smart-wake evaluation (dependency-free mirror of hypnogram stages).
public enum SmartWakeStage: String, CaseIterable, Equatable, Sendable, Codable {
    case awake
    case light
    case deep
    case rem
    case unknown

    /// Normalize a raw segment stage string (e.g. `"wake"`, `"awake"`, `"light"`, `"deep"`, `"rem"`).
    public static func from(raw: String) -> SmartWakeStage {
        if SleepStageVocabulary.isWake(raw) { return .awake }
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "light": return .light
        case "deep":  return .deep
        case "rem":   return .rem
        default:      return .unknown
        }
    }
}

/// Decision emitted by `SleepPlannerEngine.evaluateSmartWake`.
public enum SmartWakeDecision: Equatable, Sendable {
    /// Keep sleeping; re-evaluate on the next check.
    case wait
    /// Wake the wearer now via haptic buzz for the given reason.
    case triggerNow(reason: String)
    /// At or past the hard ceiling; rely on / fire the exact fail-safe alarm.
    case fallbackExactTime
}

public enum SleepPlannerEngine {

    // MARK: - Tuning constants (mirrored verbatim in Kotlin SleepPlannerEngine.kt)

    public static let minutesPerDay: Int = 1440

    /// Default personal baseline sleep need (minutes) — mirrors `AnalyticsEngine.Rest.defaultNeedHours` (8 h).
    public static let defaultBaselineNeedMin: Double = AnalyticsEngine.Rest.defaultNeedHours * 60.0
    public static let minBaselineNeedMin: Double = 360.0   // 6 h
    public static let maxBaselineNeedMin: Double = 600.0   // 10 h

    /// Effort (0–100) threshold below which no extra recovery sleep is added.
    public static let strainThresholdEffort: Double = 20.0
    /// Maximum extra sleep added for a maximal (Effort = 100) day (minutes).
    public static let maxStrainAdjustmentMin: Double = 60.0

    /// Maximum sleep debt repaid in a single planned night (minutes).
    public static let maxRepayableDebtMin: Double = 120.0
    /// Maximum daytime nap duration credited against main-night need (minutes).
    public static let maxNapCreditMin: Double = 90.0

    /// Overall clamp on nightly sleep need after adding strain/debt and subtracting naps.
    public static let minNightlyNeedMin: Double = 360.0    // 6 h
    public static let maxNightlyNeedMin: Double = 660.0    // 11 h

    /// Default sleep-onset latency (minutes) and post-onset efficiency used for time-in-bed.
    public static let defaultSleepLatencyMin: Double = 15.0
    public static let minSleepLatencyMin: Double = 0.0
    public static let maxSleepLatencyMin: Double = 90.0
    public static let defaultSleepEfficiency: Double = 0.95
    public static let minSleepEfficiency: Double = 0.50
    public static let maxSleepEfficiency: Double = 1.00

    /// Default evening wind-down lead before recommended bedtime (minutes).
    public static let defaultWindDownLeadMin: Double = 30.0

    /// Provisional Recovery % threshold for "In the Green".
    public static let defaultGreenRecoveryThreshold: Double = 67.0

    /// Maximum allowed width for `.lightSleepWindow` (minutes).
    public static let maxLightSleepWindowMin: Int = 180

    /// Post-latest grace window (minutes) during which `currentMinuteOfDay` is treated as
    /// at/past the hard alarm ceiling on the circular 24 h clock.
    public static let postLatestGraceMin: Int = 120

    // MARK: - Sleep Planner

    /// Extra sleep need (minutes) attributed to daytime Effort (0–100 scale).
    ///
    /// Returns 0 for Effort ≤ `strainThresholdEffort` (20), ramping linearly to
    /// `maxStrainAdjustmentMin` (60 min) at Effort = 100.
    public static func strainAdjustment(dayEffort: Double) -> Double {
        let clamped = clamp(dayEffort, min: 0.0, max: StrainScorer.maxStrain)
        guard clamped > strainThresholdEffort else { return 0.0 }
        let span = StrainScorer.maxStrain - strainThresholdEffort
        return round1(maxStrainAdjustmentMin * ((clamped - strainThresholdEffort) / span))
    }

    /// Compute a nightly sleep plan anchored to the desired wake time.
    ///
    /// - Parameters:
    ///   - wakeMinuteOfDay: target wake time (minute of day; wrapped into `0..<1440`).
    ///   - goalMode: `.peak` (100%), `.perform` (85%), or `.getBy` (70%).
    ///   - baselineNeedMinutes: personal baseline nightly need (minutes), clamped to `[360, 600]`.
    ///   - dayEffort: today's Effort on the 0–100 scale (`StrainScorer.maxStrain`).
    ///   - sleepDebtMin: positive magnitude of accumulated sleep debt (e.g. `SleepDebtLedger.magnitudeMin`);
    ///     negative values are clamped to 0, large values capped at `maxRepayableDebtMin` (120 min).
    ///   - napMinutes: daytime nap asleep minutes credited toward tonight, clamped to `[0, 90]`.
    ///   - sleepLatencyMinutes: average minutes to fall asleep, clamped to `[0, 90]`.
    ///   - sleepEfficiency: average sleep efficiency ratio, clamped to `[0.50, 1.00]`.
    ///   - windDownLeadMinutes: minutes before recommended bedtime to surface wind-down cue.
    public static func computePlan(
        wakeMinuteOfDay: Int,
        goalMode: SleepGoalMode = .peak,
        baselineNeedMinutes: Double = defaultBaselineNeedMin,
        dayEffort: Double = 0.0,
        sleepDebtMin: Double = 0.0,
        napMinutes: Double = 0.0,
        sleepLatencyMinutes: Double = defaultSleepLatencyMin,
        sleepEfficiency: Double = defaultSleepEfficiency,
        windDownLeadMinutes: Double = defaultWindDownLeadMin
    ) -> SleepPlan {
        let baseline = round1(clamp(baselineNeedMinutes, min: minBaselineNeedMin, max: maxBaselineNeedMin))
        let strainAdj = strainAdjustment(dayEffort: dayEffort)
        let debt = round1(clamp(sleepDebtMin, min: 0.0, max: maxRepayableDebtMin))
        let napCredit = round1(clamp(napMinutes, min: 0.0, max: maxNapCreditMin))

        let rawNeed = baseline + strainAdj + debt - napCredit
        let totalNeed = round1(clamp(rawNeed, min: minNightlyNeedMin, max: maxNightlyNeedMin))
        let targetSleep = round1(totalNeed * goalMode.fraction)

        let latency = round1(clamp(sleepLatencyMinutes, min: minSleepLatencyMin, max: maxSleepLatencyMin))
        let efficiency = clamp(sleepEfficiency, min: minSleepEfficiency, max: maxSleepEfficiency)
        let timeInBed = round1((targetSleep / efficiency) + latency)

        let wakeMin = wrapMinuteOfDay(wakeMinuteOfDay)
        let bedMin = wrapMinuteOfDay(wakeMin - Int(roundHalfAwayFromZero(timeInBed)))
        let leadMin = Int(roundHalfAwayFromZero(max(0.0, windDownLeadMinutes)))
        let windDown = wrapMinuteOfDay(bedMin - leadMin)

        return SleepPlan(
            goalMode: goalMode,
            baselineNeedMinutes: baseline,
            strainAdjustmentMinutes: strainAdj,
            repayableDebtMinutes: debt,
            napCreditMinutes: napCredit,
            totalNeedMinutes: totalNeed,
            targetSleepMinutes: targetSleep,
            sleepLatencyMinutes: latency,
            sleepEfficiency: efficiency,
            timeInBedMinutes: timeInBed,
            recommendedBedtimeMin: bedMin,
            recommendedWakeMin: wakeMin,
            windDownMin: windDown
        )
    }

    // MARK: - Dynamic Smart Wake Evaluator

    /// Evaluate whether an overnight smart alarm should wait, trigger immediately, or fall back
    /// to the exact firmware wake ceiling.
    ///
    /// Window comparisons wrap cleanly across midnight on the 1440-minute clock. The hard
    /// ceiling (`latestMin` or `scheduledWakeMin`) is checked first so exact-time fallback
    /// always wins at/after the deadline.
    public static func evaluateSmartWake(
        currentMinuteOfDay: Int,
        accumulatedSleepMinutes: Double,
        targetSleepMinutes: Double,
        currentStage: SmartWakeStage,
        provisionalRecovery: Double?,
        mode: SmartWakeMode,
        scheduledWakeMin: Int? = nil
    ) -> SmartWakeDecision {
        let current = wrapMinuteOfDay(currentMinuteOfDay)
        let slept = max(0.0, accumulatedSleepMinutes)
        let target = max(0.0, targetSleepMinutes)

        switch mode {
        case .exactTime:
            guard let wake = scheduledWakeMin else { return .wait }
            return isAtOrPastCeiling(current: current, ceiling: wake) ? .fallbackExactTime : .wait

        case let .sleepGoalMet(earliestMin, latestMin):
            let earliest = wrapMinuteOfDay(earliestMin)
            let latest = wrapMinuteOfDay(latestMin)
            if isAtOrPastCeiling(current: current, ceiling: latest) {
                return .fallbackExactTime
            }
            if isInsideWindow(current: current, earliest: earliest, latest: latest),
               target > 0.0, slept >= target {
                return .triggerNow(reason: "Sleep goal reached")
            }
            return .wait

        case let .lightSleepWindow(windowMinutes, latestMin):
            let latest = wrapMinuteOfDay(latestMin)
            let span = Int(clamp(Double(windowMinutes), min: 0.0, max: Double(maxLightSleepWindowMin)))
            let earliest = wrapMinuteOfDay(latest - span)
            if isAtOrPastCeiling(current: current, ceiling: latest) {
                return .fallbackExactTime
            }
            if isInsideWindow(current: current, earliest: earliest, latest: latest),
               (currentStage == .light || currentStage == .awake) {
                let stageLabel = currentStage == .awake ? "Awake" : "Light sleep"
                return .triggerNow(reason: "\(stageLabel) in wake window")
            }
            return .wait

        case let .inTheGreen(targetRecovery, earliestMin, latestMin):
            let earliest = wrapMinuteOfDay(earliestMin)
            let latest = wrapMinuteOfDay(latestMin)
            let goal = clamp(targetRecovery, min: 0.0, max: 100.0)
            if isAtOrPastCeiling(current: current, ceiling: latest) {
                return .fallbackExactTime
            }
            if isInsideWindow(current: current, earliest: earliest, latest: latest),
               let recovery = provisionalRecovery, recovery >= goal {
                let pct = Int(roundHalfAwayFromZero(recovery))
                return .triggerNow(reason: "In the green (\(pct)%)")
            }
            return .wait
        }
    }

    // MARK: - Formatting & Clock Helpers

    /// Wrap any integer minute value into `0..<1440`.
    public static func wrapMinuteOfDay(_ minute: Int) -> Int {
        let r = minute % minutesPerDay
        return r < 0 ? r + minutesPerDay : r
    }

    /// Forward circular distance in minutes from `start` to `end` in `0..<1440`.
    public static func forwardMinutes(from start: Int, to end: Int) -> Int {
        wrapMinuteOfDay(end - start)
    }

    /// Format a minute of day as locale-free 24-hour `"HH:MM"`.
    public static func formatClock(_ minuteOfDay: Int) -> String {
        let m = wrapMinuteOfDay(minuteOfDay)
        return String(format: "%02d:%02d", m / 60, m % 60)
    }

    /// Format a duration in minutes as `"Xh Ym"` (or `"Ym"` if under one hour).
    public static func formatDuration(_ minutes: Double) -> String {
        let total = max(0, Int(roundHalfAwayFromZero(minutes)))
        let h = total / 60
        let m = total % 60
        if h == 0 { return "\(m)m" }
        if m == 0 { return "\(h)h" }
        return "\(h)h \(m)m"
    }

    // MARK: - Internal helpers

    static func isAtOrPastCeiling(current: Int, ceiling: Int) -> Bool {
        forwardMinutes(from: wrapMinuteOfDay(ceiling), to: wrapMinuteOfDay(current)) < postLatestGraceMin
    }

    static func isInsideWindow(current: Int, earliest: Int, latest: Int) -> Bool {
        let span = forwardMinutes(from: earliest, to: latest)
        guard span > 0 else { return false }
        let elapsed = forwardMinutes(from: earliest, to: current)
        return elapsed < span
    }

    static func clamp(_ value: Double, min lo: Double, max hi: Double) -> Double {
        Swift.min(Swift.max(value, lo), hi)
    }

    /// Round half-away-from-zero (mirrors Kotlin `SleepPlannerEngine.roundHalfAwayFromZero`).
    static func roundHalfAwayFromZero(_ v: Double) -> Double {
        v.rounded(.toNearestOrAwayFromZero)
    }

    /// Round to 1 decimal place using half-away-from-zero semantics.
    static func round1(_ v: Double) -> Double {
        roundHalfAwayFromZero(v * 10.0) / 10.0
    }
}
