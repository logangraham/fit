//
//  ProfileView.swift
//  Fit
//

import SwiftUI

struct ProfileView: View {
    @Environment(\.dismiss) private var dismiss
    @Bindable private var profile = UserProfile.shared

    @State private var showingBirthDatePicker = false
    @State private var showingGoalDatePicker = false

    // Local state for text fields
    @State private var heightFeet: String = ""
    @State private var heightInches: String = ""
    @State private var weightGoalText: String = ""
    @State private var weeklyChangeText: String = ""
    @State private var workoutGoalText: String = ""

    var body: some View {
        NavigationStack {
            Form {
                // MARK: - Settings
                Section {
                    Toggle("Use Metric Units", isOn: $profile.useMetricUnits)
                } header: {
                    Text("Settings")
                } footer: {
                    Text(profile.useMetricUnits
                        ? "Using kilograms and kilometers"
                        : "Using pounds and miles")
                }

                // MARK: - Personal Info
                Section {
                    Picker("Gender", selection: $profile.gender) {
                        ForEach(Gender.allCases, id: \.self) { gender in
                            Text(gender.displayName).tag(gender)
                        }
                    }

                    HStack {
                        Text("Birth Date")
                        Spacer()
                        if let date = profile.birthDate {
                            Text(date.formatted(.dateTime.month().day().year()))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Not set")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showingBirthDatePicker = true }

                    HStack {
                        Text("Height")
                        Spacer()
                        TextField("ft", text: $heightFeet)
                            .keyboardType(.numberPad)
                            .frame(width: 40)
                            .multilineTextAlignment(.trailing)
                        Text("'")
                        TextField("in", text: $heightInches)
                            .keyboardType(.numberPad)
                            .frame(width: 40)
                            .multilineTextAlignment(.trailing)
                        Text("\"")
                    }
                    .onChange(of: heightFeet) { updateHeight() }
                    .onChange(of: heightInches) { updateHeight() }
                } header: {
                    Text("Personal Info")
                } footer: {
                    Text("This helps your coach give personalized advice.")
                }

                // MARK: - Weight Goal
                Section {
                    HStack {
                        Text("Target Weight")
                        Spacer()
                        TextField("lbs", text: $weightGoalText)
                            .keyboardType(.decimalPad)
                            .frame(width: 80)
                            .multilineTextAlignment(.trailing)
                        Text("lbs")
                            .foregroundStyle(.secondary)
                    }
                    .onChange(of: weightGoalText) {
                        profile.weightGoal = Double(weightGoalText)
                    }

                    HStack {
                        Text("Target Date")
                        Spacer()
                        if let date = profile.weightGoalDate {
                            Text(date.formatted(.dateTime.month().day().year()))
                                .foregroundStyle(.secondary)
                        } else {
                            Text("Not set")
                                .foregroundStyle(.tertiary)
                        }
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { showingGoalDatePicker = true }

                    HStack {
                        Text("Weekly Change")
                        Spacer()
                        TextField("+/-", text: $weeklyChangeText)
                            .keyboardType(.numbersAndPunctuation)
                            .frame(width: 60)
                            .multilineTextAlignment(.trailing)
                        Text("lbs/wk")
                            .foregroundStyle(.secondary)
                    }
                    .onChange(of: weeklyChangeText) {
                        profile.weeklyWeightChangeGoal = Double(weeklyChangeText)
                    }
                } header: {
                    Text("Weight Goal")
                } footer: {
                    Text("Use positive numbers for gaining (e.g. +0.5), negative for losing (e.g. -1.0). Typical healthy gain is 0.5-1 lb/week.")
                }

                // MARK: - Workout Goal
                Section {
                    Picker("Goal Type", selection: $profile.workoutGoalType) {
                        ForEach(WorkoutGoalType.allCases, id: \.self) { type in
                            Text(type.displayName).tag(type)
                        }
                    }

                    HStack {
                        Text("Target")
                        Spacer()
                        TextField("0", text: $workoutGoalText)
                            .keyboardType(.numberPad)
                            .frame(width: 60)
                            .multilineTextAlignment(.trailing)
                        Text(profile.workoutGoalType.unit)
                            .foregroundStyle(.secondary)
                    }
                    .onChange(of: workoutGoalText) {
                        profile.workoutGoalValue = Int(workoutGoalText)
                    }
                } header: {
                    Text("Workout Goal")
                } footer: {
                    Text("Set a weekly workout target to stay consistent.")
                }

                // MARK: - Additional Info
                Section {
                    TextField("Anything else your coach should know...", text: $profile.additionalInfo, axis: .vertical)
                        .lineLimit(3...6)
                } header: {
                    Text("Additional Info")
                } footer: {
                    Text("Injuries, preferences, equipment access, dietary restrictions, etc.")
                }

                // MARK: - Clear Goals
                Section {
                    Button("Clear Weight Goal", role: .destructive) {
                        profile.weightGoal = nil
                        profile.weightGoalDate = nil
                        profile.weeklyWeightChangeGoal = nil
                        weightGoalText = ""
                        weeklyChangeText = ""
                    }
                    .disabled(profile.weightGoal == nil)

                    Button("Clear Workout Goal", role: .destructive) {
                        profile.workoutGoalValue = nil
                        workoutGoalText = ""
                    }
                    .disabled(profile.workoutGoalValue == nil)
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showingBirthDatePicker) {
                DatePickerSheet(
                    title: "Birth Date",
                    date: Binding(
                        get: { profile.birthDate ?? Calendar.current.date(byAdding: .year, value: -25, to: Date())! },
                        set: { profile.birthDate = $0 }
                    ),
                    displayedComponents: .date
                )
            }
            .sheet(isPresented: $showingGoalDatePicker) {
                DatePickerSheet(
                    title: "Goal Date",
                    date: Binding(
                        get: { profile.weightGoalDate ?? Calendar.current.date(byAdding: .month, value: 6, to: Date())! },
                        set: { profile.weightGoalDate = $0 }
                    ),
                    displayedComponents: .date,
                    minDate: Date()
                )
            }
            .onAppear {
                loadCurrentValues()
            }
        }
    }

    private func loadCurrentValues() {
        if let inches = profile.heightInches {
            heightFeet = String(Int(inches) / 12)
            heightInches = String(Int(inches) % 12)
        }
        if let goal = profile.weightGoal {
            weightGoalText = String(format: "%.0f", goal)
        }
        if let change = profile.weeklyWeightChangeGoal {
            weeklyChangeText = String(format: "%.1f", change)
        }
        if let value = profile.workoutGoalValue {
            workoutGoalText = String(value)
        }
    }

    private func updateHeight() {
        let feet = Int(heightFeet) ?? 0
        let inches = Int(heightInches) ?? 0
        if feet > 0 || inches > 0 {
            profile.heightInches = Double(feet * 12 + inches)
        } else {
            profile.heightInches = nil
        }
    }
}

// MARK: - Date Picker Sheet

struct DatePickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @Binding var date: Date
    var displayedComponents: DatePickerComponents = .date
    var minDate: Date? = nil

    var body: some View {
        NavigationStack {
            VStack {
                if let minDate = minDate {
                    DatePicker(title, selection: $date, in: minDate..., displayedComponents: displayedComponents)
                        .datePickerStyle(.graphical)
                        .padding()
                } else {
                    DatePicker(title, selection: $date, displayedComponents: displayedComponents)
                        .datePickerStyle(.graphical)
                        .padding()
                }
                Spacer()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

#Preview {
    ProfileView()
}
