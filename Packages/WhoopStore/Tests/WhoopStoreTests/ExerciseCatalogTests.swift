import XCTest
@testable import WhoopStore

final class ExerciseCatalogTests: XCTestCase {

    func testCatalogHasAtLeastSixtyExercises() {
        XCTAssertGreaterThanOrEqual(ExerciseCatalog.all.count, 60)
    }

    func testIdsAndNamesAreUniqueAndNonEmpty() {
        let ids = ExerciseCatalog.all.map(\.id)
        let names = ExerciseCatalog.all.map { $0.name.lowercased() }

        XCTAssertEqual(Set(ids).count, ids.count, "exercise ids must be unique")
        XCTAssertEqual(Set(names).count, names.count, "exercise names must be unique")

        for entry in ExerciseCatalog.all {
            XCTAssertFalse(entry.id.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(entry.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            XCTAssertFalse(entry.secondaryMuscles.contains(entry.primaryMuscle),
                           "\(entry.id) should not list primary muscle in secondaryMuscles")
            XCTAssertEqual(Set(entry.secondaryMuscles).count, entry.secondaryMuscles.count,
                           "\(entry.id) should not contain duplicate secondary muscles")
        }
    }

    func testEveryLiftMuscleHasAtLeastOnePrimaryExercise() {
        let covered = Set(ExerciseCatalog.all.map(\.primaryMuscle))
        let missing = Set(LiftMuscle.allCases).subtracting(covered)
        XCTAssertTrue(missing.isEmpty, "Missing primary exercises for: \(missing.map(\.rawValue))")
    }

    func testLookupByIdReturnsExpectedEntry() {
        let bench = ExerciseCatalog.exercise(id: "barbell-bench-press")
        XCTAssertNotNil(bench)
        XCTAssertEqual(bench?.primaryMuscle, .chest)
        XCTAssertEqual(bench?.equipment, .barbell)
        XCTAssertEqual(bench?.movementPattern, .horizontalPush)
        XCTAssertNil(ExerciseCatalog.exercise(id: "nonexistent-exercise"))
    }

    func testSearchAndFiltersWorkCorrectly() {
        let all = ExerciseCatalog.search("   ")
        XCTAssertEqual(all.count, ExerciseCatalog.all.count)

        let squats = ExerciseCatalog.search("squat")
        XCTAssertFalse(squats.isEmpty)
        XCTAssertTrue(squats.allSatisfy {
            $0.name.lowercased().contains("squat") ||
            $0.movementPattern == .squat
        })

        let barbellChest = ExerciseCatalog.search("", muscle: .chest, equipment: .barbell, includeSecondaryMuscles: false)
        XCTAssertFalse(barbellChest.isEmpty)
        XCTAssertTrue(barbellChest.allSatisfy { $0.primaryMuscle == .chest && $0.equipment == .barbell })

        let tricepsAll = ExerciseCatalog.byMuscle(.triceps, includeSecondary: true)
        let tricepsPrimary = ExerciseCatalog.byMuscle(.triceps, includeSecondary: false)
        XCTAssertGreaterThan(tricepsAll.count, tricepsPrimary.count)

        let cableOnly = ExerciseCatalog.byEquipment(.cable)
        XCTAssertFalse(cableOnly.isEmpty)
        XCTAssertTrue(cableOnly.allSatisfy { $0.equipment == .cable })

        let hinges = ExerciseCatalog.byMovementPattern(.hinge)
        XCTAssertFalse(hinges.isEmpty)
        XCTAssertTrue(hinges.allSatisfy { $0.movementPattern == .hinge })
    }
}
