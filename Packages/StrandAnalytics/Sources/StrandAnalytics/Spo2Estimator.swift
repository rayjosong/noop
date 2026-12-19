import Foundation

// Spo2Estimator.swift — experimental on-device Beer-Lambert AC/DC ratio-of-ratios SpO2 estimator.
//
// Pure, Sendable, deterministic math. NO clinical validation, NO device I/O, and NO claim that raw
// optical channels on any strap are wavelength-calibrated: WHOOP 4.0 and 5.0/MG optical calibration
// coefficients remain unvalidated against hardware/reference oximetry (see docs/WHOOP_PARITY_PLAN.md §1.3).
//
// Method (standard dual-wavelength reflectance pulse oximetry):
//   1. Partition (ts, red, ir, motionMagnitude?) samples into sliding windows.
//   2. Reject windows that are too short, non-finite, high-motion, saturated, or low-DC.
//   3. For each channel compute DC = mean(x) and AC = RMS or peak-to-peak of mean-centered (x - DC).
//   4. Perfusion index PI = AC_ir / DC_ir; reject when PI < minPerfusionIndex or AC_red <= 0.
//   5. Ratio of ratios R = (AC_red / DC_red) / (AC_ir / DC_ir).
//   6. Experimental quadratic calibration: SpO2 = a - b*R - c*R^2, clamped to [70, 100].
//   7. Aggregate valid windows into nightly median, IQR (Q3 - Q1), valid window count, and quality flag.
//
// Kotlin twin: `com.noop.analytics.Spo2Estimator` — keep constants, rejection order, and math identical.

public enum Spo2Estimator {

    /// Hard output clamp bounds (% SpO2).
    public static let minSpo2Pct: Double = 70.0
    public static let maxSpo2Pct: Double = 100.0

    /// One dual-wavelength PPG observation with optional motion magnitude sample for stillness gating.
    public struct Sample: Equatable, Sendable {
        public let ts: Double
        public let red: Double
        public let ir: Double
        public let motionMagnitude: Double?

        public init(ts: Double, red: Double, ir: Double, motionMagnitude: Double? = nil) {
            self.ts = ts
            self.red = red
            self.ir = ir
            self.motionMagnitude = motionMagnitude
        }
    }

    /// How the pulsatile AC component is measured inside a mean-centered window.
    public enum AcMethod: String, Equatable, Sendable, CaseIterable {
        /// Root-mean-square amplitude around the window mean.
        case rms
        /// Peak-to-peak amplitude (max - min) around the window mean.
        case peakToPeak
    }

    /// Empirical Beer-Lambert quadratic calibration: `SpO2 = a - b*R - c*R^2`.
    public struct Calibration: Equatable, Sendable {
        public let a: Double
        public let b: Double
        public let c: Double

        public init(a: Double, b: Double, c: Double) {
            self.a = a
            self.b = b
            self.c = c
        }

        /// Experimental default curve inspired by textbook Red/IR reflectance oximetry
        /// (R ≈ 0.50 → ~98%, R ≈ 0.63 → ~95%, R ≈ 0.82 → ~90%). NOT clinically calibrated.
        public static let experimentalDefault = Calibration(a: 110.0, b: 22.0, c: 3.0)

        /// Apply the quadratic curve and clamp to `[minSpo2Pct, maxSpo2Pct]`.
        public func estimate(ratio r: Double) -> Double {
            let raw = a - b * r - c * r * r
            return min(max(raw, minSpo2Pct), maxSpo2Pct)
        }
    }

    /// Tuning and gating parameters for window evaluation and nightly aggregation.
    public struct Config: Equatable, Sendable {
        public let windowSize: Int
        public let windowStride: Int
        public let minValidSamples: Int
        public let maxMotionMagnitude: Double
        public let minDc: Double
        public let saturationThreshold: Double
        public let minPerfusionIndex: Double
        public let minRatio: Double
        public let maxRatio: Double
        public let minValidWindowsForNight: Int
        public let maxIqrForGoodQuality: Double
        public let acMethod: AcMethod
        public let calibration: Calibration

        public init(
            windowSize: Int = 128,
            windowStride: Int = 64,
            minValidSamples: Int = 32,
            maxMotionMagnitude: Double = 0.15,
            minDc: Double = 100.0,
            saturationThreshold: Double = 260_000.0,
            minPerfusionIndex: Double = 0.002,
            minRatio: Double = 0.3,
            maxRatio: Double = 2.0,
            minValidWindowsForNight: Int = 3,
            maxIqrForGoodQuality: Double = 3.0,
            acMethod: AcMethod = .rms,
            calibration: Calibration = .experimentalDefault
        ) {
            self.windowSize = max(windowSize, 4)
            self.windowStride = max(windowStride, 1)
            self.minValidSamples = min(max(minValidSamples, 4), self.windowSize)
            self.maxMotionMagnitude = maxMotionMagnitude
            self.minDc = minDc
            self.saturationThreshold = saturationThreshold
            self.minPerfusionIndex = minPerfusionIndex
            self.minRatio = minRatio
            self.maxRatio = maxRatio
            self.minValidWindowsForNight = max(minValidWindowsForNight, 1)
            self.maxIqrForGoodQuality = maxIqrForGoodQuality
            self.acMethod = acMethod
            self.calibration = calibration
        }
    }

    /// Reason a single window was excluded from the nightly aggregate.
    public enum WindowRejection: String, Equatable, Sendable, CaseIterable {
        case insufficientSamples
        case nonFinite
        case highMotion
        case saturated
        case lowDc
        case lowPerfusion
        case ratioOutOfRange
    }

    /// Diagnostic + derived output for a single PPG window.
    public struct WindowResult: Equatable, Sendable {
        public let startTs: Double
        public let endTs: Double
        public let acRed: Double
        public let dcRed: Double
        public let acIr: Double
        public let dcIr: Double
        public let perfusionIndex: Double
        public let ratioOfRatios: Double
        public let spo2Pct: Double
        public let rejection: WindowRejection?

        public var isValid: Bool { rejection == nil }

        public init(
            startTs: Double,
            endTs: Double,
            acRed: Double = 0.0,
            dcRed: Double = 0.0,
            acIr: Double = 0.0,
            dcIr: Double = 0.0,
            perfusionIndex: Double = 0.0,
            ratioOfRatios: Double = 0.0,
            spo2Pct: Double = 0.0,
            rejection: WindowRejection?
        ) {
            self.startTs = startTs
            self.endTs = endTs
            self.acRed = acRed
            self.dcRed = dcRed
            self.acIr = acIr
            self.dcIr = dcIr
            self.perfusionIndex = perfusionIndex
            self.ratioOfRatios = ratioOfRatios
            self.spo2Pct = spo2Pct
            self.rejection = rejection
        }
    }

    /// Night-level quality label. Every case is explicitly prefixed `experimental` so callers cannot
    /// accidentally present an unvalidated estimate as clinical-grade oximetry.
    public enum QualityFlag: String, Equatable, Sendable, CaseIterable {
        case experimentalInsufficientData
        case experimentalLowConsistency
        case experimentalModerate
        case experimentalGood
    }

    /// Aggregated nightly SpO2 summary over all evaluated windows.
    public struct NightSummary: Equatable, Sendable {
        public let medianPct: Double?
        public let iqrPct: Double?
        public let validWindowCount: Int
        public let rejectedWindowCount: Int
        public let rejectionCounts: [WindowRejection: Int]
        public let medianPerfusionIndex: Double?
        public let medianRatio: Double?
        public let quality: QualityFlag
        public let isExperimental: Bool
        public let windows: [WindowResult]

        public init(
            medianPct: Double?,
            iqrPct: Double?,
            validWindowCount: Int,
            rejectedWindowCount: Int,
            rejectionCounts: [WindowRejection: Int],
            medianPerfusionIndex: Double?,
            medianRatio: Double?,
            quality: QualityFlag,
            isExperimental: Bool = true,
            windows: [WindowResult]
        ) {
            self.medianPct = medianPct
            self.iqrPct = iqrPct
            self.validWindowCount = validWindowCount
            self.rejectedWindowCount = rejectedWindowCount
            self.rejectionCounts = rejectionCounts
            self.medianPerfusionIndex = medianPerfusionIndex
            self.medianRatio = medianRatio
            self.quality = quality
            self.isExperimental = isExperimental
            self.windows = windows
        }
    }

    // MARK: - Window evaluation

    /// Evaluate a single window of `(ts, red, ir, motionMagnitude?)` samples.
    public static func evaluateWindow(_ samples: [Sample], config: Config = Config()) -> WindowResult {
        let startTs = samples.first?.ts ?? 0.0
        let endTs = samples.last?.ts ?? startTs

        guard samples.count >= config.minValidSamples else {
            return WindowResult(startTs: startTs, endTs: endTs, rejection: .insufficientSamples)
        }

        var sumRed = 0.0
        var sumIr = 0.0
        for s in samples {
            guard s.ts.isFinite, s.red.isFinite, s.ir.isFinite else {
                return WindowResult(startTs: startTs, endTs: endTs, rejection: .nonFinite)
            }
            if let m = s.motionMagnitude {
                guard m.isFinite else {
                    return WindowResult(startTs: startTs, endTs: endTs, rejection: .nonFinite)
                }
                if abs(m) > config.maxMotionMagnitude {
                    return WindowResult(startTs: startTs, endTs: endTs, rejection: .highMotion)
                }
            }
            if s.red >= config.saturationThreshold || s.ir >= config.saturationThreshold {
                return WindowResult(startTs: startTs, endTs: endTs, rejection: .saturated)
            }
            sumRed += s.red
            sumIr += s.ir
        }

        let n = Double(samples.count)
        let dcRed = sumRed / n
        let dcIr = sumIr / n

        guard dcRed >= config.minDc, dcIr >= config.minDc else {
            return WindowResult(
                startTs: startTs,
                endTs: endTs,
                dcRed: dcRed,
                dcIr: dcIr,
                rejection: .lowDc
            )
        }

        let acRed = computeAc(samples: samples, mean: dcRed, method: config.acMethod, isRed: true)
        let acIr = computeAc(samples: samples, mean: dcIr, method: config.acMethod, isRed: false)

        let piRed = acRed / dcRed
        let piIr = acIr / dcIr

        guard piIr.isFinite, piRed.isFinite, piIr >= config.minPerfusionIndex, piRed > 0.0 else {
            return WindowResult(
                startTs: startTs,
                endTs: endTs,
                acRed: acRed,
                dcRed: dcRed,
                acIr: acIr,
                dcIr: dcIr,
                perfusionIndex: piIr.isFinite ? piIr : 0.0,
                rejection: .lowPerfusion
            )
        }

        let ratio = piRed / piIr
        guard ratio.isFinite, ratio >= config.minRatio, ratio <= config.maxRatio else {
            return WindowResult(
                startTs: startTs,
                endTs: endTs,
                acRed: acRed,
                dcRed: dcRed,
                acIr: acIr,
                dcIr: dcIr,
                perfusionIndex: piIr,
                ratioOfRatios: ratio.isFinite ? ratio : 0.0,
                rejection: .ratioOutOfRange
            )
        }

        let spo2 = config.calibration.estimate(ratio: ratio)
        return WindowResult(
            startTs: startTs,
            endTs: endTs,
            acRed: acRed,
            dcRed: dcRed,
            acIr: acIr,
            dcIr: dcIr,
            perfusionIndex: piIr,
            ratioOfRatios: ratio,
            spo2Pct: spo2,
            rejection: nil
        )
    }

    // MARK: - Nightly aggregation

    /// Slide a window over `samples` and return nightly median, IQR, valid window count, and quality flag.
    public static func estimateNight(samples: [Sample], config: Config = Config()) -> NightSummary {
        var windows = [WindowResult]()
        if samples.count >= config.windowSize {
            var start = 0
            while start + config.windowSize <= samples.count {
                let slice = Array(samples[start..<(start + config.windowSize)])
                windows.append(evaluateWindow(slice, config: config))
                start += config.windowStride
            }
        } else if !samples.isEmpty {
            windows.append(evaluateWindow(samples, config: config))
        }

        var validSpo2 = [Double]()
        var validPi = [Double]()
        var validRatio = [Double]()
        var rejectionCounts = [WindowRejection: Int]()
        var rejectedCount = 0

        for w in windows {
            if let reason = w.rejection {
                rejectedCount += 1
                rejectionCounts[reason, default: 0] += 1
            } else {
                validSpo2.append(w.spo2Pct)
                validPi.append(w.perfusionIndex)
                validRatio.append(w.ratioOfRatios)
            }
        }

        guard !validSpo2.isEmpty else {
            return NightSummary(
                medianPct: nil,
                iqrPct: nil,
                validWindowCount: 0,
                rejectedWindowCount: rejectedCount,
                rejectionCounts: rejectionCounts,
                medianPerfusionIndex: nil,
                medianRatio: nil,
                quality: .experimentalInsufficientData,
                isExperimental: true,
                windows: windows
            )
        }

        let sortedSpo2 = validSpo2.sorted()
        let medianPct = quantile(sorted: sortedSpo2, p: 0.5)
        let q1 = quantile(sorted: sortedSpo2, p: 0.25)
        let q3 = quantile(sorted: sortedSpo2, p: 0.75)
        let iqrPct = q3 - q1

        let medianPi = quantile(sorted: validPi.sorted(), p: 0.5)
        let medianR = quantile(sorted: validRatio.sorted(), p: 0.5)

        let quality = classifyQuality(
            validCount: validSpo2.count,
            rejectedCount: rejectedCount,
            iqrPct: iqrPct,
            config: config
        )

        return NightSummary(
            medianPct: medianPct,
            iqrPct: iqrPct,
            validWindowCount: validSpo2.count,
            rejectedWindowCount: rejectedCount,
            rejectionCounts: rejectionCounts,
            medianPerfusionIndex: medianPi,
            medianRatio: medianR,
            quality: quality,
            isExperimental: true,
            windows: windows
        )
    }

    // MARK: - Helpers

    /// Solve `a - b*R - c*R^2 = targetPct` for the positive physiological root `R`.
    /// Useful for synthetic waveform tests and offline curve checks.
    public static func ratioForTargetSpo2(
        _ targetPct: Double,
        calibration: Calibration = .experimentalDefault
    ) -> Double? {
        if calibration.c == 0.0 {
            guard calibration.b != 0.0 else { return nil }
            let r = (calibration.a - targetPct) / calibration.b
            return r > 0.0 && r.isFinite ? r : nil
        }
        // c*R^2 + b*R + (targetPct - a) = 0
        let disc = calibration.b * calibration.b - 4.0 * calibration.c * (targetPct - calibration.a)
        guard disc >= 0.0 else { return nil }
        let sqrtDisc = sqrt(disc)
        let r1 = (-calibration.b + sqrtDisc) / (2.0 * calibration.c)
        let r2 = (-calibration.b - sqrtDisc) / (2.0 * calibration.c)
        let candidates = [r1, r2].filter { $0 > 0.0 && $0.isFinite }.sorted()
        return candidates.first
    }

    private static func computeAc(
        samples: [Sample],
        mean: Double,
        method: AcMethod,
        isRed: Bool
    ) -> Double {
        switch method {
        case .rms:
            var sumSq = 0.0
            for s in samples {
                let d = (isRed ? s.red : s.ir) - mean
                sumSq += d * d
            }
            return sqrt(sumSq / Double(samples.count))
        case .peakToPeak:
            var lo = Double.infinity
            var hi = -Double.infinity
            for s in samples {
                let d = (isRed ? s.red : s.ir) - mean
                if d < lo { lo = d }
                if d > hi { hi = d }
            }
            return hi - lo
        }
    }

    /// Type-7 linear-interpolated quantile on a pre-sorted, non-empty array (`p` in `0...1`).
    static func quantile(sorted: [Double], p: Double) -> Double {
        guard !sorted.isEmpty else { return 0.0 }
        if sorted.count == 1 { return sorted[0] }
        let clampedP = min(max(p, 0.0), 1.0)
        let index = clampedP * Double(sorted.count - 1)
        let lower = Int(floor(index))
        let upper = Int(ceil(index))
        if lower == upper { return sorted[lower] }
        let weight = index - Double(lower)
        return sorted[lower] + (sorted[upper] - sorted[lower]) * weight
    }

    private static func classifyQuality(
        validCount: Int,
        rejectedCount: Int,
        iqrPct: Double,
        config: Config
    ) -> QualityFlag {
        if validCount < config.minValidWindowsForNight {
            return .experimentalInsufficientData
        }
        if iqrPct > config.maxIqrForGoodQuality {
            return .experimentalLowConsistency
        }
        let total = validCount + rejectedCount
        let validFraction = total > 0 ? Double(validCount) / Double(total) : 0.0
        if validFraction >= 0.6 && iqrPct <= config.maxIqrForGoodQuality * 0.5 {
            return .experimentalGood
        }
        return .experimentalModerate
    }
}
