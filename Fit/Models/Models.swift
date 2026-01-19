//
//  Models.swift
//  Fit
//

import Foundation
import SwiftData

// MARK: - Utility Functions

/// Format duration in seconds to human-readable string (mm:ss or h:mm:ss)
func formatDuration(_ seconds: Int) -> String {
    if seconds >= 3600 {
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let secs = seconds % 60
        return String(format: "%d:%02d:%02d", hours, minutes, secs)
    } else {
        let minutes = seconds / 60
        let secs = seconds % 60
        return String(format: "%d:%02d", minutes, secs)
    }
}

// MARK: - Workout Type

enum WorkoutType: String, Codable, CaseIterable {
    case normal = "normal"
    case amrap = "amrap"
    case forTime = "forTime"
    case emom = "emom"

    var displayName: String {
        switch self {
        case .normal: return "Normal"
        case .amrap: return "AMRAP"
        case .forTime: return "For Time"
        case .emom: return "EMOM"
        }
    }
}

// MARK: - Workout Classification

enum WorkoutClassification: String, Codable, CaseIterable {
    case cardio = "cardio"
    case functional = "functional"
    case weights = "weights"
    case stretching = "stretching"
    case other = "other"

    var displayName: String {
        switch self {
        case .cardio: return "Cardio"
        case .functional: return "Functional"
        case .weights: return "Weights"
        case .stretching: return "Stretching"
        case .other: return "Other"
        }
    }

    var icon: String {
        switch self {
        case .cardio: return "heart.fill"
        case .functional: return "figure.flexibility"
        case .weights: return "dumbbell.fill"
        case .stretching: return "figure.cooldown"
        case .other: return "ellipsis.circle.fill"
        }
    }

    var color: String {
        switch self {
        case .cardio: return "red"
        case .functional: return "orange"
        case .weights: return "blue"
        case .stretching: return "green"
        case .other: return "gray"
        }
    }
}

@Model
final class Workout {
    var id: UUID = UUID()
    var date: Date = Date()
    var title: String = ""       // AI-inferred or user-provided title
    var rawInput: String = ""
    var durationMinutes: Int? = nil
    var notes: String = ""
    var workoutTypeRaw: String = WorkoutType.normal.rawValue
    var classificationRaw: String? = nil  // cardio, functional, weights
    var timeCap: Int? = nil      // seconds (for AMRAP, EMOM)
    var score: String? = nil     // "4+12" for AMRAP, "8:35" for time, etc.
    var distance: Double? = nil  // miles (for endurance workouts)
    var activityName: String? = nil  // "Running", "Cycling", "Snowshoeing", etc.
    var isFavorite: Bool = false
    @Attribute(.externalStorage) var photoData: Data? = nil  // Legacy: single photo (kept for backwards compat)
    var coachReflection: String? = nil  // AI coach's reflection on this workout
    var healthKitUUID: String? = nil  // UUID of the HKWorkout for sync/delete
    @Relationship(deleteRule: .cascade)
    var exercises: [Exercise] = []  // Legacy: direct exercises (for backwards compat)
    @Relationship(deleteRule: .cascade)
    var blocks: [ExerciseBlock] = []  // Exercise blocks with duration and category
    @Relationship(deleteRule: .cascade)
    var photos: [WorkoutPhoto] = []  // Multiple photos with progress photo flag

    /// Get all photo data (combines legacy single photo with new photos array)
    var allPhotos: [WorkoutPhoto] {
        var result: [WorkoutPhoto] = []
        // Include legacy photo if no new photos exist and legacy photo exists
        if photos.isEmpty, let legacyData = photoData {
            result.append(WorkoutPhoto(photoData: legacyData, isProgressPhoto: false, sortOrder: 0))
        } else {
            result = photos.sorted { $0.sortOrder < $1.sortOrder }
        }
        return result
    }

    /// Check if this workout has any photos
    var hasPhotos: Bool {
        !photos.isEmpty || photoData != nil
    }

    /// Get first photo data (for thumbnail display)
    var firstPhotoData: Data? {
        if let first = photos.sorted(by: { $0.sortOrder < $1.sortOrder }).first {
            return first.photoData
        }
        return photoData
    }

    /// Get progress photos only
    var progressPhotos: [WorkoutPhoto] {
        photos.filter { $0.isProgressPhoto }.sorted { $0.sortOrder < $1.sortOrder }
    }

    /// Get all exercises from blocks and legacy exercises combined
    var allExercises: [Exercise] {
        let blockExercises = blocks.sorted { $0.sortOrder < $1.sortOrder }.flatMap { $0.exercises }
        return blockExercises + exercises
    }

    /// Get time breakdown by category from blocks (in minutes)
    var timeByCategory: [WorkoutClassification: Int] {
        var result: [WorkoutClassification: Int] = [:]
        for block in blocks {
            result[block.classification, default: 0] += block.durationMinutes
        }
        return result
    }

    /// Get sorted blocks
    var sortedBlocks: [ExerciseBlock] {
        blocks.sorted { $0.sortOrder < $1.sortOrder }
    }

    var workoutType: WorkoutType {
        get { WorkoutType(rawValue: workoutTypeRaw) ?? .normal }
        set { workoutTypeRaw = newValue.rawValue }
    }

    var classification: WorkoutClassification? {
        get { classificationRaw.flatMap { WorkoutClassification(rawValue: $0) } }
        set { classificationRaw = newValue?.rawValue }
    }

    /// Auto-classify based on workout type and exercises
    var autoClassification: WorkoutClassification {
        // If manually set, use that
        if let c = classification { return c }

        // Default to functional for all workout types
        return .functional
    }

    init(id: UUID? = nil, date: Date = Date(), title: String = "", rawInput: String = "", durationMinutes: Int? = nil, notes: String = "", workoutType: WorkoutType = .normal, classification: WorkoutClassification? = nil, timeCap: Int? = nil, score: String? = nil, distance: Double? = nil, activityName: String? = nil, isFavorite: Bool = false, photoData: Data? = nil, coachReflection: String? = nil, healthKitUUID: String? = nil, exercises: [Exercise] = [], blocks: [ExerciseBlock] = [], photos: [WorkoutPhoto] = []) {
        self.id = id ?? UUID()
        self.date = date
        self.title = title
        self.rawInput = rawInput
        self.durationMinutes = durationMinutes
        self.notes = notes
        self.workoutTypeRaw = workoutType.rawValue
        self.classificationRaw = classification?.rawValue
        self.timeCap = timeCap
        self.score = score
        self.distance = distance
        self.activityName = activityName
        self.isFavorite = isFavorite
        self.photoData = photoData
        self.coachReflection = coachReflection
        self.healthKitUUID = healthKitUUID
        self.exercises = exercises
        self.blocks = blocks
        self.photos = photos
    }
}

// MARK: - Weight Entry

@Model
final class WeightEntry {
    var id: UUID = UUID()
    var date: Date = Date()
    var weight: Double = 0  // in lbs
    var notes: String = ""
    @Attribute(.externalStorage) var photoData: Data? = nil  // Progress photo

    init(id: UUID? = nil, date: Date = Date(), weight: Double, notes: String = "", photoData: Data? = nil) {
        self.id = id ?? UUID()
        self.date = date
        self.weight = weight
        self.notes = notes
        self.photoData = photoData
    }
}

// MARK: - Workout Photo

@Model
final class WorkoutPhoto {
    var id: UUID = UUID()
    @Attribute(.externalStorage) var photoData: Data = Data()
    var isProgressPhoto: Bool = false
    var sortOrder: Int = 0

    init(id: UUID? = nil, photoData: Data, isProgressPhoto: Bool = false, sortOrder: Int = 0) {
        self.id = id ?? UUID()
        self.photoData = photoData
        self.isProgressPhoto = isProgressPhoto
        self.sortOrder = sortOrder
    }
}

// MARK: - Exercise Block

@Model
final class ExerciseBlock {
    var id: UUID = UUID()
    var durationMinutes: Int = 0
    var classificationRaw: String = WorkoutClassification.functional.rawValue
    var sortOrder: Int = 0
    @Relationship(deleteRule: .cascade)
    var exercises: [Exercise] = []

    var classification: WorkoutClassification {
        get { WorkoutClassification(rawValue: classificationRaw) ?? .functional }
        set { classificationRaw = newValue.rawValue }
    }

    init(id: UUID? = nil, durationMinutes: Int = 0, classification: WorkoutClassification = .functional, sortOrder: Int = 0, exercises: [Exercise] = []) {
        self.id = id ?? UUID()
        self.durationMinutes = durationMinutes
        self.classificationRaw = classification.rawValue
        self.sortOrder = sortOrder
        self.exercises = exercises
    }
}

// MARK: - Exercise

@Model
final class Exercise {
    var id: UUID = UUID()
    var name: String = ""
    var setsData: Data = Data()

    var sets: [SetEntry] {
        get {
            (try? JSONDecoder().decode([SetEntry].self, from: setsData)) ?? []
        }
        set {
            setsData = (try? JSONEncoder().encode(newValue)) ?? Data()
        }
    }

    init(id: UUID? = nil, name: String = "", sets: [SetEntry] = []) {
        self.id = id ?? UUID()
        self.name = name
        self.setsData = (try? JSONEncoder().encode(sets)) ?? Data()
    }
}

struct SetEntry: Codable, Equatable {
    var reps: Int?
    var weight: Double?
    var duration: Int?    // seconds
    var distance: Double? // miles

    var summary: String {
        var parts: [String] = []
        if let reps = reps {
            parts.append("\(reps) reps")
        }
        if let weight = weight {
            parts.append("@ \(Int(weight)) lbs")
        }
        if let duration = duration {
            parts.append(formatDuration(duration))
        }
        if let distance = distance {
            parts.append(String(format: "%.2f mi", distance))
        }
        return parts.isEmpty ? "1 set" : parts.joined(separator: " ")
    }

    /// Returns summary with unit-aware formatting (call from @MainActor context)
    @MainActor
    var formattedSummary: String {
        let profile = UserProfile.shared
        var parts: [String] = []
        if let reps = reps {
            parts.append("\(reps) reps")
        }
        if let weight = weight {
            parts.append("@ \(Int(profile.displayWeight(weight))) \(profile.weightUnit)")
        }
        if let duration = duration {
            parts.append(formatDuration(duration))
        }
        if let distance = distance {
            parts.append(profile.formatDistance(distance))
        }
        return parts.isEmpty ? "1 set" : parts.joined(separator: " ")
    }
}

// MARK: - PR Tracking

struct PRTracker {
    /// Returns dictionary of exercise name (lowercased) -> max weight ever lifted
    static func exercisePRs(from workouts: [Workout]) -> [String: Double] {
        var prs: [String: Double] = [:]
        for workout in workouts {
            for exercise in workout.allExercises {
                let name = exercise.name.lowercased()
                let maxWeight = exercise.sets.compactMap { $0.weight }.max() ?? 0
                if maxWeight > (prs[name] ?? 0) {
                    prs[name] = maxWeight
                }
            }
        }
        return prs
    }

    /// Check if a specific weight is a PR for an exercise
    static func isPR(exerciseName: String, weight: Double, allWorkouts: [Workout]) -> Bool {
        let prs = exercisePRs(from: allWorkouts)
        return weight > 0 && weight >= (prs[exerciseName.lowercased()] ?? 0)
    }

    /// Creates a signature for a workout based on exercises and reps (for matching identical workouts)
    static func workoutSignature(_ workout: Workout) -> String {
        // Only create signatures for non-normal workouts with scores
        guard workout.workoutType != .normal else { return "" }

        let exerciseParts = workout.allExercises.map { exercise -> String in
            let totalReps = exercise.sets.compactMap { $0.reps }.reduce(0, +)
            return "\(exercise.name.lowercased()):\(totalReps)"
        }.sorted()

        return "\(workout.workoutType.rawValue)|\(exerciseParts.joined(separator: ","))"
    }

    /// Check if a workout's score is a PR (best for that workout signature)
    static func isWorkoutPR(_ workout: Workout, allWorkouts: [Workout]) -> Bool {
        guard let score = workout.score, !score.isEmpty else { return false }

        let signature = workoutSignature(workout)
        guard !signature.isEmpty else { return false }

        // Find all workouts with same signature
        let matchingWorkouts = allWorkouts.filter { workoutSignature($0) == signature && $0.score != nil }
        guard matchingWorkouts.count > 1 else { return false } // Need at least 2 to compare

        // Parse scores and compare
        let scores = matchingWorkouts.compactMap { ($0, parseScore($0.score ?? "", type: $0.workoutType)) }

        switch workout.workoutType {
        case .forTime:
            // Lower time is better
            guard let bestTime = scores.map({ $0.1 }).min() else { return false }
            let thisScore = parseScore(score, type: workout.workoutType)
            return thisScore <= bestTime && thisScore > 0
        case .amrap:
            // Higher is better
            guard let bestScore = scores.map({ $0.1 }).max() else { return false }
            let thisScore = parseScore(score, type: workout.workoutType)
            return thisScore >= bestScore
        default:
            return false
        }
    }

    /// Parse score string to comparable number
    /// For time: "8:35" -> 515 (seconds)
    /// For AMRAP: "4+12" -> 412 (rounds * 100 + reps)
    private static func parseScore(_ score: String, type: WorkoutType) -> Double {
        switch type {
        case .forTime:
            // Parse time format "M:SS" or "MM:SS"
            let parts = score.split(separator: ":")
            if parts.count == 2,
               let minutes = Double(parts[0]),
               let seconds = Double(parts[1]) {
                return minutes * 60 + seconds
            }
            return Double(score) ?? Double.infinity
        case .amrap:
            // Parse "rounds+reps" format
            let parts = score.split(separator: "+")
            if parts.count == 2,
               let rounds = Double(parts[0]),
               let reps = Double(parts[1]) {
                return rounds * 100 + reps
            }
            return Double(score) ?? 0
        default:
            return 0
        }
    }
}
