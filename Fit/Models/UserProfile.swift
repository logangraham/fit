//
//  UserProfile.swift
//  Fit
//

import Foundation
import SwiftUI

// MARK: - User Profile

@MainActor
@Observable
final class UserProfile {
    static let shared = UserProfile()

    private let defaults = UserDefaults.standard
    private let profileKey = "userProfile"

    // MARK: - Settings

    var useMetricUnits: Bool {
        didSet { save() }
    }

    // MARK: - Personal Info

    var gender: Gender {
        didSet { save() }
    }

    var birthDate: Date? {
        didSet { save() }
    }

    var heightInches: Double? {
        didSet { save() }
    }

    // MARK: - Weight Goal

    var weightGoal: Double? {
        didSet { save() }
    }

    var weightGoalDate: Date? {
        didSet { save() }
    }

    var weeklyWeightChangeGoal: Double? {  // lbs per week (positive = gain, negative = lose)
        didSet { save() }
    }

    // MARK: - Workout Goal

    var workoutGoalType: WorkoutGoalType {
        didSet { save() }
    }

    var workoutGoalValue: Int? {  // minutes or count per week
        didSet { save() }
    }

    // MARK: - Additional Info

    var additionalInfo: String {
        didSet { save() }
    }

    // MARK: - Computed Properties

    var age: Int? {
        guard let birthDate = birthDate else { return nil }
        let calendar = Calendar.current
        let components = calendar.dateComponents([.year], from: birthDate, to: Date())
        return components.year
    }

    var heightFormatted: String? {
        guard let inches = heightInches else { return nil }
        let feet = Int(inches) / 12
        let remainingInches = Int(inches) % 12
        return "\(feet)'\(remainingInches)\""
    }

    var hasWeightGoal: Bool {
        weightGoal != nil && weightGoalDate != nil
    }

    var hasWorkoutGoal: Bool {
        workoutGoalValue != nil && workoutGoalValue! > 0
    }

    // MARK: - Unit Formatting

    var weightUnit: String {
        useMetricUnits ? "kg" : "lbs"
    }

    var distanceUnit: String {
        useMetricUnits ? "km" : "mi"
    }

    /// Convert weight from stored lbs to display units
    func displayWeight(_ lbs: Double) -> Double {
        useMetricUnits ? lbs * 0.453592 : lbs
    }

    /// Convert weight from display units to stored lbs
    func storageWeight(_ display: Double) -> Double {
        useMetricUnits ? display / 0.453592 : display
    }

    /// Format weight with units
    func formatWeight(_ lbs: Double, decimals: Int = 1) -> String {
        let value = displayWeight(lbs)
        return String(format: "%.\(decimals)f \(weightUnit)", value)
    }

    /// Convert distance from stored miles to display units
    func displayDistance(_ miles: Double) -> Double {
        useMetricUnits ? miles * 1.60934 : miles
    }

    /// Convert distance from display units to stored miles
    func storageDistance(_ display: Double) -> Double {
        useMetricUnits ? display / 1.60934 : display
    }

    /// Format distance with units
    func formatDistance(_ miles: Double, decimals: Int = 2) -> String {
        let value = displayDistance(miles)
        return String(format: "%.\(decimals)f \(distanceUnit)", value)
    }

    /// Format height based on unit preference
    func formatHeight(_ inches: Double) -> String {
        if useMetricUnits {
            let cm = inches * 2.54
            return "\(Int(cm)) cm"
        } else {
            let feet = Int(inches) / 12
            let remainingInches = Int(inches) % 12
            return "\(feet)'\(remainingInches)\""
        }
    }

    // MARK: - Weight Goal Progress

    /// Calculate if user is on track for weight goal
    func weightGoalProgress(currentWeight: Double) -> WeightGoalStatus? {
        guard let goal = weightGoal,
              let goalDate = weightGoalDate,
              let weeklyChange = weeklyWeightChangeGoal else { return nil }

        let now = Date()
        guard goalDate > now else {
            // Goal date passed
            let achieved = (weeklyChange > 0 && currentWeight >= goal) ||
                          (weeklyChange < 0 && currentWeight <= goal)
            return WeightGoalStatus(
                isOnTrack: achieved,
                currentWeight: currentWeight,
                goalWeight: goal,
                weightToGo: goal - currentWeight,
                weeksRemaining: 0,
                projectedWeight: currentWeight,
                requiredWeeklyChange: 0,
                message: achieved ? "Goal achieved!" : "Goal date passed"
            )
        }

        let weeksRemaining = now.distance(to: goalDate) / (7 * 24 * 60 * 60)
        let weightToGo = goal - currentWeight
        let requiredWeeklyChange = weightToGo / weeksRemaining

        // Project where they'll be if they continue at their target rate
        let projectedWeight = currentWeight + (weeklyChange * weeksRemaining)

        // Check if on track - EXACT check, no tolerance
        // Will the projected weight reach or exceed the goal?
        let isGaining = weeklyChange > 0
        let isOnTrack: Bool
        if isGaining {
            // For gaining: will projected weight reach goal?
            isOnTrack = projectedWeight >= goal
        } else {
            // For losing: will projected weight reach goal?
            isOnTrack = projectedWeight <= goal
        }

        let message = generateWeightMessage(
            isOnTrack: isOnTrack,
            projectedWeight: projectedWeight,
            goalWeight: goal,
            weeksRemaining: weeksRemaining,
            isGaining: isGaining
        )

        return WeightGoalStatus(
            isOnTrack: isOnTrack,
            currentWeight: currentWeight,
            goalWeight: goal,
            weightToGo: weightToGo,
            weeksRemaining: weeksRemaining,
            projectedWeight: projectedWeight,
            requiredWeeklyChange: requiredWeeklyChange,
            message: message
        )
    }

    private func generateWeightMessage(isOnTrack: Bool, projectedWeight: Double, goalWeight: Double, weeksRemaining: Double, isGaining: Bool) -> String {
        if isOnTrack {
            if weeksRemaining < 1 {
                return "Almost there!"
            } else {
                return "Will reach goal"
            }
        } else {
            let shortfall = abs(projectedWeight - goalWeight)
            if isGaining {
                return "Will be \(String(format: "%.1f", shortfall)) lbs short"
            } else {
                return "Will be \(String(format: "%.1f", shortfall)) lbs over"
            }
        }
    }

    // MARK: - Init & Persistence

    private init() {
        // Load from UserDefaults
        if let data = defaults.data(forKey: profileKey),
           let saved = try? JSONDecoder().decode(SavedProfile.self, from: data) {
            self.useMetricUnits = saved.useMetricUnits ?? false
            self.gender = saved.gender
            self.birthDate = saved.birthDate
            self.heightInches = saved.heightInches
            self.weightGoal = saved.weightGoal
            self.weightGoalDate = saved.weightGoalDate
            self.weeklyWeightChangeGoal = saved.weeklyWeightChangeGoal
            self.workoutGoalType = saved.workoutGoalType
            self.workoutGoalValue = saved.workoutGoalValue
            self.additionalInfo = saved.additionalInfo
        } else {
            self.useMetricUnits = false
            self.gender = .notSpecified
            self.birthDate = nil
            self.heightInches = nil
            self.weightGoal = nil
            self.weightGoalDate = nil
            self.weeklyWeightChangeGoal = nil
            self.workoutGoalType = .workoutsPerWeek
            self.workoutGoalValue = nil
            self.additionalInfo = ""
        }
    }

    private func save() {
        let saved = SavedProfile(
            useMetricUnits: useMetricUnits,
            gender: gender,
            birthDate: birthDate,
            heightInches: heightInches,
            weightGoal: weightGoal,
            weightGoalDate: weightGoalDate,
            weeklyWeightChangeGoal: weeklyWeightChangeGoal,
            workoutGoalType: workoutGoalType,
            workoutGoalValue: workoutGoalValue,
            additionalInfo: additionalInfo
        )
        if let data = try? JSONEncoder().encode(saved) {
            defaults.set(data, forKey: profileKey)
        }
    }

    // MARK: - AI Context

    func buildProfileContext() -> String {
        var context = ""

        // Personal info
        if gender != .notSpecified {
            context += "Gender: \(gender.displayName)\n"
        }
        if let age = age {
            context += "Age: \(age) years old\n"
        }
        if let height = heightFormatted {
            context += "Height: \(height)\n"
        }

        // Weight goal
        if let goal = weightGoal, let date = weightGoalDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            let direction = (weeklyWeightChangeGoal ?? 0) >= 0 ? "gain to" : "lose to"
            context += "Weight goal: \(direction) \(String(format: "%.0f", goal)) lbs by \(formatter.string(from: date))\n"
            if let rate = weeklyWeightChangeGoal {
                let rateStr = rate >= 0 ? "+\(String(format: "%.1f", rate))" : String(format: "%.1f", rate)
                context += "Target rate: \(rateStr) lbs/week\n"
            }
        }

        // Workout goal
        if let value = workoutGoalValue, value > 0 {
            switch workoutGoalType {
            case .minutesPerWeek:
                context += "Workout goal: \(value) minutes per week\n"
            case .workoutsPerWeek:
                context += "Workout goal: \(value) workouts per week\n"
            }
        }

        // Additional info
        if !additionalInfo.isEmpty {
            context += "Additional notes: \(additionalInfo)\n"
        }

        return context
    }
}

// MARK: - Supporting Types

enum Gender: String, Codable, CaseIterable {
    case male
    case female
    case other
    case notSpecified

    var displayName: String {
        switch self {
        case .male: return "Male"
        case .female: return "Female"
        case .other: return "Other"
        case .notSpecified: return "Not specified"
        }
    }
}

enum WorkoutGoalType: String, Codable, CaseIterable {
    case minutesPerWeek
    case workoutsPerWeek

    var displayName: String {
        switch self {
        case .minutesPerWeek: return "Minutes per week"
        case .workoutsPerWeek: return "Workouts per week"
        }
    }

    var unit: String {
        switch self {
        case .minutesPerWeek: return "min"
        case .workoutsPerWeek: return "workouts"
        }
    }
}

struct WeightGoalStatus {
    let isOnTrack: Bool
    let currentWeight: Double
    let goalWeight: Double
    let weightToGo: Double
    let weeksRemaining: Double
    let projectedWeight: Double
    let requiredWeeklyChange: Double
    let message: String
}

// MARK: - Persistence Model

private struct SavedProfile: Codable {
    let useMetricUnits: Bool?  // Optional for backwards compatibility
    let gender: Gender
    let birthDate: Date?
    let heightInches: Double?
    let weightGoal: Double?
    let weightGoalDate: Date?
    let weeklyWeightChangeGoal: Double?
    let workoutGoalType: WorkoutGoalType
    let workoutGoalValue: Int?
    let additionalInfo: String
}
