import XCTest
@testable import StrandAnalytics

final class Spo2EstimatorTests: XCTestCase {

    // MARK: - Synthetic PPG fixture generator

    /// Generate an integer number of sinusoidal cardiac cycles at a known ratio of ratios `R`.
    /// Uses `irPi = irAc / irDc` and `redPi = R * irPi`, so `R = (AC_red / DC_red) / (AC_ir / DC_ir)`.
    private func syntheticPpg(
        ratio: Double,
        count: Int = 128,
        cycles: Double = 4.0,
        startTs: Double = 0.0,
        dt: Double = 0.04,
        redDc: Double = 40_000.0,
        irDc: Double = 80_000.0,
        irPeakPerfusion: Double = 0.02,
        motion: Double? = 0.02
    ) -> [Spo2Estimator.Sample] {
        let redPeakPerfusion = ratio * irPeakPerfusion
        return (0..<count).map { i in
            let phase = 2.0 * Double.pi * cycles * Double(i) / Double(count)
            let wave = sin(phase)
            let red = redDc * (1.0 + redPeakPerfusion * wave)
            let ir = irDc * (1.0 + irPeakPerfusion * wave)
            return Spo2Estimator.Sample(
                ts: startTs + Double(i) * dt,
                red: red,
                ir: ir,
                motionMagnitude: motion
            )
        }
    }

    // MARK: - Calibration recovery (RMS & Peak-to-Peak)

    func testRecovers98_95_90PercentFromKnownRatiosRms() {
        let targets: [Double] = [98.0, 95.0, 90.0]
        for target in targets {
            guard let r = Spo2Estimator.ratioForTargetSpo2(target) else {
                return XCTFail("Failed to invert calibration for target \(target)%")
            }
            let samples = syntheticPpg(ratio: r, count: 128, cycles: 4.0)
            let result = Spo2Estimator.evaluateWindow(samples, config: .init(acMethod: .rms))
            XCTAssertNil(result.rejection, "Expected valid window for \(target)%")
            XCTAssertEqual(result.ratioOfRatios, r, accuracy: 1e-4)
            XCTAssertEqual(result.spo2Pct, target, accuracy: 0.05)
            XCTAssertGreaterThan(result.perfusionIndex, 0.01)
        }
    }

    func testRecovers98_95_90PercentFromKnownRatiosPeakToPeak() {
        let targets: [Double] = [98.0, 95.0, 90.0]
        for target in targets {
            guard let r = Spo2Estimator.ratioForTargetSpo2(target) else {
                return XCTFail("Failed to invert calibration for target \(target)%")
            }
            let samples = syntheticPpg(ratio: r, count: 128, cycles: 4.0)
            let result = Spo2Estimator.evaluateWindow(samples, config: .init(acMethod: .peakToPeak))
            XCTAssertNil(result.rejection)
            XCTAssertEqual(result.ratioOfRatios, r, accuracy: 1e-4)
            XCTAssertEqual(result.spo2Pct, target, accuracy: 0.05)
        }
    }

    func testClampsSpo2To70And100Bounds() {
        // Very low R within physiological acceptance window produces > 100 before clamp
        let highSpo2 = Spo2Estimator.Calibration.experimentalDefault.estimate(ratio: 0.30)
        XCTAssertEqual(highSpo2, 100.0)

        // High R within physiological acceptance window produces < 70 before clamp
        let lowSpo2 = Spo2Estimator.Calibration.experimentalDefault.estimate(ratio: 2.0)
        XCTAssertEqual(lowSpo2, 70.0)
    }

    // MARK: - Rejection gates

    func testRejectsHighMotionWindow() {
        let r = Spo2Estimator.ratioForTargetSpo2(97.0)!
        var samples = syntheticPpg(ratio: r, motion: 0.03)
        samples[40] = Spo2Estimator.Sample(ts: samples[40].ts, red: samples[40].red, ir: samples[40].ir, motionMagnitude: 0.45)

        let result = Spo2Estimator.evaluateWindow(samples, config: .init(maxMotionMagnitude: 0.15))
        XCTAssertFalse(result.isValid)
        XCTAssertEqual(result.rejection, .highMotion)
    }

    func testAllowsWindowWhenMotionIsNil() {
        let r = Spo2Estimator.ratioForTargetSpo2(96.0)!
        let samples = syntheticPpg(ratio: r, motion: nil)
        let result = Spo2Estimator.evaluateWindow(samples)
        XCTAssertTrue(result.isValid)
        XCTAssertEqual(result.spo2Pct, 96.0, accuracy: 0.05)
    }

    func testRejectsSaturatedWindow() {
        let r = Spo2Estimator.ratioForTargetSpo2(97.0)!
        var samples = syntheticPpg(ratio: r)
        samples[10] = Spo2Estimator.Sample(ts: samples[10].ts, red: 262_143.0, ir: samples[10].ir, motionMagnitude: 0.01)

        let result = Spo2Estimator.evaluateWindow(samples, config: .init(saturationThreshold: 260_000.0))
        XCTAssertEqual(result.rejection, .saturated)
    }

    func testRejectsFlatLowPerfusionWindow() {
        let samples = (0..<128).map { i in
            Spo2Estimator.Sample(ts: Double(i) * 0.04, red: 40_000.0, ir: 80_000.0, motionMagnitude: 0.01)
        }
        let result = Spo2Estimator.evaluateWindow(samples)
        XCTAssertEqual(result.rejection, .lowPerfusion)
    }

    func testRejectsLowDcOffWristWindow() {
        let samples = (0..<128).map { i in
            Spo2Estimator.Sample(ts: Double(i) * 0.04, red: 15.0, ir: 20.0, motionMagnitude: 0.0)
        }
        let result = Spo2Estimator.evaluateWindow(samples, config: .init(minDc: 100.0))
        XCTAssertEqual(result.rejection, .lowDc)
    }

    func testRejectsOutOfRangeRatio() {
        let samples = syntheticPpg(ratio: 2.5)
        let result = Spo2Estimator.evaluateWindow(samples)
        XCTAssertEqual(result.rejection, .ratioOutOfRange)
    }

    func testRejectsInsufficientAndNonFiniteSamples() {
        let short = syntheticPpg(ratio: 0.55, count: 16)
        XCTAssertEqual(Spo2Estimator.evaluateWindow(short).rejection, .insufficientSamples)

        var bad = syntheticPpg(ratio: 0.55)
        bad[5] = Spo2Estimator.Sample(ts: bad[5].ts, red: .nan, ir: bad[5].ir)
        XCTAssertEqual(Spo2Estimator.evaluateWindow(bad).rejection, .nonFinite)
    }

    // MARK: - Nightly aggregation

    func testNightSummaryAggregatesMedianIqrAndRejections() {
        let config = Spo2Estimator.Config(windowSize: 128, windowStride: 128, minValidWindowsForNight: 3)
        let r97 = Spo2Estimator.ratioForTargetSpo2(97.0)!
        let r96 = Spo2Estimator.ratioForTargetSpo2(96.0)!
        let r98 = Spo2Estimator.ratioForTargetSpo2(98.0)!
        let r95 = Spo2Estimator.ratioForTargetSpo2(95.0)!

        var all = [Spo2Estimator.Sample]()
        all += syntheticPpg(ratio: r95, startTs: 0)
        all += syntheticPpg(ratio: r96, startTs: 10)
        all += syntheticPpg(ratio: r97, startTs: 20)
        all += syntheticPpg(ratio: r98, startTs: 30)
        // One high-motion window that must be excluded from median/IQR
        all += syntheticPpg(ratio: Spo2Estimator.ratioForTargetSpo2(85.0)!, startTs: 40, motion: 0.8)
        // One saturated window that must be excluded
        var satWindow = syntheticPpg(ratio: r97, startTs: 50)
        satWindow[20] = Spo2Estimator.Sample(ts: satWindow[20].ts, red: satWindow[20].red, ir: 262_000.0, motionMagnitude: 0.01)
        all += satWindow

        let summary = Spo2Estimator.estimateNight(samples: all, config: config)
        XCTAssertTrue(summary.isExperimental)
        XCTAssertEqual(summary.validWindowCount, 4)
        XCTAssertEqual(summary.rejectedWindowCount, 2)
        XCTAssertEqual(summary.rejectionCounts[.highMotion], 1)
        XCTAssertEqual(summary.rejectionCounts[.saturated], 1)

        // Median of [95, 96, 97, 98] = 96.5; Q1 = 95.75, Q3 = 97.25, IQR = 1.5
        XCTAssertEqual(summary.medianPct ?? 0, 96.5, accuracy: 0.05)
        XCTAssertEqual(summary.iqrPct ?? 0, 1.5, accuracy: 0.05)
        XCTAssertEqual(summary.quality, .experimentalGood)
    }

    func testNightSummaryMarksInsufficientWhenTooFewValidWindows() {
        let config = Spo2Estimator.Config(windowSize: 128, windowStride: 128, minValidWindowsForNight: 3)
        let r97 = Spo2Estimator.ratioForTargetSpo2(97.0)!
        let samples = syntheticPpg(ratio: r97, startTs: 0) + syntheticPpg(ratio: r97, startTs: 10)
        let summary = Spo2Estimator.estimateNight(samples: samples, config: config)
        XCTAssertEqual(summary.validWindowCount, 2)
        XCTAssertEqual(summary.quality, .experimentalInsufficientData)
        XCTAssertNotNil(summary.medianPct)
    }

    func testNightSummaryEmptyInputReturnsNilMedianAndInsufficient() {
        let summary = Spo2Estimator.estimateNight(samples: [])
        XCTAssertNil(summary.medianPct)
        XCTAssertNil(summary.iqrPct)
        XCTAssertEqual(summary.validWindowCount, 0)
        XCTAssertEqual(summary.quality, .experimentalInsufficientData)
        XCTAssertTrue(summary.isExperimental)
    }

    func testNightSummaryFlagsLowConsistencyWhenIqrIsWide() {
        let config = Spo2Estimator.Config(
            windowSize: 128,
            windowStride: 128,
            minValidWindowsForNight: 3,
            maxIqrForGoodQuality: 3.0
        )
        let all =
            syntheticPpg(ratio: Spo2Estimator.ratioForTargetSpo2(90.0)!, startTs: 0) +
            syntheticPpg(ratio: Spo2Estimator.ratioForTargetSpo2(91.0)!, startTs: 10) +
            syntheticPpg(ratio: Spo2Estimator.ratioForTargetSpo2(98.0)!, startTs: 20) +
            syntheticPpg(ratio: Spo2Estimator.ratioForTargetSpo2(99.0)!, startTs: 30)

        let summary = Spo2Estimator.estimateNight(samples: all, config: config)
        XCTAssertEqual(summary.validWindowCount, 4)
        XCTAssertGreaterThan(summary.iqrPct ?? 0, 3.0)
        XCTAssertEqual(summary.quality, .experimentalLowConsistency)
    }
}
