//
//  WidgetDataSync.swift
//  Fit
//
//  Syncs app data to the widget via App Group UserDefaults

import Foundation
import WidgetKit
import SwiftData

@MainActor
final class WidgetDataSync {
    static let shared = WidgetDataSync()

    private init() {}

    /// Sync current app state to widget
    func sync(workouts: [Workout], weightEntries: [WeightEntry]) {
        let profile = UserProfile.shared
        let calendar = Calendar.current
        let now = Date()
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now

        // Calculate workout stats
        let workoutsThisWeek = workouts.filter { $0.date >= sevenDaysAgo }
        let workoutCount = workoutsThisWeek.count
        let minutesCount = workoutsThisWeek.compactMap { $0.durationMinutes }.reduce(0, +)

        // Workout goal data
        var workoutGoalType: String? = nil
        var workoutGoalValue: Int? = nil
        var workoutGoalCurrent: Int? = nil

        if profile.hasWorkoutGoal, let goalValue = profile.workoutGoalValue {
            workoutGoalValue = goalValue
            switch profile.workoutGoalType {
            case .minutesPerWeek:
                workoutGoalType = "minutes"
                workoutGoalCurrent = minutesCount
            case .workoutsPerWeek:
                workoutGoalType = "workouts"
                workoutGoalCurrent = workoutCount
            }
        }

        // Weight goal data
        var hasWeightGoal = false
        var isOnTrack: Bool? = nil
        var currentWeight: Double? = nil
        var goalWeight: Double? = nil
        var weightToGo: Double? = nil

        // Get current weight (prefer HealthKit if more recent)
        let localWeight = weightEntries.first
        let hkWeight = HealthKitManager.shared.latestBodyMass
        let hkDate = HealthKitManager.shared.latestBodyMassDate

        if let local = localWeight, let hk = hkWeight, let hkD = hkDate {
            currentWeight = local.date > hkD ? local.weight : hk
        } else if let local = localWeight {
            currentWeight = local.weight
        } else if let hk = hkWeight {
            currentWeight = hk
        }

        if profile.hasWeightGoal, let cw = currentWeight {
            hasWeightGoal = true
            goalWeight = profile.weightGoal

            if let status = profile.weightGoalProgress(currentWeight: cw) {
                isOnTrack = status.isOnTrack
                weightToGo = status.weightToGo
            }
        }

        // Create and save widget data
        let widgetData = WidgetData(
            workoutGoalType: workoutGoalType,
            workoutGoalValue: workoutGoalValue,
            workoutGoalCurrent: workoutGoalCurrent,
            hasWeightGoal: hasWeightGoal,
            isOnTrack: isOnTrack,
            currentWeight: currentWeight,
            goalWeight: goalWeight,
            weightToGo: weightToGo,
            workoutsThisWeek: workoutCount,
            minutesThisWeek: minutesCount,
            lastUpdated: Date()
        )

        widgetData.save()

        // Tell WidgetKit to refresh
        WidgetCenter.shared.reloadAllTimelines()
    }
}
