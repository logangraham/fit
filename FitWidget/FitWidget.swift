//
//  FitWidget.swift
//  FitWidget
//

import WidgetKit
import SwiftUI

// MARK: - Timeline Provider

struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> FitEntry {
        FitEntry(date: Date(), data: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (FitEntry) -> Void) {
        let data = WidgetData.load() ?? .placeholder
        let entry = FitEntry(date: Date(), data: data)
        completion(entry)
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FitEntry>) -> Void) {
        let data = WidgetData.load() ?? WidgetData(
            workoutGoalType: nil,
            workoutGoalValue: nil,
            workoutGoalCurrent: nil,
            hasWeightGoal: false,
            isOnTrack: nil,
            currentWeight: nil,
            goalWeight: nil,
            weightToGo: nil,
            workoutsThisWeek: 0,
            minutesThisWeek: 0,
            lastUpdated: Date()
        )

        let entry = FitEntry(date: Date(), data: data)

        // Refresh every 15 minutes
        let nextUpdate = Calendar.current.date(byAdding: .minute, value: 15, to: Date())!
        let timeline = Timeline(entries: [entry], policy: .after(nextUpdate))

        completion(timeline)
    }
}

// MARK: - Timeline Entry

struct FitEntry: TimelineEntry {
    let date: Date
    let data: WidgetData
}

// MARK: - Widget Views

struct FitWidgetEntryView: View {
    var entry: Provider.Entry
    @Environment(\.widgetFamily) var family

    var body: some View {
        switch family {
        case .systemSmall:
            SmallWidgetView(data: entry.data)
        case .systemMedium:
            MediumWidgetView(data: entry.data)
        default:
            SmallWidgetView(data: entry.data)
        }
    }
}

// MARK: - Small Widget (single metric)

struct SmallWidgetView: View {
    let data: WidgetData

    var body: some View {
        VStack(spacing: 8) {
            if let goalType = data.workoutGoalType,
               let goalValue = data.workoutGoalValue,
               let current = data.workoutGoalCurrent {
                // Workout goal exists - show it
                workoutGoalView(type: goalType, current: current, goal: goalValue)
            } else if data.hasWeightGoal {
                // Only weight goal - show it
                weightGoalView
            } else {
                // No goals - show basic stats
                basicStatsView
            }
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    private func workoutGoalView(type: String, current: Int, goal: Int) -> some View {
        VStack(spacing: 4) {
            Image(systemName: "flame.fill")
                .font(.system(size: 24))
                .foregroundStyle(.orange)

            Text("\(current)/\(goal)")
                .font(.system(size: 32, weight: .bold, design: .rounded))

            Text(type == "minutes" ? "min/week" : "workouts")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
        }
    }

    private var weightGoalView: some View {
        VStack(spacing: 4) {
            Image(systemName: "scalemass.fill")
                .font(.system(size: 24))
                .foregroundStyle(.green)

            if let current = data.currentWeight, let goal = data.goalWeight {
                Text(String(format: "%.0f", current))
                    .font(.system(size: 32, weight: .bold, design: .rounded))

                HStack(spacing: 4) {
                    Text("→ \(String(format: "%.0f", goal))")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
                }
            }

            if let onTrack = data.isOnTrack {
                Text(onTrack ? "on track" : "off track")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(onTrack ? .green : .red)
            }
        }
    }

    private var basicStatsView: some View {
        VStack(spacing: 4) {
            Image(systemName: "figure.run")
                .font(.system(size: 24))
                .foregroundStyle(.blue)

            Text("\(data.workoutsThisWeek)")
                .font(.system(size: 32, weight: .bold, design: .rounded))

            Text("workouts")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)

            Text("\(data.minutesThisWeek) min")
                .font(.system(size: 11))
                .foregroundStyle(.tertiary)
        }
    }
}

// MARK: - Medium Widget (both metrics side by side)

struct MediumWidgetView: View {
    let data: WidgetData

    var hasWorkoutGoal: Bool {
        data.workoutGoalType != nil && data.workoutGoalValue != nil
    }

    var body: some View {
        HStack(spacing: 0) {
            // Left side: Workout goal or basic stats
            leftSide
                .frame(maxWidth: .infinity)

            // Divider
            Rectangle()
                .fill(.quaternary)
                .frame(width: 1)
                .padding(.vertical, 16)

            // Right side: Weight goal or basic stats
            rightSide
                .frame(maxWidth: .infinity)
        }
        .containerBackground(.fill.tertiary, for: .widget)
    }

    @ViewBuilder
    private var leftSide: some View {
        if let goalType = data.workoutGoalType,
           let goalValue = data.workoutGoalValue,
           let current = data.workoutGoalCurrent {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "flame.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.orange)
                    Text("WORKOUT")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Text("\(current)/\(goalValue)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))

                Text(goalType == "minutes" ? "min this week" : "this week")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                // Progress bar
                ProgressView(value: Double(current), total: Double(goalValue))
                    .tint(current >= goalValue ? .green : .orange)
                    .padding(.horizontal, 20)
            }
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "figure.run")
                        .font(.system(size: 14))
                        .foregroundStyle(.blue)
                    Text("ACTIVITY")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Text("\(data.workoutsThisWeek)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))

                Text("workouts")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Text("\(data.minutesThisWeek) min")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }

    @ViewBuilder
    private var rightSide: some View {
        if data.hasWeightGoal, let current = data.currentWeight, let goal = data.goalWeight {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "scalemass.fill")
                        .font(.system(size: 14))
                        .foregroundStyle(.green)
                    Text("WEIGHT")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(String(format: "%.0f", current))
                        .font(.system(size: 36, weight: .bold, design: .rounded))
                    Text("lbs")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.tertiary)
                }

                Text("→ \(String(format: "%.0f", goal)) lbs")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                if let onTrack = data.isOnTrack {
                    Text(onTrack ? "on track" : "off track")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(onTrack ? .green : .red)
                }
            }
        } else {
            VStack(spacing: 6) {
                HStack(spacing: 4) {
                    Image(systemName: "clock")
                        .font(.system(size: 14))
                        .foregroundStyle(.purple)
                    Text("TIME")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }

                Text("\(data.minutesThisWeek)")
                    .font(.system(size: 36, weight: .bold, design: .rounded))

                Text("minutes")
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)

                Text("this week")
                    .font(.system(size: 11))
                    .foregroundStyle(.tertiary)
            }
        }
    }
}

// MARK: - Widget Configuration

struct FitWidget: Widget {
    let kind: String = "FitWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: Provider()) { entry in
            FitWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Fit Progress")
        .description("Track your workout and weight goals.")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Previews

#Preview(as: .systemSmall) {
    FitWidget()
} timeline: {
    FitEntry(date: .now, data: .placeholder)
}

#Preview(as: .systemMedium) {
    FitWidget()
} timeline: {
    FitEntry(date: .now, data: .placeholder)
}
