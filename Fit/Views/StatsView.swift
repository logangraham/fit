//
//  StatsView.swift
//  Fit
//

import SwiftUI
import SwiftData
import Charts

struct StatsView: View {
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weightEntries: [WeightEntry]
    @ObservedObject private var healthKit = HealthKitManager.shared
    @Bindable private var profile = UserProfile.shared

    @State private var displayedMonth: Date = Date()
    @State private var selectedDate: Date? = nil
    @State private var showingMinutesChart = false
    @State private var showingWeightChart = false
    @State private var selectedTab = 0
    @State private var minutesFilter: MinutesFilter = .all

    // Health metric detail sheets
    @State private var showingSleepDetail = false
    @State private var showingHRDetail = false
    @State private var showingStepsDetail = false
    @State private var showingVO2Detail = false

    enum MinutesFilter: String, CaseIterable {
        case all = "All"
        case cardio = "Cardio"
        case functional = "Functional"
        case weights = "Weights"
        case stretching = "Stretching"

        var classification: WorkoutClassification? {
            switch self {
            case .all: return nil
            case .cardio: return .cardio
            case .functional: return .functional
            case .weights: return .weights
            case .stretching: return .stretching
            }
        }
    }

    private var calendar: Calendar { Calendar.current }

    // MARK: - Computed Stats

    private var workoutsLast7Days: Int {
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return workouts.filter { $0.date >= sevenDaysAgo }.count
    }

    private var averageDaysBetweenWorkouts: Double? {
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let recentWorkouts = workouts.filter { $0.date >= sevenDaysAgo }

        guard recentWorkouts.count > 0 else { return nil }

        // Count unique days with workouts in the last 7 days
        let workoutDays = Set(recentWorkouts.map { calendar.startOfDay(for: $0.date) })
        let daysWithWorkouts = workoutDays.count

        guard daysWithWorkouts > 0 else { return nil }

        // 7 days / number of workout days = average days between workouts
        return 7.0 / Double(daysWithWorkouts)
    }

    private var minutesLast7Days: Int {
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        let recentWorkouts = workouts.filter { $0.date >= sevenDaysAgo }

        var totalMinutes = 0
        for workout in recentWorkouts {
            if let duration = workout.durationMinutes {
                totalMinutes += duration
            }
        }

        return totalMinutes
    }

    // MARK: - All-Time Stats

    private var totalWorkoutsAllTime: Int {
        workouts.count
    }

    private var totalMinutesAllTime: Int {
        workouts.compactMap { $0.durationMinutes }.reduce(0, +)
    }

    // MARK: - Workout Goal Progress

    private var workoutsThisWeek: Int {
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: Date()) ?? Date()
        return workouts.filter { $0.date >= sevenDaysAgo }.count
    }

    private var workoutGoalProgress: (current: Int, goal: Int, percentage: Double, isOnTrack: Bool)? {
        guard profile.hasWorkoutGoal,
              let goalValue = profile.workoutGoalValue else { return nil }

        let current: Int
        switch profile.workoutGoalType {
        case .workoutsPerWeek:
            current = workoutsThisWeek
        case .minutesPerWeek:
            current = minutesLast7Days
        }

        let percentage = min(1.0, Double(current) / Double(goalValue))
        let isOnTrack = current >= goalValue

        return (current, goalValue, percentage, isOnTrack)
    }

    private var workoutsForSelectedDate: [Workout] {
        guard let selectedDate = selectedDate else { return [] }
        let startOfDay = calendar.startOfDay(for: selectedDate)
        return workouts.filter { calendar.startOfDay(for: $0.date) == startOfDay }
    }

    // MARK: - Weekly Minutes Data (past 8 weeks)

    private var weeklyMinutesData: [WeeklyMinutes] {
        weeklyMinutesData(for: minutesFilter)
    }

    private func weeklyMinutesData(for filter: MinutesFilter) -> [WeeklyMinutes] {
        var data: [WeeklyMinutes] = []
        let today = calendar.startOfDay(for: Date())

        // Rolling 7-day windows: today-6 to today, today-13 to today-7, etc.
        for weekOffset in (0..<8).reversed() {
            // Each period ends at (today - weekOffset*7) and starts 7 days before that
            guard let periodEnd = calendar.date(byAdding: .day, value: -weekOffset * 7 + 1, to: today),
                  let periodStart = calendar.date(byAdding: .day, value: -7, to: periodEnd) else {
                continue
            }

            let weekWorkouts = workouts.filter { workout in
                let workoutDay = calendar.startOfDay(for: workout.date)
                return workoutDay >= periodStart && workoutDay < periodEnd
            }

            var totalMinutes = 0
            for workout in weekWorkouts {
                if let classification = filter.classification {
                    // Sum minutes from blocks matching this category
                    let blockMinutes = workout.timeByCategory[classification] ?? 0
                    if blockMinutes > 0 {
                        totalMinutes += blockMinutes
                    } else if workout.blocks.isEmpty, workout.autoClassification == classification {
                        // Legacy: no blocks, use workout-level classification
                        totalMinutes += workout.durationMinutes ?? 0
                    }
                } else {
                    // "All" filter - use total workout duration
                    totalMinutes += workout.durationMinutes ?? 0
                }
            }

            data.append(WeeklyMinutes(weekStart: periodStart, minutes: totalMinutes))
        }

        return data
    }

    /// All progress photos - from workouts (marked as progress) and weight entries
    private var progressPhotoSources: [(date: Date, photoData: Data, source: String)] {
        var sources: [(date: Date, photoData: Data, source: String)] = []

        // Add progress photos from workouts
        for workout in workouts {
            for photo in workout.progressPhotos {
                sources.append((workout.date, photo.photoData, "Workout"))
            }
        }

        // Add photos from weight entries (all weight entry photos are progress photos)
        for entry in weightEntries {
            if let photoData = entry.photoData {
                sources.append((entry.date, photoData, "Weight"))
            }
        }

        // Sort by date descending
        return sources.sorted { $0.date > $1.date }
    }

    var body: some View {
        ZStack {
            // Main paging content
            TabView(selection: $selectedTab) {
                fitnessTab.tag(0)
                bodyTab.tag(1)
            }
            #if os(iOS)
            .tabViewStyle(.page(indexDisplayMode: .never))
            #endif

            // Top soft gradient fade
            VStack(spacing: 0) {
                LinearGradient(
                    stops: [
                        .init(color: Color(.systemBackground), location: 0),
                        .init(color: Color(.systemBackground).opacity(0.8), location: 0.5),
                        .init(color: Color(.systemBackground).opacity(0), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 140)

                Spacer()
            }
            .allowsHitTesting(false)
            .ignoresSafeArea(edges: .top)

            // Bottom soft gradient fade for tab bar
            VStack(spacing: 0) {
                Spacer()

                LinearGradient(
                    stops: [
                        .init(color: Color(.systemBackground).opacity(0), location: 0),
                        .init(color: Color(.systemBackground).opacity(0.8), location: 0.5),
                        .init(color: Color(.systemBackground), location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(height: 100)
            }
            .allowsHitTesting(false)
            .ignoresSafeArea(edges: .bottom)

            // Floating segmented picker at top
            VStack(spacing: 0) {
                VStack(spacing: 8) {
                    Text("Stats")
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Picker("Stats", selection: $selectedTab) {
                        Text("Fitness").tag(0)
                        Text("Body").tag(1)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal, 20)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)

                Spacer()
            }
            .background(alignment: .top) {
                // Material that extends into safe area
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .frame(height: 120)
                    .mask(
                        VStack(spacing: 0) {
                            Rectangle()
                            LinearGradient(
                                colors: [.black, .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: 30)
                        }
                    )
                    .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
                    .ignoresSafeArea(edges: .top)
            }
        }
        .sheet(isPresented: $showingMinutesChart) {
            ExpandedMinutesChart(
                weeklyData: weeklyMinutesData,
                filter: $minutesFilter,
                allWorkouts: workouts
            )
            .presentationBackground(.regularMaterial)
        }
        .sheet(isPresented: $showingWeightChart) {
            ExpandedWeightChart(weightEntries: Array(weightEntries))
                .presentationBackground(.regularMaterial)
        }
    }

    // MARK: - Fitness Tab

    private var fitnessTab: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Top Stats
                HStack(spacing: 12) {
                    StatCard(
                        title: "Workouts",
                        subtitle: "Last 7 days",
                        value: "\(workoutsLast7Days)",
                        allTimeValue: "\(totalWorkoutsAllTime)",
                        allTimeLabel: "all-time sessions"
                    )

                    StatCard(
                        title: "Frequency",
                        subtitle: "Last 30 days",
                        value: averageDaysBetweenWorkouts.map { String(format: "%.1f", $0) } ?? "—",
                        detail: "days between"
                    )

                    StatCard(
                        title: "Minutes",
                        subtitle: "Last 7 days",
                        value: "\(minutesLast7Days)",
                        allTimeValue: "\(totalMinutesAllTime)",
                        allTimeLabel: "all-time minutes"
                    )
                }
                .padding(.horizontal)

                // Workout goal progress
                if let progress = workoutGoalProgress {
                    workoutGoalCard(progress: progress)
                        .padding(.horizontal)
                }

                // Sparkline Chart
                if !workouts.isEmpty {
                    minutesSparkline
                        .padding(.horizontal)
                }

                // Calendar
                WorkoutCalendarView(
                    displayedMonth: $displayedMonth,
                    selectedDate: $selectedDate,
                    workouts: workouts
                )
                .padding(.horizontal)

                // Workouts for selected date
                if let selectedDate = selectedDate {
                    selectedDateWorkouts(for: selectedDate)
                }
            }
            .padding(.top, 80) // Space for floating header
            .padding(.bottom, 100) // Space for tab bar
        }
        .scrollContentBackground(.hidden)
    }

    private var minutesSparkline: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("WEEKLY MINUTES")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(.secondary)
                    if let latest = weeklyMinutesData.last {
                        Text("\(latest.minutes)")
                            .font(.system(size: 28, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }

            // Filter tabs
            HStack(spacing: 4) {
                ForEach(MinutesFilter.allCases, id: \.self) { filter in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            minutesFilter = filter
                        }
                    } label: {
                        Text(filter.rawValue)
                            .font(.system(size: 11, weight: minutesFilter == filter ? .semibold : .medium))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                minutesFilter == filter
                                    ? Color.blue.opacity(0.15)
                                    : Color(.systemGray5),
                                in: Capsule()
                            )
                            .foregroundStyle(minutesFilter == filter ? .blue : .secondary)
                    }
                    .buttonStyle(.plain)
                }
            }

            Chart {
                // Always show a baseline so chart doesn't collapse
                RuleMark(y: .value("Baseline", 0))
                    .foregroundStyle(.clear)

                ForEach(weeklyMinutesData) { week in
                    AreaMark(
                        x: .value("Week", week.weekStart, unit: .weekOfYear),
                        y: .value("Minutes", week.minutes)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue.opacity(0.4), .blue.opacity(0.1), .blue.opacity(0.02)],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .interpolationMethod(.monotone)

                    LineMark(
                        x: .value("Week", week.weekStart, unit: .weekOfYear),
                        y: .value("Minutes", week.minutes)
                    )
                    .foregroundStyle(
                        LinearGradient(
                            colors: [.blue, .cyan],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .interpolationMethod(.monotone)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                }
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: 0...max(weeklyMinutesData.map { $0.minutes }.max() ?? 10, 10))
            .frame(height: 70)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
        .onTapGesture { showingMinutesChart = true }
    }

    private var weightSparkline: some View {
        let sortedWeights = weightEntries.sorted { $0.date < $1.date }
        let minWeight = (sortedWeights.map { $0.weight }.min() ?? 100) - 2
        let maxWeight = (sortedWeights.map { $0.weight }.max() ?? 200) + 2

        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("BODY WEIGHT")
                        .font(.system(size: 10, weight: .semibold))
                        .tracking(0.5)
                        .foregroundStyle(.secondary)
                    if let latest = weightEntries.first {
                        HStack(alignment: .firstTextBaseline, spacing: 2) {
                            Text(String(format: "%.1f", latest.weight))
                                .font(.system(size: 28, weight: .bold, design: .rounded))
                                .foregroundStyle(.primary)
                            Text("lbs")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }

            Chart(sortedWeights) { entry in
                AreaMark(
                    x: .value("Date", entry.date),
                    yStart: .value("Min", minWeight),
                    yEnd: .value("Weight", entry.weight)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [.green.opacity(0.5), .green.opacity(0.15), .green.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Date", entry.date),
                    y: .value("Weight", entry.weight)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [.green, .mint],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }
            .chartXAxis(.hidden)
            .chartYAxis(.hidden)
            .chartYScale(domain: minWeight...maxWeight)
            .frame(height: 70)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
        .onTapGesture { showingWeightChart = true }
    }

    private func selectedDateWorkouts(for date: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(date, style: .date)
                    .font(.headline)
                Spacer()
                Button {
                    selectedDate = nil
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }

            if workoutsForSelectedDate.isEmpty {
                Text("No workouts")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 20)
            } else {
                ForEach(workoutsForSelectedDate) { workout in
                    WorkoutCard(workout: workout, allWorkouts: workouts)
                        .padding(.vertical, 4)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
        .padding(.horizontal)
    }

    // MARK: - Body Tab

    /// Get the most recent weight - prefer HealthKit if more recent than local data
    private var currentWeight: (weight: Double, date: Date, source: String)? {
        let localWeight = weightEntries.first.map { ($0.weight, $0.date, "Fit") }
        let hkWeight = healthKit.latestBodyMass.flatMap { w in
            healthKit.latestBodyMassDate.map { d in (w, d, "Health") }
        }

        // Return the more recent one
        if let local = localWeight, let hk = hkWeight {
            return local.1 > hk.1 ? local : hk
        }
        return localWeight ?? hkWeight
    }

    private var bodyTab: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Weight summary
                if let current = currentWeight {
                    VStack(spacing: 8) {
                        HStack(spacing: 6) {
                            Text("CURRENT WEIGHT")
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(0.5)
                                .foregroundStyle(.secondary)
                            if current.source == "Health" {
                                Image(systemName: "heart.fill")
                                    .font(.system(size: 8))
                                    .foregroundStyle(.red)
                            }
                            if weightEntries.count > 1 {
                                Image(systemName: "chart.line.uptrend.xyaxis")
                                    .font(.system(size: 10))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        Text(String(format: "%.1f", current.weight))
                            .font(.system(size: 56, weight: .bold, design: .rounded))
                        HStack(spacing: 4) {
                            Text("lbs")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.tertiary)
                            Text("•")
                                .foregroundStyle(.quaternary)
                            Text(current.date.formatted(.dateTime.month(.abbreviated).day()))
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 24)
                    .background(
                        RoundedRectangle(cornerRadius: CornerRadius.large)
                            .fill(.ultraThinMaterial)
                            .shadow(color: .black.opacity(0.06), radius: 10, x: 0, y: 4)
                    )
                    .padding(.horizontal)
                    .onTapGesture {
                        if weightEntries.count > 1 {
                            showingWeightChart = true
                        }
                    }

                    // Weight goal progress
                    if profile.hasWeightGoal,
                       let status = profile.weightGoalProgress(currentWeight: current.weight) {
                        weightGoalCard(status: status)
                            .padding(.horizontal)
                    }
                }

                // Health metrics from HealthKit
                if healthKit.isAuthorized {
                    healthMetricsSection
                }

                // Progress photos carousel
                if !progressPhotoSources.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("PROGRESS PHOTOS")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)

                        TabView {
                            ForEach(Array(progressPhotoSources.enumerated()), id: \.offset) { index, source in
                                ProgressPhotoCardNew(
                                    date: source.date,
                                    photoData: source.photoData,
                                    source: source.source
                                )
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: progressPhotoSources.count > 1 ? .automatic : .never))
                        .frame(height: 240)
                    }
                }
            }
            .padding(.top, 80) // Space for floating header
            .padding(.bottom, 100) // Space for tab bar
        }
        .scrollContentBackground(.hidden)
        .task(id: selectedTab) {
            // Refresh health data when Body tab is selected
            if selectedTab == 1 {
                await healthKit.fetchHealthData()
            }
        }
    }

    // MARK: - Workout Goal Card

    private func workoutGoalCard(progress: (current: Int, goal: Int, percentage: Double, isOnTrack: Bool)) -> some View {
        let unit = profile.workoutGoalType == .minutesPerWeek ? "min" : "workouts"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: progress.isOnTrack ? "checkmark.circle.fill" : "flame.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(progress.isOnTrack ? .green : .orange)
                Text("WEEKLY GOAL")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 4) {
                    if progress.isOnTrack {
                        Text("Goal reached!")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.green)
                    } else {
                        Text("\(progress.goal - progress.current) \(unit) to go")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                    }
                    Text("\(progress.current) / \(progress.goal) \(unit)")
                        .font(.system(size: 13))
                        .foregroundStyle(.secondary)
                }

                Spacer()

                // Circular progress
                ZStack {
                    Circle()
                        .stroke(Color(.systemGray5), lineWidth: 6)
                        .frame(width: 50, height: 50)

                    Circle()
                        .trim(from: 0, to: progress.percentage)
                        .stroke(
                            progress.isOnTrack ? Color.green : Color.blue,
                            style: StrokeStyle(lineWidth: 6, lineCap: .round)
                        )
                        .frame(width: 50, height: 50)
                        .rotationEffect(.degrees(-90))

                    Text("\(Int(progress.percentage * 100))%")
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(progress.isOnTrack ? .green : .primary)
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
    }

    // MARK: - Weight Goal Card

    private func weightGoalCard(status: WeightGoalStatus) -> some View {
        let isGaining = (profile.weeklyWeightChangeGoal ?? 0) > 0

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: status.isOnTrack ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(status.isOnTrack ? .green : .orange)
                Text("WEIGHT GOAL")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(status.message)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(status.isOnTrack ? .green : .orange)

                    if status.weeksRemaining > 0 {
                        // Show predicted weight at goal date
                        HStack(spacing: 4) {
                            Text("Predicted:")
                                .foregroundStyle(.secondary)
                            Text(String(format: "%.1f", status.projectedWeight))
                                .fontWeight(.semibold)
                                .foregroundStyle(status.isOnTrack ? .green : .orange)
                            Text("lbs")
                                .foregroundStyle(.secondary)
                        }
                        .font(.system(size: 13))

                        Text("\(String(format: "%.1f", abs(status.weightToGo))) lbs to \(isGaining ? "gain" : "lose") • \(Int(status.weeksRemaining)) weeks")
                            .font(.system(size: 12))
                            .foregroundStyle(.tertiary)
                    }
                }

                Spacer()

                VStack(alignment: .trailing, spacing: 4) {
                    Text(String(format: "%.0f", status.goalWeight))
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("goal lbs")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.tertiary)
                }
            }

            // Progress bar
            if status.weeksRemaining > 0 {
                let progress = max(0, min(1, 1 - (abs(status.weightToGo) / max(1, abs(status.goalWeight - status.currentWeight + status.weightToGo)))))
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color(.systemGray5))
                            .frame(height: 8)

                        RoundedRectangle(cornerRadius: 4)
                            .fill(status.isOnTrack ? Color.green : Color.orange)
                            .frame(width: geo.size.width * progress, height: 8)
                    }
                }
                .frame(height: 8)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
    }

    // MARK: - Health Metrics Section

    private var healthMetricsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 6) {
                Image(systemName: "heart.fill")
                    .font(.system(size: 10))
                    .foregroundStyle(.red)
                Text("HEALTH DATA")
                    .font(.system(size: 10, weight: .semibold))
                    .tracking(0.5)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal)

            LazyVGrid(columns: [
                GridItem(.flexible()),
                GridItem(.flexible())
            ], spacing: 12) {
                if let sleep = healthKit.recentSleepHours {
                    healthMetricCard(
                        title: "Sleep",
                        value: String(format: "%.1f", sleep),
                        unit: "hrs",
                        icon: "moon.fill",
                        color: .indigo
                    )
                    .onTapGesture { showingSleepDetail = true }
                }

                if let hr = healthKit.restingHeartRate {
                    healthMetricCard(
                        title: "Resting HR",
                        value: "\(Int(hr))",
                        unit: "bpm",
                        icon: "heart.fill",
                        color: .red
                    )
                    .onTapGesture { showingHRDetail = true }
                }

                if let steps = healthKit.stepsToday {
                    healthMetricCard(
                        title: "Steps",
                        value: steps.formatted(),
                        unit: "today",
                        icon: "figure.walk",
                        color: .green
                    )
                    .onTapGesture { showingStepsDetail = true }
                }

                if let vo2 = healthKit.vo2Max {
                    healthMetricCard(
                        title: "VO2 Max",
                        value: String(format: "%.1f", vo2),
                        unit: "mL/kg·min",
                        icon: "lungs.fill",
                        color: .cyan
                    )
                    .onTapGesture { showingVO2Detail = true }
                }
            }
            .padding(.horizontal)
        }
        .sheet(isPresented: $showingSleepDetail) {
            HealthMetricDetailView(
                title: "Sleep",
                unit: "hours",
                color: .indigo,
                data: healthKit.sleepHistory.map { (date: $0.date, value: $0.hours) }
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingHRDetail) {
            HealthMetricDetailView(
                title: "Resting Heart Rate",
                unit: "bpm",
                color: .red,
                data: healthKit.restingHRHistory.map { (date: $0.date, value: $0.bpm) }
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingStepsDetail) {
            HealthMetricDetailView(
                title: "Steps",
                unit: "steps",
                color: .green,
                data: healthKit.stepsHistory.map { (date: $0.date, value: Double($0.steps)) }
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showingVO2Detail) {
            HealthMetricDetailView(
                title: "VO2 Max",
                unit: "mL/kg·min",
                color: .cyan,
                data: healthKit.vo2MaxHistory.map { (date: $0.date, value: $0.value) }
            )
            .presentationDetents([.medium])
        }
    }

    private func healthMetricCard(title: String, value: String, unit: String, icon: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 12))
                    .foregroundStyle(color)
                Text(title.uppercased())
                    .font(.system(size: 9, weight: .semibold))
                    .tracking(0.3)
                    .foregroundStyle(.secondary)
            }

            HStack(alignment: .lastTextBaseline, spacing: 4) {
                Text(value)
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(unit)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.tertiary)
            }

            // Tap hint
            Text("Tap for history")
                .font(.system(size: 9))
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding()
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.medium)
                .fill(.ultraThinMaterial)
        )
    }
}

// MARK: - Health Metric Detail View

struct HealthMetricDetailView: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    let unit: String
    let color: Color
    let data: [(date: Date, value: Double)]

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if data.isEmpty {
                    ContentUnavailableView(
                        "No Data",
                        systemImage: "chart.line.downtrend.xyaxis",
                        description: Text("No \(title.lowercased()) data available for the past 30 days")
                    )
                } else {
                    // Chart
                    Chart {
                        ForEach(data.indices, id: \.self) { index in
                            LineMark(
                                x: .value("Date", data[index].date),
                                y: .value(unit, data[index].value)
                            )
                            .foregroundStyle(color.gradient)

                            AreaMark(
                                x: .value("Date", data[index].date),
                                y: .value(unit, data[index].value)
                            )
                            .foregroundStyle(color.opacity(0.1).gradient)
                        }
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                        }
                    }
                    .chartYAxis {
                        AxisMarks { _ in
                            AxisGridLine()
                            AxisValueLabel()
                        }
                    }
                    .frame(height: 200)
                    .padding(.horizontal)

                    // Stats
                    if !data.isEmpty {
                        HStack(spacing: 30) {
                            VStack {
                                Text("Avg")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.1f", data.map { $0.value }.reduce(0, +) / Double(data.count)))
                                    .font(.title2.bold())
                            }

                            VStack {
                                Text("Min")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.1f", data.map { $0.value }.min() ?? 0))
                                    .font(.title2.bold())
                            }

                            VStack {
                                Text("Max")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text(String(format: "%.1f", data.map { $0.value }.max() ?? 0))
                                    .font(.title2.bold())
                            }
                        }
                        .padding()
                        .background(RoundedRectangle(cornerRadius: CornerRadius.medium).fill(.ultraThinMaterial))
                    }
                }

                Spacer()
            }
            .padding(.top)
            .navigationTitle("\(title) History")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }
}

struct StatCard: View {
    let title: String
    let subtitle: String
    let value: String
    var detail: String? = nil
    var allTimeValue: String? = nil
    var allTimeLabel: String? = nil

    @State private var showingAllTime = false
    @State private var isPressed = false

    var body: some View {
        VStack(spacing: 6) {
            Text(title.uppercased())
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.5)
                .foregroundStyle(.secondary)

            Text(showingAllTime ? (allTimeValue ?? value) : value)
                .font(.system(size: 32, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .contentTransition(.numericText())

            if showingAllTime, let allTimeLabel = allTimeLabel {
                Text(allTimeLabel)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else if let detail = detail {
                Text(detail)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            } else {
                Text(subtitle)
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(.tertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 18)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.medium)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
        .scaleEffect(isPressed ? 0.97 : 1.0)
        .onTapGesture {
            guard allTimeValue != nil else { return }
            withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                isPressed = true
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) {
                withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) {
                    isPressed = false
                    showingAllTime.toggle()
                }
            }
        }
    }
}

struct ProgressPhotoCard: View {
    let workout: Workout
    @State private var showingFullPhoto = false

    var body: some View {
        VStack(spacing: 8) {
            if let photoData = workout.firstPhotoData {
                #if os(iOS)
                if let image = UIImage(data: photoData) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 150, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                        .onTapGesture { showingFullPhoto = true }
                }
                #else
                if let image = NSImage(data: photoData) {
                    Image(nsImage: image)
                        .resizable()
                        .scaledToFill()
                        .frame(width: 150, height: 200)
                        .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                        .onTapGesture { showingFullPhoto = true }
                }
                #endif
            }

            Text(workout.date.formatted(.dateTime.month(.abbreviated).day().year()))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingFullPhoto) {
            FullPhotoView(photos: workout.allPhotos)
        }
        #else
        .sheet(isPresented: $showingFullPhoto) {
            FullPhotoView(photos: workout.allPhotos)
        }
        #endif
    }
}

struct ProgressPhotoCardNew: View {
    let date: Date
    let photoData: Data
    let source: String
    @State private var showingFullPhoto = false

    var body: some View {
        VStack(spacing: 8) {
            #if os(iOS)
            if let image = UIImage(data: photoData) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 150, height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                    .onTapGesture { showingFullPhoto = true }
            }
            #else
            if let image = NSImage(data: photoData) {
                Image(nsImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 150, height: 200)
                    .clipShape(RoundedRectangle(cornerRadius: CornerRadius.medium))
                    .onTapGesture { showingFullPhoto = true }
            }
            #endif

            Text(date.formatted(.dateTime.month(.abbreviated).day().year()))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        #if os(iOS)
        .fullScreenCover(isPresented: $showingFullPhoto) {
            FullPhotoView(photoData: photoData)
        }
        #else
        .sheet(isPresented: $showingFullPhoto) {
            FullPhotoView(photoData: photoData)
        }
        #endif
    }
}

struct WorkoutCalendarView: View {
    @Binding var displayedMonth: Date
    @Binding var selectedDate: Date?
    let workouts: [Workout]

    private var calendar: Calendar { Calendar.current }

    private var monthYearString: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMMM yyyy"
        return formatter.string(from: displayedMonth)
    }

    private var daysInMonth: [Date?] {
        guard let monthInterval = calendar.dateInterval(of: .month, for: displayedMonth),
              let firstWeek = calendar.dateInterval(of: .weekOfMonth, for: monthInterval.start) else {
            return []
        }

        var days: [Date?] = []
        var current = firstWeek.start

        // Add nil for days before the month starts
        while current < monthInterval.start {
            days.append(nil)
            current = calendar.date(byAdding: .day, value: 1, to: current) ?? current
        }

        // Add actual days of the month
        while current < monthInterval.end {
            days.append(current)
            current = calendar.date(byAdding: .day, value: 1, to: current) ?? current
        }

        return days
    }

    private var workoutDays: Set<Date> {
        Set(workouts.map { calendar.startOfDay(for: $0.date) })
    }

    private let weekdays = ["S", "M", "T", "W", "T", "F", "S"]
    private let columns = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)

    var body: some View {
        VStack(spacing: 16) {
            // Month navigation
            HStack {
                Button {
                    withAnimation {
                        displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                    }
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.title3)
                }

                Spacer()

                Text(monthYearString)
                    .font(.headline)

                Spacer()

                Button {
                    withAnimation {
                        displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                    }
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.title3)
                }
                .disabled(calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month))
            }

            // Weekday headers
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(weekdays, id: \.self) { day in
                    Text(day)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .frame(height: 30)
                }
            }

            // Calendar grid
            LazyVGrid(columns: columns, spacing: 4) {
                ForEach(Array(daysInMonth.enumerated()), id: \.offset) { _, date in
                    if let date = date {
                        let hasWorkout = workoutDays.contains(calendar.startOfDay(for: date))
                        let isToday = calendar.isDateInToday(date)
                        let isFuture = date > Date()
                        let isSelected = selectedDate.map { calendar.isDate($0, inSameDayAs: date) } ?? false

                        Text("\(calendar.component(.day, from: date))")
                            .font(.subheadline)
                            .frame(width: 36, height: 36)
                            .background(
                                Circle()
                                    .fill(hasWorkout ? Color.teal : (isSelected ? Color.teal.opacity(0.3) : Color.clear))
                            )
                            .foregroundStyle(
                                hasWorkout ? .white : (isFuture ? .secondary : .primary)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(isToday ? Color.teal : (isSelected && !hasWorkout ? Color.teal : Color.clear), lineWidth: 2)
                            )
                            .onTapGesture {
                                guard !isFuture else { return }
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    if isSelected {
                                        selectedDate = nil
                                    } else {
                                        selectedDate = date
                                    }
                                }
                            }
                    } else {
                        Text("")
                            .frame(width: 36, height: 36)
                    }
                }
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(.ultraThinMaterial)
                .shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
        )
        .gesture(
            DragGesture(minimumDistance: 50)
                .onEnded { value in
                    if value.translation.width > 0 {
                        // Swipe right - go to previous month
                        withAnimation {
                            displayedMonth = calendar.date(byAdding: .month, value: -1, to: displayedMonth) ?? displayedMonth
                        }
                    } else if value.translation.width < 0 {
                        // Swipe left - go to next month (if not current month)
                        if !calendar.isDate(displayedMonth, equalTo: Date(), toGranularity: .month) {
                            withAnimation {
                                displayedMonth = calendar.date(byAdding: .month, value: 1, to: displayedMonth) ?? displayedMonth
                            }
                        }
                    }
                }
        )
    }
}

// MARK: - Weekly Minutes Data Model

struct WeeklyMinutes: Identifiable {
    let id = UUID()
    let weekStart: Date
    let minutes: Int
}

// MARK: - Expanded Chart Views

struct ExpandedMinutesChart: View {
    @Environment(\.dismiss) private var dismiss
    let weeklyData: [WeeklyMinutes]
    @Binding var filter: StatsView.MinutesFilter
    let allWorkouts: [Workout]
    @State private var selectedWeek: WeeklyMinutes?

    private var calendar: Calendar { Calendar.current }

    private var filteredWeeklyData: [WeeklyMinutes] {
        var data: [WeeklyMinutes] = []
        let today = calendar.startOfDay(for: Date())

        // Rolling 7-day windows: today-6 to today, today-13 to today-7, etc.
        for weekOffset in (0..<8).reversed() {
            guard let periodEnd = calendar.date(byAdding: .day, value: -weekOffset * 7 + 1, to: today),
                  let periodStart = calendar.date(byAdding: .day, value: -7, to: periodEnd) else {
                continue
            }

            let weekWorkouts = allWorkouts.filter { workout in
                let workoutDay = calendar.startOfDay(for: workout.date)
                return workoutDay >= periodStart && workoutDay < periodEnd
            }

            var totalMinutes = 0
            for workout in weekWorkouts {
                if let classification = filter.classification {
                    // Sum minutes from blocks matching this category
                    let blockMinutes = workout.timeByCategory[classification] ?? 0
                    if blockMinutes > 0 {
                        totalMinutes += blockMinutes
                    } else if workout.blocks.isEmpty, workout.autoClassification == classification {
                        // Legacy: no blocks, use workout-level classification
                        totalMinutes += workout.durationMinutes ?? 0
                    }
                } else {
                    // "All" filter - use total workout duration
                    totalMinutes += workout.durationMinutes ?? 0
                }
            }

            data.append(WeeklyMinutes(weekStart: periodStart, minutes: totalMinutes))
        }

        return data
    }

    private var maxMinutes: Int { max(filteredWeeklyData.map { $0.minutes }.max() ?? 100, 10) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                headerView
                filterTabs
                chartView
                Spacer()
            }
            .padding(.top)
            .navigationTitle("Weekly Minutes")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var headerView: some View {
        HStack {
            Text("Weekly Minutes")
                .font(.headline)
            Spacer()
            if let selected = selectedWeek {
                VStack(alignment: .trailing) {
                    Text("\(selected.minutes) min")
                        .font(.headline)
                        .foregroundStyle(.blue)
                    Text(selected.weekStart.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal)
    }

    private var filterTabs: some View {
        HStack(spacing: 8) {
            ForEach(StatsView.MinutesFilter.allCases, id: \.self) { filterOption in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        filter = filterOption
                    }
                } label: {
                    Text(filterOption.rawValue)
                        .font(.subheadline)
                        .fontWeight(filter == filterOption ? .semibold : .regular)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(
                            filter == filterOption
                                ? Color.blue.opacity(0.2)
                                : Color.secondary.opacity(0.1),
                            in: Capsule()
                        )
                        .foregroundStyle(filter == filterOption ? .blue : .secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal)
    }

    private var chartView: some View {
        Chart(filteredWeeklyData) { week in
            AreaMark(
                x: .value("Week", week.weekStart, unit: .weekOfYear),
                y: .value("Minutes", week.minutes)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [.blue.opacity(0.3), .blue.opacity(0.05)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .interpolationMethod(.monotone)

            LineMark(
                x: .value("Week", week.weekStart, unit: .weekOfYear),
                y: .value("Minutes", week.minutes)
            )
            .foregroundStyle(.blue)
            .interpolationMethod(.monotone)
            .lineStyle(StrokeStyle(lineWidth: 2.5))

            if let selected = selectedWeek,
               calendar.isDate(week.weekStart, equalTo: selected.weekStart, toGranularity: .weekOfYear) {
                PointMark(
                    x: .value("Week", week.weekStart, unit: .weekOfYear),
                    y: .value("Minutes", week.minutes)
                )
                .foregroundStyle(.blue)
                .symbolSize(100)

                RuleMark(x: .value("Week", week.weekStart, unit: .weekOfYear))
                    .foregroundStyle(.blue.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))
            }
        }
        .chartXAxis {
            AxisMarks { value in
                if let date = value.as(Date.self) {
                    AxisValueLabel {
                        Text(date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
        .chartYScale(domain: 0...maxMinutes)
        .frame(height: 250)
        .padding(.horizontal)
        .chartOverlay { proxy in
            GeometryReader { _ in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if let date: Date = proxy.value(atX: value.location.x) {
                                    selectedWeek = filteredWeeklyData.min(by: {
                                        abs($0.weekStart.timeIntervalSince(date)) < abs($1.weekStart.timeIntervalSince(date))
                                    })
                                }
                            }
                            .onEnded { _ in
                                selectedWeek = nil
                            }
                    )
            }
        }
    }
}

struct ExpandedWeightChart: View {
    @Environment(\.dismiss) private var dismiss
    let weightEntries: [WeightEntry]
    @State private var selectedEntry: WeightEntry?

    private var sortedWeights: [WeightEntry] {
        weightEntries.sorted { $0.date < $1.date }
    }

    private var minWeight: Double {
        (sortedWeights.map { $0.weight }.min() ?? 100) - 5
    }

    private var maxWeight: Double {
        (sortedWeights.map { $0.weight }.max() ?? 200) + 5
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                headerView
                chartView
                Spacer()
            }
            .padding(.top)
            .navigationTitle("Body Weight")
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }

    private var headerView: some View {
        HStack {
            Text("Body Weight")
                .font(.headline)
            Spacer()
            if let selected = selectedEntry {
                VStack(alignment: .trailing) {
                    Text(String(format: "%.1f lbs", selected.weight))
                        .font(.headline)
                        .foregroundStyle(.green)
                    Text(selected.date.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } else if let latest = weightEntries.first {
                Text(String(format: "%.1f lbs", latest.weight))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal)
    }

    private var chartView: some View {
        Chart(sortedWeights) { entry in
            AreaMark(
                x: .value("Date", entry.date),
                yStart: .value("Min", minWeight),
                yEnd: .value("Weight", entry.weight)
            )
            .foregroundStyle(
                LinearGradient(
                    colors: [.green.opacity(0.5), .green.opacity(0.15), .green.opacity(0.0)],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .interpolationMethod(.monotone)

            LineMark(
                x: .value("Date", entry.date),
                y: .value("Weight", entry.weight)
            )
            .foregroundStyle(.green)
            .interpolationMethod(.monotone)
            .lineStyle(StrokeStyle(lineWidth: 2.5))

            PointMark(
                x: .value("Date", entry.date),
                y: .value("Weight", entry.weight)
            )
            .foregroundStyle(.green)
            .symbolSize(30)

            if let selected = selectedEntry, entry.id == selected.id {
                PointMark(
                    x: .value("Date", entry.date),
                    y: .value("Weight", entry.weight)
                )
                .foregroundStyle(.green)
                .symbolSize(100)

                RuleMark(x: .value("Date", entry.date))
                    .foregroundStyle(.green.opacity(0.3))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [5, 5]))
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic) { value in
                if let date = value.as(Date.self) {
                    AxisValueLabel {
                        Text(date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.caption2)
                    }
                }
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading)
        }
        .chartYScale(domain: minWeight...maxWeight)
        .frame(height: 250)
        .padding(.horizontal)
        .chartOverlay { proxy in
            GeometryReader { _ in
                Rectangle()
                    .fill(.clear)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                if let date: Date = proxy.value(atX: value.location.x) {
                                    selectedEntry = sortedWeights.min(by: {
                                        abs($0.date.timeIntervalSince(date)) < abs($1.date.timeIntervalSince(date))
                                    })
                                }
                            }
                            .onEnded { _ in
                                selectedEntry = nil
                            }
                    )
            }
        }
    }
}

#Preview {
    StatsView()
        .modelContainer(for: Workout.self, inMemory: true)
}
