import Foundation
import WhoopProtocol
import WhoopStore

// MuscularLoadScorer.swift — IMU-assisted muscular load, blended strain & progression helpers.
//
// Phase 2 (Strength Trainer Parity): complements `LiftMetrics` (manual arithmetic) and
// `StrainScorer` (cardiovascular HR load) with:
//   1. Mechanical tonnage, bodyweight-normalized load, and RPE intensity scaling.
//   2. IMU kinematic load from raw 6-axis strap accelerometer/gyroscope samples
//      (AC RMS acceleration, concentric impulse, estimated rep count, velocity-loss proxy).
//   3. Muscular Strain on NOOP's 0–100 Effort axis and WHOOP's 0–21 axis using the exact
//      same logarithmic curve as `StrainScorer.trimpToStrain`.
//   4. Blended Cardiovascular + Muscular Strain computed additively in pre-log TRIMP space
//      so high-HR cardio is never double-counted while heavy low-HR lifting meaningfully
//      raises total Effort.
//   5. Strength Progression helpers: Epley & Brzycki 1RM estimates, PR detection, and
//      fractional weekly set volume per `LiftMuscle`.
//
// PURE, Sendable, deterministic, offline. Kotlin twin: `com.noop.analytics.MuscularLoadScorer`.

public enum MuscularLoadScorer {

    // MARK: - Constants

    /// Log-map denominator for muscular load, matching `StrainScorer.strainDenominator`.
    public static let muscularLoadDenominator: Double = StrainScorer.strainDenominator

    /// Default RPE intensity multiplier applied when a working set has no RPE rating.
    public static let defaultRpeFactor: Double = 0.75

    /// Base intercept and slope for `rpeFactor = 0.40 + 0.06 * clamp(rpe, 1, 10)`.
    /// Maps RPE 1 -> 0.46, RPE 6 -> 0.76, RPE 8 -> 0.88, RPE 10 -> 1.00.
    public static let rpeFactorBase: Double = 0.40
    public static let rpeFactorSlope: Double = 0.06

    /// Conversion factor from bodyweight-normalized, RPE-weighted reps into pre-log load units.
    /// Calibrated so a typical 20-set x 8-rep x ~0.88 BW session (~123 units) lands near ~54 Effort
    /// (WHOOP ~11.4 / 21), matching real Strength Trainer sessions.
    public static let mechanicalToLoadScale: Double = 1.0

    /// Conversion factor from IMU kinematic load index into pre-log load units.
    public static let imuToLoadScale: Double = 0.25

    /// Minimum dynamic acceleration (g) required to register a rep peak.
    public static let minRepPeakAccelG: Double = 0.15

    /// Hysteresis fraction of `minRepPeakAccelG` below which the detector re-arms for the next rep.
    public static let repRearmFraction: Double = 0.30

    /// Minimum time between consecutive detected rep peaks (seconds).
    public static let minRepSeparationSec: Double = 0.65

    /// Minimum number of IMU samples required for kinematic analysis.
    public static let minImuSamples: Int = 4

    /// Maximum rep count accepted by both Epley and Brzycki 1RM formulas.
    public static let oneRepMaxRepCeiling: Int = LiftMetrics.oneRepMaxRepCeiling

    /// Default fraction of bodyweight moved for bodyweight exercises (e.g. pull-up/dip/push-up).
    public static let defaultBodyweightFactor: Double = 0.70

    // MARK: - Input / Output Types

    /// One logged set (with optional raw IMU capture) for muscular load computation.
    public struct SetInput: Equatable, Sendable, Codable {
        public let exercise: String
        public let reps: Int
        public let weightKg: Double
        public let rpe: Double?
        public let isWarmup: Bool
        public let isBodyweight: Bool
        public let bodyweightFactor: Double
        public let primaryMuscle: LiftMuscle?
        public let secondaryMuscles: [LiftMuscle]
        public let durationSec: Double?
        public let imuSamples: [RawImuSample]
        public let imuSampleRateHz: Int

        public init(
            exercise: String,
            reps: Int,
            weightKg: Double = 0.0,
            rpe: Double? = nil,
            isWarmup: Bool = false,
            isBodyweight: Bool = false,
            bodyweightFactor: Double = MuscularLoadScorer.defaultBodyweightFactor,
            primaryMuscle: LiftMuscle? = nil,
            secondaryMuscles: [LiftMuscle] = [],
            durationSec: Double? = nil,
            imuSamples: [RawImuSample] = [],
            imuSampleRateHz: Int = 100
        ) {
            self.exercise = exercise
            self.reps = reps
            self.weightKg = weightKg
            self.rpe = rpe
            self.isWarmup = isWarmup
            self.isBodyweight = isBodyweight
            self.bodyweightFactor = bodyweightFactor
            self.primaryMuscle = primaryMuscle
            self.secondaryMuscles = secondaryMuscles
            self.durationSec = durationSec
            self.imuSamples = imuSamples
            self.imuSampleRateHz = imuSampleRateHz
        }
    }

    /// Mechanical volume and intensity metrics across a set or session.
    public struct MechanicalLoadResult: Equatable, Sendable, Codable {
        /// Effective mechanical tonnage including normalized bodyweight load when applicable (kg).
        public let tonnageKg: Double
        /// Pure external load tonnage (weightKg * reps), excluding bodyweight contribution (kg).
        public let externalTonnageKg: Double
        /// Effective tonnage divided by user bodyweight (0 when bodyweight is unknown/zero).
        public let bodyweightNormalizedLoad: Double
        /// Mean RPE intensity scaling factor across performed working sets.
        public let meanRpeIntensityFactor: Double
        /// Intensity-weighted, bodyweight-normalized load score.
        public let relativeLoadScore: Double
        public let workingSets: Int
        public let totalReps: Int

        public init(
            tonnageKg: Double,
            externalTonnageKg: Double,
            bodyweightNormalizedLoad: Double,
            meanRpeIntensityFactor: Double,
            relativeLoadScore: Double,
            workingSets: Int,
            totalReps: Int
        ) {
            self.tonnageKg = tonnageKg
            self.externalTonnageKg = externalTonnageKg
            self.bodyweightNormalizedLoad = bodyweightNormalizedLoad
            self.meanRpeIntensityFactor = meanRpeIntensityFactor
            self.relativeLoadScore = relativeLoadScore
            self.workingSets = workingSets
            self.totalReps = totalReps
        }
    }

    /// Kinematic load summary derived from raw 3-axis accelerometer + gyroscope samples.
    public struct ImuKinematicLoad: Equatable, Sendable, Codable {
        public let sampleCount: Int
        public let durationSec: Double
        /// RMS of dynamic acceleration magnitude (gravity removed), in g.
        public let rmsAccelG: Double
        /// Integral of positive dynamic acceleration above threshold over time, in g*s.
        public let concentricImpulseGs: Double
        /// Estimated repetition count detected from dynamic acceleration peaks.
        public let estimatedReps: Int
        /// Fatigue proxy in 0...1 comparing late-rep peak acceleration against early-rep peaks.
        public let velocityLossProxy: Double
        /// Composite non-negative kinematic load index.
        public let kinematicLoad: Double

        public init(
            sampleCount: Int,
            durationSec: Double,
            rmsAccelG: Double,
            concentricImpulseGs: Double,
            estimatedReps: Int,
            velocityLossProxy: Double,
            kinematicLoad: Double
        ) {
            self.sampleCount = sampleCount
            self.durationSec = durationSec
            self.rmsAccelG = rmsAccelG
            self.concentricImpulseGs = concentricImpulseGs
            self.estimatedReps = estimatedReps
            self.velocityLossProxy = velocityLossProxy
            self.kinematicLoad = kinematicLoad
        }

        public static let empty = ImuKinematicLoad(
            sampleCount: 0,
            durationSec: 0.0,
            rmsAccelG: 0.0,
            concentricImpulseGs: 0.0,
            estimatedReps: 0,
            velocityLossProxy: 0.0,
            kinematicLoad: 0.0
        )
    }

    /// Muscular strain scored onto NOOP's 0–100 Effort and WHOOP's 0–21 Strain scales.
    public struct MuscularStrainScore: Equatable, Sendable, Codable {
        public let muscularEffort: Double
        public let whoopMuscularStrain: Double
        public let rawLoadUnits: Double
        public let mechanicalLoad: MechanicalLoadResult
        public let imuLoad: ImuKinematicLoad

        public init(
            muscularEffort: Double,
            whoopMuscularStrain: Double,
            rawLoadUnits: Double,
            mechanicalLoad: MechanicalLoadResult,
            imuLoad: ImuKinematicLoad
        ) {
            self.muscularEffort = muscularEffort
            self.whoopMuscularStrain = whoopMuscularStrain
            self.rawLoadUnits = rawLoadUnits
            self.mechanicalLoad = mechanicalLoad
            self.imuLoad = imuLoad
        }
    }

    /// Combined cardiovascular + muscular strain with proportional attribution shares.
    public struct BlendedStrainResult: Equatable, Sendable, Codable {
        public let cardioEffort: Double
        public let muscularEffort: Double
        public let blendedEffort: Double
        public let whoopBlendedStrain: Double
        public let cardioShare: Double
        public let muscularShare: Double

        public init(
            cardioEffort: Double,
            muscularEffort: Double,
            blendedEffort: Double,
            whoopBlendedStrain: Double,
            cardioShare: Double,
            muscularShare: Double
        ) {
            self.cardioEffort = cardioEffort
            self.muscularEffort = muscularEffort
            self.blendedEffort = blendedEffort
            self.whoopBlendedStrain = whoopBlendedStrain
            self.cardioShare = cardioShare
            self.muscularShare = muscularShare
        }
    }

    /// Minimal historical set input for personal record (PR) detection.
    public struct HistoricalLiftEntry: Equatable, Sendable, Codable {
        public let exercise: String
        public let ts: Int
        public let weightKg: Double
        public let reps: Int
        public let isWarmup: Bool

        public init(
            exercise: String,
            ts: Int,
            weightKg: Double,
            reps: Int,
            isWarmup: Bool = false
        ) {
            self.exercise = exercise
            self.ts = ts
            self.weightKg = weightKg
            self.reps = reps
            self.isWarmup = isWarmup
        }
    }

    /// A detected personal best event for one exercise.
    public struct PerformanceRecord: Equatable, Sendable, Codable {
        public let exercise: String
        public let ts: Int
        public let weightKg: Double
        public let reps: Int
        public let estimatedOneRepMaxKg: Double?
        public let setVolumeKg: Double
        public let isWeightPR: Bool
        public let isOneRepMaxPR: Bool
        public let isVolumePR: Bool

        public init(
            exercise: String,
            ts: Int,
            weightKg: Double,
            reps: Int,
            estimatedOneRepMaxKg: Double?,
            setVolumeKg: Double,
            isWeightPR: Bool,
            isOneRepMaxPR: Bool,
            isVolumePR: Bool
        ) {
            self.exercise = exercise
            self.ts = ts
            self.weightKg = weightKg
            self.reps = reps
            self.estimatedOneRepMaxKg = estimatedOneRepMaxKg
            self.setVolumeKg = setVolumeKg
            self.isWeightPR = isWeightPR
            self.isOneRepMaxPR = isOneRepMaxPR
            self.isVolumePR = isVolumePR
        }
    }

    /// Minimal set input for weekly muscle volume rollups.
    public struct WeeklySetEntry: Equatable, Sendable, Codable {
        public let ts: Int
        public let primaryMuscle: LiftMuscle?
        public let secondaryMuscles: [LiftMuscle]
        public let isWarmup: Bool
        public let reps: Int?

        public init(
            ts: Int,
            primaryMuscle: LiftMuscle?,
            secondaryMuscles: [LiftMuscle] = [],
            isWarmup: Bool = false,
            reps: Int? = nil
        ) {
            self.ts = ts
            self.primaryMuscle = primaryMuscle
            self.secondaryMuscles = secondaryMuscles
            self.isWarmup = isWarmup
            self.reps = reps
        }
    }

    // MARK: - Scale Helpers

    /// Convert a 0–100 Effort value to WHOOP's 0–21 Strain axis, rounded to 2 dp.
    public static func whoopStrainValue(fromEffort effort: Double) -> Double {
        let clamped = min(max(effort, 0.0), StrainScorer.maxStrain)
        let scaled = clamped * (StrainScorer.whoopMaxStrain / StrainScorer.maxStrain)
        return round2(scaled)
    }

    /// Map RPE (1–10) to a monotonic intensity multiplier in [0.46, 1.00].
    /// Returns `defaultRpeFactor` when unrated.
    public static func rpeIntensityFactor(_ rpe: Double?) -> Double {
        guard let rpe, rpe.isFinite else { return defaultRpeFactor }
        let clamped = min(max(rpe, 1.0), 10.0)
        return rpeFactorBase + rpeFactorSlope * clamped
    }

    // MARK: - 1. Mechanical Tonnage & Relative Intensity

    /// Compute mechanical tonnage, bodyweight normalization, and RPE-weighted relative load.
    public static func mechanicalLoad(
        _ sets: [SetInput],
        bodyweightKg: Double
    ) -> MechanicalLoadResult {
        let validBw = bodyweightKg > 0 && bodyweightKg.isFinite ? bodyweightKg : 0.0
        var tonnage = 0.0
        var externalTonnage = 0.0
        var relativeScore = 0.0
        var factorSum = 0.0
        var workingSets = 0
        var totalReps = 0

        for s in sets {
            guard !s.isWarmup, s.reps > 0 else { continue }
            let extWeight = max(0.0, s.weightKg.isFinite ? s.weightKg : 0.0)
            let bwFactor = min(max(s.bodyweightFactor.isFinite ? s.bodyweightFactor : defaultBodyweightFactor, 0.0), 1.5)
            let effectiveWeight = s.isBodyweight ? (extWeight + validBw * bwFactor) : extWeight
            guard effectiveWeight > 0 else { continue }

            let repsDouble = Double(s.reps)
            let rpeFactor = rpeIntensityFactor(s.rpe)
            let setTonnage = effectiveWeight * repsDouble

            tonnage += setTonnage
            externalTonnage += extWeight * repsDouble
            factorSum += rpeFactor
            workingSets += 1
            totalReps += s.reps

            if validBw > 0 {
                relativeScore += (setTonnage / validBw) * rpeFactor
            } else {
                // Without bodyweight, fall back to a neutral 75 kg reference so relative load stays useful.
                relativeScore += (setTonnage / 75.0) * rpeFactor
            }
        }

        let bwNormalized = validBw > 0 ? (tonnage / validBw) : 0.0
        let meanFactor = workingSets > 0 ? (factorSum / Double(workingSets)) : 0.0

        return MechanicalLoadResult(
            tonnageKg: round2(tonnage),
            externalTonnageKg: round2(externalTonnage),
            bodyweightNormalizedLoad: round2(bwNormalized),
            meanRpeIntensityFactor: round4(meanFactor),
            relativeLoadScore: round2(relativeScore),
            workingSets: workingSets,
            totalReps: totalReps
        )
    }

    // MARK: - 2. IMU Kinematic Load

    /// Extract RMS acceleration, concentric impulse, estimated rep count, and velocity-loss proxy
    /// from a window of raw 6-axis IMU samples.
    public static func imuKinematicLoad(
        _ samples: [RawImuSample],
        sampleRateHz: Int
    ) -> ImuKinematicLoad {
        let n = samples.count
        guard n >= minImuSamples, sampleRateHz > 0 else { return .empty }

        let dt = 1.0 / Double(sampleRateHz)
        let durationSec = Double(n) * dt

        // 1. Dynamic acceleration magnitude (gravity DC removed).
        var amag = [Double]()
        amag.reserveCapacity(n)
        var sumMag = 0.0
        for s in samples {
            let m = (s.ax * s.ax + s.ay * s.ay + s.az * s.az).squareRoot()
            amag.append(m)
            sumMag += m
        }
        let meanMag = sumMag / Double(n)

        var ac = [Double]()
        ac.reserveCapacity(n)
        var sumSq = 0.0
        for m in amag {
            let d = m - meanMag
            ac.append(d)
            sumSq += d * d
        }
        let rmsAccelG = (sumSq / Double(n)).squareRoot()

        // 2. Smooth dynamic accel with a short boxcar window (~50 ms) to suppress sensor noise.
        let win = max(1, min(9, sampleRateHz / 20))
        var smoothed = [Double](repeating: 0.0, count: n)
        if win <= 1 {
            smoothed = ac
        } else {
            let half = win / 2
            for i in 0..<n {
                let lo = max(0, i - half)
                let hi = min(n - 1, i + half)
                var acc = 0.0
                for j in lo...hi { acc += ac[j] }
                smoothed[i] = acc / Double(hi - lo + 1)
            }
        }

        // 3. Concentric impulse: integral of positive dynamic accel above noise floor.
        let impulseThreshold = minRepPeakAccelG * 0.25
        var concentricImpulse = 0.0
        for v in smoothed where v > impulseThreshold {
            concentricImpulse += (v - impulseThreshold) * dt
        }

        // 4. Hysteresis peak detection for rep count + per-rep peak amplitudes.
        let minSepSamples = max(1, Int((minRepSeparationSec * Double(sampleRateHz)).rounded()))
        let rearmThreshold = minRepPeakAccelG * repRearmFraction
        var repPeaks: [Double] = []
        var armed = true
        var inPeak = false
        var currentPeakVal = 0.0
        var currentPeakIdx = 0
        var lastAcceptedIdx = -minSepSamples - 1

        for i in 0..<n {
            let v = smoothed[i]
            if armed {
                if v >= minRepPeakAccelG {
                    if !inPeak {
                        inPeak = true
                        currentPeakVal = v
                        currentPeakIdx = i
                    } else if v > currentPeakVal {
                        currentPeakVal = v
                        currentPeakIdx = i
                    }
                } else if inPeak && v <= rearmThreshold {
                    if currentPeakIdx - lastAcceptedIdx >= minSepSamples {
                        repPeaks.append(currentPeakVal)
                        lastAcceptedIdx = currentPeakIdx
                    }
                    inPeak = false
                    armed = false
                }
            }
            if v <= rearmThreshold {
                armed = true
            }
        }
        // Flush a trailing peak if the capture ended mid-rep.
        if inPeak && (currentPeakIdx - lastAcceptedIdx >= minSepSamples) {
            repPeaks.append(currentPeakVal)
        }

        // 5. Velocity-loss / fatigue proxy: drop from early-rep peaks to late-rep peaks.
        let velocityLoss: Double
        if repPeaks.count >= 2 {
            let k = max(1, repPeaks.count / 3)
            var earlySum = 0.0
            for i in 0..<k { earlySum += repPeaks[i] }
            let earlyMean = earlySum / Double(k)

            var lateSum = 0.0
            for i in (repPeaks.count - k)..<repPeaks.count { lateSum += repPeaks[i] }
            let lateMean = lateSum / Double(k)

            if earlyMean > 0 {
                velocityLoss = min(max((earlyMean - lateMean) / earlyMean, 0.0), 1.0)
            } else {
                velocityLoss = 0.0
            }
        } else {
            velocityLoss = 0.0
        }

        // 6. Composite kinematic load index.
        let kinematicLoad = (concentricImpulse * 10.0) + (rmsAccelG * durationSec * 2.0)

        return ImuKinematicLoad(
            sampleCount: n,
            durationSec: round2(durationSec),
            rmsAccelG: round4(rmsAccelG),
            concentricImpulseGs: round4(concentricImpulse),
            estimatedReps: repPeaks.count,
            velocityLossProxy: round4(velocityLoss),
            kinematicLoad: round4(kinematicLoad)
        )
    }

    /// Aggregate IMU kinematic load across multiple sets.
    public static func aggregateImuLoad(_ sets: [SetInput]) -> ImuKinematicLoad {
        var totalSamples = 0
        var totalDuration = 0.0
        var weightedRmsSq = 0.0
        var totalImpulse = 0.0
        var totalReps = 0
        var lossWeightedSum = 0.0
        var lossWeightTotal = 0.0
        var totalKinematic = 0.0

        for s in sets where !s.isWarmup {
            let load = imuKinematicLoad(s.imuSamples, sampleRateHz: s.imuSampleRateHz)
            guard load.sampleCount > 0 else { continue }
            totalSamples += load.sampleCount
            totalDuration += load.durationSec
            weightedRmsSq += load.rmsAccelG * load.rmsAccelG * Double(load.sampleCount)
            totalImpulse += load.concentricImpulseGs
            totalReps += load.estimatedReps
            if load.estimatedReps >= 2 {
                let w = Double(load.estimatedReps)
                lossWeightedSum += load.velocityLossProxy * w
                lossWeightTotal += w
            }
            totalKinematic += load.kinematicLoad
        }

        guard totalSamples > 0 else { return .empty }
        return ImuKinematicLoad(
            sampleCount: totalSamples,
            durationSec: round2(totalDuration),
            rmsAccelG: round4((weightedRmsSq / Double(totalSamples)).squareRoot()),
            concentricImpulseGs: round4(totalImpulse),
            estimatedReps: totalReps,
            velocityLossProxy: lossWeightTotal > 0 ? round4(lossWeightedSum / lossWeightTotal) : 0.0,
            kinematicLoad: round4(totalKinematic)
        )
    }

    // MARK: - 3. Muscular Strain (0–100 Effort / 0–21 WHOOP)

    /// Score muscular strain from mechanical set data and optional strap IMU captures.
    public static func muscularStrain(
        _ sets: [SetInput],
        bodyweightKg: Double
    ) -> MuscularStrainScore {
        let mech = mechanicalLoad(sets, bodyweightKg: bodyweightKg)
        let imu = aggregateImuLoad(sets)

        let rawLoad = max(0.0, mech.relativeLoadScore * mechanicalToLoadScale + imu.kinematicLoad * imuToLoadScale)
        let effort = min(StrainScorer.maxStrain, StrainScorer.trimpToStrain(rawLoad, denominator: muscularLoadDenominator))
        let whoop = whoopStrainValue(fromEffort: effort)

        return MuscularStrainScore(
            muscularEffort: round2(effort),
            whoopMuscularStrain: whoop,
            rawLoadUnits: round2(rawLoad),
            mechanicalLoad: mech,
            imuLoad: imu
        )
    }

    // MARK: - 4. Blended Cardiovascular + Muscular Strain

    /// Invert `StrainScorer`'s log map: `load = D^(effort/100) - 1`.
    public static func effortToLoadUnits(_ effort: Double, denominator: Double = StrainScorer.strainDenominator) -> Double {
        let clamped = min(max(effort.isFinite ? effort : 0.0, 0.0), StrainScorer.maxStrain)
        guard clamped > 0.0, denominator > 1.0 else { return 0.0 }
        return pow(denominator, clamped / StrainScorer.maxStrain) - 1.0
    }

    /// Combine cardiovascular Effort (0–100) and muscular Effort (0–100) additively in pre-log
    /// TRIMP space. Properties:
    /// - Bounded in `[0, 100]` (and `[0, 21]` WHOOP scale).
    /// - Monotonically non-decreasing in both inputs.
    /// - Exact identity when either input is 0.
    /// - Avoids double-counting high-HR cardio while meaningfully crediting low-HR heavy strength.
    public static func blendedStrain(
        cardioEffort: Double,
        muscularEffort: Double
    ) -> BlendedStrainResult {
        let c = min(max(cardioEffort.isFinite ? cardioEffort : 0.0, 0.0), StrainScorer.maxStrain)
        let m = min(max(muscularEffort.isFinite ? muscularEffort : 0.0, 0.0), StrainScorer.maxStrain)

        let cUnits = effortToLoadUnits(c)
        let mUnits = effortToLoadUnits(m)
        let totalUnits = cUnits + mUnits

        let blended = min(
            StrainScorer.maxStrain,
            StrainScorer.trimpToStrain(totalUnits, denominator: StrainScorer.strainDenominator)
        )
        let cardioShare = totalUnits > 0.0 ? round4(cUnits / totalUnits) : 0.0
        let muscularShare = totalUnits > 0.0 ? round4(mUnits / totalUnits) : 0.0

        return BlendedStrainResult(
            cardioEffort: round2(c),
            muscularEffort: round2(m),
            blendedEffort: round2(blended),
            whoopBlendedStrain: whoopStrainValue(fromEffort: blended),
            cardioShare: cardioShare,
            muscularShare: muscularShare
        )
    }

    // MARK: - 5. Strength Progression Helpers

    /// Epley estimated 1RM: `w * (1 + r/30)` (returns `w` for a single rep, nil above rep ceiling).
    public static func estimatedOneRepMaxEpley(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, weightKg.isFinite, reps > 0, reps <= oneRepMaxRepCeiling else { return nil }
        guard reps > 1 else { return weightKg }
        return weightKg * (1.0 + Double(reps) / 30.0)
    }

    /// Brzycki estimated 1RM: `w * (36 / (37 - r))` (returns `w` for a single rep, nil above rep ceiling).
    public static func estimatedOneRepMaxBrzycki(weightKg: Double, reps: Int) -> Double? {
        guard weightKg > 0, weightKg.isFinite, reps > 0, reps <= oneRepMaxRepCeiling else { return nil }
        guard reps > 1 else { return weightKg }
        return weightKg * (36.0 / (37.0 - Double(reps)))
    }

    /// Detect personal bests across chronological lift history (weight, Epley 1RM, single-set volume).
    /// Exercise matching is case-insensitive and whitespace-trimmed. Warmups and non-positive sets are ignored.
    public static func detectPersonalRecords(_ entries: [HistoricalLiftEntry]) -> [PerformanceRecord] {
        let sorted = entries
            .filter { !$0.isWarmup && $0.weightKg > 0 && $0.weightKg.isFinite && $0.reps > 0 }
            .sorted { a, b in
                if a.ts != b.ts { return a.ts < b.ts }
                return a.exercise.lowercased() < b.exercise.lowercased()
            }

        var bestWeight: [String: Double] = [:]
        var best1RM: [String: Double] = [:]
        var bestVolume: [String: Double] = [:]
        var records: [PerformanceRecord] = []

        for e in sorted {
            let trimmed = e.exercise.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { continue }
            let key = trimmed.lowercased()
            let setVol = e.weightKg * Double(e.reps)
            let e1rm = estimatedOneRepMaxEpley(weightKg: e.weightKg, reps: e.reps)

            let prevWeight = bestWeight[key]
            let prev1RM = best1RM[key]
            let prevVolume = bestVolume[key]

            let isWeightPR = prevWeight == nil || e.weightKg > prevWeight!
            let is1RMPR: Bool
            if let e1rm {
                is1RMPR = prev1RM == nil || e1rm > prev1RM!
            } else {
                is1RMPR = false
            }
            let isVolumePR = prevVolume == nil || setVol > prevVolume!

            if isWeightPR { bestWeight[key] = e.weightKg }
            if is1RMPR, let e1rm { best1RM[key] = e1rm }
            if isVolumePR { bestVolume[key] = setVol }

            if isWeightPR || is1RMPR || isVolumePR {
                records.append(PerformanceRecord(
                    exercise: trimmed,
                    ts: e.ts,
                    weightKg: e.weightKg,
                    reps: e.reps,
                    estimatedOneRepMaxKg: e1rm.map { round2($0) },
                    setVolumeKg: round2(setVol),
                    isWeightPR: isWeightPR,
                    isOneRepMaxPR: is1RMPR,
                    isVolumePR: isVolumePR
                ))
            }
        }
        return records
    }

    /// Fractional weekly set counts per muscle (direct = 1.0, indirect = 0.5), optionally filtered
    /// to `[windowStartTs, windowEndTs]` inclusive.
    public static func weeklyMuscleVolume(
        _ entries: [WeeklySetEntry],
        windowStartTs: Int? = nil,
        windowEndTs: Int? = nil
    ) -> [LiftMuscle: Double] {
        var counts: [LiftMuscle: Double] = [:]
        for e in entries {
            if e.isWarmup || !LiftMetrics.isPerformed(reps: e.reps) { continue }
            if let start = windowStartTs, e.ts < start { continue }
            if let end = windowEndTs, e.ts > end { continue }

            var seenSecondary = Set<LiftMuscle>()
            if let primary = e.primaryMuscle {
                counts[primary, default: 0.0] += LiftMuscle.directSetCredit
                seenSecondary.insert(primary)
            }
            for m in e.secondaryMuscles where seenSecondary.insert(m).inserted {
                counts[m, default: 0.0] += LiftMuscle.indirectSetCredit
            }
        }
        return counts
    }

    // MARK: - Rounding Helpers

    private static func round2(_ value: Double) -> Double {
        (value * 100.0).rounded() / 100.0
    }

    private static func round4(_ value: Double) -> Double {
        (value * 10_000.0).rounded() / 10_000.0
    }
}
