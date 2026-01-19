//
//  CoachService.swift
//  Fit
//

import Foundation
import SwiftData
import UserNotifications

// Notification delegate to show notifications in foreground and handle taps
class CoachNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        // Show banner and play sound even when app is in foreground
        completionHandler([.banner, .sound])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        // Handle notification tap
        let userInfo = response.notification.request.content.userInfo
        if let workoutIdString = userInfo["workoutId"] as? String,
           let workoutId = UUID(uuidString: workoutIdString) {
            // Post notification to open workout detail
            DispatchQueue.main.async {
                NotificationCenter.default.post(
                    name: .openWorkoutDetail,
                    object: nil,
                    userInfo: ["workoutId": workoutId]
                )
            }
        }
        completionHandler()
    }
}

// Custom notification name for opening workout detail
extension Notification.Name {
    static let openWorkoutDetail = Notification.Name("openWorkoutDetail")
}

@MainActor
final class CoachService {
    static let shared = CoachService()

    private var modelContainer: ModelContainer?
    private let notificationDelegate = CoachNotificationDelegate()

    private init() {
        setupNotifications()
    }

    /// Configure the model container (call from app init)
    func configure(with container: ModelContainer) {
        self.modelContainer = container
    }

    /// Request a coach reflection for a workout (call after saving)
    func requestReflection(for workoutId: UUID) {
        print("CoachService: requestReflection called for \(workoutId)")
        Task { @MainActor [weak self] in
            await self?.fetchAndSaveReflection(workoutId: workoutId)
        }
    }

    private func fetchAndSaveReflection(workoutId: UUID) async {
        print("CoachService: fetchAndSaveReflection starting")

        guard let container = modelContainer else {
            print("CoachService: No model container configured")
            return
        }
        print("CoachService: Got model container")

        guard await APIClient.shared.hasAPIKey else {
            print("CoachService: No API key configured")
            return
        }
        print("CoachService: API key present, proceeding...")

        do {
            // Create a new context for background work
            let context = ModelContext(container)

            // Fetch the workout
            let workoutDescriptor = FetchDescriptor<Workout>(
                predicate: #Predicate { $0.id == workoutId }
            )
            guard let workout = try context.fetch(workoutDescriptor).first else {
                print("CoachService: Workout not found for id \(workoutId)")
                return
            }
            print("CoachService: Found workout: \(workout.title)")

            // Fetch all workouts for context
            let allWorkoutsDescriptor = FetchDescriptor<Workout>(
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            let allWorkouts = try context.fetch(allWorkoutsDescriptor)
            print("CoachService: Fetched \(allWorkouts.count) total workouts")

            // Fetch weight entries for context
            let weightDescriptor = FetchDescriptor<WeightEntry>(
                sortBy: [SortDescriptor(\.date, order: .reverse)]
            )
            let weightEntries = try context.fetch(weightDescriptor)
            print("CoachService: Fetched \(weightEntries.count) weight entries")

            // Request the coach reflection
            print("CoachService: Calling API...")
            let reflection = try await APIClient.shared.requestCoachReflection(
                workout: workout,
                allWorkouts: allWorkouts,
                weightEntries: weightEntries
            )
            print("CoachService: Got reflection: \(reflection.prefix(50))...")

            // Update the workout with the reflection
            workout.coachReflection = reflection
            try context.save()
            print("CoachService: Saved reflection to workout")

            // Send notification
            await sendCoachNotification(reflection: reflection, workoutTitle: workout.title, workoutId: workoutId)

        } catch {
            print("CoachService: Error - \(error)")
        }
    }

    // MARK: - Notifications

    private func setupNotifications() {
        let center = UNUserNotificationCenter.current()
        // Set delegate to show notifications in foreground
        center.delegate = notificationDelegate

        Task {
            await requestNotificationPermission()
        }
    }

    func requestNotificationPermission() async {
        let center = UNUserNotificationCenter.current()
        do {
            let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
            if granted {
                print("CoachService: Notification permission granted")
            } else {
                print("CoachService: Notification permission denied")
            }
        } catch {
            print("CoachService: Error requesting notification permission - \(error)")
        }
    }

    private func sendCoachNotification(reflection: String, workoutTitle: String, workoutId: UUID) async {
        let center = UNUserNotificationCenter.current()

        // Check if we have permission
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized else {
            print("CoachService: Notifications not authorized")
            return
        }

        // Strip any markdown formatting
        let cleanReflection = stripMarkdown(reflection)

        let content = UNMutableNotificationContent()
        content.title = workoutTitle.isEmpty ? "Workout" : workoutTitle
        content.subtitle = "Coach's Take"

        // Truncate for notification if too long (iOS shows ~4 lines expanded)
        let maxLength = 150
        if cleanReflection.count > maxLength {
            let truncated = String(cleanReflection.prefix(maxLength))
            // Try to break at a word boundary
            if let lastSpace = truncated.lastIndex(of: " ") {
                content.body = String(truncated[..<lastSpace]) + "…"
            } else {
                content.body = truncated + "…"
            }
        } else {
            content.body = cleanReflection
        }

        content.sound = .default
        content.userInfo = ["workoutId": workoutId.uuidString]

        // Use a unique identifier
        let identifier = UUID().uuidString

        // Deliver immediately
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)

        let request = UNNotificationRequest(identifier: identifier, content: content, trigger: trigger)

        do {
            try await center.add(request)
            print("CoachService: Notification scheduled")
        } catch {
            print("CoachService: Error scheduling notification - \(error)")
        }
    }

    private func stripMarkdown(_ text: String) -> String {
        var result = text
        // Remove bold (**text** or __text__)
        result = result.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "__(.+?)__", with: "$1", options: .regularExpression)
        // Remove italic (*text* or _text_)
        result = result.replacingOccurrences(of: "\\*(.+?)\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?<![\\w])_(.+?)_(?![\\w])", with: "$1", options: .regularExpression)
        return result
    }
}
