//
//  EditWorkoutSheet.swift
//  Fit
//

import SwiftUI
import SwiftData
import PhotosUI

struct EditableExercise: Identifiable {
    let id: UUID
    var name: String
    var sets: Int?
    var reps: Int?
    var weight: Double?
    var duration: Int?    // seconds
    var distance: Double? // miles

    init(from exercise: Exercise) {
        self.id = exercise.id
        self.name = exercise.name
        let firstSet = exercise.sets.first
        self.sets = exercise.sets.count
        self.reps = firstSet?.reps
        self.weight = firstSet?.weight
        self.duration = firstSet?.duration
        self.distance = firstSet?.distance
    }

    init(name: String, sets: Int?, reps: Int?, weight: Double?, duration: Int? = nil, distance: Double? = nil) {
        self.id = UUID()
        self.name = name
        self.sets = sets
        self.reps = reps
        self.weight = weight
        self.duration = duration
        self.distance = distance
    }
}

struct EditWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var workout: Workout

    @State private var workoutTitle: String
    @State private var workoutDate: Date
    @State private var durationText: String
    @State private var workoutNotes: String
    @State private var workoutType: WorkoutType
    @State private var workoutClassification: WorkoutClassification
    @State private var timeCapText: String
    @State private var score: String
    @State private var distanceText: String
    @State private var activityName: String
    @State private var exercises: [EditableExercise]

    // New exercise fields
    @State private var newExerciseName: String = ""
    @State private var newExerciseSets: String = ""
    @State private var newExerciseReps: String = ""
    @State private var newExerciseWeight: String = ""
    @State private var newExerciseDurationMin: String = ""
    @State private var newExerciseDurationSec: String = ""
    @State private var newExerciseDistance: String = ""

    // Workout photos - support multiple
    struct EditablePhoto: Identifiable {
        let id = UUID()
        var data: Data
        var isProgressPhoto: Bool
    }

    @State private var workoutPhotos: [EditablePhoto] = []
    #if os(iOS)
    @State private var photoPickerItems: [PhotosPickerItem] = []
    #else
    @State private var showingPhotoImporter = false
    #endif

    init(workout: Workout) {
        self.workout = workout
        _workoutTitle = State(initialValue: workout.title)
        _workoutDate = State(initialValue: workout.date)
        _durationText = State(initialValue: workout.durationMinutes.map { String($0) } ?? "")
        _workoutNotes = State(initialValue: workout.notes)
        _workoutType = State(initialValue: workout.workoutType)
        _workoutClassification = State(initialValue: workout.classification ?? .functional)
        _timeCapText = State(initialValue: workout.timeCap.map { String($0 / 60) } ?? "")
        _score = State(initialValue: workout.score ?? "")
        _distanceText = State(initialValue: workout.distance.map { String(format: "%.2f", $0) } ?? "")
        _activityName = State(initialValue: workout.activityName ?? "")
        _exercises = State(initialValue: workout.allExercises.map { EditableExercise(from: $0) })

        // Convert existing photos to editable format
        var photos: [EditablePhoto] = []
        if workout.photos.isEmpty {
            // Legacy single photo
            if let data = workout.photoData {
                photos.append(EditablePhoto(data: data, isProgressPhoto: false))
            }
        } else {
            for photo in workout.photos.sorted(by: { $0.sortOrder < $1.sortOrder }) {
                photos.append(EditablePhoto(data: photo.photoData, isProgressPhoto: photo.isProgressPhoto))
            }
        }
        _workoutPhotos = State(initialValue: photos)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Form {
                    // Title section
                    Section {
                        TextField("Title", text: $workoutTitle)
                            .font(.headline)
                    } header: {
                        Text("Title")
                    }

                    // Workout type section
                    Section {
                        Picker("Type", selection: $workoutType) {
                            ForEach(WorkoutType.allCases, id: \.self) { type in
                                Text(type.displayName).tag(type)
                            }
                        }

                        Picker("Category", selection: $workoutClassification) {
                            ForEach(WorkoutClassification.allCases, id: \.self) { classification in
                                Label(classification.displayName, systemImage: classification.icon)
                                    .tag(classification)
                            }
                        }

                        if workoutType == .amrap || workoutType == .emom {
                            HStack {
                                Text("Time Cap")
                                Spacer()
                                TextField("min", text: $timeCapText)
                                    #if os(iOS)
                                    .keyboardType(.numberPad)
                                    #endif
                                    .multilineTextAlignment(.trailing)
                                    .frame(width: 60)
                                Text("min")
                                    .foregroundStyle(.secondary)
                            }
                        }

                        if workoutType == .amrap {
                            TextField("Score (e.g., 8+12 for 8 rounds + 12 reps)", text: $score)
                        } else if workoutType == .forTime {
                            TextField("Time (e.g., 8:35)", text: $score)
                        }
                    } header: {
                        Text("Workout Type")
                    }

                    // Date and duration section
                    Section {
                        DatePicker(
                            "Date",
                            selection: $workoutDate,
                            in: ...Date(),
                            displayedComponents: .date
                        )

                        HStack {
                            Text("Duration")
                            Spacer()
                            TextField("min", text: $durationText)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .multilineTextAlignment(.trailing)
                                .frame(width: 60)
                            Text("min")
                                .foregroundStyle(.secondary)
                        }

                        TextField("Notes", text: $workoutNotes, axis: .vertical)
                            .lineLimit(2...4)
                    } header: {
                        Text("Workout Info")
                    }

                    // Photos section - multiple photos with progress photo toggle
                    Section {
                        // Existing photos
                        ForEach(Array(workoutPhotos.enumerated()), id: \.element.id) { index, photo in
                            HStack(spacing: 12) {
                                #if os(iOS)
                                if let image = UIImage(data: photo.data) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 60, height: 60)
                                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
                                }
                                #else
                                if let image = NSImage(data: photo.data) {
                                    Image(nsImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 60, height: 60)
                                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
                                }
                                #endif

                                VStack(alignment: .leading, spacing: 4) {
                                    Text("Photo \(index + 1)")
                                        .font(.subheadline)

                                    Toggle("Progress Photo", isOn: Binding(
                                        get: { workoutPhotos[index].isProgressPhoto },
                                        set: { workoutPhotos[index].isProgressPhoto = $0 }
                                    ))
                                    .toggleStyle(.switch)
                                    .labelsHidden()
                                    .scaleEffect(0.8)
                                    .frame(maxWidth: .infinity, alignment: .leading)

                                    if workoutPhotos[index].isProgressPhoto {
                                        Text("Progress photo")
                                            .font(.caption)
                                            .foregroundStyle(.green)
                                    }
                                }

                                Spacer()

                                Button {
                                    workoutPhotos.remove(at: index)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        // Add photo button
                        #if os(iOS)
                        PhotosPicker(selection: $photoPickerItems, maxSelectionCount: 5, matching: .images) {
                            Label("Add Photos", systemImage: "photo.badge.plus")
                        }
                        .onChange(of: photoPickerItems) { _, newItems in
                            Task { @MainActor in
                                for item in newItems {
                                    if let data = try? await item.loadTransferable(type: Data.self),
                                       let compressed = compressImageToJPEG(data, quality: 0.5) {
                                        workoutPhotos.append(EditablePhoto(data: compressed, isProgressPhoto: false))
                                    }
                                }
                                photoPickerItems = []
                            }
                        }
                        #else
                        Button {
                            showingPhotoImporter = true
                        } label: {
                            Label("Add Photos", systemImage: "photo.badge.plus")
                        }
                        .fileImporter(
                            isPresented: $showingPhotoImporter,
                            allowedContentTypes: [.image],
                            allowsMultipleSelection: true
                        ) { result in
                            if case .success(let urls) = result {
                                for url in urls {
                                    if url.startAccessingSecurityScopedResource() {
                                        defer { url.stopAccessingSecurityScopedResource() }
                                        if let data = try? Data(contentsOf: url),
                                           let compressed = compressImageToJPEG(data, quality: 0.5) {
                                            workoutPhotos.append(EditablePhoto(data: compressed, isProgressPhoto: false))
                                        }
                                    }
                                }
                            }
                        }
                        #endif
                    } header: {
                        Text("Photos")
                    } footer: {
                        Text("Toggle to mark photos as progress photos for body tracking")
                            .font(.caption)
                    }

                    // Exercises section
                    Section {
                        ForEach($exercises) { $exercise in
                            ExerciseEditRow(exercise: $exercise)
                        }
                        .onDelete(perform: deleteExercise)
                    } header: {
                        Text("Exercises (\(exercises.count))")
                    }

                    // Add new exercise section
                    Section {
                        TextField("Exercise name", text: $newExerciseName)

                        // Sets x Reps @ Weight row
                        HStack {
                            TextField("Sets", text: $newExerciseSets)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .frame(maxWidth: .infinity)
                            Text("x")
                            TextField("Reps", text: $newExerciseReps)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .frame(maxWidth: .infinity)
                            Text("@")
                            TextField("Weight", text: $newExerciseWeight)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .frame(maxWidth: .infinity)
                            Text("lbs")
                                .foregroundStyle(.secondary)
                        }

                        // Duration row
                        HStack {
                            Text("Duration")
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("min", text: $newExerciseDurationMin)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .frame(width: 50)
                                .multilineTextAlignment(.trailing)
                            Text(":")
                                .foregroundStyle(.secondary)
                            TextField("sec", text: $newExerciseDurationSec)
                                #if os(iOS)
                                .keyboardType(.numberPad)
                                #endif
                                .frame(width: 50)
                                .multilineTextAlignment(.trailing)
                        }

                        // Distance row
                        HStack {
                            Text("Distance")
                                .foregroundStyle(.secondary)
                            Spacer()
                            TextField("mi", text: $newExerciseDistance)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                                .frame(width: 80)
                                .multilineTextAlignment(.trailing)
                            Text("mi")
                                .foregroundStyle(.secondary)
                        }

                        Button {
                            addExercise()
                        } label: {
                            Label("Add Exercise", systemImage: "plus.circle.fill")
                        }
                        .disabled(newExerciseName.isEmpty)
                    } header: {
                        Text("Add Exercise")
                    } footer: {
                        Text("Fill in sets/reps/weight for strength exercises, or duration/distance for cardio")
                            .font(.caption)
                    }
                }
                .formStyle(.grouped)

                Button {
                    saveChanges()
                } label: {
                    Text("Save Changes")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .padding()
            }
            .navigationTitle("Edit Workout")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            #else
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        dismiss()
                    }
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(width: 450, height: 600)
        #endif
    }

    private func addExercise() {
        guard !newExerciseName.isEmpty else { return }

        let sets = Int(newExerciseSets)
        let reps = Int(newExerciseReps)
        let weight = Double(newExerciseWeight)

        // Calculate duration in seconds
        var duration: Int? = nil
        let mins = Int(newExerciseDurationMin) ?? 0
        let secs = Int(newExerciseDurationSec) ?? 0
        if mins > 0 || secs > 0 {
            duration = mins * 60 + secs
        }

        let distance = Double(newExerciseDistance)

        let exercise = EditableExercise(
            name: newExerciseName.capitalized,
            sets: sets,
            reps: reps,
            weight: weight,
            duration: duration,
            distance: distance
        )
        exercises.append(exercise)

        newExerciseName = ""
        newExerciseSets = ""
        newExerciseReps = ""
        newExerciseWeight = ""
        newExerciseDurationMin = ""
        newExerciseDurationSec = ""
        newExerciseDistance = ""
    }

    private func deleteExercise(at offsets: IndexSet) {
        exercises.remove(atOffsets: offsets)
    }

    private func saveChanges() {
        // Update workout properties
        workout.title = workoutTitle
        workout.date = workoutDate
        workout.durationMinutes = Int(durationText)
        workout.notes = workoutNotes
        workout.workoutType = workoutType
        workout.classification = workoutClassification
        workout.timeCap = Int(timeCapText).map { $0 * 60 }
        workout.score = score.isEmpty ? nil : score
        workout.distance = Double(distanceText)
        workout.activityName = activityName.isEmpty ? nil : activityName

        // Clear legacy single photo when using new photos array
        workout.photoData = nil

        // Update photos - create new WorkoutPhoto objects
        workout.photos = workoutPhotos.enumerated().map { index, editablePhoto in
            WorkoutPhoto(
                photoData: editablePhoto.data,
                isProgressPhoto: editablePhoto.isProgressPhoto,
                sortOrder: index
            )
        }

        // Convert editable exercises to Exercise objects
        let exerciseObjects = exercises.map { editable in
            let setCount = editable.sets ?? 1
            let sets = (0..<setCount).map { _ in
                SetEntry(
                    reps: editable.reps,
                    weight: editable.weight,
                    duration: editable.duration,
                    distance: editable.distance
                )
            }
            return Exercise(name: editable.name, sets: sets)
        }

        // Clear legacy exercises and update blocks
        workout.exercises = []
        workout.blocks = [ExerciseBlock(
            durationMinutes: Int(durationText) ?? 0,
            classification: workoutClassification,
            sortOrder: 0,
            exercises: exerciseObjects
        )]

        dismiss()
    }

    private func compressImageToJPEG(_ data: Data, quality: CGFloat = 0.8) -> Data? {
        #if os(iOS)
        guard let image = UIImage(data: data) else { return nil }
        return image.jpegData(compressionQuality: quality)
        #else
        guard let image = NSImage(data: data),
              let tiffData = image.tiffRepresentation,
              let bitmap = NSBitmapImageRep(data: tiffData) else { return nil }
        return bitmap.representation(using: .jpeg, properties: [.compressionFactor: quality])
        #endif
    }
}

struct ExerciseEditRow: View {
    @Binding var exercise: EditableExercise

    private var hasDuration: Bool {
        exercise.duration != nil
    }

    private var hasDistance: Bool {
        exercise.distance != nil
    }

    private var hasRepsWeight: Bool {
        exercise.reps != nil || exercise.weight != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            TextField("Name", text: $exercise.name)
                .font(.headline)

            // Show sets/reps/weight if applicable
            if hasRepsWeight || (!hasDuration && !hasDistance) {
                HStack {
                    HStack(spacing: 4) {
                        TextField("", value: $exercise.sets, format: .number)
                            .frame(width: 40)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                        Text("x")
                            .foregroundStyle(.secondary)
                        TextField("", value: $exercise.reps, format: .number)
                            .frame(width: 40)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                    }

                    if exercise.weight != nil {
                        HStack(spacing: 4) {
                            Text("@")
                                .foregroundStyle(.secondary)
                            TextField("", value: $exercise.weight, format: .number)
                                .frame(width: 50)
                                #if os(iOS)
                                .keyboardType(.decimalPad)
                                #endif
                            Text("lbs")
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer()
                }
                .font(.subheadline)
            }

            // Show duration/distance if applicable
            if hasDuration || hasDistance {
                HStack(spacing: 12) {
                    if let duration = exercise.duration {
                        Text(formatDuration(duration))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    if let distance = exercise.distance {
                        Text(String(format: "%.2f mi", distance))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                }
            }
        }
        .padding(.vertical, 4)
    }

    private func formatDuration(_ seconds: Int) -> String {
        let mins = seconds / 60
        let secs = seconds % 60
        if secs > 0 {
            return "\(mins):\(String(format: "%02d", secs))"
        }
        return "\(mins) min"
    }
}

#Preview {
    let workout = Workout(
        rawInput: "squats 5x5 225",
        exercises: [Exercise(name: "Squats", sets: [
            SetEntry(reps: 5, weight: 225),
            SetEntry(reps: 5, weight: 225),
            SetEntry(reps: 5, weight: 225)
        ])]
    )
    return EditWorkoutSheet(workout: workout)
}
