//
//  FitApp.swift
//  Fit
//

import SwiftUI
import SwiftData

@main
struct FitApp: App {
    @Environment(\.scenePhase) private var scenePhase

    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Workout.self,
            Exercise.self,
            WeightEntry.self,
            WorkoutPhoto.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)

        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()

    init() {
        // Configure CoachService with the model container
        CoachService.shared.configure(with: sharedModelContainer)
    }

    var body: some Scene {
        WindowGroup {
            MainTabView()
                .onAppear {
                    syncWidgetData()
                }
        }
        .modelContainer(sharedModelContainer)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                syncWidgetData()
            }
        }
    }

    @MainActor
    private func syncWidgetData() {
        let context = sharedModelContainer.mainContext

        let workoutDescriptor = FetchDescriptor<Workout>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        let weightDescriptor = FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.date, order: .reverse)])

        do {
            let workouts = try context.fetch(workoutDescriptor)
            let weights = try context.fetch(weightDescriptor)
            WidgetDataSync.shared.sync(workouts: workouts, weightEntries: weights)
        } catch {
            print("Failed to fetch data for widget sync: \(error)")
        }
    }
}
