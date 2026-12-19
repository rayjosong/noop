import XCTest
@testable import StrandAnalytics
import WhoopProtocol
import WhoopStore

final class MuscularLoadScorerTests: XCTestCase {

    // MARK: - Helpers

    /// Generates synthetic 100 Hz accel samples with `repCount` sinusoidal reps over `repCount * repPeriodSec`
    /// seconds, with optional linear amplitude decay `decayFraction` (0 = constant, 0.4 = last rep 40% lower).
    private func repSamples(
        repCount: Int,
        repPeriodSec: Double = 2.0,
        amplitudeG: Double = 0.6,
        decayFraction: Double = 0.0,
        sampleRateHz: Int = 100
    ) -> [RawImuSample] {
        let totalSec = Double(repCount) * repPeriodSec
        let totalSamples = Int(totalSec * Double(sampleRateHz))
        guard totalSamples > 0 else { return [] }
        return (0..<totalSamples).map { i in
            let t = Double(i) / Double(sampleRateHz)
            let progress = t / totalSec
            let scale = 1.0 - decayFraction * progress
            // Use -cos so each rep starts at the trough, peaks cleanly in the middle, and returns to trough.
            let wave = -cos(2.0 * .pi * t / repPeriodSec)
            let az = 1.0 + amplitudeG * scale * wave
            return RawImuSample(ax: 0, ay: 0, az: az, gx: 0, gy: 0, gz: 0)
        }
    }

    // MARK: - Mechanical Tonnage & Bodyweight Normalization

    func testMechanicalTonnageExcludesWarmupsAndZeroReps() {
        let sets: [MuscularLoadScorer.SetInput] = [
            .init(exercise: "Back Squat", reps: 5, weightKg: 100, rpe: 8),
            .init(exercise: "Back Squat", reps: 8, weightKg: 80, rpe: 7.5),
            .init(exercise: "Back Squat", reps: 10, weightKg: 40, rpe: 3, isWarmup: true),
            .init(exercise: "Back Squat", reps: 0, weightKg: 100, rpe: 8),
        ]
        let result = MuscularLoadScorer.mechanicalLoad(sets, bodyweightKg: 80)
        XCTAssertEqual(result.tonnageKg, 1140.0, accuracy: 0.01)
        XCTAssertEqual(result.externalTonnageKg, 1140.0, accuracy: 0.01)
        XCTAssertEqual(result.bodyweightNormalizedLoad, 14.25, accuracy: 0.01)
        XCTAssertEqual(result.workingSets, 2)
        XCTAssertEqual(result.totalReps, 13)
    }

    func testZeroWeightNonBodyweightSetProducesZeroLoad() {
        let sets: [MuscularLoadScorer.SetInput] = [
            .init(exercise: "Empty Bar", reps: 10, weightKg: 0, rpe: 5, isBodyweight: false)
        ]
        let result = MuscularLoadScorer.mechanicalLoad(sets, bodyweightKg: 75)
        XCTAssertEqual(result.tonnageKg, 0.0)
        XCTAssertEqual(result.workingSets, 0)
        XCTAssertEqual(result.relativeLoadScore, 0.0)
    }

    func testBodyweightOnlyExerciseUsesBodyweightFactor() {
        let sets: [MuscularLoadScorer.SetInput] = [
            .init(exercise: "Pull-Up", reps: 10, weightKg: 0, rpe: 8, isBodyweight: true, bodyweightFactor: 1.0),
            .init(exercise: "Push-Up", reps: 20, weightKg: 0, rpe: 7, isBodyweight: true, bodyweightFactor: 0.65),
        ]
        let bw = 80.0
        let result = MuscularLoadScorer.mechanicalLoad(sets, bodyweightKg: bw)
        // Pull-up: 80 * 1.0 * 10 = 800; Push-up: 80 * 0.65 * 20 = 1040 -> total 1840
        XCTAssertEqual(result.tonnageKg, 1840.0, accuracy: 0.01)
        XCTAssertEqual(result.externalTonnageKg, 0.0, accuracy: 0.01)
        XCTAssertEqual(result.bodyweightNormalizedLoad, 23.0, accuracy: 0.01)
        XCTAssertGreaterThan(result.relativeLoadScore, 0.0)
    }

    func testWeightedBodyweightExerciseAddsExternalLoad() {
        let sets: [MuscularLoadScorer.SetInput] = [
            .init(exercise: "Weighted Dip", reps: 8, weightKg: 20, rpe: 8.5, isBodyweight: true, bodyweightFactor: 0.90)
        ]
        let result = MuscularLoadScorer.mechanicalLoad(sets, bodyweightKg: 80)
        // Effective weight: 20 + 80 * 0.9 = 92 -> tonnage = 92 * 8 = 736
        XCTAssertEqual(result.tonnageKg, 736.0, accuracy: 0.01)
        XCTAssertEqual(result.externalTonnageKg, 160.0, accuracy: 0.01)
    }

    // MARK: - RPE Intensity Factor

    func testRpeIntensityFactorIsMonotonicAndClamped() {
        XCTAssertEqual(MuscularLoadScorer.rpeIntensityFactor(nil), MuscularLoadScorer.defaultRpeFactor)
        XCTAssertEqual(MuscularLoadScorer.rpeIntensityFactor(1.0), 0.46, accuracy: 0.0001)
        XCTAssertEqual(MuscularLoadScorer.rpeIntensityFactor(10.0), 1.00, accuracy: 0.0001)
        XCTAssertEqual(MuscularLoadScorer.rpeIntensityFactor(-5.0), 0.46, accuracy: 0.0001)
        XCTAssertEqual(MuscularLoadScorer.rpeIntensityFactor(15.0), 1.00, accuracy: 0.0001)

        var prev = 0.0
        for rpe in stride(from: 1.0, through: 10.0, by: 0.5) {
            let f = MuscularLoadScorer.rpeIntensityFactor(rpe)
            XCTAssertGreaterThan(f, prev)
            prev = f
        }
    }

    func testHigherRpeIncreasesMuscularStrainForIdenticalTonnage() {
        let easy = MuscularLoadScorer.muscularStrain([
            .init(exercise: "Bench Press", reps: 10, weightKg: 80, rpe: 5)
        ], bodyweightKg: 80)
        let hard = MuscularLoadScorer.muscularStrain([
            .init(exercise: "Bench Press", reps: 10, weightKg: 80, rpe: 9.5)
        ], bodyweightKg: 80)
        XCTAssertGreaterThan(hard.muscularEffort, easy.muscularEffort)
        XCTAssertGreaterThan(hard.whoopMuscularStrain, easy.whoopMuscularStrain)
    }

    // MARK: - IMU Kinematic Load

    func testEmptyAndTinyImuWindowsReturnEmpty() {
        XCTAssertEqual(MuscularLoadScorer.imuKinematicLoad([], sampleRateHz: 100), .empty)
        let tiny = [RawImuSample(ax: 0, ay: 0, az: 1, gx: 0, gy: 0, gz: 0),
                    RawImuSample(ax: 0, ay: 0, az: 1.5, gx: 0, gy: 0, gz: 0)]
        XCTAssertEqual(MuscularLoadScorer.imuKinematicLoad(tiny, sampleRateHz: 100), .empty)
        XCTAssertEqual(MuscularLoadScorer.imuKinematicLoad(repSamples(repCount: 3), sampleRateHz: 0), .empty)
    }

    func testStillImuSignalDetectsZeroRepsAndNearZeroEnergy() {
        let still = (0..<500).map { _ in RawImuSample(ax: 0, ay: 0, az: 1.0, gx: 0, gy: 0, gz: 0) }
        let load = MuscularLoadScorer.imuKinematicLoad(still, sampleRateHz: 100)
        XCTAssertEqual(load.sampleCount, 500)
        XCTAssertEqual(load.estimatedReps, 0)
        XCTAssertEqual(load.rmsAccelG, 0.0, accuracy: 0.001)
        XCTAssertEqual(load.concentricImpulseGs, 0.0, accuracy: 0.001)
        XCTAssertEqual(load.velocityLossProxy, 0.0, accuracy: 0.001)
    }

    func testImuRecoversRepCountAndImpulse() {
        let fiveReps = MuscularLoadScorer.imuKinematicLoad(repSamples(repCount: 5, amplitudeG: 0.55), sampleRateHz: 100)
        let eightReps = MuscularLoadScorer.imuKinematicLoad(repSamples(repCount: 8, amplitudeG: 0.55), sampleRateHz: 100)
        XCTAssertEqual(fiveReps.estimatedReps, 5)
        XCTAssertEqual(eightReps.estimatedReps, 8)
        XCTAssertGreaterThan(eightReps.concentricImpulseGs, fiveReps.concentricImpulseGs)
        XCTAssertGreaterThan(eightReps.kinematicLoad, fiveReps.kinematicLoad)
    }

    func testImuVelocityLossProxyDetectsFatigueDecay() {
        let steady = MuscularLoadScorer.imuKinematicLoad(repSamples(repCount: 6, amplitudeG: 0.6, decayFraction: 0.0), sampleRateHz: 100)
        let fatigued = MuscularLoadScorer.imuKinematicLoad(repSamples(repCount: 6, amplitudeG: 0.6, decayFraction: 0.45), sampleRateHz: 100)
        XCTAssertEqual(steady.velocityLossProxy, 0.0, accuracy: 0.02)
        XCTAssertGreaterThan(fatigued.velocityLossProxy, 0.20)
        XCTAssertLessThanOrEqual(fatigued.velocityLossProxy, 1.0)
    }

    // MARK: - Muscular Strain Scale

    func testMuscularStrainMatchesWhoopProportionalMapping() {
        let sets: [MuscularLoadScorer.SetInput] = (0..<16).map { _ in
            .init(exercise: "Squat", reps: 8, weightKg: 80, rpe: 8)
        }
        let score = MuscularLoadScorer.muscularStrain(sets, bodyweightKg: 80)
        XCTAssertGreaterThan(score.muscularEffort, 35.0)
        XCTAssertLessThanOrEqual(score.muscularEffort, 100.0)
        XCTAssertEqual(score.whoopMuscularStrain, score.muscularEffort * 0.21, accuracy: 0.05)
    }

    // MARK: - Blended Cardio + Muscular Strain

    func testBlendedStrainIdentityAndZeroCases() {
        let zero = MuscularLoadScorer.blendedStrain(cardioEffort: 0, muscularEffort: 0)
        XCTAssertEqual(zero.blendedEffort, 0.0)
        XCTAssertEqual(zero.whoopBlendedStrain, 0.0)
        XCTAssertEqual(zero.cardioShare, 0.0)
        XCTAssertEqual(zero.muscularShare, 0.0)

        let cardioOnly = MuscularLoadScorer.blendedStrain(cardioEffort: 62.5, muscularEffort: 0)
        XCTAssertEqual(cardioOnly.blendedEffort, 62.5, accuracy: 0.02)
        XCTAssertEqual(cardioOnly.cardioShare, 1.0, accuracy: 0.001)
        XCTAssertEqual(cardioOnly.muscularShare, 0.0, accuracy: 0.001)

        let muscularOnly = MuscularLoadScorer.blendedStrain(cardioEffort: 0, muscularEffort: 48.0)
        XCTAssertEqual(muscularOnly.blendedEffort, 48.0, accuracy: 0.02)
        XCTAssertEqual(muscularOnly.muscularShare, 1.0, accuracy: 0.001)
    }

    func testBlendedStrainIsBoundedSymmetricAndMonotonic() {
        let ab = MuscularLoadScorer.blendedStrain(cardioEffort: 40, muscularEffort: 65)
        let ba = MuscularLoadScorer.blendedStrain(cardioEffort: 65, muscularEffort: 40)
        XCTAssertEqual(ab.blendedEffort, ba.blendedEffort, accuracy: 0.001)
        XCTAssertEqual(ab.cardioShare + ab.muscularShare, 1.0, accuracy: 0.001)

        let clamped = MuscularLoadScorer.blendedStrain(cardioEffort: 120, muscularEffort: 150)
        XCTAssertEqual(clamped.blendedEffort, 100.0)
        XCTAssertEqual(clamped.whoopBlendedStrain, 21.0)

        // Monotonicity grid.
        let grid = [0.0, 15.0, 35.0, 55.0, 75.0, 95.0, 100.0]
        for c in grid {
            var prev = -1.0
            for m in grid {
                let res = MuscularLoadScorer.blendedStrain(cardioEffort: c, muscularEffort: m)
                XCTAssertGreaterThanOrEqual(res.blendedEffort, prev)
                XCTAssertGreaterThanOrEqual(res.blendedEffort, 0.0)
                XCTAssertLessThanOrEqual(res.blendedEffort, 100.0)
                prev = res.blendedEffort
            }
        }
    }

    func testBlendedStrainAvoidsDoubleCountingCardioWhileLiftingLowHrStrength() {
        // High-HR cardio + light lifting should barely exceed cardio alone.
        let runPlusLight = MuscularLoadScorer.blendedStrain(cardioEffort: 85, muscularEffort: 35)
        XCTAssertLessThan(runPlusLight.blendedEffort - 85.0, 2.0)

        // Low-HR heavy strength should substantially lift Effort above cardio alone.
        let heavyLift = MuscularLoadScorer.blendedStrain(cardioEffort: 30, muscularEffort: 60)
        XCTAssertGreaterThan(heavyLift.blendedEffort - 30.0, 25.0)
    }

    // MARK: - 1RM (Epley & Brzycki)

    func testOneRepMaxFormulasMatchKnownValuesAndRespectCeiling() {
        XCTAssertEqual(MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 100, reps: 1)!, 100.0, accuracy: 0.001)
        XCTAssertEqual(MuscularLoadScorer.estimatedOneRepMaxBrzycki(weightKg: 100, reps: 1)!, 100.0, accuracy: 0.001)

        // Epley 100 x 5 = 116.67; Brzycki 100 x 5 = 100 * 36 / 32 = 112.50
        XCTAssertEqual(MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 100, reps: 5)!, 116.6667, accuracy: 0.001)
        XCTAssertEqual(MuscularLoadScorer.estimatedOneRepMaxBrzycki(weightKg: 100, reps: 5)!, 112.5, accuracy: 0.001)

        XCTAssertNil(MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 100, reps: 13))
        XCTAssertNil(MuscularLoadScorer.estimatedOneRepMaxBrzycki(weightKg: 100, reps: 13))
        XCTAssertNil(MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 0, reps: 5))
        XCTAssertNil(MuscularLoadScorer.estimatedOneRepMaxBrzycki(weightKg: -20, reps: 5))
        XCTAssertNil(MuscularLoadScorer.estimatedOneRepMaxEpley(weightKg: 100, reps: 0))
    }

    // MARK: - PR Detection

    func testDetectPersonalRecordsTracksWeightOneRepMaxAndVolume() {
        let history: [MuscularLoadScorer.HistoricalLiftEntry] = [
            .init(exercise: "Bench Press", ts: 100, weightKg: 80, reps: 5),                  // baseline PR (all 3)
            .init(exercise: "bench press", ts: 200, weightKg: 75, reps: 5),                  // no PR
            .init(exercise: "BENCH PRESS", ts: 300, weightKg: 80, reps: 8),                  // 1RM + volume PR only
            .init(exercise: "Bench Press", ts: 400, weightKg: 100, reps: 1),                 // weight PR only (100 < 101.33 e1RM, 100 < 640 vol)
            .init(exercise: "Bench Press", ts: 500, weightKg: 120, reps: 1, isWarmup: true), // ignored warmup
        ]
        let prs = MuscularLoadScorer.detectPersonalRecords(history)
        XCTAssertEqual(prs.count, 3)

        XCTAssertTrue(prs[0].isWeightPR && prs[0].isOneRepMaxPR && prs[0].isVolumePR)
        XCTAssertFalse(prs[1].isWeightPR)
        XCTAssertTrue(prs[1].isOneRepMaxPR && prs[1].isVolumePR)
        XCTAssertTrue(prs[2].isWeightPR)
        XCTAssertFalse(prs[2].isOneRepMaxPR)
        XCTAssertFalse(prs[2].isVolumePR)
    }

    // MARK: - Weekly Muscle Volume

    func testWeeklyMuscleVolumeRespectsWindowFractionalCreditsAndDeduplication() {
        let entries: [MuscularLoadScorer.WeeklySetEntry] = [
            .init(ts: 100, primaryMuscle: .chest, secondaryMuscles: [.triceps, .triceps, .chest], reps: 8),
            .init(ts: 200, primaryMuscle: .chest, secondaryMuscles: [.frontDelts], isWarmup: true, reps: 10),
            .init(ts: 300, primaryMuscle: .lats, secondaryMuscles: [.biceps], reps: 0),
            .init(ts: 500, primaryMuscle: .quads, secondaryMuscles: [.glutes], reps: 6),
        ]
        let counts = MuscularLoadScorer.weeklyMuscleVolume(entries, windowStartTs: 50, windowEndTs: 400)
        XCTAssertEqual(counts[.chest]!, 1.0, accuracy: 0.001)
        XCTAssertEqual(counts[.triceps]!, 0.5, accuracy: 0.001)
        XCTAssertNil(counts[.frontDelts])
        XCTAssertNil(counts[.lats])
        XCTAssertNil(counts[.quads])
    }
}
