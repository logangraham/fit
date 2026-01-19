//
//  WorkoutFeedView.swift
//  Fit
//

import SwiftUI
import SwiftData
import PhotosUI

// Unified feed item for sorting workouts and weight entries together
enum FeedItem: Identifiable {
    case workout(Workout)
    case weight(WeightEntry)

    var id: UUID {
        switch self {
        case .workout(let w): return w.id
        case .weight(let w): return w.id
        }
    }

    var date: Date {
        switch self {
        case .workout(let w): return w.date
        case .weight(let w): return w.date
        }
    }
}

struct WorkoutFeedView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weightEntries: [WeightEntry]

    @State private var showingAddSheet = false
    @State private var showingSettings = false
    @Binding var searchText: String

    // Feed filter
    @State private var showFavoritesOnly = false

    // Interactive pull-to-add state
    @State private var pullOffset: CGFloat = 0
    @State private var isPulling = false
    private let pullThreshold: CGFloat = 140
    private let maxPullHeight: CGFloat = 400

    // For opening workout from notification
    @State private var selectedWorkoutFromNotification: Workout?

    init(searchText: Binding<String>) {
        self._searchText = searchText
    }

    private var feedItems: [FeedItem] {
        var items: [FeedItem] = []
        let filteredWorkouts = showFavoritesOnly ? workouts.filter { $0.isFavorite } : workouts
        items.append(contentsOf: filteredWorkouts.map { .workout($0) })
        if !showFavoritesOnly {
            items.append(contentsOf: weightEntries.map { .weight($0) })
        }
        return items.sorted { $0.date > $1.date }
    }

    var body: some View {
        NavigationStack {
            Group {
                if feedItems.isEmpty {
                    ContentUnavailableView(
                        "No Entries",
                        systemImage: "figure.run",
                        description: Text("Pull down or tap + to log your first workout")
                    )
                } else {
                    ZStack(alignment: .bottom) {
                        List {
                            ForEach(Array(feedItems.enumerated()), id: \.element.id) { index, item in
                                switch item {
                                case .workout(let workout):
                                    WorkoutCardWithEdit(workout: workout, allWorkouts: workouts)
                                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                        .listRowSeparator(.hidden)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                // Delete from HealthKit if synced
                                                if let hkUUID = workout.healthKitUUID {
                                                    Task {
                                                        await HealthKitManager.shared.deleteWorkout(healthKitUUID: hkUUID)
                                                    }
                                                }
                                                withAnimation {
                                                    modelContext.delete(workout)
                                                }
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                        .swipeActions(edge: .leading) {
                                            Button {
                                                withAnimation {
                                                    workout.isFavorite.toggle()
                                                }
                                            } label: {
                                                Label(
                                                    workout.isFavorite ? "Unfavorite" : "Favorite",
                                                    systemImage: workout.isFavorite ? "star.slash" : "star.fill"
                                                )
                                            }
                                            .tint(.yellow)
                                        }
                                        .modifier(FeedItemAppearance(index: index))
                                case .weight(let entry):
                                    WeightEntryCard(entry: entry)
                                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                                        .listRowSeparator(.hidden)
                                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                            Button(role: .destructive) {
                                                withAnimation {
                                                    modelContext.delete(entry)
                                                }
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                        .contextMenu {
                                            Button(role: .destructive) {
                                                withAnimation {
                                                    modelContext.delete(entry)
                                                }
                                            } label: {
                                                Label("Delete", systemImage: "trash")
                                            }
                                        }
                                        .modifier(FeedItemAppearance(index: index))
                                }
                            }
                        }
                        .listStyle(.plain)
                        .scrollContentBackground(.hidden)
                        .simultaneousGesture(
                            DragGesture()
                                .onChanged { value in
                                    // Only respond to pull down, with small dead zone
                                    let adjustedHeight = value.translation.height - 15
                                    if adjustedHeight > 0 {
                                        // Card rises faster than finger moves (1.4x multiplier)
                                        pullOffset = min(adjustedHeight * 1.4, maxPullHeight)
                                        isPulling = true

                                        // Haptic at threshold
                                        if adjustedHeight > pullThreshold && pullOffset < pullThreshold * 1.4 + 5 {
                                            triggerHaptic()
                                        }
                                    }
                                }
                                .onEnded { value in
                                    let adjustedHeight = value.translation.height - 15
                                    if adjustedHeight > pullThreshold {
                                        // Open the sheet
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            pullOffset = 0
                                            isPulling = false
                                        }
                                        showingAddSheet = true
                                    } else {
                                        // Snap back
                                        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                                            pullOffset = 0
                                            isPulling = false
                                        }
                                    }
                                }
                        )

                        // Pull-to-add entry modal preview
                        if isPulling && pullOffset > 0 {
                            pullEntryModal
                        }
                    }
                }
            }
            .navigationTitle(showFavoritesOnly ? "Favorites" : "Workouts")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 15, weight: .medium))
                    }
                }
                ToolbarItem(placement: .principal) {
                    Menu {
                        Button {
                            withAnimation { showFavoritesOnly = false }
                        } label: {
                            Label("All Workouts", systemImage: showFavoritesOnly ? "" : "checkmark")
                        }
                        Button {
                            withAnimation { showFavoritesOnly = true }
                        } label: {
                            Label("Favorites", systemImage: showFavoritesOnly ? "checkmark" : "")
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Text(showFavoritesOnly ? "Favorites" : "Workouts")
                                .font(.headline)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                        .foregroundStyle(.primary)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .semibold))
                    }
                }
            }
            #endif
            .safeAreaInset(edge: .bottom) {
                Color.clear.frame(height: 70) // Space for custom tab bar
            }
            .sheet(isPresented: $showingAddSheet) {
                AddWorkoutSheet()
                    .presentationDetents([.fraction(0.75), .large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(.regularMaterial)
                    .presentationCornerRadius(24)
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView()
                    .presentationDetents([.medium])
                    .presentationBackground(.regularMaterial)
            }
            .sheet(item: $selectedWorkoutFromNotification) { workout in
                WorkoutDetailSheet(workout: workout, allWorkouts: workouts)
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
                    .presentationBackground(.regularMaterial)
            }
            .onReceive(NotificationCenter.default.publisher(for: .openWorkoutDetail)) { notification in
                if let workoutId = notification.userInfo?["workoutId"] as? UUID,
                   let workout = workouts.first(where: { $0.id == workoutId }) {
                    selectedWorkoutFromNotification = workout
                }
            }
        }
    }

    private var pullEntryModal: some View {
        let visibleHeight = pullOffset

        return VStack(spacing: 0) {
            // Drag handle
            Capsule()
                .fill(Color.secondary.opacity(0.4))
                .frame(width: 36, height: 5)
                .padding(.top, 8)
                .padding(.bottom, 16)

            // Entry modal content preview
            VStack(spacing: 16) {
                // Header
                Text("What did you do?")
                    .font(.title2)
                    .fontWeight(.semibold)

                Text("Describe your workout or enter your weight")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                // Text input placeholder
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: CornerRadius.medium)
                        .fill(Color(.systemGray6))
                        .frame(height: 120)

                    Text("squats 5x5 @ 225, bench 3x8 @ 185\nran 3 miles in 25 min\n182.5 lbs")
                        .font(.body)
                        .foregroundStyle(.tertiary)
                        .padding(12)
                }
                .padding(.horizontal, 20)

                Spacer()
            }
            .opacity(visibleHeight > 80 ? Double((visibleHeight - 80) / 100) : 0)
        }
        .frame(height: visibleHeight)
        .frame(maxWidth: .infinity)
        .background(
            UnevenRoundedRectangle(topLeadingRadius: 24, topTrailingRadius: 24)
                .fill(.regularMaterial)
                .shadow(color: .black.opacity(0.2), radius: 20, x: 0, y: -5)
        )
        .offset(y: maxPullHeight - visibleHeight)
    }

    private func triggerHaptic() {
        #if os(iOS)
        let generator = UIImpactFeedbackGenerator(style: .medium)
        generator.impactOccurred()
        #endif
    }
}

// MARK: - Weight Entry Card

struct WeightEntryCard: View {
    @Bindable var entry: WeightEntry
    @State private var showingDetailSheet = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                Image(systemName: "scalemass")
                    .font(.title2)
                    .foregroundStyle(.green)
                    .frame(width: 32)

                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f lbs", entry.weight))
                        .font(.headline)
                    if !entry.notes.isEmpty {
                        Text(entry.notes)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Text(entry.date, style: .date)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Progress photo thumbnail (preview only - tap card to view details)
            if let photoData = entry.photoData {
                #if os(iOS)
                if let image = UIImage(data: photoData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
                }
                #else
                if let image = NSImage(data: photoData) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(maxWidth: .infinity)
                        .frame(height: 120)
                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.small))
                }
                #endif
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            showingDetailSheet = true
        }
        .contextMenu {
            Button {
                showingDetailSheet = true
            } label: {
                Label("Edit Weight", systemImage: "pencil")
            }
        }
        .sheet(isPresented: $showingDetailSheet) {
            WeightDetailSheet(entry: entry)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
                .presentationBackground(.regularMaterial)
        }
    }
}

// MARK: - Weight Detail Sheet

struct WeightDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var entry: WeightEntry
    @State private var showingEditSheet = false
    @State private var showingFullPhoto = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    // Weight info
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text(entry.date.formatted(.dateTime.weekday(.wide).month(.abbreviated).day().year()))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }

                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(String(format: "%.1f", entry.weight))
                                .font(.system(size: 48, weight: .bold, design: .rounded))
                            Text("lbs")
                                .font(.title2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.horizontal)

                    // Notes
                    if !entry.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Notes")
                                .font(.headline)

                            Text(entry.notes)
                                .font(.body)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal)
                    }

                    // Photo
                    if let photoData = entry.photoData {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Progress Photo")
                                .font(.headline)
                                .padding(.horizontal)

                            #if os(iOS)
                            if let image = UIImage(data: photoData) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 300)
                                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                                    .padding(.horizontal)
                                    .onTapGesture {
                                        showingFullPhoto = true
                                    }
                            }
                            #else
                            if let image = NSImage(data: photoData) {
                                Image(nsImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 300)
                                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                                    .padding(.horizontal)
                                    .onTapGesture {
                                        showingFullPhoto = true
                                    }
                            }
                            #endif
                        }
                    }

                    Spacer(minLength: 40)
                }
                .padding(.top)
            }
            .navigationTitle("Weight Entry")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Done") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Edit") {
                        showingEditSheet = true
                    }
                }
            }
            .sheet(isPresented: $showingEditSheet) {
                EditWeightSheet(entry: entry)
                    .presentationBackground(.regularMaterial)
            }
            #if os(iOS)
            .fullScreenCover(isPresented: $showingFullPhoto) {
                FullPhotoView(photoData: entry.photoData)
            }
            #endif
        }
    }
}

// MARK: - Edit Weight Sheet

struct EditWeightSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable var entry: WeightEntry

    @State private var weight: Double
    @State private var date: Date
    @State private var notes: String
    @State private var photoData: Data?

    #if os(iOS)
    @State private var photoItem: PhotosPickerItem?
    #else
    @State private var showingPhotoImporter = false
    #endif

    init(entry: WeightEntry) {
        self.entry = entry
        _weight = State(initialValue: entry.weight)
        _date = State(initialValue: entry.date)
        _notes = State(initialValue: entry.notes)
        _photoData = State(initialValue: entry.photoData)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("Weight")
                        Spacer()
                        TextField("lbs", value: $weight, format: .number)
                            #if os(iOS)
                            .keyboardType(.decimalPad)
                            #endif
                            .multilineTextAlignment(.trailing)
                            .frame(width: 80)
                        Text("lbs")
                            .foregroundStyle(.secondary)
                    }

                    DatePicker("Date", selection: $date, in: ...Date(), displayedComponents: .date)

                    TextField("Notes (optional)", text: $notes, axis: .vertical)
                        .lineLimit(2...4)
                } header: {
                    Text("Body Weight")
                }

                Section {
                    HStack {
                        #if os(iOS)
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            photoLabel
                        }
                        .buttonStyle(.plain)
                        .onChange(of: photoItem) { _, newItem in
                            Task {
                                if let data = try? await newItem?.loadTransferable(type: Data.self) {
                                    photoData = compressImageToJPEG(data, quality: 0.5)
                                }
                            }
                        }
                        #else
                        Button {
                            showingPhotoImporter = true
                        } label: {
                            photoLabel
                        }
                        .buttonStyle(.plain)
                        .fileImporter(
                            isPresented: $showingPhotoImporter,
                            allowedContentTypes: [.image],
                            allowsMultipleSelection: false
                        ) { result in
                            if case .success(let urls) = result, let url = urls.first {
                                if url.startAccessingSecurityScopedResource() {
                                    defer { url.stopAccessingSecurityScopedResource() }
                                    if let data = try? Data(contentsOf: url) {
                                        photoData = compressImageToJPEG(data, quality: 0.5)
                                    }
                                }
                            }
                        }
                        #endif

                        if photoData != nil {
                            Spacer()
                            Button {
                                #if os(iOS)
                                photoItem = nil
                                #endif
                                photoData = nil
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
            .navigationTitle("Edit Weight")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Save") {
                        entry.weight = weight
                        entry.date = date
                        entry.notes = notes
                        entry.photoData = photoData
                        dismiss()
                    }
                    .fontWeight(.semibold)
                    .disabled(weight <= 0)
                }
            }
            #else
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        entry.weight = weight
                        entry.date = date
                        entry.notes = notes
                        entry.photoData = photoData
                        dismiss()
                    }
                    .disabled(weight <= 0)
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(width: 400, height: 350)
        #endif
    }

    @ViewBuilder
    private var photoLabel: some View {
        if let photoData = photoData {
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

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var apiKey: String = APIClient.shared.apiKey
    @State private var showingProfile = false

    // Backup state
    @State private var isExporting = false
    @State private var isImporting = false
    @State private var showingImportPicker = false
    @State private var showingShareSheet = false
    @State private var exportedURL: URL?
    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingAlert = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Button {
                        showingProfile = true
                    } label: {
                        HStack {
                            Label("Profile", systemImage: "person.circle")
                            Spacer()
                            Image(systemName: "chevron.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                        .foregroundStyle(.primary)
                    }
                } header: {
                    Text("Personal")
                } footer: {
                    Text("Set your goals and info for personalized coaching.")
                }

                Section {
                    SecureField("API Key", text: $apiKey)
                        .textContentType(.password)
                        #if os(iOS)
                        .autocapitalization(.none)
                        #endif
                        .autocorrectionDisabled()
                } header: {
                    Text("Claude API")
                } footer: {
                    Text("Get your API key from console.anthropic.com")
                }

                Section {
                    Button {
                        exportBackup()
                    } label: {
                        HStack {
                            Label("Export Backup", systemImage: "square.and.arrow.up")
                            Spacer()
                            if isExporting {
                                ProgressView()
                                    .scaleEffect(0.8)
                            }
                        }
                    }
                    .disabled(isExporting)

                    Button {
                        showingImportPicker = true
                    } label: {
                        HStack {
                            Label("Import Backup", systemImage: "square.and.arrow.down")
                            Spacer()
                            if isImporting {
                                ProgressView()
                                    .scaleEffect(0.8)
                            }
                        }
                    }
                    .disabled(isImporting)
                } header: {
                    Text("Backup")
                } footer: {
                    Text("Export your workouts and weight entries to a JSON file. Duplicates are skipped on import.")
                }
            }
            .navigationTitle("Settings")
            .sheet(isPresented: $showingProfile) {
                ProfileView()
                    .presentationBackground(.regularMaterial)
            }
            #if os(iOS)
            .sheet(isPresented: $showingShareSheet) {
                if let url = exportedURL {
                    BackupShareSheet(url: url)
                }
            }
            .fileImporter(
                isPresented: $showingImportPicker,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false
            ) { result in
                handleImport(result)
            }
            #endif
            .alert(alertTitle, isPresented: $showingAlert) {
                Button("OK") { }
            } message: {
                Text(alertMessage)
            }
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") {
                        APIClient.shared.apiKey = apiKey
                        dismiss()
                    }
                }
            }
            #else
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        APIClient.shared.apiKey = apiKey
                        dismiss()
                    }
                }
            }
            #endif
        }
    }

    private func exportBackup() {
        isExporting = true

        Task {
            do {
                let workouts = try modelContext.fetch(FetchDescriptor<Workout>())
                let weightEntries = try modelContext.fetch(FetchDescriptor<WeightEntry>())

                let backup = FitBackup.from(workouts: workouts, weightEntries: weightEntries)

                let encoder = JSONEncoder()
                encoder.dateEncodingStrategy = .iso8601
                encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
                let data = try encoder.encode(backup)

                // Write to temp file
                let formatter = DateFormatter()
                formatter.dateFormat = "yyyy-MM-dd"
                let filename = "Fit_Backup_\(formatter.string(from: Date())).json"
                let tempURL = FileManager.default.temporaryDirectory.appendingPathComponent(filename)
                try data.write(to: tempURL)

                await MainActor.run {
                    exportedURL = tempURL
                    isExporting = false
                    #if os(iOS)
                    showingShareSheet = true
                    #endif
                }
            } catch {
                await MainActor.run {
                    alertTitle = "Export Failed"
                    alertMessage = error.localizedDescription
                    isExporting = false
                    showingAlert = true
                }
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            importBackup(from: url)
        case .failure(let error):
            alertTitle = "Import Failed"
            alertMessage = error.localizedDescription
            showingAlert = true
        }
    }

    private func importBackup(from url: URL) {
        isImporting = true

        Task {
            do {
                guard url.startAccessingSecurityScopedResource() else {
                    throw NSError(domain: "Fit", code: 1, userInfo: [NSLocalizedDescriptionKey: "Cannot access file"])
                }
                defer { url.stopAccessingSecurityScopedResource() }

                let data = try Data(contentsOf: url)
                let decoder = JSONDecoder()
                decoder.dateDecodingStrategy = .iso8601
                let backup = try decoder.decode(FitBackup.self, from: data)

                // Get existing IDs to skip duplicates
                let existingWorkoutIDs = Set(try modelContext.fetch(FetchDescriptor<Workout>()).map(\.id))
                let existingWeightIDs = Set(try modelContext.fetch(FetchDescriptor<WeightEntry>()).map(\.id))

                var workoutsImported = 0
                var weightEntriesImported = 0

                // Import workouts
                for w in backup.workouts where !existingWorkoutIDs.contains(w.id) {
                    let exercises = w.exercises.map { e in
                        Exercise(id: e.id, name: e.name, sets: e.sets)
                    }
                    let photos = w.photos.compactMap { p -> WorkoutPhoto? in
                        guard let photoData = Data(base64Encoded: p.photoDataBase64) else { return nil }
                        return WorkoutPhoto(id: p.id, photoData: photoData, isProgressPhoto: p.isProgressPhoto, sortOrder: p.sortOrder)
                    }
                    let legacyPhoto = w.photoDataBase64.flatMap { Data(base64Encoded: $0) }

                    let workout = Workout(
                        id: w.id,
                        date: w.date,
                        title: w.title,
                        rawInput: w.rawInput,
                        durationMinutes: w.durationMinutes,
                        notes: w.notes,
                        workoutType: WorkoutType(rawValue: w.workoutType) ?? .normal,
                        classification: w.classification.flatMap { WorkoutClassification(rawValue: $0) },
                        timeCap: w.timeCap,
                        score: w.score,
                        distance: w.distance,
                        activityName: w.activityName,
                        isFavorite: w.isFavorite,
                        photoData: legacyPhoto,
                        coachReflection: w.coachReflection,
                        exercises: exercises,
                        photos: photos
                    )
                    modelContext.insert(workout)
                    workoutsImported += 1
                }

                // Import weight entries
                for w in backup.weightEntries where !existingWeightIDs.contains(w.id) {
                    let photoData = w.photoDataBase64.flatMap { Data(base64Encoded: $0) }
                    let entry = WeightEntry(id: w.id, date: w.date, weight: w.weight, notes: w.notes, photoData: photoData)
                    modelContext.insert(entry)
                    weightEntriesImported += 1
                }

                try modelContext.save()

                await MainActor.run {
                    alertTitle = "Import Complete"
                    alertMessage = "\(workoutsImported) workouts, \(weightEntriesImported) weight entries imported."
                    isImporting = false
                    showingAlert = true
                }
            } catch {
                await MainActor.run {
                    alertTitle = "Import Failed"
                    alertMessage = error.localizedDescription
                    isImporting = false
                    showingAlert = true
                }
            }
        }
    }
}

// MARK: - Backup Data Structure

struct FitBackup: Codable {
    let version: Int
    let exportDate: Date
    let workouts: [WorkoutData]
    let weightEntries: [WeightEntryData]

    struct WorkoutData: Codable {
        let id: UUID
        let date: Date
        let title: String
        let rawInput: String
        let durationMinutes: Int?
        let notes: String
        let workoutType: String
        let classification: String?
        let timeCap: Int?
        let score: String?
        let distance: Double?
        let activityName: String?
        let isFavorite: Bool
        let photoDataBase64: String?
        let coachReflection: String?
        let exercises: [ExerciseData]
        let photos: [PhotoData]
    }

    struct ExerciseData: Codable {
        let id: UUID
        let name: String
        let sets: [SetEntry]
    }

    struct PhotoData: Codable {
        let id: UUID
        let photoDataBase64: String
        let isProgressPhoto: Bool
        let sortOrder: Int
    }

    struct WeightEntryData: Codable {
        let id: UUID
        let date: Date
        let weight: Double
        let notes: String
        let photoDataBase64: String?
    }

    static func from(workouts: [Workout], weightEntries: [WeightEntry]) -> FitBackup {
        let workoutData = workouts.map { w in
            WorkoutData(
                id: w.id,
                date: w.date,
                title: w.title,
                rawInput: w.rawInput,
                durationMinutes: w.durationMinutes,
                notes: w.notes,
                workoutType: w.workoutTypeRaw,
                classification: w.classificationRaw,
                timeCap: w.timeCap,
                score: w.score,
                distance: w.distance,
                activityName: w.activityName,
                isFavorite: w.isFavorite,
                photoDataBase64: w.photoData?.base64EncodedString(),
                coachReflection: w.coachReflection,
                exercises: w.exercises.map { e in
                    ExerciseData(id: e.id, name: e.name, sets: e.sets)
                },
                photos: w.photos.map { p in
                    PhotoData(id: p.id, photoDataBase64: p.photoData.base64EncodedString(), isProgressPhoto: p.isProgressPhoto, sortOrder: p.sortOrder)
                }
            )
        }

        let weightData = weightEntries.map { w in
            WeightEntryData(
                id: w.id,
                date: w.date,
                weight: w.weight,
                notes: w.notes,
                photoDataBase64: w.photoData?.base64EncodedString()
            )
        }

        return FitBackup(version: 1, exportDate: Date(), workouts: workoutData, weightEntries: weightData)
    }
}

// MARK: - Share Sheet

#if os(iOS)
struct BackupShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
#endif

// MARK: - Workout Card with Edit

struct WorkoutCardWithEdit: View {
    @Environment(\.modelContext) private var modelContext
    let workout: Workout
    let allWorkouts: [Workout]
    @State private var showingEditSheet = false
    @State private var showingShareSheet = false

    var body: some View {
        WorkoutCard(workout: workout, allWorkouts: allWorkouts)
            .contextMenu {
                Button {
                    showingEditSheet = true
                } label: {
                    Label("Edit", systemImage: "pencil")
                }
                Button {
                    withAnimation {
                        workout.isFavorite.toggle()
                    }
                } label: {
                    Label(
                        workout.isFavorite ? "Unfavorite" : "Favorite",
                        systemImage: workout.isFavorite ? "star.slash" : "star.fill"
                    )
                }
                #if os(iOS)
                Button {
                    showingShareSheet = true
                } label: {
                    Label("Share", systemImage: "square.and.arrow.up")
                }
                #endif
                Button(role: .destructive) {
                    // Delete from HealthKit if synced
                    if let hkUUID = workout.healthKitUUID {
                        Task {
                            await HealthKitManager.shared.deleteWorkout(healthKitUUID: hkUUID)
                        }
                    }
                    withAnimation {
                        modelContext.delete(workout)
                    }
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .sheet(isPresented: $showingEditSheet) {
                EditWorkoutSheet(workout: workout)
                    .presentationDetents([.large])
                    .presentationBackground(.regularMaterial)
            }
            #if os(iOS)
            .sheet(isPresented: $showingShareSheet) {
                WorkoutShareSheet(workout: workout)
            }
            #endif
    }
}

// MARK: - Feed Item Animation

struct FeedItemAppearance: ViewModifier {
    let index: Int
    @State private var isVisible = false

    func body(content: Content) -> some View {
        content
            .opacity(isVisible ? 1 : 0)
            .offset(y: isVisible ? 0 : 12)
            .onAppear {
                // Stagger animation based on index, but cap it to avoid long delays
                let delay = Double(min(index, 8)) * 0.05
                withAnimation(.easeOut(duration: 0.35).delay(delay)) {
                    isVisible = true
                }
            }
    }
}

#Preview {
    MainTabView()
        .modelContainer(for: Workout.self, inMemory: true)
}
