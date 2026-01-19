//
//  WidgetData.swift
//  Fit
//
//  Shared data model for widget communication

import Foundation

/// Data shared between the main app and widget via App Group
struct WidgetData: Codable {
    // Workout goal
    var workoutGoalType: String?  // "minutes" or "workouts"
    var workoutGoalValue: Int?
    var workoutGoalCurrent: Int?

    // Weight goal
    var hasWeightGoal: Bool
    var isOnTrack: Bool?
    var currentWeight: Double?
    var goalWeight: Double?
    var weightToGo: Double?

    // Fallback stats (when no goals set)
    var workoutsThisWeek: Int
    var minutesThisWeek: Int

    // Timestamp
    var lastUpdated: Date

    static let appGroupID = "group.logco.Fit"
    static let userDefaultsKey = "widgetData"

    /// Save widget data to shared UserDefaults
    func save() {
        guard let defaults = UserDefaults(suiteName: Self.appGroupID) else {
            print("Widget: Failed to access App Group UserDefaults")
            return
        }

        if let encoded = try? JSONEncoder().encode(self) {
            defaults.set(encoded, forKey: Self.userDefaultsKey)
            print("Widget: Saved data to App Group")
        }
    }

    /// Load widget data from shared UserDefaults
    static func load() -> WidgetData? {
        guard let defaults = UserDefaults(suiteName: appGroupID),
              let data = defaults.data(forKey: userDefaultsKey),
              let decoded = try? JSONDecoder().decode(WidgetData.self, from: data) else {
            return nil
        }
        return decoded
    }

    /// Create a placeholder for widget preview
    static var placeholder: WidgetData {
        WidgetData(
            workoutGoalType: "workouts",
            workoutGoalValue: 5,
            workoutGoalCurrent: 3,
            hasWeightGoal: true,
            isOnTrack: true,
            currentWeight: 175.0,
            goalWeight: 180.0,
            weightToGo: 5.0,
            workoutsThisWeek: 3,
            minutesThisWeek: 120,
            lastUpdated: Date()
        )
    }
}
