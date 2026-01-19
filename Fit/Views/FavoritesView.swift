//
//  FavoritesView.swift
//  Fit
//

import SwiftUI
import SwiftData

struct FavoritesView: View {
    @Query(filter: #Predicate<Workout> { $0.isFavorite },
           sort: \Workout.date,
           order: .reverse)
    private var favoriteWorkouts: [Workout]

    @Query(sort: \Workout.date)
    private var allWorkouts: [Workout]  // For PR tracking

    @Environment(\.modelContext) private var modelContext

    var body: some View {
        NavigationStack {
            Group {
                if favoriteWorkouts.isEmpty {
                    ContentUnavailableView(
                        "No Favorites",
                        systemImage: "star",
                        description: Text("Star a workout to add it to your favorites")
                    )
                } else {
                    List {
                        ForEach(favoriteWorkouts) { workout in
                            WorkoutCard(workout: workout, allWorkouts: allWorkouts)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        withAnimation {
                                            workout.isFavorite = false
                                        }
                                    } label: {
                                        Image(systemName: "star.slash")
                                    }
                                    .tint(.yellow)
                                }
                        }
                        .onDelete(perform: unfavoriteWorkouts)
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle("Favorites")
        }
    }

    private func unfavoriteWorkouts(at offsets: IndexSet) {
        for index in offsets {
            favoriteWorkouts[index].isFavorite = false
        }
    }
}

#Preview {
    FavoritesView()
        .modelContainer(for: Workout.self, inMemory: true)
}
