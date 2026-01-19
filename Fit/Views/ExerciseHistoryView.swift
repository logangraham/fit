//
//  ExerciseHistoryView.swift
//  Fit
//

import SwiftUI
import SwiftData
import Charts

struct ExerciseDataPoint: Identifiable {
    let id = UUID()
    let date: Date
    let maxWeight: Double
    let totalVolume: Double  // reps * weight
}

struct ExerciseHistoryView: View {
    let exerciseName: String
    @Query(sort: \Workout.date, order: .reverse) private var allWorkouts: [Workout]
    @Environment(\.dismiss) private var dismiss

    private var matchingWorkouts: [(workout: Workout, exercise: Exercise)] {
        allWorkouts.compactMap { workout in
            if let exercise = workout.allExercises.first(where: {
                $0.name.localizedCaseInsensitiveCompare(exerciseName) == .orderedSame
            }) {
                return (workout, exercise)
            }
            return nil
        }
    }

    private var chartData: [ExerciseDataPoint] {
        matchingWorkouts.reversed().compactMap { item in
            let maxWeight = item.exercise.sets.compactMap { $0.weight }.max() ?? 0
            let volume = item.exercise.sets.reduce(0.0) { total, set in
                total + Double(set.reps ?? 0) * (set.weight ?? 0)
            }
            guard maxWeight > 0 else { return nil }
            return ExerciseDataPoint(date: item.workout.date, maxWeight: maxWeight, totalVolume: volume)
        }
    }

    private var maxWeight: Double? {
        matchingWorkouts.compactMap { item in
            item.exercise.sets.compactMap { $0.weight }.max()
        }.max()
    }

    private var firstWeight: Double? {
        chartData.first?.maxWeight
    }

    private var latestWeight: Double? {
        chartData.last?.maxWeight
    }

    private var weightChange: Double? {
        guard let first = firstWeight, let latest = latestWeight, chartData.count > 1 else { return nil }
        return latest - first
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    // Stats row
                    if let max = maxWeight {
                        HStack(spacing: 16) {
                            statBox(title: "PR", value: "\(Int(max))", unit: "lbs", color: .orange)

                            if let change = weightChange {
                                statBox(
                                    title: "Progress",
                                    value: change >= 0 ? "+\(Int(change))" : "\(Int(change))",
                                    unit: "lbs",
                                    color: change >= 0 ? .green : .red
                                )
                            }

                            statBox(title: "Sessions", value: "\(matchingWorkouts.count)", unit: nil, color: .blue)
                        }
                        .padding(.horizontal)
                    }

                    // Chart
                    if chartData.count >= 2 {
                        progressChart
                            .padding(.horizontal)
                    }

                    // History list
                    VStack(alignment: .leading, spacing: 12) {
                        Text("HISTORY")
                            .font(.caption)
                            .fontWeight(.semibold)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal)

                        if matchingWorkouts.isEmpty {
                            Text("No history found")
                                .foregroundStyle(.secondary)
                                .padding()
                        } else {
                            ForEach(matchingWorkouts, id: \.workout.id) { item in
                                historyRow(item: item)
                            }
                        }
                    }
                }
                .padding(.top)
            }
            .navigationTitle(exerciseName)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            #else
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            #endif
        }
        #if os(macOS)
        .frame(minWidth: 400, minHeight: 400)
        #endif
    }

    private func statBox(title: String, value: String, unit: String?, color: Color) -> some View {
        VStack(spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.title2)
                    .fontWeight(.bold)
                    .foregroundStyle(color)
                if let unit = unit {
                    Text(unit)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(.regularMaterial, in: .rect(cornerRadius: CornerRadius.medium))
    }

    private var progressChart: some View {
        let minWeight = (chartData.map { $0.maxWeight }.min() ?? 0) - 10
        let maxWeight = (chartData.map { $0.maxWeight }.max() ?? 100) + 10

        return VStack(alignment: .leading, spacing: 8) {
            Text("WEIGHT PROGRESS")
                .font(.caption)
                .fontWeight(.semibold)
                .foregroundStyle(.secondary)

            Chart(chartData) { point in
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Min", minWeight),
                    yEnd: .value("Weight", point.maxWeight)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [.blue.opacity(0.5), .blue.opacity(0.15), .blue.opacity(0.0)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .interpolationMethod(.monotone)

                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Weight", point.maxWeight)
                )
                .foregroundStyle(.blue)
                .interpolationMethod(.monotone)
                .lineStyle(StrokeStyle(lineWidth: 2.5))

                PointMark(
                    x: .value("Date", point.date),
                    y: .value("Weight", point.maxWeight)
                )
                .foregroundStyle(.blue)
                .symbolSize(30)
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
                AxisMarks(position: .leading) { value in
                    AxisValueLabel {
                        if let weight = value.as(Double.self) {
                            Text("\(Int(weight))")
                                .font(.caption2)
                        }
                    }
                    AxisGridLine()
                }
            }
            .chartYScale(domain: minWeight...maxWeight)
            .frame(height: 180)
        }
        .padding(16)
        .background(.regularMaterial, in: .rect(cornerRadius: CornerRadius.medium))
    }

    private func historyRow(item: (workout: Workout, exercise: Exercise)) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(item.workout.date, style: .date)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Spacer()
                Text(setSummary(item.exercise))
                    .font(.subheadline)
                    .fontWeight(.medium)
            }

            ForEach(Array(item.exercise.sets.enumerated()), id: \.offset) { index, set in
                Text("Set \(index + 1): \(set.formattedSummary)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !item.workout.notes.isEmpty {
                Text(item.workout.notes)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .italic()
            }
        }
        .padding(16)
        .background(.regularMaterial, in: .rect(cornerRadius: CornerRadius.medium))
        .padding(.horizontal)
    }

    private func setSummary(_ exercise: Exercise) -> String {
        let sets = exercise.sets
        guard !sets.isEmpty else { return "" }

        // Check if all sets are the same
        if sets.count > 1 && sets.dropFirst().allSatisfy({ $0 == sets[0] }) {
            let set = sets[0]
            var parts: [String] = ["\(sets.count)x\(set.reps ?? 0)"]
            if let weight = set.weight {
                parts.append("@ \(Int(weight))")
            }
            return parts.joined(separator: " ")
        }

        // Find max weight
        if let maxWeight = sets.compactMap({ $0.weight }).max() {
            return "\(sets.count) sets @ \(Int(maxWeight)) max"
        }

        return "\(sets.count) sets"
    }
}

#Preview {
    ExerciseHistoryView(exerciseName: "Squats")
        .modelContainer(for: Workout.self, inMemory: true)
}
