//
//  WorkoutCard.swift
//  Fit
//

import SwiftUI

// Helper to strip markdown from coach responses
extension String {
    var strippingMarkdown: String {
        var result = self
        // Remove bold (**text** or __text__)
        result = result.replacingOccurrences(of: "\\*\\*(.+?)\\*\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "__(.+?)__", with: "$1", options: .regularExpression)
        // Remove italic (*text* or _text_)
        result = result.replacingOccurrences(of: "\\*(.+?)\\*", with: "$1", options: .regularExpression)
        result = result.replacingOccurrences(of: "(?<![\\w])_(.+?)_(?![\\w])", with: "$1", options: .regularExpression)
        return result
    }
}

struct SelectedExercise: Identifiable {
    let id = UUID()
    let name: String
}

struct WorkoutCard: View {
    @Bindable var workout: Workout
    var allWorkouts: [Workout] = []  // For PR tracking
    @State private var selectedExercise: SelectedExercise?
    @State private var showingEditSheet = false
    @State private var showingDetailSheet = false
    private var exercisePRs: [String: Double] {
        PRTracker.exercisePRs(from: allWorkouts)
    }

    private var isWorkoutPR: Bool {
        PRTracker.isWorkoutPR(workout, allWorkouts: allWorkouts)
    }

    private var workoutTitle: String {
        // Use stored title if available
        if !workout.title.isEmpty {
            return workout.title
        }

        // Fallback: Use activity name if available (e.g., "Running", "Snowshoeing")
        if let activityName = workout.activityName, !activityName.isEmpty {
            return activityName
        }

        // Fallback: For special workout types, use the type name
        if workout.workoutType != .normal {
            return workout.workoutType.displayName
        }

        // Fallback: Generate title from exercise names
        let exerciseNames = workout.allExercises.prefix(3).map { $0.name }
        if exerciseNames.isEmpty {
            return "Workout"
        }
        let title = exerciseNames.joined(separator: ", ")
        if workout.allExercises.count > 3 {
            return title + " +\(workout.allExercises.count - 3)"
        }
        return title
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Title row
            HStack(alignment: .center, spacing: 8) {
                // Favorite button
                Button {
                    workout.isFavorite.toggle()
                } label: {
                    Image(systemName: workout.isFavorite ? "star.fill" : "star")
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(workout.isFavorite ? .yellow : Color.secondary.opacity(0.4))
                }
                .buttonStyle(.plain)

                // Title
                Text(workoutTitle)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                // Score badge (for AMRAP, For Time, etc.)
                if let score = workout.score, !score.isEmpty {
                    HStack(spacing: 4) {
                        if isWorkoutPR {
                            Text("PR")
                                .font(.system(size: 8, weight: .black))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 2)
                                .background(
                                    LinearGradient(
                                        colors: [.orange, .red],
                                        startPoint: .topLeading,
                                        endPoint: .bottomTrailing
                                    )
                                )
                                .foregroundStyle(.white)
                                .clipShape(Capsule())
                        }
                        Text(score)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }
                }

                // AI coach icon
                if workout.coachReflection != nil {
                    Image(systemName: "sparkles")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.purple)
                }

                Spacer()

                // Date and duration
                HStack(spacing: 6) {
                    Text(workout.date.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.tertiary)

                    if let duration = workout.durationMinutes {
                        Text("•")
                            .font(.system(size: 10))
                            .foregroundStyle(.quaternary)
                        Text("\(duration)m")
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            // Exercises list (smaller, secondary)
            if !workout.allExercises.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(workout.allExercises) { exercise in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Button {
                                selectedExercise = SelectedExercise(name: exercise.name)
                            } label: {
                                Text(exercise.name)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)

                            // PR badge
                            if let maxWeight = exercise.sets.compactMap({ $0.weight }).max(),
                               maxWeight > 0,
                               maxWeight >= (exercisePRs[exercise.name.lowercased()] ?? 0),
                               !allWorkouts.isEmpty {
                                Text("PR")
                                    .font(.system(size: 8, weight: .black))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(
                                        LinearGradient(
                                            colors: [.orange, .red],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                                    .foregroundStyle(.white)
                                    .clipShape(Capsule())
                            }

                            Spacer()

                            // Set summary
                            Text(exerciseSummary(exercise))
                                .font(.system(size: 13, weight: .regular, design: .rounded))
                                .monospacedDigit()
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            }

            // Note preview (one line)
            if !workout.notes.isEmpty {
                Text(workout.notes)
                    .font(.system(size: 13, weight: .regular))
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            // Workout photo preview (shows first photo with count badge)
            if workout.hasPhotos, let photoData = workout.firstPhotoData {
                #if os(iOS)
                if let image = UIImage(data: photoData) {
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))

                        // Show count badge if multiple photos
                        if workout.allPhotos.count > 1 {
                            Text("\(workout.allPhotos.count)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.6), in: Capsule())
                                .padding(8)
                        }
                    }
                }
                #else
                if let image = NSImage(data: photoData) {
                    ZStack(alignment: .topTrailing) {
                        Image(nsImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 150)
                            .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))

                        if workout.allPhotos.count > 1 {
                            Text("\(workout.allPhotos.count)")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.black.opacity(0.6), in: Capsule())
                                .padding(8)
                        }
                    }
                }
                #endif
            }
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
        .onTapGesture {
            showingDetailSheet = true
        }
        .contextMenu {
            Button {
                showingEditSheet = true
            } label: {
                Label("Edit Workout", systemImage: "pencil")
            }

            Button {
                workout.isFavorite.toggle()
            } label: {
                Label(
                    workout.isFavorite ? "Unfavorite" : "Favorite",
                    systemImage: workout.isFavorite ? "star.slash" : "star"
                )
            }
        }
        .sheet(item: $selectedExercise) { selected in
            ExerciseHistoryView(exerciseName: selected.name)
                .presentationBackground(.regularMaterial)
        }
        .sheet(isPresented: $showingEditSheet) {
            EditWorkoutSheet(workout: workout)
                .presentationBackground(.regularMaterial)
        }
        .sheet(isPresented: $showingDetailSheet) {
            WorkoutDetailSheet(workout: workout, allWorkouts: allWorkouts)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.regularMaterial)
        }
    }

    private func exerciseSummary(_ exercise: Exercise) -> String {
        let sets = exercise.sets
        guard !sets.isEmpty else { return "" }

        let firstSet = sets[0]

        // Check if this is a duration/distance based exercise
        let hasDuration = firstSet.duration != nil
        let hasDistance = firstSet.distance != nil
        let hasReps = firstSet.reps != nil

        if hasDuration || hasDistance {
            var parts: [String] = []
            if let duration = firstSet.duration {
                parts.append(formatDuration(duration / 60))
            }
            if let distance = firstSet.distance {
                parts.append(String(format: "%.2f mi", distance))
            }
            return parts.joined(separator: " • ")
        }

        // Check if all sets are the same (e.g., 5x5 @225)
        if sets.count > 1 && allSetsEqual(sets) && hasReps {
            var parts: [String] = ["\(sets.count)x\(firstSet.reps ?? 0)"]
            if let weight = firstSet.weight {
                parts.append("@ \(Int(weight))")
            }
            return parts.joined(separator: " ")
        }

        // Otherwise show set count
        return "\(sets.count) sets"
    }

    private func allSetsEqual(_ sets: [SetEntry]) -> Bool {
        guard let first = sets.first else { return true }
        return sets.allSatisfy { $0 == first }
    }

    private var workoutTypeColor: Color {
        switch workout.workoutType {
        case .normal: return .gray
        case .amrap: return .orange
        case .forTime: return .blue
        case .emom: return .purple
        }
    }

    private var classificationColor: Color {
        switch workout.autoClassification {
        case .cardio: return .red
        case .functional: return .orange
        case .weights: return .blue
        case .stretching: return .green
        case .other: return .gray
        }
    }

    private func formatTimeCap(_ seconds: Int) -> String {
        let minutes = seconds / 60
        return "\(minutes) min cap"
    }

    private func formatDuration(_ minutes: Int) -> String {
        if minutes >= 60 {
            let hours = minutes / 60
            let mins = minutes % 60
            if mins == 0 {
                return "\(hours)h"
            }
            return "\(hours)h \(mins)m"
        }
        return "\(minutes)m"
    }

    private func formatPace(distance: Double, minutes: Int) -> String {
        guard distance > 0 else { return "" }
        let paceMinutesPerMile = Double(minutes) / distance
        let paceMinutes = Int(paceMinutesPerMile)
        let paceSeconds = Int((paceMinutesPerMile - Double(paceMinutes)) * 60)
        return String(format: "%d:%02d/mi", paceMinutes, paceSeconds)
    }
}

// MARK: - Workout Detail Sheet

struct WorkoutDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var workout: Workout
    var allWorkouts: [Workout] = []
    @State private var showingEditSheet = false
    @State private var showingFullPhoto = false

    private var exercisePRs: [String: Double] {
        PRTracker.exercisePRs(from: allWorkouts)
    }

    private var workoutTitle: String {
        if !workout.title.isEmpty {
            return workout.title
        }
        if let activityName = workout.activityName, !activityName.isEmpty {
            return activityName
        }
        if workout.workoutType != .normal {
            return workout.workoutType.displayName
        }
        let exerciseNames = workout.allExercises.prefix(3).map { $0.name }
        if exerciseNames.isEmpty {
            return "Workout"
        }
        return exerciseNames.joined(separator: ", ")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Header info
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            // Classification icon
                            if let classification = workout.classification {
                                Image(systemName: classification.icon)
                                    .font(.system(size: 14))
                                    .foregroundStyle(.secondary)
                            }

                            Text(workout.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year()))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)

                            if let duration = workout.durationMinutes {
                                Text("•")
                                    .foregroundStyle(.quaternary)
                                Text("\(duration) min")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }

                        // Score for special workout types
                        if let score = workout.score, !score.isEmpty {
                            HStack(spacing: 8) {
                                Text(workout.workoutType.displayName)
                                    .font(.caption)
                                    .fontWeight(.medium)
                                    .foregroundStyle(.secondary)

                                Text(score)
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .fontDesign(.rounded)
                            }
                        }

                        // Distance for cardio
                        if let distance = workout.distance {
                            HStack(spacing: 4) {
                                Text(String(format: "%.2f", distance))
                                    .font(.title2)
                                    .fontWeight(.bold)
                                    .fontDesign(.rounded)
                                Text("miles")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.horizontal)

                    // Coach reflection
                    if let reflection = workout.coachReflection, !reflection.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack(spacing: 6) {
                                Image(systemName: "sparkles")
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.blue)
                                Text("Coach's Take")
                                    .font(.subheadline)
                                    .fontWeight(.semibold)
                                    .foregroundStyle(.blue)
                            }

                            Text(reflection.strippingMarkdown)
                                .font(.body)
                                .foregroundStyle(.primary)
                        }
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: CornerRadius.medium)
                                .fill(Color.blue.opacity(0.1))
                        )
                        .padding(.horizontal)
                    }

                    // Exercises
                    if !workout.allExercises.isEmpty {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Exercises")
                                .font(.headline)
                                .padding(.horizontal)

                            VStack(spacing: 0) {
                                ForEach(workout.allExercises) { exercise in
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack {
                                            Text(exercise.name)
                                                .font(.system(size: 16, weight: .semibold))

                                            // PR badge
                                            if let maxWeight = exercise.sets.compactMap({ $0.weight }).max(),
                                               maxWeight > 0,
                                               maxWeight >= (exercisePRs[exercise.name.lowercased()] ?? 0),
                                               !allWorkouts.isEmpty {
                                                Text("PR")
                                                    .font(.system(size: 9, weight: .black))
                                                    .padding(.horizontal, 5)
                                                    .padding(.vertical, 2)
                                                    .background(
                                                        LinearGradient(
                                                            colors: [.orange, .red],
                                                            startPoint: .topLeading,
                                                            endPoint: .bottomTrailing
                                                        )
                                                    )
                                                    .foregroundStyle(.white)
                                                    .clipShape(Capsule())
                                            }

                                            Spacer()
                                        }

                                        // Sets detail
                                        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { index, set in
                                            HStack {
                                                Text("Set \(index + 1)")
                                                    .font(.caption)
                                                    .foregroundStyle(.tertiary)
                                                    .frame(width: 45, alignment: .leading)

                                                Text(set.formattedSummary)
                                                    .font(.subheadline)
                                                    .foregroundStyle(.secondary)

                                                Spacer()
                                            }
                                        }
                                    }
                                    .padding(.vertical, 12)
                                    .padding(.horizontal)

                                    if exercise.id != workout.allExercises.last?.id {
                                        Divider()
                                            .padding(.leading)
                                    }
                                }
                            }
                            .background(
                                RoundedRectangle(cornerRadius: CornerRadius.medium)
                                    .fill(.ultraThinMaterial)
                            )
                            .padding(.horizontal)
                        }
                    }

                    // Notes
                    if !workout.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes")
                                .font(.headline)

                            Text(workout.notes)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal)
                    }

                    // Photos
                    if workout.hasPhotos {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(workout.allPhotos.count > 1 ? "Photos" : "Photo")
                                .font(.headline)
                                .padding(.horizontal)

                            TabView {
                                ForEach(workout.allPhotos) { photo in
                                    #if os(iOS)
                                    if let image = UIImage(data: photo.photoData) {
                                        ZStack(alignment: .topLeading) {
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 250)
                                                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))

                                            if photo.isProgressPhoto {
                                                Text("Progress")
                                                    .font(.caption2)
                                                    .fontWeight(.semibold)
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 4)
                                                    .background(.green.opacity(0.8), in: Capsule())
                                                    .padding(8)
                                            }
                                        }
                                        .onTapGesture {
                                            showingFullPhoto = true
                                        }
                                    }
                                    #else
                                    if let image = NSImage(data: photo.photoData) {
                                        ZStack(alignment: .topLeading) {
                                            Image(nsImage: image)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(maxWidth: .infinity)
                                                .frame(height: 250)
                                                .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))

                                            if photo.isProgressPhoto {
                                                Text("Progress")
                                                    .font(.caption2)
                                                    .fontWeight(.semibold)
                                                    .foregroundStyle(.white)
                                                    .padding(.horizontal, 8)
                                                    .padding(.vertical, 4)
                                                    .background(.green.opacity(0.8), in: Capsule())
                                                    .padding(8)
                                            }
                                        }
                                        .onTapGesture {
                                            showingFullPhoto = true
                                        }
                                    }
                                    #endif
                                }
                            }
                            .tabViewStyle(.page(indexDisplayMode: workout.allPhotos.count > 1 ? .automatic : .never))
                            .frame(height: 280)
                            .padding(.horizontal)
                        }
                    }

                    Spacer(minLength: 40)
                }
                .padding(.top)
            }
            .navigationTitle(workoutTitle)
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingEditSheet = true
                    } label: {
                        Text("Edit")
                    }
                }
            }
            .sheet(isPresented: $showingEditSheet) {
                EditWorkoutSheet(workout: workout)
                    .presentationBackground(.regularMaterial)
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showingFullPhoto) {
                FullPhotoView(photos: workout.allPhotos)
            }
            #endif
        }
    }
}

// MARK: - Full Photo View

struct FullPhotoView: View {
    @Environment(\.dismiss) private var dismiss
    let photos: [WorkoutPhoto]
    @State private var currentIndex: Int = 0
    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var dragOffset: CGSize = .zero

    init(photoData: Data?) {
        if let data = photoData {
            self.photos = [WorkoutPhoto(photoData: data, isProgressPhoto: false, sortOrder: 0)]
        } else {
            self.photos = []
        }
    }

    init(photos: [WorkoutPhoto]) {
        self.photos = photos
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if !photos.isEmpty {
                #if os(iOS)
                TabView(selection: $currentIndex) {
                    ForEach(Array(photos.enumerated()), id: \.element.id) { index, photo in
                        ZoomablePhotoView(
                            photoData: photo.photoData,
                            scale: $scale,
                            lastScale: $lastScale,
                            offset: $offset,
                            dragOffset: $dragOffset,
                            onDismiss: { dismiss() }
                        )
                        .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: photos.count > 1 ? .automatic : .never))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                #else
                if let photo = photos[safe: currentIndex] {
                    ZoomablePhotoView(
                        photoData: photo.photoData,
                        scale: $scale,
                        lastScale: $lastScale,
                        offset: $offset,
                        dragOffset: $dragOffset,
                        onDismiss: { dismiss() }
                    )
                }
                #endif
            }
        }
        .overlay(alignment: .topTrailing) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.title)
                    .foregroundStyle(.white.opacity(0.8))
                    .padding()
            }
        }
        .overlay(alignment: .top) {
            // Progress photo indicator
            if let photo = photos[safe: currentIndex], photo.isProgressPhoto {
                Text("Progress Photo")
                    .font(.caption)
                    .fontWeight(.medium)
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.green.opacity(0.8), in: Capsule())
                    .padding(.top, 60)
            }
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
    }
}

// MARK: - Zoomable Photo View

struct ZoomablePhotoView: View {
    let photoData: Data
    @Binding var scale: CGFloat
    @Binding var lastScale: CGFloat
    @Binding var offset: CGSize
    @Binding var dragOffset: CGSize
    let onDismiss: () -> Void

    @State private var dismissProgress: CGFloat = 0
    @State private var isDraggingVertically = false

    var body: some View {
        GeometryReader { geometry in
            #if os(iOS)
            if let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .offset(x: offset.width + dragOffset.width, y: offset.height + dragOffset.height)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { value in
                                let delta = value / lastScale
                                lastScale = value
                                scale = min(max(scale * delta, 1), 4)
                            }
                            .onEnded { _ in
                                lastScale = 1.0
                                if scale < 1 {
                                    withAnimation { scale = 1 }
                                }
                            }
                    )
                    .gesture(
                        DragGesture()
                            .onChanged { value in
                                if scale > 1 {
                                    // Pan when zoomed - capture all drags
                                    offset = CGSize(
                                        width: offset.width + value.translation.width / scale,
                                        height: offset.height + value.translation.height / scale
                                    )
                                } else {
                                    // Only capture vertical drags for dismiss
                                    let isVertical = abs(value.translation.height) > abs(value.translation.width)
                                    if isVertical || isDraggingVertically {
                                        isDraggingVertically = true
                                        dragOffset = CGSize(width: 0, height: value.translation.height)
                                        dismissProgress = min(1, abs(value.translation.height) / 200)
                                    }
                                }
                            }
                            .onEnded { value in
                                if scale > 1 {
                                    // Nothing special needed
                                } else if isDraggingVertically {
                                    if abs(value.translation.height) > 100 {
                                        onDismiss()
                                    } else {
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                                            dragOffset = .zero
                                            dismissProgress = 0
                                        }
                                    }
                                }
                                isDraggingVertically = false
                            }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                            if scale > 1 {
                                scale = 1
                                offset = .zero
                            } else {
                                scale = 2
                            }
                        }
                    }
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            #else
            if let image = NSImage(data: photoData) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFit()
                    .scaleEffect(scale)
                    .frame(width: geometry.size.width, height: geometry.size.height)
            }
            #endif
        }
        .background(Color.black.opacity(Double(1 - dismissProgress * 0.5)))
    }
}

// Safe array access
extension Array {
    subscript(safe index: Int) -> Element? {
        indices.contains(index) ? self[index] : nil
    }
}

#Preview {
    let exercise = Exercise(name: "Squats", sets: [
        SetEntry(reps: 5, weight: 225),
        SetEntry(reps: 5, weight: 225),
        SetEntry(reps: 5, weight: 225),
        SetEntry(reps: 5, weight: 225),
        SetEntry(reps: 5, weight: 225)
    ])
    let workout = Workout(rawInput: "squats 5x5 225", exercises: [exercise])

    return List {
        WorkoutCard(workout: workout)
    }
}
