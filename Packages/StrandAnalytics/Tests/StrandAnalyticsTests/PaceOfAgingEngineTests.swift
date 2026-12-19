import XCTest
@testable import StrandAnalytics

final class PaceOfAgingEngineTests: XCTestCase {

    // MARK: - Reference Profiles

    private var referenceInputs: PaceOfAgingEngine.HealthspanInputs {
        .init(
            chronoAge: 40,
            restingHR: 65,
            vo2max: 45,
            expectedVO2max: 45,
            sleepHours: 7.5,
            sleepConsistency: 0.75,
            rmssd: 33,
            rmssdNorm: 33,
            dailySteps: 7000,
            weeklyZone1to3Minutes: 150,
            weeklyZone4to5Minutes: 75,
            weeklyStrengthMinutes: 60,
            leanBodyMassPct: 74
        )
    }

    private var healthyInputs: PaceOfAgingEngine.HealthspanInputs {
        .init(
            chronoAge: 40,
            restingHR: 52,
            vo2max: 55.5,
            expectedVO2max: 45,
            sleepHours: 7.5,
            sleepConsistency: 0.90,
            rmssd: 42,
            rmssdNorm: 33,
            dailySteps: 11000,
            weeklyZone1to3Minutes: 260,
            weeklyZone4to5Minutes: 120,
            weeklyStrengthMinutes: 120,
            leanBodyMassPct: 82
        )
    }

    private var stressedInputs: PaceOfAgingEngine.HealthspanInputs {
        .init(
            chronoAge: 40,
            restingHR: 80,
            vo2max: 34.5,
            expectedVO2max: 45,
            sleepHours: 5.5,
            sleepConsistency: 0.50,
            rmssd: 22,
            rmssdNorm: 33,
            dailySteps: 3000,
            weeklyZone1to3Minutes: 40,
            weeklyZone4to5Minutes: 10,
            weeklyStrengthMinutes: 0,
            leanBodyMassPct: 64
        )
    }

    // MARK: - Gating

    func testGatingBelowMinFactorsReturnsNil() {
        // 0 factors
        XCTAssertNil(PaceOfAgingEngine.computeHealthspan(recent30d: .init(chronoAge: 40)))
        // 3 factors (< minFactors = 4)
        XCTAssertNil(PaceOfAgingEngine.computeHealthspan(recent30d: .init(
            chronoAge: 40, restingHR: 60, sleepHours: 7.5, dailySteps: 8000
        )))
        // Non-positive chronoAge
        XCTAssertNil(PaceOfAgingEngine.computeHealthspan(recent30d: .init(
            chronoAge: 0, restingHR: 60, sleepHours: 7.5, sleepConsistency: 0.8, dailySteps: 8000
        )))
        // Exactly 4 factors succeeds
        let ok = PaceOfAgingEngine.computeHealthspan(recent30d: .init(
            chronoAge: 40, restingHR: 65, sleepHours: 7.5, sleepConsistency: 0.75, dailySteps: 7000
        ))
        XCTAssertNotNil(ok)
        XCTAssertEqual(ok?.factorsUsed, 4)
        XCTAssertEqual(ok?.hasBaselineComparison, false)
    }

    func testHalfSuppliedPairsDoNotCount() {
        // vo2max without expectedVO2max and rmssd without rmssdNorm are ignored → only 2 valid factors.
        XCTAssertNil(PaceOfAgingEngine.computeHealthspan(recent30d: .init(
            chronoAge: 40, restingHR: 60, vo2max: 50, rmssd: 45, dailySteps: 8000
        )))
    }

    // MARK: - Reference / Healthy / Stressed Profiles

    func testReferenceProfileIsNeutralAtOneX() {
        let r = PaceOfAgingEngine.computeHealthspan(recent30d: referenceInputs, baseline180d: referenceInputs)!
        XCTAssertEqual(r.bodyAge, 40.0, accuracy: 0.01)
        XCTAssertEqual(r.deltaYears, 0.0, accuracy: 0.01)
        XCTAssertEqual(r.paceOfAging, 1.0, accuracy: 0.01)
        XCTAssertEqual(r.paceCategory, .steady)
        XCTAssertEqual(r.vitality, 50.0, accuracy: 0.01)
        XCTAssertEqual(r.trendDeltaYears, 0.0, accuracy: 0.01)
        XCTAssertTrue(r.hasBaselineComparison)
        XCTAssertEqual(r.factorsUsed, 10)
    }

    func testHealthyVsStressedProfiles() {
        let healthy = PaceOfAgingEngine.computeHealthspan(recent30d: healthyInputs, baseline180d: healthyInputs)!
        let stressed = PaceOfAgingEngine.computeHealthspan(recent30d: stressedInputs, baseline180d: stressedInputs)!

        // Healthy reads younger with Pace < 1.0x
        XCTAssertLessThan(healthy.bodyAge, healthy.chronoAge)
        XCTAssertGreaterThan(healthy.deltaYears, 5.0)
        XCTAssertLessThan(healthy.paceOfAging, 0.9)
        XCTAssertEqual(healthy.paceCategory, .slower)
        XCTAssertGreaterThan(healthy.vitality, 65.0)

        // Stressed reads older with Pace > 1.0x
        XCTAssertGreaterThan(stressed.bodyAge, stressed.chronoAge)
        XCTAssertLessThan(stressed.deltaYears, -5.0)
        XCTAssertGreaterThan(stressed.paceOfAging, 1.2)
        XCTAssertLessThan(stressed.vitality, 35.0)

        // Clear separation
        XCTAssertLessThan(healthy.bodyAge, stressed.bodyAge)
        XCTAssertLessThan(healthy.paceOfAging, stressed.paceOfAging)
    }

    func testTrendAcceleratesOrSlowsPaceOfAging() {
        // Worsening from healthy (180d) to stressed (30d) accelerates Pace of Aging sharply.
        let worsening = PaceOfAgingEngine.computeHealthspan(recent30d: stressedInputs, baseline180d: healthyInputs)!
        let steadyStressed = PaceOfAgingEngine.computeHealthspan(recent30d: stressedInputs, baseline180d: stressedInputs)!
        XCTAssertGreaterThan(worsening.trendDeltaYears, 0.0)
        XCTAssertGreaterThan(worsening.paceOfAging, steadyStressed.paceOfAging)
        XCTAssertEqual(worsening.paceCategory, .accelerated)

        // Improving from stressed (180d) to healthy (30d) lowers Pace of Aging.
        let improving = PaceOfAgingEngine.computeHealthspan(recent30d: healthyInputs, baseline180d: stressedInputs)!
        XCTAssertLessThan(improving.trendDeltaYears, 0.0)
        XCTAssertLessThan(improving.paceOfAging, 1.0)
    }

    func testNewSensorInRecentWindowDoesNotCreatePhantomTrend() {
        let baseNoStrength = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 40, restingHR: 65, sleepHours: 7.5, sleepConsistency: 0.75, dailySteps: 7000
        )
        let recentWithStrength = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 40, restingHR: 65, sleepHours: 7.5, sleepConsistency: 0.75, dailySteps: 7000,
            weeklyStrengthMinutes: 180
        )
        let r = PaceOfAgingEngine.computeHealthspan(recent30d: recentWithStrength, baseline180d: baseNoStrength)!
        XCTAssertTrue(r.hasBaselineComparison)
        XCTAssertEqual(r.trendDeltaYears, 0.0, accuracy: 1e-9)
    }

    func testContributionYearsSumToDeltaAge() {
        let r = PaceOfAgingEngine.computeHealthspan(recent30d: healthyInputs)!
        let sumImpact = r.contributions.reduce(0.0) { $0 + $1.yearsImpact }
        XCTAssertEqual(sumImpact, -r.deltaYears, accuracy: 0.01)
    }

    // MARK: - Bounds & Clamps

    func testPaceOfAgingAndBodyAgeBounds() {
        let ultraHealthy = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 22, restingHR: 38, vo2max: 75, expectedVO2max: 40,
            sleepHours: 7.5, sleepConsistency: 1.0, rmssd: 95, rmssdNorm: 45,
            dailySteps: 18000, weeklyZone1to3Minutes: 600, weeklyZone4to5Minutes: 300,
            weeklyStrengthMinutes: 240, leanBodyMassPct: 90
        )
        let ultraStressed = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 85, restingHR: 115, vo2max: 14, expectedVO2max: 38,
            sleepHours: 3.0, sleepConsistency: 0.05, rmssd: 8, rmssdNorm: 25,
            dailySteps: 200, weeklyZone1to3Minutes: 0, weeklyZone4to5Minutes: 0,
            weeklyStrengthMinutes: 0, leanBodyMassPct: 45
        )

        let lowPace = PaceOfAgingEngine.computeHealthspan(recent30d: ultraHealthy, baseline180d: ultraStressed)!
        XCTAssertEqual(lowPace.paceOfAging, PaceOfAgingEngine.minPaceOfAging, accuracy: 1e-9)
        XCTAssertGreaterThanOrEqual(lowPace.bodyAge, PaceOfAgingEngine.minBodyAge)
        XCTAssertLessThanOrEqual(lowPace.vitality, 100.0)

        let highPace = PaceOfAgingEngine.computeHealthspan(recent30d: ultraStressed, baseline180d: ultraHealthy)!
        XCTAssertEqual(highPace.paceOfAging, PaceOfAgingEngine.maxPaceOfAging, accuracy: 1e-9)
        XCTAssertLessThanOrEqual(highPace.bodyAge, PaceOfAgingEngine.maxBodyAge)
        XCTAssertGreaterThanOrEqual(highPace.vitality, 0.0)
    }

    // MARK: - Monotonicity of Every Factor

    private func hazard(key: String, inputs: PaceOfAgingEngine.HealthspanInputs) -> Double {
        PaceOfAgingEngine.contributions(inputs).first { $0.key == key }!.lnHazard
    }

    func testEveryFactorIsMonotonic() {
        // Resting HR: lower → more protective (lower lnHazard)
        XCTAssertLessThan(
            hazard(key: "rhr", inputs: .init(chronoAge: 40, restingHR: 50)),
            hazard(key: "rhr", inputs: .init(chronoAge: 40, restingHR: 65))
        )
        XCTAssertLessThan(
            hazard(key: "rhr", inputs: .init(chronoAge: 40, restingHR: 65)),
            hazard(key: "rhr", inputs: .init(chronoAge: 40, restingHR: 80))
        )

        // VO2max: higher → more protective
        XCTAssertLessThan(
            hazard(key: "vo2max", inputs: .init(chronoAge: 40, vo2max: 52, expectedVO2max: 45)),
            hazard(key: "vo2max", inputs: .init(chronoAge: 40, vo2max: 45, expectedVO2max: 45))
        )
        XCTAssertLessThan(
            hazard(key: "vo2max", inputs: .init(chronoAge: 40, vo2max: 45, expectedVO2max: 45)),
            hazard(key: "vo2max", inputs: .init(chronoAge: 40, vo2max: 36, expectedVO2max: 45))
        )

        // Sleep hours: moving from short sleep toward 7.5h → lower lnHazard
        XCTAssertLessThan(
            hazard(key: "sleep", inputs: .init(chronoAge: 40, sleepHours: 7.5)),
            hazard(key: "sleep", inputs: .init(chronoAge: 40, sleepHours: 6.25))
        )
        XCTAssertLessThan(
            hazard(key: "sleep", inputs: .init(chronoAge: 40, sleepHours: 6.25)),
            hazard(key: "sleep", inputs: .init(chronoAge: 40, sleepHours: 5.5))
        )

        // Sleep consistency: higher → more protective
        XCTAssertLessThan(
            hazard(key: "consistency", inputs: .init(chronoAge: 40, sleepConsistency: 0.9)),
            hazard(key: "consistency", inputs: .init(chronoAge: 40, sleepConsistency: 0.7))
        )
        XCTAssertLessThan(
            hazard(key: "consistency", inputs: .init(chronoAge: 40, sleepConsistency: 0.7)),
            hazard(key: "consistency", inputs: .init(chronoAge: 40, sleepConsistency: 0.5))
        )

        // HRV (RMSSD): higher → more protective
        XCTAssertLessThan(
            hazard(key: "hrv", inputs: .init(chronoAge: 40, rmssd: 50, rmssdNorm: 33)),
            hazard(key: "hrv", inputs: .init(chronoAge: 40, rmssd: 33, rmssdNorm: 33))
        )
        XCTAssertLessThan(
            hazard(key: "hrv", inputs: .init(chronoAge: 40, rmssd: 33, rmssdNorm: 33)),
            hazard(key: "hrv", inputs: .init(chronoAge: 40, rmssd: 20, rmssdNorm: 33))
        )

        // Daily steps: higher → more protective
        XCTAssertLessThan(
            hazard(key: "steps", inputs: .init(chronoAge: 40, dailySteps: 10000)),
            hazard(key: "steps", inputs: .init(chronoAge: 40, dailySteps: 7000))
        )
        XCTAssertLessThan(
            hazard(key: "steps", inputs: .init(chronoAge: 40, dailySteps: 7000)),
            hazard(key: "steps", inputs: .init(chronoAge: 40, dailySteps: 3000))
        )

        // HR Zones 1–3: more weekly minutes → more protective
        XCTAssertLessThan(
            hazard(key: "zone1to3", inputs: .init(chronoAge: 40, weeklyZone1to3Minutes: 300)),
            hazard(key: "zone1to3", inputs: .init(chronoAge: 40, weeklyZone1to3Minutes: 150))
        )
        XCTAssertLessThan(
            hazard(key: "zone1to3", inputs: .init(chronoAge: 40, weeklyZone1to3Minutes: 150)),
            hazard(key: "zone1to3", inputs: .init(chronoAge: 40, weeklyZone1to3Minutes: 30))
        )

        // HR Zones 4–5: more weekly minutes → more protective
        XCTAssertLessThan(
            hazard(key: "zone4to5", inputs: .init(chronoAge: 40, weeklyZone4to5Minutes: 150)),
            hazard(key: "zone4to5", inputs: .init(chronoAge: 40, weeklyZone4to5Minutes: 75))
        )
        XCTAssertLessThan(
            hazard(key: "zone4to5", inputs: .init(chronoAge: 40, weeklyZone4to5Minutes: 75)),
            hazard(key: "zone4to5", inputs: .init(chronoAge: 40, weeklyZone4to5Minutes: 15))
        )

        // Strength training: more weekly minutes → more protective
        XCTAssertLessThan(
            hazard(key: "strength", inputs: .init(chronoAge: 40, weeklyStrengthMinutes: 120)),
            hazard(key: "strength", inputs: .init(chronoAge: 40, weeklyStrengthMinutes: 60))
        )
        XCTAssertLessThan(
            hazard(key: "strength", inputs: .init(chronoAge: 40, weeklyStrengthMinutes: 60)),
            hazard(key: "strength", inputs: .init(chronoAge: 40, weeklyStrengthMinutes: 0))
        )

        // Lean body mass %: higher → more protective
        XCTAssertLessThan(
            hazard(key: "lean_mass", inputs: .init(chronoAge: 40, leanBodyMassPct: 82)),
            hazard(key: "lean_mass", inputs: .init(chronoAge: 40, leanBodyMassPct: 74))
        )
        XCTAssertLessThan(
            hazard(key: "lean_mass", inputs: .init(chronoAge: 40, leanBodyMassPct: 74)),
            hazard(key: "lean_mass", inputs: .init(chronoAge: 40, leanBodyMassPct: 62))
        )
    }

    // MARK: - What-If Simulator

    func testWhatIfPresetsImproveStressedProfile() {
        let levers: [PaceOfAgingEngine.WhatIfDelta] = [
            .sleepPlus15Min,
            .sleepRegularityPlus10Pct,
            .stepsPlus2000,
            .strengthPlus60Min,
            .zone4to5Plus30Min,
            .restingHRMinus3Bpm,
        ]
        for lever in levers {
            let sim = PaceOfAgingEngine.simulateWhatIf(base: stressedInputs, delta: lever)!
            XCTAssertLessThan(sim.bodyAgeDeltaYears, 0.0)
            XCTAssertLessThan(sim.paceOfAgingDelta, 0.0)
            XCTAssertGreaterThan(sim.vitalityDelta, 0.0)
        }
    }

    func testCombinedWhatIfBeatsSingleLever() {
        let single = PaceOfAgingEngine.simulateWhatIf(base: stressedInputs, delta: .stepsPlus2000)!
        let combined = PaceOfAgingEngine.simulateWhatIf(
            base: stressedInputs,
            delta: .combine([.sleepPlus15Min, .stepsPlus2000, .strengthPlus60Min, .zone4to5Plus30Min, .restingHRMinus3Bpm])
        )!
        XCTAssertLessThan(combined.bodyAgeDeltaYears, single.bodyAgeDeltaYears)
        XCTAssertLessThan(combined.paceOfAgingDelta, single.paceOfAgingDelta)
        XCTAssertGreaterThan(combined.vitalityDelta, single.vitalityDelta)
    }

    func testWhatIfNilWhenBaseBelowMinFactors() {
        XCTAssertNil(PaceOfAgingEngine.simulateWhatIf(
            base: .init(chronoAge: 40, restingHR: 60, dailySteps: 5000),
            delta: .stepsPlus2000
        ))
    }

    func testWhatIfAddsMissingStrengthFactor() {
        let base = PaceOfAgingEngine.HealthspanInputs(
            chronoAge: 40, restingHR: 65, sleepHours: 7.5, sleepConsistency: 0.75, dailySteps: 7000
        )
        let sim = PaceOfAgingEngine.simulateWhatIf(base: base, delta: .strengthPlus60Min)!
        XCTAssertEqual(sim.baseResult.factorsUsed, 4)
        XCTAssertEqual(sim.projectedResult.factorsUsed, 5)
        XCTAssertEqual(sim.projectedResult.bodyAge, base.chronoAge, accuracy: 0.01) // 60 min is ref = 0.0 hazard
    }
}
