import XCTest
@testable import StrandAnalytics

final class SleepPlannerEngineTests: XCTestCase {

    // MARK: - Goal Mode Math (Peak / Perform / Get By)

    func testGoalModesScaleTotalNeedCorrectly() {
        let peak = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60,
            goalMode: .peak,
            baselineNeedMinutes: 480,
            dayEffort: 0,
            sleepDebtMin: 0,
            napMinutes: 0,
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0
        )
        let perform = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60,
            goalMode: .perform,
            baselineNeedMinutes: 480,
            dayEffort: 0,
            sleepDebtMin: 0,
            napMinutes: 0,
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0
        )
        let getBy = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60,
            goalMode: .getBy,
            baselineNeedMinutes: 480,
            dayEffort: 0,
            sleepDebtMin: 0,
            napMinutes: 0,
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0
        )

        XCTAssertEqual(peak.totalNeedMinutes, 480.0, accuracy: 1e-9)
        XCTAssertEqual(peak.targetSleepMinutes, 480.0, accuracy: 1e-9)
        XCTAssertEqual(peak.recommendedBedtimeMin, 23 * 60)

        XCTAssertEqual(perform.totalNeedMinutes, 480.0, accuracy: 1e-9)
        XCTAssertEqual(perform.targetSleepMinutes, 408.0, accuracy: 1e-9) // 85% of 480
        XCTAssertEqual(perform.recommendedBedtimeMin, 12)                // 07:00 - 6h48m = 00:12

        XCTAssertEqual(getBy.totalNeedMinutes, 480.0, accuracy: 1e-9)
        XCTAssertEqual(getBy.targetSleepMinutes, 336.0, accuracy: 1e-9)   // 70% of 480
        XCTAssertEqual(getBy.recommendedBedtimeMin, 84)                  // 07:00 - 5h36m = 01:24
    }

    // MARK: - Strain Adjustment

    func testStrainAdjustmentThresholdAndClamping() {
        XCTAssertEqual(SleepPlannerEngine.strainAdjustment(dayEffort: -10), 0.0, accuracy: 1e-9)
        XCTAssertEqual(SleepPlannerEngine.strainAdjustment(dayEffort: 0), 0.0, accuracy: 1e-9)
        XCTAssertEqual(SleepPlannerEngine.strainAdjustment(dayEffort: 20), 0.0, accuracy: 1e-9)
        XCTAssertEqual(SleepPlannerEngine.strainAdjustment(dayEffort: 60), 30.0, accuracy: 1e-9)
        XCTAssertEqual(SleepPlannerEngine.strainAdjustment(dayEffort: 100), 60.0, accuracy: 1e-9)
        XCTAssertEqual(SleepPlannerEngine.strainAdjustment(dayEffort: 140), 60.0, accuracy: 1e-9)
    }

    // MARK: - Debt, Nap & Overall Need Clamping

    func testDebtAndNapClamping() {
        let plan = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60,
            goalMode: .peak,
            baselineNeedMinutes: 480,
            dayEffort: 60,       // +30
            sleepDebtMin: 240,   // clamped to +120
            napMinutes: 150,     // clamped to -90
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0
        )
        XCTAssertEqual(plan.strainAdjustmentMinutes, 30.0, accuracy: 1e-9)
        XCTAssertEqual(plan.repayableDebtMinutes, 120.0, accuracy: 1e-9)
        XCTAssertEqual(plan.napCreditMinutes, 90.0, accuracy: 1e-9)
        XCTAssertEqual(plan.totalNeedMinutes, 540.0, accuracy: 1e-9) // 480 + 30 + 120 - 90
    }

    func testNegativeDebtAndNapIgnoredAndTotalNeedClamped() {
        let low = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60,
            baselineNeedMinutes: 300, // clamped to 360
            dayEffort: 0,
            sleepDebtMin: -45,        // clamped to 0
            napMinutes: 90            // -90 => 270, clamped to 360
        )
        XCTAssertEqual(low.baselineNeedMinutes, 360.0, accuracy: 1e-9)
        XCTAssertEqual(low.repayableDebtMinutes, 0.0, accuracy: 1e-9)
        XCTAssertEqual(low.napCreditMinutes, 90.0, accuracy: 1e-9)
        XCTAssertEqual(low.totalNeedMinutes, 360.0, accuracy: 1e-9)

        let high = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60,
            baselineNeedMinutes: 700, // clamped to 600
            dayEffort: 100,           // +60
            sleepDebtMin: 120,        // +120 => 780, clamped to 660
            napMinutes: -20           // clamped to 0
        )
        XCTAssertEqual(high.baselineNeedMinutes, 600.0, accuracy: 1e-9)
        XCTAssertEqual(high.napCreditMinutes, 0.0, accuracy: 1e-9)
        XCTAssertEqual(high.totalNeedMinutes, 660.0, accuracy: 1e-9)
    }

    // MARK: - Latency, Efficiency & Midnight Wrap-Around

    func testLatencyAndEfficiencyAdjustBedtimeAndWindDown() {
        let plan = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 7 * 60, // 07:00 = 420
            goalMode: .peak,
            baselineNeedMinutes: 480,
            sleepLatencyMinutes: 15,
            sleepEfficiency: 0.95,
            windDownLeadMinutes: 30
        )
        // timeInBed = 480 / 0.95 + 15 = 505.263... + 15 = 520.3
        XCTAssertEqual(plan.timeInBedMinutes, 520.3, accuracy: 1e-9)
        // 420 - 520 = -100 => 1340 = 22:20
        XCTAssertEqual(plan.recommendedBedtimeMin, 22 * 60 + 20)
        // 1340 - 30 = 1310 = 21:50
        XCTAssertEqual(plan.windDownMin, 21 * 60 + 50)
    }

    func testEfficiencyAndLatencyBoundsAreClamped() {
        let plan = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 8 * 60,
            baselineNeedMinutes: 480,
            sleepLatencyMinutes: 200, // clamped to 90
            sleepEfficiency: 0.10     // clamped to 0.50
        )
        XCTAssertEqual(plan.sleepLatencyMinutes, 90.0, accuracy: 1e-9)
        XCTAssertEqual(plan.sleepEfficiency, 0.50, accuracy: 1e-9)
        XCTAssertEqual(plan.timeInBedMinutes, 1050.0, accuracy: 1e-9) // 480 / 0.50 + 90
    }

    func testMidnightWrapAroundBedtimes() {
        // Wake 08:00, need 8h 30m => bedtime 23:30
        let lateNight = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 8 * 60,
            baselineNeedMinutes: 510,
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0,
            windDownLeadMinutes: 45
        )
        XCTAssertEqual(lateNight.recommendedBedtimeMin, 23 * 60 + 30)
        XCTAssertEqual(lateNight.windDownMin, 22 * 60 + 45)

        // Wake 08:00, need 8h => bedtime 00:00 (exact midnight), wind-down 23:30
        let exactMidnight = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 8 * 60,
            baselineNeedMinutes: 480,
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0,
            windDownLeadMinutes: 30
        )
        XCTAssertEqual(exactMidnight.recommendedBedtimeMin, 0)
        XCTAssertEqual(exactMidnight.windDownMin, 23 * 60 + 30)

        // Wake 00:15 (wrapped from 24:15), need 8h => bedtime 16:15
        let shiftWorker = SleepPlannerEngine.computePlan(
            wakeMinuteOfDay: 1455,
            baselineNeedMinutes: 480,
            sleepLatencyMinutes: 0,
            sleepEfficiency: 1.0
        )
        XCTAssertEqual(shiftWorker.recommendedWakeMin, 15)
        XCTAssertEqual(shiftWorker.recommendedBedtimeMin, 16 * 60 + 15)
    }

    // MARK: - SmartWakeStage Parsing

    func testSmartWakeStageNormalization() {
        XCTAssertEqual(SmartWakeStage.from(raw: "wake"), .awake)
        XCTAssertEqual(SmartWakeStage.from(raw: " Awake "), .awake)
        XCTAssertEqual(SmartWakeStage.from(raw: "LIGHT"), .light)
        XCTAssertEqual(SmartWakeStage.from(raw: "deep"), .deep)
        XCTAssertEqual(SmartWakeStage.from(raw: "REM"), .rem)
        XCTAssertEqual(SmartWakeStage.from(raw: "unscored"), .unknown)
    }

    // MARK: - Smart Wake Mode 1: Exact Time

    func testSmartWakeExactTime() {
        // Before alarm
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 59,
                accumulatedSleepMinutes: 500,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 90,
                mode: .exactTime,
                scheduledWakeMin: 7 * 60
            ),
            .wait
        )

        // At exact alarm time
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 7 * 60,
                accumulatedSleepMinutes: 300,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: nil,
                mode: .exactTime,
                scheduledWakeMin: 7 * 60
            ),
            .fallbackExactTime
        )

        // Missing scheduled wake time safely waits
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 7 * 60,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 80,
                mode: .exactTime,
                scheduledWakeMin: nil
            ),
            .wait
        )

        // Midnight wrap-around: alarm 00:10, current 23:55 -> wait; 00:10 -> fallback
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 23 * 60 + 55,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 80,
                mode: .exactTime,
                scheduledWakeMin: 10
            ),
            .wait
        )
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 15,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: 80,
                mode: .exactTime,
                scheduledWakeMin: 10
            ),
            .fallbackExactTime
        )
    }

    // MARK: - Smart Wake Mode 2: Sleep Goal Met

    func testSmartWakeSleepGoalMet() {
        let mode = SmartWakeMode.sleepGoalMet(earliestMin: 6 * 60, latestMin: 7 * 60)

        // Before earliest window even if goal met -> wait
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 5 * 60 + 59,
                accumulatedSleepMinutes: 500,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: mode
            ),
            .wait
        )

        // Inside window, goal not yet met -> wait
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 30,
                accumulatedSleepMinutes: 479,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: mode
            ),
            .wait
        )

        // Inside window, goal exactly met -> triggerNow
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 31,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .rem,
                provisionalRecovery: nil,
                mode: mode
            ),
            .triggerNow(reason: "Sleep goal reached")
        )

        // At latest ceiling even when short of goal -> fail-safe fallbackExactTime
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 7 * 60,
                accumulatedSleepMinutes: 350,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: nil,
                mode: mode
            ),
            .fallbackExactTime
        )

        // Overnight wrap-around window: 23:30..<00:30
        let wrapMode = SmartWakeMode.sleepGoalMet(earliestMin: 23 * 60 + 30, latestMin: 30)
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 23 * 60 + 45,
                accumulatedSleepMinutes: 485,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: wrapMode
            ),
            .triggerNow(reason: "Sleep goal reached")
        )
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 30,
                accumulatedSleepMinutes: 400,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: nil,
                mode: wrapMode
            ),
            .fallbackExactTime
        )
    }

    // MARK: - Smart Wake Mode 3: Light Sleep Window

    func testSmartWakeLightSleepWindow() {
        let mode = SmartWakeMode.lightSleepWindow(windowMinutes: 30, latestMin: 7 * 60) // 06:30..<07:00

        // Before window even in light sleep -> wait
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 29,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: mode
            ),
            .wait
        )

        // Inside window in deep / rem / unknown -> wait
        for stage in [SmartWakeStage.deep, .rem, .unknown] {
            XCTAssertEqual(
                SleepPlannerEngine.evaluateSmartWake(
                    currentMinuteOfDay: 6 * 60 + 40,
                    accumulatedSleepMinutes: 480,
                    targetSleepMinutes: 480,
                    currentStage: stage,
                    provisionalRecovery: nil,
                    mode: mode
                ),
                .wait,
                "Expected wait for stage \(stage)"
            )
        }

        // Inside window in light or awake -> triggerNow
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 30,
                accumulatedSleepMinutes: 420,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: mode
            ),
            .triggerNow(reason: "Light sleep in wake window")
        )
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 50,
                accumulatedSleepMinutes: 420,
                targetSleepMinutes: 480,
                currentStage: .awake,
                provisionalRecovery: nil,
                mode: mode
            ),
            .triggerNow(reason: "Awake in wake window")
        )

        // At latest ceiling in deep sleep -> fail-safe fallbackExactTime
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 7 * 60,
                accumulatedSleepMinutes: 420,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: nil,
                mode: mode
            ),
            .fallbackExactTime
        )

        // Wrap-around window crossing midnight: 30m before 00:15 => 23:45..<00:15
        let wrapMode = SmartWakeMode.lightSleepWindow(windowMinutes: 30, latestMin: 15)
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 23 * 60 + 50,
                accumulatedSleepMinutes: 400,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: wrapMode
            ),
            .triggerNow(reason: "Light sleep in wake window")
        )

        // Zero-width window acts as exact fail-safe
        let zeroWindow = SmartWakeMode.lightSleepWindow(windowMinutes: 0, latestMin: 7 * 60)
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 59,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: zeroWindow
            ),
            .wait
        )
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 7 * 60,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: nil,
                mode: zeroWindow
            ),
            .fallbackExactTime
        )
    }

    // MARK: - Smart Wake Mode 4: In the Green

    func testSmartWakeInTheGreen() {
        let mode = SmartWakeMode.inTheGreen(
            targetRecovery: 67.0,
            earliestMin: 6 * 60,
            latestMin: 7 * 60
        )

        // Before earliest even with high recovery -> wait
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 5 * 60 + 59,
                accumulatedSleepMinutes: 480,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 88,
                mode: mode
            ),
            .wait
        )

        // Inside window with nil recovery -> wait
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 20,
                accumulatedSleepMinutes: 450,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: nil,
                mode: mode
            ),
            .wait
        )

        // Inside window below threshold -> wait
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 20,
                accumulatedSleepMinutes: 450,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 66.9,
                mode: mode
            ),
            .wait
        )

        // Inside window meeting threshold -> triggerNow
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 20,
                accumulatedSleepMinutes: 450,
                targetSleepMinutes: 480,
                currentStage: .rem,
                provisionalRecovery: 67.0,
                mode: mode
            ),
            .triggerNow(reason: "In the green (67%)")
        )

        // Inside window exceeding threshold -> triggerNow
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 6 * 60 + 45,
                accumulatedSleepMinutes: 470,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 82.6,
                mode: mode
            ),
            .triggerNow(reason: "In the green (83%)")
        )

        // At latest ceiling with low/nil recovery -> fail-safe fallbackExactTime
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 7 * 60,
                accumulatedSleepMinutes: 400,
                targetSleepMinutes: 480,
                currentStage: .deep,
                provisionalRecovery: 41,
                mode: mode
            ),
            .fallbackExactTime
        )

        // Overnight wrap-around window: 23:30..<00:30
        let wrapMode = SmartWakeMode.inTheGreen(targetRecovery: 67.0, earliestMin: 23 * 60 + 30, latestMin: 30)
        XCTAssertEqual(
            SleepPlannerEngine.evaluateSmartWake(
                currentMinuteOfDay: 5,
                accumulatedSleepMinutes: 450,
                targetSleepMinutes: 480,
                currentStage: .light,
                provisionalRecovery: 74.0,
                mode: wrapMode
            ),
            .triggerNow(reason: "In the green (74%)")
        )
    }

    // MARK: - Formatting Helpers

    func testFormattingHelpers() {
        XCTAssertEqual(SleepPlannerEngine.formatClock(0), "00:00")
        XCTAssertEqual(SleepPlannerEngine.formatClock(22 * 60 + 20), "22:20")
        XCTAssertEqual(SleepPlannerEngine.formatClock(-30), "23:30")
        XCTAssertEqual(SleepPlannerEngine.formatClock(1440 + 75), "01:15")

        XCTAssertEqual(SleepPlannerEngine.formatDuration(45), "45m")
        XCTAssertEqual(SleepPlannerEngine.formatDuration(480), "8h")
        XCTAssertEqual(SleepPlannerEngine.formatDuration(520.3), "8h 40m")
        XCTAssertEqual(SleepPlannerEngine.formatDuration(-5), "0m")
    }
}
