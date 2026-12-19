import Foundation

// ExerciseCatalog.swift — curated, offline strength & hypertrophy exercise catalog.
//
// Complements `LiftLogStore`'s free-text exercise names (backward-compatible with spreadsheet import)
// by giving users searchable, structured movements pre-mapped to canonical `LiftMuscle` tokens.
// Every single `LiftMuscle` case has at least one primary exercise.

public enum ExerciseMovementPattern: String, CaseIterable, Codable, Sendable {
    case horizontalPush
    case verticalPush
    case horizontalPull
    case verticalPull
    case squat
    case hinge
    case lunge
    case carry
    case isolation
    case core
    case plyometric
    case calfRaise
}

public enum ExerciseEquipment: String, CaseIterable, Codable, Sendable {
    case barbell
    case dumbbell
    case kettlebell
    case cable
    case machine
    case bodyweight
    case bands
    case ezBar
    case trapBar
    case smithMachine
    case medicineBall
    case sled
}

public struct ExerciseCatalogEntry: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let name: String
    public let movementPattern: ExerciseMovementPattern
    public let equipment: ExerciseEquipment
    public let primaryMuscle: LiftMuscle
    public let secondaryMuscles: [LiftMuscle]

    public init(
        id: String,
        name: String,
        movementPattern: ExerciseMovementPattern,
        equipment: ExerciseEquipment,
        primaryMuscle: LiftMuscle,
        secondaryMuscles: [LiftMuscle] = []
    ) {
        self.id = id
        self.name = name
        self.movementPattern = movementPattern
        self.equipment = equipment
        self.primaryMuscle = primaryMuscle
        self.secondaryMuscles = secondaryMuscles
    }
}

public enum ExerciseCatalog {

    /// Curated offline library of 76 common strength & hypertrophy exercises covering all `LiftMuscle` cases.
    public static let all: [ExerciseCatalogEntry] = [
        // MARK: Chest (8)
        ExerciseCatalogEntry(
            id: "barbell-bench-press",
            name: "Barbell Bench Press",
            movementPattern: .horizontalPush,
            equipment: .barbell,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "incline-barbell-bench-press",
            name: "Incline Barbell Bench Press",
            movementPattern: .horizontalPush,
            equipment: .barbell,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "dumbbell-bench-press",
            name: "Dumbbell Bench Press",
            movementPattern: .horizontalPush,
            equipment: .dumbbell,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "incline-dumbbell-press",
            name: "Incline Dumbbell Press",
            movementPattern: .horizontalPush,
            equipment: .dumbbell,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "cable-chest-fly",
            name: "Cable Chest Fly",
            movementPattern: .isolation,
            equipment: .cable,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts]
        ),
        ExerciseCatalogEntry(
            id: "machine-chest-press",
            name: "Machine Chest Press",
            movementPattern: .horizontalPush,
            equipment: .machine,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "pec-deck-fly",
            name: "Pec Deck Fly",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts]
        ),
        ExerciseCatalogEntry(
            id: "push-up",
            name: "Push-Up",
            movementPattern: .horizontalPush,
            equipment: .bodyweight,
            primaryMuscle: .chest,
            secondaryMuscles: [.frontDelts, .triceps, .abs]
        ),

        // MARK: Front Delts (4)
        ExerciseCatalogEntry(
            id: "barbell-overhead-press",
            name: "Barbell Overhead Press",
            movementPattern: .verticalPush,
            equipment: .barbell,
            primaryMuscle: .frontDelts,
            secondaryMuscles: [.sideDelts, .triceps, .abs]
        ),
        ExerciseCatalogEntry(
            id: "seated-dumbbell-shoulder-press",
            name: "Seated Dumbbell Shoulder Press",
            movementPattern: .verticalPush,
            equipment: .dumbbell,
            primaryMuscle: .frontDelts,
            secondaryMuscles: [.sideDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "arnold-press",
            name: "Arnold Press",
            movementPattern: .verticalPush,
            equipment: .dumbbell,
            primaryMuscle: .frontDelts,
            secondaryMuscles: [.sideDelts, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "dumbbell-front-raise",
            name: "Dumbbell Front Raise",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .frontDelts,
            secondaryMuscles: [.chest]
        ),

        // MARK: Side Delts (3)
        ExerciseCatalogEntry(
            id: "dumbbell-lateral-raise",
            name: "Dumbbell Lateral Raise",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .sideDelts,
            secondaryMuscles: [.traps]
        ),
        ExerciseCatalogEntry(
            id: "cable-lateral-raise",
            name: "Cable Lateral Raise",
            movementPattern: .isolation,
            equipment: .cable,
            primaryMuscle: .sideDelts,
            secondaryMuscles: [.traps]
        ),
        ExerciseCatalogEntry(
            id: "machine-lateral-raise",
            name: "Machine Lateral Raise",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .sideDelts,
            secondaryMuscles: [.traps]
        ),

        // MARK: Rear Delts (3)
        ExerciseCatalogEntry(
            id: "cable-face-pull",
            name: "Cable Face Pull",
            movementPattern: .horizontalPull,
            equipment: .cable,
            primaryMuscle: .rearDelts,
            secondaryMuscles: [.upperBack, .traps]
        ),
        ExerciseCatalogEntry(
            id: "reverse-pec-deck",
            name: "Reverse Pec Deck",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .rearDelts,
            secondaryMuscles: [.upperBack]
        ),
        ExerciseCatalogEntry(
            id: "bent-over-rear-delt-fly",
            name: "Bent-Over Rear Delt Fly",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .rearDelts,
            secondaryMuscles: [.upperBack, .traps]
        ),

        // MARK: Triceps (4)
        ExerciseCatalogEntry(
            id: "close-grip-bench-press",
            name: "Close-Grip Bench Press",
            movementPattern: .horizontalPush,
            equipment: .barbell,
            primaryMuscle: .triceps,
            secondaryMuscles: [.chest, .frontDelts]
        ),
        ExerciseCatalogEntry(
            id: "cable-triceps-pushdown",
            name: "Cable Triceps Pushdown",
            movementPattern: .isolation,
            equipment: .cable,
            primaryMuscle: .triceps,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "ez-bar-skullcrusher",
            name: "EZ-Bar Skullcrusher",
            movementPattern: .isolation,
            equipment: .ezBar,
            primaryMuscle: .triceps,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "parallel-bar-dip",
            name: "Parallel Bar Dip",
            movementPattern: .verticalPush,
            equipment: .bodyweight,
            primaryMuscle: .triceps,
            secondaryMuscles: [.chest, .frontDelts]
        ),

        // MARK: Lats (6)
        ExerciseCatalogEntry(
            id: "pull-up",
            name: "Pull-Up",
            movementPattern: .verticalPull,
            equipment: .bodyweight,
            primaryMuscle: .lats,
            secondaryMuscles: [.upperBack, .biceps, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "chin-up",
            name: "Chin-Up",
            movementPattern: .verticalPull,
            equipment: .bodyweight,
            primaryMuscle: .lats,
            secondaryMuscles: [.biceps, .upperBack, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "lat-pulldown",
            name: "Lat Pulldown",
            movementPattern: .verticalPull,
            equipment: .cable,
            primaryMuscle: .lats,
            secondaryMuscles: [.biceps, .upperBack]
        ),
        ExerciseCatalogEntry(
            id: "straight-arm-pulldown",
            name: "Straight-Arm Pulldown",
            movementPattern: .isolation,
            equipment: .cable,
            primaryMuscle: .lats,
            secondaryMuscles: [.abs, .triceps]
        ),
        ExerciseCatalogEntry(
            id: "single-arm-dumbbell-row",
            name: "Single-Arm Dumbbell Row",
            movementPattern: .horizontalPull,
            equipment: .dumbbell,
            primaryMuscle: .lats,
            secondaryMuscles: [.upperBack, .biceps, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "assisted-pull-up",
            name: "Assisted Pull-Up Machine",
            movementPattern: .verticalPull,
            equipment: .machine,
            primaryMuscle: .lats,
            secondaryMuscles: [.biceps, .upperBack]
        ),

        // MARK: Upper Back (4)
        ExerciseCatalogEntry(
            id: "barbell-bent-over-row",
            name: "Barbell Bent-Over Row",
            movementPattern: .horizontalPull,
            equipment: .barbell,
            primaryMuscle: .upperBack,
            secondaryMuscles: [.lats, .biceps, .lowerBack, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "seated-cable-row",
            name: "Seated Cable Row",
            movementPattern: .horizontalPull,
            equipment: .cable,
            primaryMuscle: .upperBack,
            secondaryMuscles: [.lats, .biceps, .rearDelts]
        ),
        ExerciseCatalogEntry(
            id: "chest-supported-row",
            name: "Chest-Supported Row",
            movementPattern: .horizontalPull,
            equipment: .machine,
            primaryMuscle: .upperBack,
            secondaryMuscles: [.lats, .rearDelts, .biceps]
        ),
        ExerciseCatalogEntry(
            id: "pendlay-row",
            name: "Pendlay Row",
            movementPattern: .horizontalPull,
            equipment: .barbell,
            primaryMuscle: .upperBack,
            secondaryMuscles: [.lats, .lowerBack, .biceps]
        ),

        // MARK: Traps (3)
        ExerciseCatalogEntry(
            id: "barbell-shrug",
            name: "Barbell Shrug",
            movementPattern: .isolation,
            equipment: .barbell,
            primaryMuscle: .traps,
            secondaryMuscles: [.forearms]
        ),
        ExerciseCatalogEntry(
            id: "dumbbell-shrug",
            name: "Dumbbell Shrug",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .traps,
            secondaryMuscles: [.forearms]
        ),
        ExerciseCatalogEntry(
            id: "farmers-walk",
            name: "Farmer's Walk",
            movementPattern: .carry,
            equipment: .kettlebell,
            primaryMuscle: .traps,
            secondaryMuscles: [.forearms, .abs, .upperBack]
        ),

        // MARK: Biceps (4)
        ExerciseCatalogEntry(
            id: "barbell-curl",
            name: "Barbell Curl",
            movementPattern: .isolation,
            equipment: .barbell,
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms]
        ),
        ExerciseCatalogEntry(
            id: "ez-bar-curl",
            name: "EZ-Bar Curl",
            movementPattern: .isolation,
            equipment: .ezBar,
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms]
        ),
        ExerciseCatalogEntry(
            id: "incline-dumbbell-curl",
            name: "Incline Dumbbell Curl",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms]
        ),
        ExerciseCatalogEntry(
            id: "hammer-curl",
            name: "Hammer Curl",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .biceps,
            secondaryMuscles: [.forearms]
        ),

        // MARK: Forearms (3)
        ExerciseCatalogEntry(
            id: "dumbbell-wrist-curl",
            name: "Dumbbell Wrist Curl",
            movementPattern: .isolation,
            equipment: .dumbbell,
            primaryMuscle: .forearms,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "reverse-barbell-curl",
            name: "Reverse Barbell Curl",
            movementPattern: .isolation,
            equipment: .barbell,
            primaryMuscle: .forearms,
            secondaryMuscles: [.biceps]
        ),
        ExerciseCatalogEntry(
            id: "dead-hang",
            name: "Dead Hang",
            movementPattern: .carry,
            equipment: .bodyweight,
            primaryMuscle: .forearms,
            secondaryMuscles: [.lats, .upperBack]
        ),

        // MARK: Quads (8)
        ExerciseCatalogEntry(
            id: "barbell-back-squat",
            name: "Barbell Back Squat",
            movementPattern: .squat,
            equipment: .barbell,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .hamstrings, .lowerBack, .abs]
        ),
        ExerciseCatalogEntry(
            id: "barbell-front-squat",
            name: "Barbell Front Squat",
            movementPattern: .squat,
            equipment: .barbell,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .upperBack, .abs]
        ),
        ExerciseCatalogEntry(
            id: "hack-squat",
            name: "Hack Squat",
            movementPattern: .squat,
            equipment: .machine,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes]
        ),
        ExerciseCatalogEntry(
            id: "leg-press",
            name: "Leg Press",
            movementPattern: .squat,
            equipment: .machine,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .hamstrings]
        ),
        ExerciseCatalogEntry(
            id: "goblet-squat",
            name: "Goblet Squat",
            movementPattern: .squat,
            equipment: .kettlebell,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .abs]
        ),
        ExerciseCatalogEntry(
            id: "bulgarian-split-squat",
            name: "Bulgarian Split Squat",
            movementPattern: .lunge,
            equipment: .dumbbell,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .hamstrings, .adductors]
        ),
        ExerciseCatalogEntry(
            id: "leg-extension",
            name: "Leg Extension",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .quads,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "sled-push",
            name: "Sled Push",
            movementPattern: .carry,
            equipment: .sled,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .calves, .abs]
        ),

        // MARK: Hamstrings (5)
        ExerciseCatalogEntry(
            id: "romanian-deadlift",
            name: "Romanian Deadlift",
            movementPattern: .hinge,
            equipment: .barbell,
            primaryMuscle: .hamstrings,
            secondaryMuscles: [.glutes, .lowerBack, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "dumbbell-romanian-deadlift",
            name: "Dumbbell Romanian Deadlift",
            movementPattern: .hinge,
            equipment: .dumbbell,
            primaryMuscle: .hamstrings,
            secondaryMuscles: [.glutes, .lowerBack]
        ),
        ExerciseCatalogEntry(
            id: "lying-leg-curl",
            name: "Lying Leg Curl",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .hamstrings,
            secondaryMuscles: [.calves]
        ),
        ExerciseCatalogEntry(
            id: "seated-leg-curl",
            name: "Seated Leg Curl",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .hamstrings,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "nordic-hamstring-curl",
            name: "Nordic Hamstring Curl",
            movementPattern: .isolation,
            equipment: .bodyweight,
            primaryMuscle: .hamstrings,
            secondaryMuscles: [.glutes, .calves]
        ),

        // MARK: Glutes (5)
        ExerciseCatalogEntry(
            id: "conventional-deadlift",
            name: "Conventional Deadlift",
            movementPattern: .hinge,
            equipment: .barbell,
            primaryMuscle: .glutes,
            secondaryMuscles: [.hamstrings, .lowerBack, .quads, .traps, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "trap-bar-deadlift",
            name: "Trap Bar Deadlift",
            movementPattern: .hinge,
            equipment: .trapBar,
            primaryMuscle: .glutes,
            secondaryMuscles: [.quads, .hamstrings, .lowerBack, .traps]
        ),
        ExerciseCatalogEntry(
            id: "barbell-hip-thrust",
            name: "Barbell Hip Thrust",
            movementPattern: .hinge,
            equipment: .barbell,
            primaryMuscle: .glutes,
            secondaryMuscles: [.hamstrings]
        ),
        ExerciseCatalogEntry(
            id: "kettlebell-swing",
            name: "Kettlebell Swing",
            movementPattern: .hinge,
            equipment: .kettlebell,
            primaryMuscle: .glutes,
            secondaryMuscles: [.hamstrings, .lowerBack, .abs]
        ),
        ExerciseCatalogEntry(
            id: "walking-lunge",
            name: "Walking Lunge",
            movementPattern: .lunge,
            equipment: .dumbbell,
            primaryMuscle: .glutes,
            secondaryMuscles: [.quads, .hamstrings, .adductors]
        ),

        // MARK: Adductors (2)
        ExerciseCatalogEntry(
            id: "hip-adduction-machine",
            name: "Hip Adduction Machine",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .adductors,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "copenhagen-plank",
            name: "Copenhagen Plank",
            movementPattern: .core,
            equipment: .bodyweight,
            primaryMuscle: .adductors,
            secondaryMuscles: [.obliques, .abs]
        ),

        // MARK: Abductors (2)
        ExerciseCatalogEntry(
            id: "hip-abduction-machine",
            name: "Hip Abduction Machine",
            movementPattern: .isolation,
            equipment: .machine,
            primaryMuscle: .abductors,
            secondaryMuscles: [.glutes]
        ),
        ExerciseCatalogEntry(
            id: "banded-lateral-walk",
            name: "Banded Lateral Walk",
            movementPattern: .isolation,
            equipment: .bands,
            primaryMuscle: .abductors,
            secondaryMuscles: [.glutes]
        ),

        // MARK: Calves (3)
        ExerciseCatalogEntry(
            id: "standing-calf-raise",
            name: "Standing Calf Raise",
            movementPattern: .calfRaise,
            equipment: .machine,
            primaryMuscle: .calves,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "seated-calf-raise",
            name: "Seated Calf Raise",
            movementPattern: .calfRaise,
            equipment: .machine,
            primaryMuscle: .calves,
            secondaryMuscles: []
        ),
        ExerciseCatalogEntry(
            id: "smith-machine-calf-raise",
            name: "Smith Machine Calf Raise",
            movementPattern: .calfRaise,
            equipment: .smithMachine,
            primaryMuscle: .calves,
            secondaryMuscles: []
        ),

        // MARK: Abs (4)
        ExerciseCatalogEntry(
            id: "cable-crunch",
            name: "Cable Crunch",
            movementPattern: .core,
            equipment: .cable,
            primaryMuscle: .abs,
            secondaryMuscles: [.obliques]
        ),
        ExerciseCatalogEntry(
            id: "hanging-leg-raise",
            name: "Hanging Leg Raise",
            movementPattern: .core,
            equipment: .bodyweight,
            primaryMuscle: .abs,
            secondaryMuscles: [.obliques, .forearms]
        ),
        ExerciseCatalogEntry(
            id: "plank",
            name: "Plank",
            movementPattern: .core,
            equipment: .bodyweight,
            primaryMuscle: .abs,
            secondaryMuscles: [.obliques, .lowerBack]
        ),
        ExerciseCatalogEntry(
            id: "box-jump",
            name: "Box Jump",
            movementPattern: .plyometric,
            equipment: .bodyweight,
            primaryMuscle: .quads,
            secondaryMuscles: [.glutes, .calves, .hamstrings]
        ),

        // MARK: Obliques (2)
        ExerciseCatalogEntry(
            id: "pallof-press",
            name: "Pallof Press",
            movementPattern: .core,
            equipment: .cable,
            primaryMuscle: .obliques,
            secondaryMuscles: [.abs]
        ),
        ExerciseCatalogEntry(
            id: "medicine-ball-russian-twist",
            name: "Medicine Ball Russian Twist",
            movementPattern: .core,
            equipment: .medicineBall,
            primaryMuscle: .obliques,
            secondaryMuscles: [.abs]
        ),

        // MARK: Lower Back (2)
        ExerciseCatalogEntry(
            id: "back-extension",
            name: "Back Extension",
            movementPattern: .hinge,
            equipment: .bodyweight,
            primaryMuscle: .lowerBack,
            secondaryMuscles: [.glutes, .hamstrings]
        ),
        ExerciseCatalogEntry(
            id: "good-morning",
            name: "Good Morning",
            movementPattern: .hinge,
            equipment: .barbell,
            primaryMuscle: .lowerBack,
            secondaryMuscles: [.hamstrings, .glutes]
        ),

        // MARK: Neck (1)
        ExerciseCatalogEntry(
            id: "plate-neck-flexion",
            name: "Plate Neck Flexion",
            movementPattern: .isolation,
            equipment: .bodyweight,
            primaryMuscle: .neck,
            secondaryMuscles: [.traps]
        ),
    ]

    /// Fast lookup map by stable kebab-case identifier.
    private static let byId: [String: ExerciseCatalogEntry] = {
        Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    }()

    /// Return the exercise matching `id`, if present.
    public static func exercise(id: String) -> ExerciseCatalogEntry? {
        byId[id]
    }

    /// Search and filter exercises offline. Empty/whitespace query matches all entries.
    public static func search(
        _ query: String,
        muscle: LiftMuscle? = nil,
        equipment: ExerciseEquipment? = nil,
        movementPattern: ExerciseMovementPattern? = nil,
        includeSecondaryMuscles: Bool = true
    ) -> [ExerciseCatalogEntry] {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        return all.filter { entry in
            if let muscle {
                let matchesPrimary = entry.primaryMuscle == muscle
                let matchesSecondary = includeSecondaryMuscles && entry.secondaryMuscles.contains(muscle)
                if !matchesPrimary && !matchesSecondary { return false }
            }
            if let equipment, entry.equipment != equipment {
                return false
            }
            if let movementPattern, entry.movementPattern != movementPattern {
                return false
            }
            guard !needle.isEmpty else { return true }
            if entry.name.lowercased().contains(needle) { return true }
            if entry.id.lowercased().contains(needle) { return true }
            if entry.primaryMuscle.rawValue.lowercased().contains(needle) { return true }
            if entry.equipment.rawValue.lowercased().contains(needle) { return true }
            if entry.movementPattern.rawValue.lowercased().contains(needle) { return true }
            if entry.secondaryMuscles.contains(where: { $0.rawValue.lowercased().contains(needle) }) { return true }
            return false
        }
    }

    /// Filter exercises targeting `muscle`.
    public static func byMuscle(_ muscle: LiftMuscle, includeSecondary: Bool = false) -> [ExerciseCatalogEntry] {
        all.filter { entry in
            entry.primaryMuscle == muscle || (includeSecondary && entry.secondaryMuscles.contains(muscle))
        }
    }

    /// Filter exercises using `equipment`.
    public static func byEquipment(_ equipment: ExerciseEquipment) -> [ExerciseCatalogEntry] {
        all.filter { $0.equipment == equipment }
    }

    /// Filter exercises by `movementPattern`.
    public static func byMovementPattern(_ pattern: ExerciseMovementPattern) -> [ExerciseCatalogEntry] {
        all.filter { $0.movementPattern == pattern }
    }
}
