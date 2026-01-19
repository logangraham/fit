//
//  WorkoutParser.swift
//  Fit
//

import Foundation

// MARK: - Parsed Entry (unified response)

enum ParsedEntryType: String, Codable {
    case workout
    case weight
}

struct ParsedEntry: Codable {
    let type: ParsedEntryType
    let workout: ParsedWorkout?
    let weight: ParsedWeight?
}

struct ParsedExerciseBlock: Codable {
    let durationMinutes: Int    // how long this block took
    let classification: String  // cardio, functional, weights, stretching, other
    let exercises: [ParsedExercise]
}

struct ParsedWorkout: Codable {
    let title: String?          // Short, descriptive title for the workout
    let date: String?           // ISO date string or relative like "yesterday"
    let durationMinutes: Int?   // total workout duration
    let notes: String?          // user notes (Rx, scaled, felt good, etc.)
    let workoutType: String?    // strength, amrap, forTime, emom, rft, tabata, endurance
    let classification: String? // cardio, functional, weights (auto-classified if not provided) - legacy, used as default for single-block workouts
    let timeCap: Int?           // seconds (for AMRAP, EMOM)
    let score: String?          // "4+12" for AMRAP, "8:35" for time, etc.
    let distance: Double?       // miles (for endurance workouts)
    let activityName: String?   // "Running", "Cycling", "Snowshoeing", etc.
    let blocks: [ParsedExerciseBlock]? // exercise blocks with duration and category
    let exercises: [ParsedExercise]?   // legacy: direct exercises (for backwards compat)
}

struct ParsedWeight: Codable {
    let date: String?
    let weight: Double          // in lbs
    let notes: String?
}

struct ParsedExercise: Codable {
    let name: String
    let sets: [SetEntry]
}

@MainActor
class WorkoutParser {
    private let api = APIClient.shared

    private var systemPrompt: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        let today = formatter.string(from: Date())
        let yesterday = formatter.string(from: Calendar.current.date(byAdding: .day, value: -1, to: Date())!)

        return """
            You parse fitness entries into JSON. This can be either a WORKOUT or a BODY WEIGHT entry.
            Return ONLY valid JSON, no markdown or code blocks.

            Today's date is \(today).

            First, determine the type of entry:
            - If the input mentions body weight, scale weight, weighed in, etc. -> type: "weight"
            - If the input mentions exercises, workout, training, etc. -> type: "workout"

            For WEIGHT entries, return:
            {"type": "weight", "weight": {"date": "YYYY-MM-DD or null", "weight": N, "notes": "string or null"}}

            For WORKOUT entries, return:
            {"type": "workout", "workout": {"title": "string", "date": "YYYY-MM-DD or null", "durationMinutes": N or null, "notes": "string or null", "workoutType": "string", "timeCap": N or null, "score": "string or null", "distance": N or null, "activityName": "string or null", "blocks": [{"durationMinutes": N, "classification": "string", "exercises": [{"name": "Exercise Name", "sets": [{"reps": N, "weight": N}, ...]}]}]}}

            Exercise Blocks:
            - Workouts are organized into "blocks" - groups of exercises with a duration and category
            - Each block has: durationMinutes (how long that part took), classification (category), exercises (list)
            - This allows mixed workouts (e.g., 20 min weights, 15 min cardio, 10 min stretching)
            - For simple single-category workouts, use one block with the full duration
            - The total durationMinutes of all blocks should roughly equal the workout's durationMinutes

            Title Guidelines:
            - Create a short, descriptive title (2-5 words) that captures the essence of the workout
            - For strength workouts: use primary exercise names (e.g., "Squat & Bench Day", "Upper Body Push")
            - For cardio: use the activity (e.g., "Morning Run", "Long Bike Ride")
            - For CrossFit/functional: use workout name if mentioned or describe the type (e.g., "Cindy", "AMRAP Chipper")
            - For mixed workouts: summarize the focus (e.g., "Full Body Circuit", "Leg Day")

            Workout Types:
            - "normal" - general workout (default) - use for strength training, cardio sessions, stretching, or any workout that doesn't fit the other types
            - "amrap" - As Many Rounds As Possible within a time cap
            - "forTime" - complete workout as fast as possible
            - "emom" - Every Minute On the Minute

            Workout Classifications (should be specified based on content):
            - "cardio" - running, cycling, swimming, rowing, hiking, endurance activities
            - "functional" - CrossFit WODs, AMRAP, EMOM, circuit training, mixed movements (default)
            - "weights" - strength training, powerlifting, bodybuilding, isolated lifts
            - "stretching" - stretching, yoga, mobility work, recovery routines
            - "other" - activities that don't fit above categories

            Exercise Set Structure:
            Each exercise can have sets with any combination of: reps, weight, duration (seconds), distance (miles)
            - For strength: use reps and weight (e.g., {"reps": 5, "weight": 225})
            - For cardio/endurance: use duration and/or distance (e.g., {"duration": 1200, "distance": 2.0})
            - For mixed: can combine any fields (e.g., {"reps": 10, "duration": 60} for 10 reps in 60 seconds)

            Rules:
            - If user mentions a date (yesterday, monday, 12/25, etc), convert to YYYY-MM-DD format
            - If no date mentioned, set date to null
            - For workouts: extract duration, notes, workout type, time cap, score as applicable
            - For cardio activities (running, cycling, etc): create an exercise with the activity name and use duration/distance in the set
            - For weight: extract weight in lbs (convert from kg if mentioned: 1kg = 2.2lbs)
            - Extract any notes or comments
            - For strength exercises, expand "5x5" into 5 separate sets with same reps/weight
            - For CrossFit metcons, create one set per exercise with the prescribed reps
            - Capitalize exercise names properly
            - weights in lbs, distance in miles, duration in seconds for sets
            - Convert km to miles: 1 km = 0.621371 miles

            Examples:
            "185 lbs" -> {"type": "weight", "weight": {"date": null, "weight": 185, "notes": null}}
            "weighed in at 182.5 this morning" -> {"type": "weight", "weight": {"date": "\(today)", "weight": 182.5, "notes": null}}
            "yesterday 180 lbs, feeling lean" -> {"type": "weight", "weight": {"date": "\(yesterday)", "weight": 180, "notes": "feeling lean"}}
            "squats 5x5 225, 45 min" -> {"type": "workout", "workout": {"title": "Heavy Squats", "workoutType": "normal", "durationMinutes": 45, "blocks": [{"durationMinutes": 45, "classification": "weights", "exercises": [{"name": "Squats", "sets": [{"reps": 5, "weight": 225}, ...5 sets]}]}]}}
            "20 min AMRAP: 5 pullups, 10 pushups. Got 6+5" -> {"type": "workout", "workout": {"title": "Bodyweight AMRAP", "workoutType": "amrap", "timeCap": 1200, "score": "6+5", "durationMinutes": 20, "blocks": [{"durationMinutes": 20, "classification": "functional", "exercises": [...]}]}}
            "ran 5 miles in 42 minutes" -> {"type": "workout", "workout": {"title": "5 Mile Run", "workoutType": "normal", "durationMinutes": 42, "blocks": [{"durationMinutes": 42, "classification": "cardio", "exercises": [{"name": "Running", "sets": [{"duration": 2520, "distance": 5}]}]}]}}
            "2 hour bike ride, 28 miles" -> {"type": "workout", "workout": {"title": "Long Bike Ride", "workoutType": "normal", "durationMinutes": 120, "blocks": [{"durationMinutes": 120, "classification": "cardio", "exercises": [{"name": "Cycling", "sets": [{"duration": 7200, "distance": 28}]}]}]}}
            "stretching 8 minutes" -> {"type": "workout", "workout": {"title": "Stretching", "workoutType": "normal", "durationMinutes": 8, "blocks": [{"durationMinutes": 8, "classification": "stretching", "exercises": [{"name": "Stretching", "sets": [{"duration": 480}]}]}]}}
            "orange theory: 20 min running, 20 min rowing, 20 min weights" -> {"type": "workout", "workout": {"title": "Orange Theory", "workoutType": "normal", "durationMinutes": 60, "blocks": [{"durationMinutes": 20, "classification": "cardio", "exercises": [{"name": "Running", "sets": [{"duration": 1200}]}]}, {"durationMinutes": 20, "classification": "cardio", "exercises": [{"name": "Rowing", "sets": [{"duration": 1200}]}]}, {"durationMinutes": 20, "classification": "weights", "exercises": [{"name": "Weights", "sets": [{"duration": 1200}]}]}]}}
            "45 min: 30 min weights (squats, bench), 15 min stretching" -> {"type": "workout", "workout": {"title": "Weights & Stretching", "workoutType": "normal", "durationMinutes": 45, "blocks": [{"durationMinutes": 30, "classification": "weights", "exercises": [{"name": "Squats", "sets": [...]}, {"name": "Bench Press", "sets": [...]}]}, {"durationMinutes": 15, "classification": "stretching", "exercises": [{"name": "Stretching", "sets": [{"duration": 900}]}]}]}}
            """
    }

    func parse(_ input: String) async throws -> ParsedEntry {
        let response = try await api.complete(
            prompt: input,
            system: systemPrompt
        )

        return try decodeResponse(response)
    }

    func parse(imageData: Data, mediaType: String, context: String) async throws -> ParsedEntry {
        let prompt = context.isEmpty
            ? "Parse the fitness entry shown in this image. It could be a workout or a body weight measurement."
            : context

        let response = try await api.completeWithImage(
            prompt: prompt,
            system: systemPrompt,
            imageData: imageData,
            mediaType: mediaType
        )

        return try decodeResponse(response)
    }

    private func decodeResponse(_ response: String) throws -> ParsedEntry {
        // Clean up response in case it has markdown code blocks
        let cleaned = response
            .replacingOccurrences(of: "```json", with: "")
            .replacingOccurrences(of: "```", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard let data = cleaned.data(using: .utf8) else {
            throw ParserError.invalidJSON
        }

        do {
            return try JSONDecoder().decode(ParsedEntry.self, from: data)
        } catch {
            throw ParserError.decodingFailed(error.localizedDescription)
        }
    }

    func parseDate(_ dateString: String?) -> Date {
        guard let dateString = dateString else { return Date() }

        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"

        return formatter.date(from: dateString) ?? Date()
    }
}

enum ParserError: LocalizedError {
    case invalidJSON
    case decodingFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidJSON:
            return "Invalid JSON response"
        case .decodingFailed(let reason):
            return "Failed to decode: \(reason)"
        }
    }
}
