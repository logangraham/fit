//
//  HealthKitManager.swift
//  Fit
//

import Foundation
import HealthKit

@MainActor
final class HealthKitManager: ObservableObject {
    static let shared = HealthKitManager()

    private let healthStore = HKHealthStore()

    @Published var isAuthorized = false
    @Published var lastSyncDate: Date?

    // Cached health data for coach context
    @Published var recentSleepHours: Double?
    @Published var restingHeartRate: Double?
    @Published var heartRateVariability: Double?
    @Published var stepsToday: Int?
    @Published var activeEnergyToday: Double?
    @Published var latestBodyMass: Double?  // in lbs
    @Published var latestBodyMassDate: Date?
    @Published var vo2Max: Double?  // mL/(kg·min)

    // Historical data for charts
    @Published var sleepHistory: [(date: Date, hours: Double)] = []
    @Published var restingHRHistory: [(date: Date, bpm: Double)] = []
    @Published var stepsHistory: [(date: Date, steps: Int)] = []
    @Published var vo2MaxHistory: [(date: Date, value: Double)] = []

    private init() {}

    // MARK: - Authorization

    var isHealthKitAvailable: Bool {
        HKHealthStore.isHealthDataAvailable()
    }

    /// Data types we want to read
    private var readTypes: Set<HKObjectType> {
        var types = Set<HKObjectType>()

        // Sleep
        if let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) {
            types.insert(sleepType)
        }

        // Heart rate
        if let hrType = HKObjectType.quantityType(forIdentifier: .heartRate) {
            types.insert(hrType)
        }

        // Resting heart rate
        if let restingHRType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) {
            types.insert(restingHRType)
        }

        // HRV
        if let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) {
            types.insert(hrvType)
        }

        // Steps
        if let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) {
            types.insert(stepsType)
        }

        // Active energy
        if let energyType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) {
            types.insert(energyType)
        }

        // Body mass
        if let massType = HKObjectType.quantityType(forIdentifier: .bodyMass) {
            types.insert(massType)
        }

        // VO2 Max
        if let vo2Type = HKObjectType.quantityType(forIdentifier: .vo2Max) {
            types.insert(vo2Type)
        }

        return types
    }

    /// Data types we want to write
    private var writeTypes: Set<HKSampleType> {
        var types = Set<HKSampleType>()

        // Workouts
        types.insert(HKObjectType.workoutType())

        // Body mass (to sync weight entries)
        if let massType = HKObjectType.quantityType(forIdentifier: .bodyMass) {
            types.insert(massType)
        }

        return types
    }

    func requestAuthorization() async -> Bool {
        guard isHealthKitAvailable else {
            print("HealthKit not available")
            return false
        }

        do {
            try await healthStore.requestAuthorization(toShare: writeTypes, read: readTypes)
            // Note: HealthKit doesn't tell us if user denied - we just try to read
            isAuthorized = true
            print("HealthKit authorization requested successfully")
            return true
        } catch {
            print("HealthKit authorization failed: \(error)")
            return false
        }
    }

    // MARK: - Push Workouts

    /// Save a workout to HealthKit and return the UUID
    func saveWorkout(_ workout: Workout) async -> String? {
        guard isAuthorized else { return nil }

        let activityType = mapToHKActivityType(workout)
        let startDate = workout.date
        let duration = TimeInterval((workout.durationMinutes ?? 30) * 60)
        let endDate = startDate.addingTimeInterval(duration)

        // Calculate total energy (rough estimate based on duration and type)
        let energyBurned = estimateCalories(for: workout)

        let hkWorkout = HKWorkout(
            activityType: activityType,
            start: startDate,
            end: endDate,
            duration: duration,
            totalEnergyBurned: energyBurned != nil ? HKQuantity(unit: .kilocalorie(), doubleValue: energyBurned!) : nil,
            totalDistance: workout.distance != nil ? HKQuantity(unit: .mile(), doubleValue: workout.distance!) : nil,
            metadata: [
                HKMetadataKeyWorkoutBrandName: "Fit",
                "FitWorkoutID": workout.id.uuidString
            ]
        )

        do {
            try await healthStore.save(hkWorkout)
            return hkWorkout.uuid.uuidString
        } catch {
            print("Failed to save workout to HealthKit: \(error)")
            return nil
        }
    }

    /// Delete a workout from HealthKit by UUID
    func deleteWorkout(healthKitUUID: String) async -> Bool {
        guard isAuthorized, let uuid = UUID(uuidString: healthKitUUID) else { return false }

        let predicate = HKQuery.predicateForObject(with: uuid)

        do {
            let workouts = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKWorkout], Error>) in
                let query = HKSampleQuery(
                    sampleType: .workoutType(),
                    predicate: predicate,
                    limit: 1,
                    sortDescriptors: nil
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKWorkout] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            if let workout = workouts.first {
                try await healthStore.delete(workout)
                return true
            }
            return false
        } catch {
            print("Failed to delete workout from HealthKit: \(error)")
            return false
        }
    }

    // MARK: - Pull Health Data

    /// Fetch all health metrics for coach context
    func fetchHealthData() async {
        guard isAuthorized else { return }

        async let sleep = fetchLastNightSleep()
        async let restingHR = fetchRestingHeartRate()
        async let hrv = fetchHRV()
        async let steps = fetchStepsToday()
        async let energy = fetchActiveEnergyToday()
        async let mass = fetchLatestBodyMass()
        async let vo2 = fetchVO2Max()

        // Historical data
        async let sleepHist = fetchSleepHistory()
        async let hrHist = fetchRestingHRHistory()
        async let stepsHist = fetchStepsHistory()
        async let vo2Hist = fetchVO2MaxHistory()

        let (sleepResult, hrResult, hrvResult, stepsResult, energyResult, massResult, vo2Result) = await (sleep, restingHR, hrv, steps, energy, mass, vo2)
        let (sleepHistResult, hrHistResult, stepsHistResult, vo2HistResult) = await (sleepHist, hrHist, stepsHist, vo2Hist)

        recentSleepHours = sleepResult
        restingHeartRate = hrResult
        heartRateVariability = hrvResult
        stepsToday = stepsResult
        activeEnergyToday = energyResult
        vo2Max = vo2Result
        if let (weight, date) = massResult {
            latestBodyMass = weight
            latestBodyMassDate = date
        }

        sleepHistory = sleepHistResult
        restingHRHistory = hrHistResult
        stepsHistory = stepsHistResult
        vo2MaxHistory = vo2HistResult

        lastSyncDate = Date()
    }

    /// Fetch last night's sleep duration in hours
    /// Counts all sleep from yesterday evening through this morning
    private func fetchLastNightSleep() async -> Double? {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return nil }

        let calendar = Calendar.current
        let now = Date()
        let startOfToday = calendar.startOfDay(for: now)

        // Define the sleep window: yesterday 6 PM to today noon
        // This captures a full night's sleep regardless of when stages ended
        let yesterdayEvening = calendar.date(byAdding: .hour, value: -6, to: startOfToday)!
        let todayNoon = calendar.date(byAdding: .hour, value: 12, to: startOfToday)!
        let endTime = min(now, todayNoon)

        let predicate = HKQuery.predicateForSamples(withStart: yesterdayEvening, end: endTime, options: .strictStartDate)

        do {
            let samples = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKCategorySample], Error>) in
                let query = HKSampleQuery(
                    sampleType: sleepType,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKCategorySample] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            // Sum up all asleep time (excluding inBed, awake states)
            let asleepValues: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue,
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
            ]

            let totalSeconds = samples
                .filter { asleepValues.contains($0.value) }
                .reduce(0.0) { $0 + $1.endDate.timeIntervalSince($1.startDate) }

            return totalSeconds / 3600.0  // Convert to hours
        } catch {
            print("Failed to fetch sleep: \(error)")
            return nil
        }
    }

    /// Fetch most recent resting heart rate
    private func fetchRestingHeartRate() async -> Double? {
        guard let hrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else { return nil }

        return await fetchMostRecentQuantity(type: hrType, unit: HKUnit(from: "count/min"))
    }

    /// Fetch most recent HRV
    private func fetchHRV() async -> Double? {
        guard let hrvType = HKObjectType.quantityType(forIdentifier: .heartRateVariabilitySDNN) else { return nil }

        return await fetchMostRecentQuantity(type: hrvType, unit: .secondUnit(with: .milli))
    }

    /// Fetch steps for today
    private func fetchStepsToday() async -> Int? {
        guard let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return nil }

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())

        return await fetchSumQuantity(type: stepsType, unit: .count(), start: startOfDay, end: Date()).map { Int($0) }
    }

    /// Fetch active energy for today
    private func fetchActiveEnergyToday() async -> Double? {
        guard let energyType = HKObjectType.quantityType(forIdentifier: .activeEnergyBurned) else { return nil }

        let calendar = Calendar.current
        let startOfDay = calendar.startOfDay(for: Date())

        return await fetchSumQuantity(type: energyType, unit: .kilocalorie(), start: startOfDay, end: Date())
    }

    /// Fetch latest body mass
    private func fetchLatestBodyMass() async -> (Double, Date)? {
        guard let massType = HKObjectType.quantityType(forIdentifier: .bodyMass) else {
            print("HealthKit: Body mass type not available")
            return nil
        }

        do {
            let samples = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKQuantitySample], Error>) in
                let query = HKSampleQuery(
                    sampleType: massType,
                    predicate: nil,
                    limit: 1,
                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKQuantitySample] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            if let sample = samples.first {
                let weightInLbs = sample.quantity.doubleValue(for: .pound())
                print("HealthKit: Found body mass \(weightInLbs) lbs from \(sample.startDate)")
                return (weightInLbs, sample.startDate)
            }
            print("HealthKit: No body mass samples found")
            return nil
        } catch {
            print("HealthKit: Failed to fetch body mass: \(error)")
            return nil
        }
    }

    /// Fetch most recent VO2 max
    private func fetchVO2Max() async -> Double? {
        guard let vo2Type = HKObjectType.quantityType(forIdentifier: .vo2Max) else { return nil }

        return await fetchMostRecentQuantity(type: vo2Type, unit: HKUnit(from: "mL/kg*min"))
    }

    // MARK: - Historical Data

    /// Fetch sleep history for the past 30 days
    private func fetchSleepHistory() async -> [(date: Date, hours: Double)] {
        guard let sleepType = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [] }

        let calendar = Calendar.current
        let now = Date()
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now)!

        let predicate = HKQuery.predicateForSamples(withStart: thirtyDaysAgo, end: now, options: .strictStartDate)

        do {
            let samples = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKCategorySample], Error>) in
                let query = HKSampleQuery(
                    sampleType: sleepType,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKCategorySample] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            let asleepValues: Set<Int> = [
                HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                HKCategoryValueSleepAnalysis.asleepDeep.rawValue,
                HKCategoryValueSleepAnalysis.asleepREM.rawValue,
                HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue
            ]

            // Group by day (based on end date)
            var dailySleep: [Date: Double] = [:]
            for sample in samples where asleepValues.contains(sample.value) {
                let dayStart = calendar.startOfDay(for: sample.endDate)
                let hours = sample.endDate.timeIntervalSince(sample.startDate) / 3600.0
                dailySleep[dayStart, default: 0] += hours
            }

            return dailySleep.map { ($0.key, $0.value) }.sorted { $0.0 < $1.0 }
        } catch {
            return []
        }
    }

    /// Fetch resting heart rate history for the past 30 days
    private func fetchRestingHRHistory() async -> [(date: Date, bpm: Double)] {
        guard let hrType = HKObjectType.quantityType(forIdentifier: .restingHeartRate) else { return [] }

        let calendar = Calendar.current
        let now = Date()
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now)!

        let predicate = HKQuery.predicateForSamples(withStart: thirtyDaysAgo, end: now, options: .strictStartDate)

        do {
            let samples = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKQuantitySample], Error>) in
                let query = HKSampleQuery(
                    sampleType: hrType,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKQuantitySample] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            return samples.map { ($0.startDate, $0.quantity.doubleValue(for: HKUnit(from: "count/min"))) }
        } catch {
            return []
        }
    }

    /// Fetch steps history for the past 30 days
    private func fetchStepsHistory() async -> [(date: Date, steps: Int)] {
        guard let stepsType = HKObjectType.quantityType(forIdentifier: .stepCount) else { return [] }

        let calendar = Calendar.current
        let now = Date()
        var results: [(date: Date, steps: Int)] = []

        for dayOffset in 0..<30 {
            let date = calendar.date(byAdding: .day, value: -dayOffset, to: now)!
            let startOfDay = calendar.startOfDay(for: date)
            let endOfDay = calendar.date(byAdding: .day, value: 1, to: startOfDay)!

            if let steps = await fetchSumQuantity(type: stepsType, unit: .count(), start: startOfDay, end: endOfDay) {
                results.append((startOfDay, Int(steps)))
            }
        }

        return results.sorted { $0.date < $1.date }
    }

    /// Fetch VO2 max history for the past 30 days
    private func fetchVO2MaxHistory() async -> [(date: Date, value: Double)] {
        guard let vo2Type = HKObjectType.quantityType(forIdentifier: .vo2Max) else { return [] }

        let calendar = Calendar.current
        let now = Date()
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now)!

        let predicate = HKQuery.predicateForSamples(withStart: thirtyDaysAgo, end: now, options: .strictStartDate)

        do {
            let samples = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKQuantitySample], Error>) in
                let query = HKSampleQuery(
                    sampleType: vo2Type,
                    predicate: predicate,
                    limit: HKObjectQueryNoLimit,
                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKQuantitySample] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            return samples.map { ($0.startDate, $0.quantity.doubleValue(for: HKUnit(from: "mL/kg*min"))) }
        } catch {
            return []
        }
    }

    // MARK: - Helper Methods

    private func fetchMostRecentQuantity(type: HKQuantityType, unit: HKUnit) async -> Double? {
        do {
            let samples = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[HKQuantitySample], Error>) in
                let query = HKSampleQuery(
                    sampleType: type,
                    predicate: nil,
                    limit: 1,
                    sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)]
                ) { _, samples, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: samples as? [HKQuantitySample] ?? [])
                    }
                }
                healthStore.execute(query)
            }

            return samples.first?.quantity.doubleValue(for: unit)
        } catch {
            return nil
        }
    }

    private func fetchSumQuantity(type: HKQuantityType, unit: HKUnit, start: Date, end: Date) async -> Double? {
        do {
            let result = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<HKStatistics?, Error>) in
                let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
                let query = HKStatisticsQuery(
                    quantityType: type,
                    quantitySamplePredicate: predicate,
                    options: .cumulativeSum
                ) { _, statistics, error in
                    if let error = error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume(returning: statistics)
                    }
                }
                healthStore.execute(query)
            }

            return result?.sumQuantity()?.doubleValue(for: unit)
        } catch {
            return nil
        }
    }

    private func mapToHKActivityType(_ workout: Workout) -> HKWorkoutActivityType {
        // Map based on activity name first
        if let activityName = workout.activityName?.lowercased() {
            switch activityName {
            case "running", "run": return .running
            case "cycling", "biking", "bike": return .cycling
            case "swimming", "swim": return .swimming
            case "walking", "walk": return .walking
            case "hiking", "hike": return .hiking
            case "rowing", "row": return .rowing
            case "snowshoeing": return .snowSports
            case "skiing": return .crossCountrySkiing
            case "yoga": return .yoga
            case "pilates": return .pilates
            default: break
            }
        }

        // Map based on classification
        switch workout.classification {
        case .cardio: return .mixedCardio
        case .weights: return .traditionalStrengthTraining
        case .functional: return .functionalStrengthTraining
        case .stretching: return .flexibility
        default: return .functionalStrengthTraining
        }
    }

    private func estimateCalories(for workout: Workout) -> Double? {
        guard let duration = workout.durationMinutes else { return nil }

        // Rough estimates based on workout type (calories per minute)
        let caloriesPerMinute: Double
        switch workout.classification {
        case .cardio: caloriesPerMinute = 10.0
        case .weights: caloriesPerMinute = 6.0
        case .functional: caloriesPerMinute = 8.0
        case .stretching: caloriesPerMinute = 3.0
        default: caloriesPerMinute = 7.0
        }

        return Double(duration) * caloriesPerMinute
    }

    // MARK: - Coach Context

    /// Build a string summary of health data for the AI coach
    func buildHealthContext() -> String {
        var context = ""

        if let sleep = recentSleepHours {
            context += "Last night's sleep: \(String(format: "%.1f", sleep)) hours\n"
        }

        if let hr = restingHeartRate {
            context += "Resting heart rate: \(Int(hr)) bpm\n"
        }

        if let hrv = heartRateVariability {
            context += "Heart rate variability: \(Int(hrv)) ms\n"
        }

        if let steps = stepsToday {
            context += "Steps today: \(steps.formatted())\n"
        }

        if let energy = activeEnergyToday {
            context += "Active calories today: \(Int(energy)) kcal\n"
        }

        if let weight = latestBodyMass, let date = latestBodyMassDate {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            context += "Body weight: \(String(format: "%.1f", weight)) lbs (as of \(formatter.string(from: date)))\n"
        }

        return context
    }
}
