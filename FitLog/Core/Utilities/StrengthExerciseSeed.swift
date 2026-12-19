//
//  StrengthExerciseSeed.swift
//  FitLog
//
//  Built-in strength library. Original 53 names stay stable; later rows merge in by name.
//

import Foundation

enum StrengthExerciseSeed {
    /// Names shipped in the first bundled strength library. Do not rename.
    static let originalBuiltInNames: [String] = [
        "Barbell Bench Press", "Incline Barbell Bench Press", "Decline Barbell Bench Press",
        "Dumbbell Bench Press", "Incline Dumbbell Press", "Dumbbell Flies", "Cable Crossover",
        "Overhead Barbell Press", "Seated Dumbbell Press", "Arnold Press", "Lateral Raise",
        "Front Raise", "Rear Delt Fly", "Tricep Pushdown", "Overhead Tricep Extension",
        "Skull Crushers", "Close-Grip Bench Press", "Dips (Chest/Triceps)", "Pull-Up", "Chin-Up",
        "Lat Pulldown (Wide Grip)", "Lat Pulldown (Neutral Grip)", "Bent-Over Barbell Row",
        "Pendlay Row", "Seated Cable Row", "Single-Arm Dumbbell Row", "T-Bar Row", "Face Pull",
        "Deadlift (Conventional)", "Romanian Deadlift", "Barbell Shrug",
        "Back Squat (High Bar)", "Low-Bar Back Squat", "Front Squat", "Leg Press", "Hack Squat",
        "Bulgarian Split Squat", "Walking Lunges", "Leg Extension", "Lying Leg Curl",
        "Seated Leg Curl", "Standing Calf Raise", "Seated Calf Raise", "Barbell Bicep Curl",
        "EZ-Bar Curl", "Dumbbell Hammer Curl", "Concentration Curl", "Cable Bicep Curl",
        "Plank", "Hanging Leg Raise", "Ab Wheel Rollout", "Russian Twist", "Cable Crunch"
    ]

    static var builtInNames: Set<String> {
        Set(cachedExercises.map(\.name))
    }

    /// Stable IDs for rows added after the original 53. Original rows still receive fresh UUIDs
    /// on first seed, matching historical installs; merge is by normalized name.
    private static func addedId(_ index: UInt16) -> UUID {
        UUID(uuidString: String(format: "57E80000-%04X-4000-8000-000000000001", index))!
    }

    /// Built once per process so library seeding and merge stay cheap under test load.
    private static let cachedExercises: [Exercise] = {
        var rows = originalExercises() + additionalExercises()
        for index in rows.indices {
            StrengthExerciseMetadataCatalog.apply(to: &rows[index])
        }
        return rows
    }()

    static func allExercises() -> [Exercise] {
        cachedExercises
    }

    /// Adds bundled rows whose names are missing. Never removes or rewrites existing rows.
    @discardableResult
    static func merge(into exercises: inout [Exercise]) -> Bool {
        var existing = Set(
            exercises.map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        )
        var added = false
        for row in allExercises() {
            let key = row.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !existing.contains(key) else { continue }
            exercises.append(row)
            existing.insert(key)
            added = true
        }
        return added
    }

    private static func originalExercises() -> [Exercise] {
        typealias MG = MuscleGroup
        return [
            Exercise(id: UUID(), name: "Barbell Bench Press", description: "Flat barbell bench press", targetedMuscles: [MG.chest, .triceps, .frontDelts]),
            Exercise(id: UUID(), name: "Incline Barbell Bench Press", description: "Incline barbell bench", targetedMuscles: [MG.upperChest, .triceps, .frontDelts]),
            Exercise(id: UUID(), name: "Decline Barbell Bench Press", description: "Decline barbell bench", targetedMuscles: [MG.lowerChest, .triceps]),
            Exercise(id: UUID(), name: "Dumbbell Bench Press", description: "Flat dumbbell press", targetedMuscles: [MG.chest, .triceps]),
            Exercise(id: UUID(), name: "Incline Dumbbell Press", description: "Incline dumbbell press", targetedMuscles: [MG.upperChest, .frontDelts]),
            Exercise(id: UUID(), name: "Dumbbell Flies", description: "Flat or incline flies", targetedMuscles: [MG.chest]),
            Exercise(id: UUID(), name: "Cable Crossover", description: "High-to-low cable fly", targetedMuscles: [MG.chest]),
            Exercise(id: UUID(), name: "Overhead Barbell Press", description: "Standing military press", targetedMuscles: [MG.frontDelts, .sideDelts, .triceps]),
            Exercise(id: UUID(), name: "Seated Dumbbell Press", description: "Seated overhead press", targetedMuscles: [MG.frontDelts, .sideDelts]),
            Exercise(id: UUID(), name: "Arnold Press", description: "Rotating dumbbell press", targetedMuscles: [MG.frontDelts, .sideDelts]),
            Exercise(id: UUID(), name: "Lateral Raise", description: "Dumbbell side lateral raise", targetedMuscles: [MG.sideDelts]),
            Exercise(id: UUID(), name: "Front Raise", description: "Dumbbell or plate front raise", targetedMuscles: [MG.frontDelts]),
            Exercise(id: UUID(), name: "Rear Delt Fly", description: "Dumbbell or machine rear delt fly", targetedMuscles: [MG.rearDelts]),
            Exercise(id: UUID(), name: "Tricep Pushdown", description: "Cable rope or bar pushdown", targetedMuscles: [MG.triceps]),
            Exercise(id: UUID(), name: "Overhead Tricep Extension", description: "Cable or dumbbell overhead extension", targetedMuscles: [MG.triceps]),
            Exercise(id: UUID(), name: "Skull Crushers", description: "EZ-bar lying tricep extension", targetedMuscles: [MG.triceps]),
            Exercise(id: UUID(), name: "Close-Grip Bench Press", description: "Triceps-focused bench", targetedMuscles: [MG.triceps, .chest, .frontDelts]),
            Exercise(id: UUID(), name: "Dips (Chest/Triceps)", description: "Parallel bar dips", targetedMuscles: [MG.triceps, .chest, .frontDelts]),
            Exercise(id: UUID(), name: "Pull-Up", description: "Strict wide-grip pull-up", targetedMuscles: [MG.lats, .biceps, .rearDelts]),
            Exercise(id: UUID(), name: "Chin-Up", description: "Supinated grip chin-up", targetedMuscles: [MG.biceps, .lats]),
            Exercise(id: UUID(), name: "Lat Pulldown (Wide Grip)", description: "Wide-grip cable pulldown", targetedMuscles: [MG.lats]),
            Exercise(id: UUID(), name: "Lat Pulldown (Neutral Grip)", description: "Neutral or V-bar pulldown", targetedMuscles: [MG.lats, .biceps]),
            Exercise(id: UUID(), name: "Bent-Over Barbell Row", description: "Barbell back row", targetedMuscles: [MG.upperBack, .lats, .biceps]),
            Exercise(id: UUID(), name: "Pendlay Row", description: "Explosive barbell row from floor", targetedMuscles: [MG.upperBack, .lats]),
            Exercise(id: UUID(), name: "Seated Cable Row", description: "Mid-back cable row", targetedMuscles: [MG.midBack, .rhomboids]),
            Exercise(id: UUID(), name: "Single-Arm Dumbbell Row", description: "Supported DB row", targetedMuscles: [MG.lats, .upperBack]),
            Exercise(id: UUID(), name: "T-Bar Row", description: "Chest-supported or landmine T-bar", targetedMuscles: [MG.upperBack, .lats]),
            Exercise(id: UUID(), name: "Face Pull", description: "Cable rear delt / external rotation", targetedMuscles: [MG.rearDelts, .rotatorCuff, .traps]),
            Exercise(id: UUID(), name: "Deadlift (Conventional)", description: "Classic barbell deadlift", targetedMuscles: [MG.posteriorChain, .glutes, .lowerBack]),
            Exercise(id: UUID(), name: "Romanian Deadlift", description: "Hamstring-focused RDL", targetedMuscles: [MG.hamstrings, .glutes, .lowerBack]),
            Exercise(id: UUID(), name: "Barbell Shrug", description: "Trap shrug", targetedMuscles: [MG.traps]),
            Exercise(id: UUID(), name: "Back Squat (High Bar)", description: "High-bar barbell squat", targetedMuscles: [MG.quads, .glutes]),
            Exercise(id: UUID(), name: "Low-Bar Back Squat", description: "Powerlifting-style squat", targetedMuscles: [MG.glutes, .quads, .hamstrings]),
            Exercise(id: UUID(), name: "Front Squat", description: "Barbell front squat", targetedMuscles: [MG.quads, .core]),
            Exercise(id: UUID(), name: "Leg Press", description: "45\u{00b0} or horizontal leg press", targetedMuscles: [MG.quads, .glutes]),
            Exercise(id: UUID(), name: "Hack Squat", description: "Machine hack squat", targetedMuscles: [MG.quads]),
            Exercise(id: UUID(), name: "Bulgarian Split Squat", description: "Rear-foot-elevated split squat", targetedMuscles: [MG.quads, .glutes]),
            Exercise(id: UUID(), name: "Walking Lunges", description: "Dumbbell walking lunges", targetedMuscles: [MG.quads, .glutes]),
            Exercise(id: UUID(), name: "Leg Extension", description: "Quad isolation machine", targetedMuscles: [MG.quads]),
            Exercise(id: UUID(), name: "Lying Leg Curl", description: "Hamstring curl machine", targetedMuscles: [MG.hamstrings]),
            Exercise(id: UUID(), name: "Seated Leg Curl", description: "Seated hamstring curl", targetedMuscles: [MG.hamstrings]),
            Exercise(id: UUID(), name: "Standing Calf Raise", description: "Machine or smith standing calf", targetedMuscles: [MG.calves]),
            Exercise(id: UUID(), name: "Seated Calf Raise", description: "Seated calf machine", targetedMuscles: [MG.soleus]),
            Exercise(id: UUID(), name: "Barbell Bicep Curl", description: "Standing barbell curl", targetedMuscles: [MG.biceps]),
            Exercise(id: UUID(), name: "EZ-Bar Curl", description: "EZ-bar bicep curl", targetedMuscles: [MG.biceps]),
            Exercise(id: UUID(), name: "Dumbbell Hammer Curl", description: "Neutral grip curl", targetedMuscles: [MG.brachialis, .biceps]),
            Exercise(id: UUID(), name: "Concentration Curl", description: "Seated DB concentration curl", targetedMuscles: [MG.biceps]),
            Exercise(id: UUID(), name: "Cable Bicep Curl", description: "Low-cable bicep curl", targetedMuscles: [MG.biceps]),
            Exercise(id: UUID(), name: "Plank", description: "Forearm plank hold", targetedMuscles: [MG.core]),
            Exercise(id: UUID(), name: "Hanging Leg Raise", description: "Strict hanging leg raise", targetedMuscles: [MG.lowerAbs]),
            Exercise(id: UUID(), name: "Ab Wheel Rollout", description: "Ab wheel from knees or standing", targetedMuscles: [MG.core]),
            Exercise(id: UUID(), name: "Russian Twist", description: "Weighted or bodyweight twist", targetedMuscles: [MG.obliques]),
            Exercise(id: UUID(), name: "Cable Crunch", description: "Kneeling cable crunch", targetedMuscles: [MG.abs])
        ]
    }

    private static func additionalExercises() -> [Exercise] {
        [
            // Chest
            added(54, "Machine Chest Press", "Seated machine press for the mid chest", [.chest, .triceps, .frontDelts]),
            added(55, "Incline Machine Press", "Incline machine press for the upper chest", [.upperChest, .frontDelts, .triceps]),
            added(56, "Decline Dumbbell Press", "Decline dumbbell press", [.lowerChest, .triceps]),
            added(57, "Dumbbell Pullover", "Flat-bench dumbbell pullover", [.chest, .lats, .serratusAnterior]),
            added(58, "Smith Machine Bench Press", "Guided flat bench on a Smith machine", [.chest, .triceps, .frontDelts]),
            added(59, "Push-Up", "Standard bodyweight push-up", [.chest, .triceps, .frontDelts]),
            added(60, "Incline Cable Fly", "Low-to-high cable fly", [.upperChest, .frontDelts]),
            added(61, "Pec Deck Fly", "Machine pec-deck fly", [.chest]),
            added(62, "Barbell Floor Press", "Floor press from pins or the floor", [.chest, .triceps, .frontDelts]),
            added(63, "Dumbbell Squeeze Press", "Neutral-grip dumbbell press with constant adduction", [.chest, .triceps]),
            added(64, "Decline Cable Fly", "High-to-low cable fly", [.lowerChest]),

            // Shoulders
            added(65, "Seated Barbell Overhead Press", "Seated military press", [.frontDelts, .sideDelts, .triceps]),
            added(66, "Barbell Push Press", "Dip-and-drive overhead press", [.frontDelts, .triceps, .quads]),
            added(67, "Cable Lateral Raise", "Single-arm cable side raise", [.sideDelts]),
            added(68, "Machine Shoulder Press", "Seated machine overhead press", [.frontDelts, .sideDelts, .triceps]),
            added(69, "Barbell Upright Row", "Narrow-to-medium grip upright row", [.sideDelts, .traps, .biceps]),
            added(70, "Dumbbell Upright Row", "Dumbbell upright row", [.sideDelts, .traps]),
            added(71, "Cable Front Raise", "Cable front raise with a straight bar or rope", [.frontDelts]),
            added(72, "Reverse Pec Deck", "Machine rear-delt fly", [.rearDelts, .rhomboids]),
            added(73, "Landmine Press", "Half-kneeling or standing landmine press", [.frontDelts, .upperChest, .triceps]),
            added(74, "Dumbbell Cuban Press", "External-rotation press for the rotator cuff", [.rotatorCuff, .rearDelts, .frontDelts]),
            added(75, "Band Pull-Apart", "Straight-arm band pull-apart", [.rearDelts, .rhomboids]),
            added(76, "Dumbbell Arnold Press Seated", "Seated rotating dumbbell press", [.frontDelts, .sideDelts]),

            // Back
            added(77, "Straight-Arm Cable Pulldown", "Standing straight-arm pulldown", [.lats, .upperBack]),
            added(78, "Chest-Supported Dumbbell Row", "Incline-bench dumbbell row", [.upperBack, .lats, .rearDelts]),
            added(79, "Meadows Row", "Landmine single-arm row", [.lats, .upperBack, .rearDelts]),
            added(80, "Inverted Row", "Bodyweight row under a bar", [.upperBack, .lats, .biceps]),
            added(81, "Barbell Rack Pull", "Partial deadlift from knee height", [.posteriorChain, .traps, .glutes]),
            added(82, "Trap Bar Deadlift", "Hex-bar deadlift", [.quads, .glutes, .posteriorChain]),
            added(83, "Sumo Deadlift", "Wide-stance barbell deadlift", [.glutes, .adductors, .posteriorChain]),
            added(84, "Dumbbell Romanian Deadlift", "Dumbbell hip hinge", [.hamstrings, .glutes, .lowerBack]),
            added(85, "Barbell Good Morning", "Hip hinge with the bar on the back", [.hamstrings, .lowerBack, .glutes]),
            added(86, "Back Extension", "45-degree or horizontal back extension", [.lowerBack, .glutes, .hamstrings]),
            added(87, "Machine Seated Row", "Plate-loaded or selectorized seated row", [.midBack, .lats, .biceps]),
            added(88, "Wide-Grip Seated Cable Row", "Wide overhand cable row", [.upperBack, .rearDelts, .rhomboids]),
            added(89, "Single-Arm Cable Row", "Standing or seated single-arm cable row", [.lats, .upperBack]),
            added(90, "Dumbbell Shrug", "Standing dumbbell shrug", [.traps]),
            added(91, "Cable Shrug", "Cable trap shrug", [.traps]),
            added(92, "Neutral-Grip Pull-Up", "Parallel-grip pull-up", [.lats, .biceps, .brachialis]),
            added(93, "Assisted Pull-Up Machine", "Counterweighted pull-up", [.lats, .biceps]),
            added(94, "Seal Row", "Prone bench barbell or dumbbell row", [.upperBack, .lats, .rearDelts]),
            added(95, "Pendlay Deficit Row", "Barbell row from a small deficit", [.upperBack, .lats]),
            added(96, "Kettlebell Single-Arm Row", "Supported kettlebell row", [.lats, .upperBack]),

            // Arms
            added(97, "Incline Dumbbell Curl", "Incline-bench stretch curl", [.biceps]),
            added(98, "EZ-Bar Preacher Curl", "Preacher curl with an EZ bar", [.biceps]),
            added(99, "Dumbbell Preacher Curl", "Single-arm preacher curl", [.biceps]),
            added(100, "Spider Curl", "Chest-supported curl on an incline bench", [.biceps]),
            added(101, "EZ-Bar Reverse Curl", "Pronated EZ-bar curl", [.brachialis, .forearms, .biceps]),
            added(102, "Barbell Wrist Curl", "Seated wrist curl", [.forearms]),
            added(103, "Barbell Reverse Wrist Curl", "Pronated wrist extension", [.forearms]),
            added(104, "Farmer Carry", "Loaded carry for grip and trunk stiffness", [.forearms, .traps, .core]),
            added(105, "Close-Grip Push-Up", "Narrow-hand push-up", [.triceps, .chest]),
            added(106, "Bench Dip", "Hands-on-bench dip", [.triceps, .frontDelts, .chest]),
            added(107, "Dumbbell Kickback", "Bent-over triceps kickback", [.triceps]),
            added(108, "Cable Overhead Tricep Extension", "Rope overhead cable extension", [.triceps]),
            added(109, "Machine Tricep Extension", "Selectorized triceps extension", [.triceps]),
            added(110, "Barbell JM Press", "Hybrid close-grip press and skull crusher", [.triceps, .chest]),
            added(111, "Dumbbell Tate Press", "Elbows-out dumbbell extension", [.triceps]),
            added(112, "Cross-Body Hammer Curl", "Hammer curl across the torso", [.brachialis, .biceps]),
            added(113, "Cable Hammer Curl", "Rope hammer curl", [.brachialis, .biceps]),
            added(114, "Dumbbell Zottman Curl", "Supinated curl, pronated lower", [.biceps, .forearms, .brachialis]),
            added(115, "Cable Reverse Curl", "Pronated cable curl", [.brachialis, .forearms]),

            // Legs
            added(116, "Goblet Squat", "Dumbbell or kettlebell goblet squat", [.quads, .glutes, .core]),
            added(117, "Dumbbell Front Squat", "Double-dumbbell front squat", [.quads, .core, .glutes]),
            added(118, "Smith Machine Squat", "Guided squat on a Smith machine", [.quads, .glutes]),
            added(119, "Belt Squat", "Hip-loaded squat", [.quads, .glutes]),
            added(120, "Dumbbell Split Squat", "Stationary split squat", [.quads, .glutes]),
            added(121, "Dumbbell Reverse Lunge", "Reverse lunge", [.quads, .glutes]),
            added(122, "Dumbbell Lateral Lunge", "Side lunge", [.quads, .glutes, .adductors]),
            added(123, "Dumbbell Step-Up", "Box step-up", [.quads, .glutes]),
            added(124, "Barbell Hip Thrust", "Bench hip thrust", [.glutes, .hamstrings]),
            added(125, "Barbell Glute Bridge", "Floor glute bridge", [.glutes, .hamstrings]),
            added(126, "Cable Pull-Through", "Hip-hinge cable pull-through", [.glutes, .hamstrings]),
            added(127, "Cable Glute Kickback", "Standing cable kickback", [.glutes]),
            added(128, "Machine Hip Abduction", "Seated hip abduction", [.abductors, .glutes]),
            added(129, "Machine Hip Adduction", "Seated hip adduction", [.adductors]),
            added(130, "Single-Leg Dumbbell Romanian Deadlift", "Single-leg hinge", [.hamstrings, .glutes, .core]),
            added(131, "Nordic Hamstring Curl", "Kneeling Nordic lower", [.hamstrings, .glutes]),
            added(132, "Glute-Ham Raise", "GHD hamstring raise", [.hamstrings, .glutes, .lowerBack]),
            added(133, "Donkey Calf Raise", "Hinged calf raise", [.calves]),
            added(134, "Dumbbell Standing Calf Raise", "Dumbbell calf raise", [.calves]),
            added(135, "Leg Press Calf Raise", "Calf press on the leg-press sled", [.calves, .soleus]),
            added(136, "Barbell Box Squat", "Squat to a box", [.glutes, .quads, .hamstrings]),
            added(137, "Safety Bar Squat", "Safety-bar squat", [.quads, .glutes, .upperBack]),
            added(138, "Barbell Zercher Squat", "Zercher-held squat", [.quads, .glutes, .core]),
            added(139, "Kettlebell Swing", "Hip-hinge swing", [.glutes, .hamstrings, .core]),
            added(140, "Kettlebell Goblet Squat", "Goblet squat holding a kettlebell", [.quads, .glutes, .core]),
            added(141, "Kettlebell Romanian Deadlift", "Two-hand kettlebell hinge", [.hamstrings, .glutes]),
            added(142, "Smith Machine Romanian Deadlift", "Guided RDL", [.hamstrings, .glutes]),
            added(143, "Walking Lunge (Barbell)", "Barbell walking lunge", [.quads, .glutes]),
            added(144, "Sissy Squat", "Bodyweight sissy squat", [.quads]),

            // Core
            added(145, "Dead Bug", "Contralateral dead bug", [.core, .lowerAbs]),
            added(146, "Bird Dog", "Quadruped bird dog", [.core, .lowerBack, .glutes]),
            added(147, "Cable Pallof Press", "Anti-rotation Pallof press", [.core, .obliques]),
            added(148, "Side Plank", "Forearm side plank", [.obliques, .core]),
            added(149, "Hanging Knee Raise", "Hanging knee raise", [.lowerAbs, .hipFlexors]),
            added(150, "Decline Sit-Up", "Decline bench sit-up", [.abs, .hipFlexors]),
            added(151, "Cable Woodchop", "High-to-low cable chop", [.obliques, .core]),
            added(152, "Ab Crunch Machine", "Selectorized crunch", [.abs]),
            added(153, "Suitcase Carry", "Single-arm loaded carry", [.obliques, .forearms, .core]),
            added(154, "Hollow Body Hold", "Gymnastic hollow hold", [.core, .abs]),
            added(155, "Copenhagen Plank", "Adductor side plank", [.adductors, .obliques, .core]),
            added(156, "Reverse Crunch", "Lying reverse crunch", [.lowerAbs]),
            added(157, "Banded Dead Bug", "Dead bug with a light band", [.core, .lowerAbs]),
            added(158, "Machine Back Extension", "Selectorized back extension", [.lowerBack, .glutes]),
            added(159, "EZ-Bar Skull Crusher", "Lying EZ-bar triceps extension", [.triceps]),
            added(160, "Dumbbell Floor Press", "Floor press with dumbbells", [.chest, .triceps]),
            added(161, "Cable Rear Delt Fly", "Standing cable reverse fly", [.rearDelts, .rhomboids]),
            added(162, "Smith Machine Overhead Press", "Guided overhead press", [.frontDelts, .triceps, .sideDelts]),
            added(163, "Trap Bar Shrug", "Hex-bar shrug", [.traps]),
            added(164, "Band Face Pull", "Band face pull", [.rearDelts, .rotatorCuff, .traps]),
            added(165, "Dumbbell Lateral Lunge to Balance", "Lateral lunge with a pause", [.quads, .glutes, .adductors])
        ]
    }

    private static func added(
        _ index: UInt16,
        _ name: String,
        _ description: String,
        _ muscles: [MuscleGroup]
    ) -> Exercise {
        Exercise(
            id: addedId(index),
            name: name,
            description: description,
            targetedMuscles: muscles
        )
    }
}
