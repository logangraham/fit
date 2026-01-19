//
//  AddWorkoutSheet.swift
//  Fit
//

import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers

struct ManualExercise: Identifiable {
    let id = UUID()
    var name: String
    var sets: Int?
    var reps: Int?
    var weight: Double?
    var duration: Int?    // seconds
    var distance: Double? // miles
}

struct ManualExerciseBlock: Identifiable {
    let id = UUID()
    var classification: WorkoutClassification
    var durationMinutes: Int
    var exercises: [ManualExercise]
}

struct AddWorkoutSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    enum ViewState {
        case input
        case parsing
        case workoutPreview
        case weightPreview
        case manualEntry
        case saving
    }

    @State private var viewState: ViewState = .input
    @State private var rawInput: String = ""
    @State private var parsedEntry: ParsedEntry?
    @State private var errorMessage: String?

    // Weight entry fields
    @State private var weightValue: Double = 0
    @State private var weightDate: Date = Date()
    @State private var weightNotes: String = ""
    @State private var weightPhotoData: Data? = nil
    #if os(iOS)
    @State private var weightPhotoItem: PhotosPickerItem?
    #else
    @State private var showingWeightPhotoImporter = false
    #endif

    // Manual entry mode (workout vs weight)
    enum ManualEntryType: String, CaseIterable {
        case workout = "Workout"
        case weight = "Weight"
    }
    @State private var manualEntryType: ManualEntryType = .workout

    // Manual entry blocks and exercises
    @State private var manualBlocks: [ManualExerciseBlock] = []
    @State private var selectedBlockIndex: Int = 0
    @State private var newBlockCategory: WorkoutClassification = .functional
    @State private var newBlockDuration: String = ""
    @State private var manualExercises: [ManualExercise] = []  // Legacy, kept for compatibility
    @State private var newExerciseName: String = ""
    @State private var newExerciseSets: String = ""
    @State private var newExerciseReps: String = ""
    @State private var newExerciseWeight: String = ""
    @State private var newExerciseDurationMin: String = ""
    @State private var newExerciseDurationSec: String = ""
    @State private var newExerciseDistance: String = ""

    // Photo input
    #if os(iOS)
    @State private var selectedPhotoItem: PhotosPickerItem?
    #else
    @State private var showingFileImporter = false
    #endif
    @State private var selectedImageData: Data?

    // Editable fields for preview
    @State private var workoutTitle: String = ""
    @State private var workoutDate: Date = Date()
    @State private var workoutDuration: Int? = nil
    @State private var durationText: String = ""
    @State private var workoutNotes: String = ""
    @State private var workoutType: WorkoutType = .normal
    @State private var workoutClassification: WorkoutClassification = .functional
    @State private var timeCap: Int? = nil
    @State private var timeCapText: String = ""
    @State private var score: String = ""
    @State private var distance: Double? = nil
    @State private var distanceText: String = ""
    @State private var activityName: String = ""

    // Workout photos (separate from input image for parsing) - supports multiple
    struct NewWorkoutPhoto: Identifiable {
        let id = UUID()
        var data: Data
        var isProgressPhoto: Bool = false
    }

    @State private var workoutPhotos: [NewWorkoutPhoto] = []
    #if os(iOS)
    @State private var workoutPhotoItems: [PhotosPickerItem] = []
    #else
    @State private var showingWorkoutPhotoImporter = false
    #endif

    private let parser = WorkoutParser()

    var body: some View {
        NavigationStack {
            Group {
                switch viewState {
                case .input:
                    inputView
                case .parsing:
                    parsingView
                case .workoutPreview:
                    workoutPreviewView
                case .weightPreview:
                    weightPreviewView
                case .manualEntry:
                    manualEntryView
                case .saving:
                    savingView
                }
            }
            .frame(minWidth: 350, minHeight: 400)
            .navigationTitle("Log Entry")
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
        .frame(width: 450, height: 500)
        #endif
    }

    private var inputView: some View {
        VStack(spacing: 20) {
            // Header prompt
            VStack(spacing: 4) {
                Text("What did you do?")
                    .font(.title2)
                    .fontWeight(.semibold)
                Text("Describe your workout or enter your weight")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 8)

            // Text input with integrated photo
            VStack(spacing: 12) {
                ZStack(alignment: .topLeading) {
                    TextEditor(text: $rawInput)
                        .frame(minHeight: 120)
                        .scrollContentBackground(.hidden)
                        .background(Color.clear)

                    if rawInput.isEmpty {
                        Text("squats 5x5 @ 225, bench 3x8 @ 185\nran 3 miles in 25 min\n182.5 lbs")
                            .foregroundStyle(.tertiary)
                            .padding(.top, 8)
                            .padding(.leading, 4)
                            .allowsHitTesting(false)
                    }
                }
                .padding(12)
                .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: CornerRadius.medium))

                // Photo picker row
                HStack {
                    #if os(iOS)
                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        HStack(spacing: 6) {
                            Image(systemName: selectedImageData != nil ? "photo.fill" : "photo")
                            Text(selectedImageData != nil ? "Photo added" : "Add photo")
                        }
                        .font(.subheadline)
                        .foregroundStyle(selectedImageData != nil ? .blue : .secondary)
                    }
                    .buttonStyle(.plain)
                    .onChange(of: selectedPhotoItem) { _, newItem in
                        Task {
                            if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                selectedImageData = data
                            }
                        }
                    }
                    #else
                    Button {
                        showingFileImporter = true
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: selectedImageData != nil ? "photo.fill" : "photo")
                            Text(selectedImageData != nil ? "Photo added" : "Add photo")
                        }
                        .font(.subheadline)
                        .foregroundStyle(selectedImageData != nil ? .blue : .secondary)
                    }
                    .buttonStyle(.plain)
                    .fileImporter(
                        isPresented: $showingFileImporter,
                        allowedContentTypes: [.image],
                        allowsMultipleSelection: false
                    ) { result in
                        switch result {
                        case .success(let urls):
                            if let url = urls.first {
                                if url.startAccessingSecurityScopedResource() {
                                    defer { url.stopAccessingSecurityScopedResource() }
                                    selectedImageData = try? Data(contentsOf: url)
                                }
                            }
                        case .failure:
                            break
                        }
                    }
                    #endif

                    if selectedImageData != nil {
                        Button {
                            #if os(iOS)
                            selectedPhotoItem = nil
                            #endif
                            selectedImageData = nil
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer()
                }
                .padding(.horizontal, 4)
            }

            if let error = errorMessage {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }

            if !APIClient.shared.hasAPIKey {
                HStack(spacing: 8) {
                    Image(systemName: "key.fill")
                        .foregroundStyle(.orange)
                    Text("Add API key in Settings to use AI parsing")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            // Action buttons
            VStack(spacing: 12) {
                Button {
                    parseWorkout()
                } label: {
                    HStack {
                        Image(systemName: "sparkles")
                        Text("Parse with AI")
                    }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .disabled(!canParse || !APIClient.shared.hasAPIKey)

                Button {
                    viewState = .manualEntry
                } label: {
                    Text("Enter manually")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
    }

    private var canParse: Bool {
        selectedImageData != nil || !rawInput.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var imagePickerLabel: some View {
        if let imageData = selectedImageData {
            #if os(iOS)
            if let image = UIImage(data: imageData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
            }
            #else
            if let image = NSImage(data: imageData) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 80, height: 80)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
            }
            #endif
        } else {
            VStack(spacing: 4) {
                Image(systemName: "photo.badge.plus")
                    .font(.title2)
                Text("Add Image")
                    .font(.caption)
            }
            .frame(width: 80, height: 80)
            .background(.regularMaterial, in: .rect(cornerRadius: 8))
        }
    }

    @ViewBuilder
    private var weightPhotoLabel: some View {
        if let photoData = weightPhotoData {
            #if os(iOS)
            if let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
            }
            #else
            if let image = NSImage(data: photoData) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 60, height: 60)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
            }
            #endif
        } else {
            Label("Add Photo", systemImage: "camera")
        }
    }

    private var parsingView: some View {
        VStack(spacing: 16) {
            ProgressView()
                .scaleEffect(1.5)
            Text("Parsing...")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var workoutPreviewView: some View {
        VStack(spacing: 0) {
            Form {
                if parsedEntry?.workout != nil {
                    // Title section
                    Section {
                        TextField("Title", text: $workoutTitle)
                            .font(.headline)
                    } header: {
                        Text("Title")
                    }

                    // Workout type and score section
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

                    // Date and Duration section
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

                        TextField("Notes (Rx, scaled, how you felt...)", text: $workoutNotes, axis: .vertical)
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
                        PhotosPicker(selection: $workoutPhotoItems, maxSelectionCount: 5, matching: .images) {
                            Label("Add Photos", systemImage: "photo.badge.plus")
                        }
                        .onChange(of: workoutPhotoItems) { _, newItems in
                            Task { @MainActor in
                                for item in newItems {
                                    if let data = try? await item.loadTransferable(type: Data.self),
                                       let compressed = compressImageToJPEG(data, quality: 0.5) {
                                        workoutPhotos.append(NewWorkoutPhoto(data: compressed))
                                    }
                                }
                                workoutPhotoItems = []
                            }
                        }
                        #else
                        Button {
                            showingWorkoutPhotoImporter = true
                        } label: {
                            Label("Add Photos", systemImage: "photo.badge.plus")
                        }
                        .fileImporter(
                            isPresented: $showingWorkoutPhotoImporter,
                            allowedContentTypes: [.image],
                            allowsMultipleSelection: true
                        ) { result in
                            if case .success(let urls) = result {
                                for url in urls {
                                    if url.startAccessingSecurityScopedResource() {
                                        defer { url.stopAccessingSecurityScopedResource() }
                                        if let data = try? Data(contentsOf: url),
                                           let compressed = compressImageToJPEG(data, quality: 0.5) {
                                            workoutPhotos.append(NewWorkoutPhoto(data: compressed))
                                        }
                                    }
                                }
                            }
                        }
                        #endif
                    } header: {
                        Text("Photos (optional)")
                    } footer: {
                        Text("Toggle to mark photos as progress photos")
                            .font(.caption)
                    }

                    if let workout = parsedEntry?.workout {
                        // Display blocks if present, otherwise fall back to legacy exercises
                        if let blocks = workout.blocks, !blocks.isEmpty {
                            ForEach(Array(blocks.enumerated()), id: \.offset) { blockIndex, block in
                                Section {
                                    ForEach(block.exercises, id: \.name) { exercise in
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(exercise.name)
                                                .font(.headline)
                                            ForEach(Array(exercise.sets.enumerated()), id: \.offset) { index, set in
                                                Text("Set \(index + 1): \(set.formattedSummary)")
                                                    .font(.subheadline)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        .padding(.vertical, 4)
                                    }
                                } header: {
                                    let classification = WorkoutClassification(rawValue: block.classification) ?? .functional
                                    Label("\(classification.displayName) • \(block.durationMinutes) min", systemImage: classification.icon)
                                }
                            }
                        } else if let exercises = workout.exercises, !exercises.isEmpty {
                            Section {
                                ForEach(exercises, id: \.name) { exercise in
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(exercise.name)
                                            .font(.headline)
                                        ForEach(Array(exercise.sets.enumerated()), id: \.offset) { index, set in
                                            Text("Set \(index + 1): \(set.formattedSummary)")
                                                .font(.subheadline)
                                                .foregroundStyle(.secondary)
                                        }
                                    }
                                    .padding(.vertical, 4)
                                }
                            } header: {
                                Text("Exercises")
                            }
                        }
                    }

                    Section {
                        Text(rawInput)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } header: {
                        Text("Original Input")
                    }
                }
            }
            .formStyle(.grouped)

            VStack(spacing: 12) {
                Button {
                    saveWorkout()
                } label: {
                    Text("Save Workout")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)

                Button {
                    viewState = .input
                    parsedEntry = nil
                } label: {
                    Text("Edit Input")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
        }
    }

    private var weightPreviewView: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("lbs", value: $weightValue, format: .number)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text("lbs")
                            .foregroundStyle(.secondary)
                    }

                    DatePicker(
                        "Date",
                        selection: $weightDate,
                        in: ...Date(),
                        displayedComponents: .date
                    )

                    TextField("Notes (optional)", text: $weightNotes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("Body Weight")
                }

                Section {
                    HStack {
                        #if os(iOS)
                        PhotosPicker(selection: $weightPhotoItem, matching: .images) {
                            weightPhotoLabel
                        }
                        .buttonStyle(.plain)
                        .onChange(of: weightPhotoItem) { _, newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    weightPhotoData = compressImageToJPEG(data, quality: 0.5)
                                }
                            }
                        }
                        #else
                        Button {
                            showingWeightPhotoImporter = true
                        } label: {
                            weightPhotoLabel
                        }
                        .buttonStyle(.plain)
                        .fileImporter(
                            isPresented: $showingWeightPhotoImporter,
                            allowedContentTypes: [.image],
                            allowsMultipleSelection: false
                        ) { result in
                            if case .success(let urls) = result, let url = urls.first {
                                if url.startAccessingSecurityScopedResource() {
                                    defer { url.stopAccessingSecurityScopedResource() }
                                    if let data = try? Data(contentsOf: url) {
                                        weightPhotoData = compressImageToJPEG(data, quality: 0.5)
                                    }
                                }
                            }
                        }
                        #endif

                        if weightPhotoData != nil {
                            Spacer()
                            Button {
                                #if os(iOS)
                                weightPhotoItem = nil
                                #endif
                                weightPhotoData = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("Progress Photo")
                }
            }
            .formStyle(.grouped)

            VStack(spacing: 12) {
                Button {
                    saveWeight()
                } label: {
                    Text("Save Weight")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(weightValue <= 0)

                Button {
                    viewState = .input
                    parsedEntry = nil
                } label: {
                    Text("Edit Input")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
        }
    }

    private var savingView: some View {
        VStack(spacing: 16) {
            ProgressView()
            Text("Saving...")
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var manualEntryView: some View {
        VStack(spacing: 0) {
            // Entry type picker
            Picker("Entry Type", selection: $manualEntryType) {
                ForEach(ManualEntryType.allCases, id: \.self) { type in
                    Text(type.rawValue).tag(type)
                }
            }
            .pickerStyle(.segmented)
            .padding()

            if manualEntryType == .weight {
                manualWeightEntryView
            } else {
                manualWorkoutEntryView
            }
        }
    }

    private var manualWeightEntryView: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("lbs", value: $weightValue, format: .number)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text("lbs")
                            .foregroundStyle(.secondary)
                    }

                    DatePicker(
                        "Date",
                        selection: $weightDate,
                        in: ...Date(),
                        displayedComponents: .date
                    )

                    TextField("Notes (optional)", text: $weightNotes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("Body Weight")
                }

                Section {
                    HStack {
                        #if os(iOS)
                        PhotosPicker(selection: $weightPhotoItem, matching: .images) {
                            weightPhotoLabel
                        }
                        .buttonStyle(.plain)
                        .onChange(of: weightPhotoItem) { _, newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    weightPhotoData = compressImageToJPEG(data, quality: 0.5)
                                }
                            }
                        }
                        #else
                        Button {
                            showingWeightPhotoImporter = true
                        } label: {
                            weightPhotoLabel
                        }
                        .buttonStyle(.plain)
                        .fileImporter(
                            isPresented: $showingWeightPhotoImporter,
                            allowedContentTypes: [.image],
                            allowsMultipleSelection: false
                        ) { result in
                            if case .success(let urls) = result, let url = urls.first {
                                if url.startAccessingSecurityScopedResource() {
                                    defer { url.stopAccessingSecurityScopedResource() }
                                    if let data = try? Data(contentsOf: url) {
                                        weightPhotoData = compressImageToJPEG(data, quality: 0.5)
                                    }
                                }
                            }
                        }
                        #endif

                        if weightPhotoData != nil {
                            Spacer()
                            Button {
                                #if os(iOS)
                                weightPhotoItem = nil
                                #endif
                                weightPhotoData = nil
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } header: {
                    Text("Progress Photo")
                }
            }
            .formStyle(.grouped)

            VStack(spacing: 12) {
                Button {
                    saveWeight()
                } label: {
                    Text("Save Weight")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(weightValue <= 0)

                Button {
                    viewState = .input
                } label: {
                    Text("Back")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
        }
    }

    private var manualWorkoutEntryView: some View {
        VStack(spacing: 0) {
            Form {
                // Title section
                Section {
                    TextField("Title", text: $workoutTitle)
                        .font(.headline)
                } header: {
                    Text("Title")
                }

                // Workout info section
                Section {
                    Picker("Type", selection: $workoutType) {
                        ForEach(WorkoutType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }

                    DatePicker(
                        "Date",
                        selection: $workoutDate,
                        in: ...Date(),
                        displayedComponents: .date
                    )

                    HStack {
                        Text("Duration")
                        Spacer()
                        TextField("auto", text: $durationText)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 60)
                        Text("min")
                            .foregroundStyle(.secondary)
                    }

                    if workoutType == .amrap {
                        TextField("Score (e.g., 8+12 for 8 rounds + 12 reps)", text: $score)
                    } else if workoutType == .forTime {
                        TextField("Time (e.g., 8:35)", text: $score)
                    }

                    TextField("Notes", text: $workoutNotes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("Workout Info")
                }

                // Exercise Blocks section
                Section {
                    Picker("Category", selection: $newBlockCategory) {
                        ForEach(WorkoutClassification.allCases, id: \.self) { classification in
                            Label(classification.displayName, systemImage: classification.icon)
                                .tag(classification)
                        }
                    }

                    HStack {
                        Text("Duration")
                        Spacer()
                        TextField("min", text: $newBlockDuration)
                            #if os(iOS)
                            .keyboardType(.numberPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 60)
                        Text("min")
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        addManualBlock()
                    } label: {
                        Label("Add Block", systemImage: "plus.rectangle.stack.fill")
                    }
                    .disabled(newBlockDuration.isEmpty)
                } header: {
                    Text("Add Exercise Block")
                } footer: {
                    Text("Create blocks to divide workout time between categories (e.g., 30 min weights, 15 min stretching)")
                        .font(.caption)
                }

                // Show existing blocks with exercises
                ForEach(Array(manualBlocks.enumerated()), id: \.element.id) { blockIndex, block in
                    Section {
                        // Block header with category and duration
                        HStack {
                            Label(block.classification.displayName, systemImage: block.classification.icon)
                                .font(.subheadline.bold())
                            Spacer()
                            Text("\(block.durationMinutes) min")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .listRowBackground(Color.clear)

                        // Exercises in this block
                        ForEach(block.exercises) { exercise in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(exercise.name)
                                        .font(.headline)
                                    Text(exerciseSummaryText(exercise))
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                        .onDelete { offsets in
                            deleteExerciseFromBlock(at: offsets, blockIndex: blockIndex)
                        }

                        // Add exercise to this block
                        if selectedBlockIndex == blockIndex {
                            exerciseInputFields
                            Button {
                                addExerciseToBlock(blockIndex: blockIndex)
                            } label: {
                                Label("Add Exercise", systemImage: "plus.circle.fill")
                            }
                            .disabled(newExerciseName.isEmpty)
                        } else {
                            Button {
                                selectedBlockIndex = blockIndex
                            } label: {
                                Label("Add Exercise to Block", systemImage: "plus.circle")
                            }
                        }
                    } header: {
                        HStack {
                            Text("Block \(blockIndex + 1)")
                            Spacer()
                            Button {
                                deleteManualBlock(at: blockIndex)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(.red)
                        }
                    }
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
                    PhotosPicker(selection: $workoutPhotoItems, maxSelectionCount: 5, matching: .images) {
                        Label("Add Photos", systemImage: "photo.badge.plus")
                    }
                    .onChange(of: workoutPhotoItems) { _, newItems in
                        Task { @MainActor in
                            for item in newItems {
                                if let data = try? await item.loadTransferable(type: Data.self),
                                   let compressed = compressImageToJPEG(data, quality: 0.5) {
                                    workoutPhotos.append(NewWorkoutPhoto(data: compressed))
                                }
                            }
                            workoutPhotoItems = []
                        }
                    }
                    #else
                    Button {
                        showingWorkoutPhotoImporter = true
                    } label: {
                        Label("Add Photos", systemImage: "photo.badge.plus")
                    }
                    .fileImporter(
                        isPresented: $showingWorkoutPhotoImporter,
                        allowedContentTypes: [.image],
                        allowsMultipleSelection: true
                    ) { result in
                        if case .success(let urls) = result {
                            for url in urls {
                                if url.startAccessingSecurityScopedResource() {
                                    defer { url.stopAccessingSecurityScopedResource() }
                                    if let data = try? Data(contentsOf: url),
                                       let compressed = compressImageToJPEG(data, quality: 0.5) {
                                        workoutPhotos.append(NewWorkoutPhoto(data: compressed))
                                    }
                                }
                            }
                        }
                    }
                    #endif
                } header: {
                    Text("Photos (optional)")
                } footer: {
                    Text("Toggle to mark photos as progress photos")
                        .font(.caption)
                }
            }
            .formStyle(.grouped)

            VStack(spacing: 12) {
                Button {
                    saveManualWorkout()
                } label: {
                    Text("Save Workout")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(manualBlocks.isEmpty || manualBlocks.allSatisfy { $0.exercises.isEmpty })

                Button {
                    viewState = .input
                    manualBlocks = []
                    manualExercises = []
                } label: {
                    Text("Back")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
            }
            .padding()
        }
    }

    @ViewBuilder
    private var exerciseInputFields: some View {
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
    }

    private func addManualBlock() {
        guard let duration = Int(newBlockDuration), duration > 0 else { return }
        let block = ManualExerciseBlock(
            classification: newBlockCategory,
            durationMinutes: duration,
            exercises: []
        )
        manualBlocks.append(block)
        selectedBlockIndex = manualBlocks.count - 1
        newBlockDuration = ""
    }

    private func addExerciseToBlock(blockIndex: Int) {
        guard !newExerciseName.isEmpty, blockIndex < manualBlocks.count else { return }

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

        let exercise = ManualExercise(
            name: newExerciseName.capitalized,
            sets: sets,
            reps: reps,
            weight: weight,
            duration: duration,
            distance: distance
        )
        manualBlocks[blockIndex].exercises.append(exercise)

        // Clear fields
        newExerciseName = ""
        newExerciseSets = ""
        newExerciseReps = ""
        newExerciseWeight = ""
        newExerciseDurationMin = ""
        newExerciseDurationSec = ""
        newExerciseDistance = ""
    }

    private func deleteExerciseFromBlock(at offsets: IndexSet, blockIndex: Int) {
        guard blockIndex < manualBlocks.count else { return }
        manualBlocks[blockIndex].exercises.remove(atOffsets: offsets)
    }

    private func deleteManualBlock(at index: Int) {
        guard index < manualBlocks.count else { return }
        manualBlocks.remove(at: index)
        if selectedBlockIndex >= manualBlocks.count {
            selectedBlockIndex = max(0, manualBlocks.count - 1)
        }
    }

    private func addManualExercise() {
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

        let exercise = ManualExercise(
            name: newExerciseName.capitalized,
            sets: sets,
            reps: reps,
            weight: weight,
            duration: duration,
            distance: distance
        )
        manualExercises.append(exercise)

        // Clear fields
        newExerciseName = ""
        newExerciseSets = ""
        newExerciseReps = ""
        newExerciseWeight = ""
        newExerciseDurationMin = ""
        newExerciseDurationSec = ""
        newExerciseDistance = ""
    }

    private func exerciseSummaryText(_ exercise: ManualExercise) -> String {
        var parts: [String] = []

        // Sets/Reps/Weight
        if let sets = exercise.sets, let reps = exercise.reps {
            if let weight = exercise.weight {
                parts.append("\(sets)x\(reps) @ \(Int(weight)) lbs")
            } else {
                parts.append("\(sets)x\(reps)")
            }
        } else if let reps = exercise.reps {
            if let weight = exercise.weight {
                parts.append("\(reps) reps @ \(Int(weight)) lbs")
            } else {
                parts.append("\(reps) reps")
            }
        }

        // Duration
        if let duration = exercise.duration {
            let mins = duration / 60
            let secs = duration % 60
            if secs > 0 {
                parts.append("\(mins):\(String(format: "%02d", secs))")
            } else {
                parts.append("\(mins) min")
            }
        }

        // Distance
        if let distance = exercise.distance {
            parts.append(String(format: "%.2f mi", distance))
        }

        return parts.isEmpty ? "1 set" : parts.joined(separator: " • ")
    }

    private func deleteManualExercise(at offsets: IndexSet) {
        manualExercises.remove(atOffsets: offsets)
    }

    private func saveManualWorkout() {
        viewState = .saving

        // Convert manual blocks to ExerciseBlock objects
        let blocks = manualBlocks.enumerated().map { index, manualBlock in
            let exercises = manualBlock.exercises.map { manual in
                let setCount = manual.sets ?? 1
                let sets = (0..<setCount).map { _ in
                    SetEntry(
                        reps: manual.reps,
                        weight: manual.weight,
                        duration: manual.duration,
                        distance: manual.distance
                    )
                }
                return Exercise(name: manual.name, sets: sets)
            }
            return ExerciseBlock(
                durationMinutes: manualBlock.durationMinutes,
                classification: manualBlock.classification,
                sortOrder: index,
                exercises: exercises
            )
        }

        // Calculate total duration from blocks if not manually set
        let duration = Int(durationText) ?? blocks.reduce(0) { $0 + $1.durationMinutes }
        let timeCapSeconds = Int(timeCapText).map { $0 * 60 }

        // Get all exercises for title generation
        let allExercises = blocks.flatMap { $0.exercises }

        // Generate title if not provided
        let title = workoutTitle.isEmpty ? generateTitle(from: allExercises) : workoutTitle

        // Create WorkoutPhoto objects from the photos array
        let photos = workoutPhotos.enumerated().map { index, photo in
            WorkoutPhoto(
                photoData: photo.data,
                isProgressPhoto: photo.isProgressPhoto,
                sortOrder: index
            )
        }

        let workout = Workout(
            date: workoutDate,
            title: title,
            rawInput: "",
            durationMinutes: duration,
            notes: workoutNotes,
            workoutType: workoutType,
            classification: workoutClassification,
            timeCap: timeCapSeconds,
            score: score.isEmpty ? nil : score,
            photoData: nil,  // Use photos array instead
            blocks: blocks,
            photos: photos
        )
        modelContext.insert(workout)

        // Save context explicitly before requesting reflection
        do {
            try modelContext.save()
        } catch {
            print("Error saving workout: \(error)")
        }

        // Sync to HealthKit in background
        Task {
            if let hkUUID = await HealthKitManager.shared.saveWorkout(workout) {
                await MainActor.run {
                    workout.healthKitUUID = hkUUID
                    try? modelContext.save()
                }
            }
        }

        // Request coach reflection in background
        CoachService.shared.requestReflection(for: workout.id)

        dismiss()
    }

    private func generateTitle(from exercises: [Exercise]) -> String {
        let names = exercises.prefix(2).map { $0.name }
        if names.isEmpty {
            return "Workout"
        }
        let title = names.joined(separator: " & ")
        if exercises.count > 2 {
            return title + " +\(exercises.count - 2)"
        }
        return title
    }

    private func parseWorkout() {
        viewState = .parsing
        errorMessage = nil

        Task {
            do {
                let result: ParsedEntry
                if let imageData = selectedImageData {
                    // Parse from image with optional text context
                    let jpegData = compressImageToJPEG(imageData) ?? imageData
                    result = try await parser.parse(
                        imageData: jpegData,
                        mediaType: "image/jpeg",
                        context: rawInput
                    )
                } else {
                    // Parse from text only
                    result = try await parser.parse(rawInput)
                }

                await MainActor.run {
                    parsedEntry = result

                    switch result.type {
                    case .weight:
                        // Set weight fields
                        if let weight = result.weight {
                            weightValue = weight.weight
                            weightDate = parser.parseDate(weight.date)
                            weightNotes = weight.notes ?? ""
                        }
                        viewState = .weightPreview

                    case .workout:
                        // Set workout fields
                        if let workout = result.workout {
                            workoutTitle = workout.title ?? ""
                            workoutDate = parser.parseDate(workout.date)
                            workoutDuration = workout.durationMinutes
                            durationText = workout.durationMinutes.map { String($0) } ?? ""
                            workoutNotes = workout.notes ?? ""

                            if let typeStr = workout.workoutType, let type = WorkoutType(rawValue: typeStr) {
                                workoutType = type
                            } else {
                                workoutType = .normal
                            }

                            if let classStr = workout.classification, let classification = WorkoutClassification(rawValue: classStr) {
                                workoutClassification = classification
                            } else {
                                workoutClassification = .functional
                            }

                            timeCap = workout.timeCap
                            timeCapText = workout.timeCap.map { String($0 / 60) } ?? ""
                            score = workout.score ?? ""

                            distance = workout.distance
                            distanceText = workout.distance.map { String(format: "%.2f", $0) } ?? ""
                            activityName = workout.activityName ?? ""
                        }
                        viewState = .workoutPreview
                    }
                }
            } catch {
                await MainActor.run {
                    errorMessage = error.localizedDescription
                    viewState = .input
                }
            }
        }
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

    private func saveWorkout() {
        guard let parsed = parsedEntry?.workout else { return }
        viewState = .saving

        // Parse duration and time cap from text fields
        let duration = Int(durationText)
        let timeCapSeconds = Int(timeCapText).map { $0 * 60 }
        let parsedDistance = Double(distanceText)

        // Create exercise blocks from parsed data
        var blocks: [ExerciseBlock] = []

        if let parsedBlocks = parsed.blocks, !parsedBlocks.isEmpty {
            // Use parsed blocks
            blocks = parsedBlocks.enumerated().map { index, parsedBlock in
                let exercises = parsedBlock.exercises.map { parsedExercise in
                    Exercise(name: parsedExercise.name, sets: parsedExercise.sets)
                }
                let classification = WorkoutClassification(rawValue: parsedBlock.classification) ?? .functional
                return ExerciseBlock(
                    durationMinutes: parsedBlock.durationMinutes,
                    classification: classification,
                    sortOrder: index,
                    exercises: exercises
                )
            }
        } else if let parsedExercises = parsed.exercises, !parsedExercises.isEmpty {
            // Legacy: create a single block from exercises
            let exercises = parsedExercises.map { parsedExercise in
                Exercise(name: parsedExercise.name, sets: parsedExercise.sets)
            }
            blocks = [ExerciseBlock(
                durationMinutes: duration ?? 0,
                classification: workoutClassification,
                sortOrder: 0,
                exercises: exercises
            )]
        }

        // Create WorkoutPhoto objects from the photos array
        let photos = workoutPhotos.enumerated().map { index, photo in
            WorkoutPhoto(
                photoData: photo.data,
                isProgressPhoto: photo.isProgressPhoto,
                sortOrder: index
            )
        }

        let workout = Workout(
            date: workoutDate,
            title: workoutTitle,
            rawInput: rawInput,
            durationMinutes: duration,
            notes: workoutNotes,
            workoutType: workoutType,
            classification: workoutClassification,
            timeCap: timeCapSeconds,
            score: score.isEmpty ? nil : score,
            distance: parsedDistance,
            activityName: activityName.isEmpty ? nil : activityName,
            photoData: nil,  // Use photos array instead
            blocks: blocks,
            photos: photos
        )
        modelContext.insert(workout)

        // Save context explicitly before requesting reflection
        do {
            try modelContext.save()
        } catch {
            print("Error saving workout: \(error)")
        }

        // Sync to HealthKit in background
        Task {
            if let hkUUID = await HealthKitManager.shared.saveWorkout(workout) {
                await MainActor.run {
                    workout.healthKitUUID = hkUUID
                    try? modelContext.save()
                }
            }
        }

        // Request coach reflection in background
        CoachService.shared.requestReflection(for: workout.id)

        dismiss()
    }

    private func saveWeight() {
        viewState = .saving

        let entry = WeightEntry(
            date: weightDate,
            weight: weightValue,
            notes: weightNotes,
            photoData: weightPhotoData
        )
        modelContext.insert(entry)

        dismiss()
    }
}

#Preview {
    AddWorkoutSheet()
        .modelContainer(for: Workout.self, inMemory: true)
}
