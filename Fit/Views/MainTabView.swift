//
//  MainTabView.swift
//  Fit
//

import SwiftUI
import SwiftData

struct MainTabView: View {
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @State private var searchText = ""

    var body: some View {
        TabView {
            Tab("Workouts", systemImage: "figure.strengthtraining.traditional") {
                WorkoutFeedView(searchText: $searchText)
            }

            Tab("Stats", systemImage: "chart.bar.fill") {
                StatsView()
            }

            Tab("Coach", systemImage: "sparkles") {
                CoachChatView()
            }

            Tab(role: .search) {
                WorkoutSearchView(workouts: workouts, searchText: $searchText)
            }
        }
        .task {
            // Request HealthKit authorization on app launch
            if HealthKitManager.shared.isHealthKitAvailable {
                let authorized = await HealthKitManager.shared.requestAuthorization()
                if authorized {
                    await HealthKitManager.shared.fetchHealthData()
                }
            }
        }
    }
}

// Search view that appears when search tab is tapped
struct WorkoutSearchView: View {
    let workouts: [Workout]
    @Binding var searchText: String

    private var filteredWorkouts: [Workout] {
        if searchText.isEmpty {
            return []
        }
        let query = searchText.lowercased()
        return workouts.filter { workout in
            workout.title.lowercased().contains(query) ||
            workout.allExercises.contains { $0.name.lowercased().contains(query) } ||
            workout.notes.lowercased().contains(query)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if searchText.isEmpty {
                    ContentUnavailableView(
                        "Search Workouts",
                        systemImage: "magnifyingglass",
                        description: Text("Search by exercise name, title, or notes")
                    )
                } else if filteredWorkouts.isEmpty {
                    ContentUnavailableView(
                        "No Results",
                        systemImage: "magnifyingglass",
                        description: Text("No workouts match \"\(searchText)\"")
                    )
                } else {
                    ForEach(filteredWorkouts) { workout in
                        WorkoutCard(workout: workout, allWorkouts: workouts)
                    }
                }
            }
            .listStyle(.plain)
            .navigationTitle("Search")
            .searchable(text: $searchText, prompt: "Exercises, titles, notes...")
        }
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: Workout.self, inMemory: true)
}
