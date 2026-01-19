//
//  WorkoutShareSheet.swift
//  Fit
//
//  Share workout as an image for Instagram, WhatsApp, etc.

import SwiftUI

#if os(iOS)
import UIKit

struct WorkoutShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    let workout: Workout

    @State private var generatedImage: UIImage?
    @State private var isGenerating = true
    @State private var statusText = "Generating quote..."

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if let image = generatedImage {
                    // Preview
                    Image(uiImage: image)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 500)
                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                        .shadow(color: .black.opacity(0.3), radius: 20, y: 10)

                    // Action buttons
                    HStack(spacing: 16) {
                        Button {
                            UIPasteboard.general.image = image
                            dismiss()
                        } label: {
                            Label("Copy", systemImage: "doc.on.doc")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)

                        ShareLink(item: Image(uiImage: image), preview: SharePreview("Workout", image: Image(uiImage: image))) {
                            Label("Share", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.horizontal)
                } else if isGenerating {
                    Spacer()
                    ProgressView()
                        .scaleEffect(1.5)
                    Text(statusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                    Spacer()
                }
            }
            .padding()
            .navigationTitle("Share Workout")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .task {
            await generateImage()
        }
    }

    @MainActor
    private func generateImage() async {
        // Small delay to let sheet present
        try? await Task.sleep(nanoseconds: 100_000_000)

        // Fetch quote from Haiku
        var quote: String? = nil
        if APIClient.shared.hasAPIKey {
            do {
                quote = try await APIClient.shared.generateWorkoutQuote(for: workout)
            } catch {
                // Continue without quote if API fails
                print("Failed to generate quote: \(error)")
            }
        }

        statusText = "Rendering..."

        let content = ShareableWorkoutImage(workout: workout, quote: quote)
        let controller = UIHostingController(rootView: content)

        // Size for Instagram story (1080x1920 at 3x = 360x640 points)
        let size = CGSize(width: 360, height: 640)
        controller.view.bounds = CGRect(origin: .zero, size: size)
        controller.view.backgroundColor = .clear

        // Force layout
        controller.view.setNeedsLayout()
        controller.view.layoutIfNeeded()

        // Render to image
        let renderer = UIGraphicsImageRenderer(size: size)
        let image = renderer.image { context in
            controller.view.drawHierarchy(in: controller.view.bounds, afterScreenUpdates: true)
        }

        generatedImage = image
        isGenerating = false
    }
}

// MARK: - The actual shareable image view

struct ShareableWorkoutImage: View {
    let workout: Workout
    var quote: String? = nil

    private var workoutTitle: String {
        if !workout.title.isEmpty { return workout.title }
        if let name = workout.activityName, !name.isEmpty { return name }
        if workout.workoutType != .normal { return workout.workoutType.displayName }
        return ""
    }

    var body: some View {
        ZStack {
            // Dark background
            Color(red: 0.07, green: 0.07, blue: 0.09)

            VStack(spacing: 0) {
                Spacer()
                    .frame(height: 56)

                // Date
                Text(workout.date.formatted(.dateTime.weekday(.wide).month(.wide).day()))
                    .font(.custom("Georgia", size: 13))
                    .italic()
                    .foregroundColor(.white.opacity(0.35))

                Spacer()
                    .frame(height: 32)

                // Content
                VStack(spacing: 24) {
                    // Title (if exists)
                    if !workoutTitle.isEmpty {
                        Text(workoutTitle.uppercased())
                            .font(.system(size: 11, weight: .medium))
                            .tracking(2.5)
                            .foregroundColor(.white.opacity(0.4))
                    }

                    // Exercises
                    VStack(spacing: 16) {
                        ForEach(Array(workout.allExercises.prefix(5).enumerated()), id: \.offset) { _, exercise in
                            VStack(spacing: 3) {
                                Text(exercise.name)
                                    .font(.custom("Georgia", size: 20))
                                    .foregroundColor(.white.opacity(0.88))

                                if let summary = formatExercise(exercise) {
                                    Text(summary)
                                        .font(.custom("Georgia", size: 13))
                                        .italic()
                                        .foregroundColor(.white.opacity(0.4))
                                }
                            }
                        }

                        if workout.allExercises.count > 5 {
                            Text("+\(workout.allExercises.count - 5) more")
                                .font(.custom("Georgia", size: 12))
                                .italic()
                                .foregroundColor(.white.opacity(0.25))
                        }
                    }

                    // Score for metcons
                    if let score = workout.score, !score.isEmpty {
                        Text(score)
                            .font(.custom("Georgia", size: 26))
                            .foregroundColor(.white.opacity(0.8))
                            .padding(.top, 4)
                    }
                }
                .padding(.horizontal, 40)

                Spacer()

                // Quote from Haiku
                if let quote = quote {
                    Text(quote)
                        .font(.custom("Georgia", size: 13))
                        .italic()
                        .foregroundColor(.white.opacity(0.45))
                        .multilineTextAlignment(.center)
                        .lineSpacing(4)
                        .padding(.horizontal, 32)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer()
                    .frame(height: 24)

                // Duration
                if let duration = workout.durationMinutes {
                    Text("\(duration) minutes")
                        .font(.custom("Georgia", size: 11))
                        .italic()
                        .foregroundColor(.white.opacity(0.25))
                }

                Spacer()
                    .frame(height: 44)
            }
        }
        .frame(width: 360, height: 640)
    }

    private func formatExercise(_ exercise: Exercise) -> String? {
        let sets = exercise.sets
        guard !sets.isEmpty else { return nil }

        let first = sets[0]

        // Cardio
        if let duration = first.duration {
            let mins = duration / 60
            if let distance = first.distance, distance > 0 {
                return String(format: "%.1f mi, %d min", distance, mins)
            }
            return "\(mins) min"
        }

        // Weights - all same
        if sets.count > 1 {
            let allSame = sets.allSatisfy { $0.reps == first.reps && $0.weight == first.weight }
            if allSame, let reps = first.reps {
                if let weight = first.weight, weight > 0 {
                    return "\(sets.count) x \(reps) @ \(Int(weight)) lbs"
                }
                return "\(sets.count) x \(reps)"
            }
        }

        // Max weight
        if let maxWeight = sets.compactMap({ $0.weight }).max(), maxWeight > 0 {
            let totalReps = sets.compactMap { $0.reps }.reduce(0, +)
            if totalReps > 0 {
                return "\(totalReps) reps @ \(Int(maxWeight)) lbs"
            }
        }

        // Total reps
        let totalReps = sets.compactMap { $0.reps }.reduce(0, +)
        if totalReps > 0 {
            return "\(totalReps) reps"
        }

        return nil
    }
}

#Preview {
    let exercise = Exercise(name: "Back Squat", sets: [
        SetEntry(reps: 5, weight: 225),
        SetEntry(reps: 5, weight: 225),
        SetEntry(reps: 5, weight: 225)
    ])
    let workout = Workout(rawInput: "back squat 3x5 225", exercises: [exercise])
    workout.durationMinutes = 45

    return WorkoutShareSheet(workout: workout)
}
#endif
