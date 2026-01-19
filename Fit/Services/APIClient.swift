//
//  APIClient.swift
//  Fit
//

import Foundation

@MainActor
final class APIClient: Sendable {
    static let shared = APIClient()

    private let apiKeyKey = "claudeAPIKey"

    var apiKey: String {
        get { UserDefaults.standard.string(forKey: apiKeyKey) ?? "" }
        set { UserDefaults.standard.set(newValue, forKey: apiKeyKey) }
    }

    var hasAPIKey: Bool {
        !apiKey.isEmpty
    }

    private init() {}

    /// Generate a short inspirational quote for a workout using Haiku
    func generateWorkoutQuote(for workout: Workout) async throws -> String {
        guard hasAPIKey else {
            throw APIError.noAPIKey
        }

        // Build workout description
        var description = ""
        for exercise in workout.allExercises {
            let setsSummary = exercise.sets.isEmpty ? "" : " (\(exercise.sets.count) sets)"
            description += "- \(exercise.name)\(setsSummary)\n"
        }
        if let duration = workout.durationMinutes {
            description += "Duration: \(duration) minutes\n"
        }
        if let score = workout.score, !score.isEmpty {
            description += "Score: \(score)\n"
        }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": "claude-haiku-4-5",
            "max_tokens": 100,
            "system": """
                Select a real quote that resonates with the specific workout described. The quote should connect thematically - strength training might evoke quotes about power or persistence, running about journeys or endurance, etc.

                Draw from figures with historical weight: ancient philosophers, medieval figures, Renaissance thinkers, Enlightenment minds, great statesmen, literary giants, modern artists, scientists, erudite quippers. Clever, reflective, weighty - not generic motivational fluff.

                CRITICAL: Return ONLY the quote in this EXACT format, nothing else:
                "Quote text here" - Speaker Name

                No preamble. No explanation. No markdown. Just the quote in quotes, a dash, and the name.
                """,
            "messages": [
                ["role": "user", "content": description]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw APIError.invalidResponse
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let content = json?["content"] as? [[String: Any]],
              let firstBlock = content.first,
              let text = firstBlock["text"] as? String else {
            throw APIError.parseError
        }

        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func complete(prompt: String, system: String) async throws -> String {
        guard hasAPIKey else {
            throw APIError.noAPIKey
        }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": "claude-sonnet-4-5",
            "max_tokens": 1024,
            "system": system,
            "messages": [
                ["role": "user", "content": prompt]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.httpError(statusCode: httpResponse.statusCode, body: errorBody)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let content = json?["content"] as? [[String: Any]],
              let firstBlock = content.first,
              let text = firstBlock["text"] as? String else {
            throw APIError.parseError
        }

        return text
    }

    func completeWithImage(prompt: String, system: String, imageData: Data, mediaType: String) async throws -> String {
        guard hasAPIKey else {
            throw APIError.noAPIKey
        }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let base64Image = imageData.base64EncodedString()

        var contentArray: [[String: Any]] = [
            [
                "type": "image",
                "source": [
                    "type": "base64",
                    "media_type": mediaType,
                    "data": base64Image
                ]
            ]
        ]

        if !prompt.isEmpty {
            contentArray.append([
                "type": "text",
                "text": prompt
            ])
        }

        let body: [String: Any] = [
            "model": "claude-sonnet-4-5",
            "max_tokens": 1024,
            "system": system,
            "messages": [
                ["role": "user", "content": contentArray]
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.httpError(statusCode: httpResponse.statusCode, body: errorBody)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let content = json?["content"] as? [[String: Any]],
              let firstBlock = content.first,
              let text = firstBlock["text"] as? String else {
            throw APIError.parseError
        }

        return text
    }
}

// MARK: - Coach Reflection

extension APIClient {

    /// Request a coach reflection for a newly logged workout
    func requestCoachReflection(
        workout: Workout,
        allWorkouts: [Workout],
        weightEntries: [WeightEntry]
    ) async throws -> String {
        let context = buildCoachingContext(
            currentWorkout: workout,
            allWorkouts: allWorkouts,
            weightEntries: weightEntries
        )

        let system = """
        You are an expert fitness coach providing brief feedback on workouts.

        FORMAT:
        - 2 sentences maximum. Be concise.
        - First sentence: Your opinion (good job, solid work, needs improvement) OR your single most important observation/advice.
        - Second sentence (optional): One specific data point or actionable suggestion.
        - Do NOT use markdown formatting (no asterisks, no bold, no italic).
        - Write in plain text only.

        STYLE:
        - Talk like a knowledgeable friend, direct and honest
        - Reference specific numbers when relevant (weights, frequency, trends)
        - Don't be generic - be specific to what you see in their data
        - Don't be cheesy or over-the-top positive

        You have access to their complete workout history - use it to give personalized feedback.
        """

        let prompt = """
        Here's my workout history and the workout I just logged. Give me your take.

        \(context)
        """

        return try await complete(prompt: prompt, system: system)
    }

    /// Chat with the coach - conversational interface with full context (streaming)
    func streamChatWithCoach(
        message: String,
        conversationHistory: ArraySlice<ChatMessage>,
        allWorkouts: [Workout],
        weightEntries: [WeightEntry]
    ) -> AsyncThrowingStream<String, Error> {
        let context = buildChatContext(allWorkouts: allWorkouts, weightEntries: weightEntries)

        let system = """
        You are an expert fitness coach. You have access to the client's workout history.

        CONTEXT:
        \(context)

        RULES:
        - Be SHORT. 1-3 sentences max for most responses.
        - No fluff, no preamble, no "Great question!" - just answer.
        - Reference their actual data when relevant (specific numbers, dates, exercises).
        - If they ask for a workout, list exercises with sets/reps/weight. Keep it brief.
        - Talk like a direct, no-BS coach.

        FORMATTING:
        Use markdown freely - **bold** for emphasis, *italic* for exercise names or subtle emphasis, and [links](url) when referencing resources. The chat interface renders markdown.
        """

        // Build conversation messages for the API
        var messages: [[String: String]] = []

        // Add conversation history
        for msg in conversationHistory {
            messages.append([
                "role": msg.role == .user ? "user" : "assistant",
                "content": msg.content
            ])
        }

        // Add current message
        messages.append(["role": "user", "content": message])

        return streamChat(messages: messages, system: system)
    }

    /// Chat with the coach - conversational interface with full context (non-streaming)
    func chatWithCoach(
        message: String,
        conversationHistory: ArraySlice<ChatMessage>,
        allWorkouts: [Workout],
        weightEntries: [WeightEntry]
    ) async throws -> String {
        let context = buildChatContext(allWorkouts: allWorkouts, weightEntries: weightEntries)

        let system = """
        You are an expert fitness coach. You have access to the client's workout history.

        CONTEXT:
        \(context)

        RULES:
        - Be SHORT. 1-3 sentences max for most responses.
        - No fluff, no preamble, no "Great question!" - just answer.
        - Reference their actual data when relevant (specific numbers, dates, exercises).
        - If they ask for a workout, list exercises with sets/reps/weight. Keep it brief.
        - Talk like a direct, no-BS coach.

        FORMATTING:
        Use markdown freely - **bold** for emphasis, *italic* for exercise names or subtle emphasis, and [links](url) when referencing resources. The chat interface renders markdown.
        """

        // Build conversation messages for the API
        var messages: [[String: String]] = []

        // Add conversation history
        for msg in conversationHistory {
            messages.append([
                "role": msg.role == .user ? "user" : "assistant",
                "content": msg.content
            ])
        }

        // Add current message
        messages.append(["role": "user", "content": message])

        return try await completeChat(messages: messages, system: system)
    }

    /// Complete a chat with multiple messages (non-streaming)
    private func completeChat(messages: [[String: String]], system: String) async throws -> String {
        guard hasAPIKey else {
            throw APIError.noAPIKey
        }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body: [String: Any] = [
            "model": "claude-sonnet-4-5",
            "max_tokens": 1024,
            "system": system,
            "messages": messages
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw APIError.invalidResponse
        }

        guard httpResponse.statusCode == 200 else {
            let errorBody = String(data: data, encoding: .utf8) ?? "Unknown error"
            throw APIError.httpError(statusCode: httpResponse.statusCode, body: errorBody)
        }

        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        guard let content = json?["content"] as? [[String: Any]],
              let firstContent = content.first,
              let text = firstContent["text"] as? String else {
            throw APIError.parseError
        }

        return text
    }

    /// Stream a chat response, yielding text chunks as they arrive
    func streamChat(messages: [[String: String]], system: String) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    guard hasAPIKey else {
                        continuation.finish(throwing: APIError.noAPIKey)
                        return
                    }

                    let url = URL(string: "https://api.anthropic.com/v1/messages")!
                    var request = URLRequest(url: url)
                    request.httpMethod = "POST"
                    request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
                    request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

                    let body: [String: Any] = [
                        "model": "claude-sonnet-4-5",
                        "max_tokens": 1024,
                        "stream": true,
                        "system": system,
                        "messages": messages
                    ]

                    request.httpBody = try JSONSerialization.data(withJSONObject: body)

                    let (bytes, response) = try await URLSession.shared.bytes(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        continuation.finish(throwing: APIError.invalidResponse)
                        return
                    }

                    guard httpResponse.statusCode == 200 else {
                        continuation.finish(throwing: APIError.httpError(statusCode: httpResponse.statusCode, body: "Stream error"))
                        return
                    }

                    // Parse SSE events
                    var dataBuffer = ""
                    for try await line in bytes.lines {
                        if line.hasPrefix("data: ") {
                            dataBuffer = String(line.dropFirst(6))

                            // Parse the JSON data
                            if let data = dataBuffer.data(using: .utf8),
                               let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {

                                // Check for text_delta events
                                if let delta = json["delta"] as? [String: Any],
                                   let text = delta["text"] as? String {
                                    continuation.yield(text)
                                }

                                // Check for errors
                                if let errorInfo = json["error"] as? [String: Any],
                                   let message = errorInfo["message"] as? String {
                                    continuation.finish(throwing: APIError.httpError(statusCode: 0, body: message))
                                    return
                                }

                                // Check for message_stop
                                if json["type"] as? String == "message_stop" {
                                    continuation.finish()
                                    return
                                }
                            }
                        }
                    }

                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    /// Build context for chat (similar to coaching context but without highlighting a specific workout)
    private func buildChatContext(
        allWorkouts: [Workout],
        weightEntries: [WeightEntry]
    ) -> String {
        var context = ""
        let calendar = Calendar.current
        let now = Date()

        // Add profile context first (personal info, goals)
        let profileContext = UserProfile.shared.buildProfileContext()
        if !profileContext.isEmpty {
            context += "CLIENT PROFILE:\n"
            context += profileContext
            context += "\n"
        }

        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now

        let workoutsThisWeek = allWorkouts.filter { $0.date >= sevenDaysAgo }
        let workoutsThisMonth = allWorkouts.filter { $0.date >= thirtyDaysAgo }
        let minutesThisWeek = workoutsThisWeek.compactMap { $0.durationMinutes }.reduce(0, +)

        context += "TODAY: \(formatDate(now))\n"
        context += "Workouts this week: \(workoutsThisWeek.count)\n"
        context += "Minutes this week: \(minutesThisWeek)\n"
        context += "Workouts this month: \(workoutsThisMonth.count)\n"
        context += "Total workouts: \(allWorkouts.count)\n"

        if let latestWeight = weightEntries.first {
            context += "Body weight: \(String(format: "%.1f", latestWeight.weight)) lbs\n"
        }

        // Add HealthKit data if available
        let healthContext = HealthKitManager.shared.buildHealthContext()
        if !healthContext.isEmpty {
            context += "\nHEALTH DATA:\n"
            context += healthContext
        }

        context += "\nRECENT WORKOUTS:\n"
        for workout in allWorkouts.prefix(20) {
            context += formatWorkout(workout, highlight: false)
        }

        let prs = PRTracker.exercisePRs(from: allWorkouts)
        if !prs.isEmpty {
            context += "\nPERSONAL RECORDS:\n"
            for (exercise, weight) in prs.sorted(by: { $0.key < $1.key }).prefix(15) {
                context += "- \(exercise.capitalized): \(Int(weight)) lbs\n"
            }
        }

        return context
    }

    /// Build a string representation of workout history + metadata for coaching context
    private func buildCoachingContext(
        currentWorkout: Workout,
        allWorkouts: [Workout],
        weightEntries: [WeightEntry]
    ) -> String {
        var context = ""
        let calendar = Calendar.current
        let now = Date()

        // MARK: - Client Profile (personal info, goals)
        let profileContext = UserProfile.shared.buildProfileContext()
        if !profileContext.isEmpty {
            context += "=== CLIENT PROFILE ===\n"
            context += profileContext
            context += "\n"
        }

        // MARK: - Current Stats
        let sevenDaysAgo = calendar.date(byAdding: .day, value: -7, to: now) ?? now
        let thirtyDaysAgo = calendar.date(byAdding: .day, value: -30, to: now) ?? now

        let workoutsThisWeek = allWorkouts.filter { $0.date >= sevenDaysAgo }
        let workoutsThisMonth = allWorkouts.filter { $0.date >= thirtyDaysAgo }
        let minutesThisWeek = workoutsThisWeek.compactMap { $0.durationMinutes }.reduce(0, +)

        context += "=== CURRENT STATS ===\n"
        context += "Today: \(formatDate(now))\n"
        context += "Workouts this week: \(workoutsThisWeek.count)\n"
        context += "Minutes this week: \(minutesThisWeek)\n"
        context += "Workouts this month: \(workoutsThisMonth.count)\n"
        context += "Total workouts logged: \(allWorkouts.count)\n"

        // Body weight
        if let latestWeight = weightEntries.first {
            context += "Current body weight: \(String(format: "%.1f", latestWeight.weight)) lbs (as of \(formatDate(latestWeight.date)))\n"
        }

        // Add HealthKit data if available
        let healthContext = HealthKitManager.shared.buildHealthContext()
        if !healthContext.isEmpty {
            context += "\n=== HEALTH DATA ===\n"
            context += healthContext
        }

        context += "\n"

        // MARK: - Current Workout (the one just logged)
        context += "=== WORKOUT JUST LOGGED ===\n"
        context += formatWorkout(currentWorkout, highlight: true)
        context += "\n"

        // MARK: - Recent Workout History (last 30 days, excluding current)
        let recentWorkouts = allWorkouts
            .filter { $0.id != currentWorkout.id && $0.date >= thirtyDaysAgo }
            .sorted { $0.date > $1.date }

        if !recentWorkouts.isEmpty {
            context += "=== RECENT WORKOUTS (Last 30 Days) ===\n"
            for workout in recentWorkouts.prefix(15) {
                context += formatWorkout(workout, highlight: false)
            }
            if recentWorkouts.count > 15 {
                context += "... and \(recentWorkouts.count - 15) more workouts this month\n"
            }
            context += "\n"
        }

        // MARK: - Exercise PRs
        let prs = PRTracker.exercisePRs(from: allWorkouts)
        if !prs.isEmpty {
            context += "=== PERSONAL RECORDS ===\n"
            let sortedPRs = prs.sorted { $0.key < $1.key }
            for (exercise, weight) in sortedPRs.prefix(20) {
                context += "- \(exercise.capitalized): \(Int(weight)) lbs\n"
            }
            context += "\n"
        }

        // MARK: - Weight History (last 5 entries)
        if weightEntries.count > 1 {
            context += "=== RECENT BODY WEIGHT ===\n"
            for entry in weightEntries.prefix(5) {
                context += "- \(formatDate(entry.date)): \(String(format: "%.1f", entry.weight)) lbs\n"
            }
            context += "\n"
        }

        return context
    }

    private func formatWorkout(_ workout: Workout, highlight: Bool) -> String {
        var result = ""
        let prefix = highlight ? ">>> " : "- "

        result += "\(prefix)\(formatDate(workout.date)): \(workout.title.isEmpty ? "Workout" : workout.title)"

        if let duration = workout.durationMinutes {
            result += " (\(duration) min)"
        }

        if let classification = workout.classification {
            result += " [\(classification.displayName)]"
        }

        result += "\n"

        // Exercises
        for exercise in workout.allExercises {
            let setsSummary = formatExerciseSets(exercise)
            result += "    • \(exercise.name): \(setsSummary)\n"
        }

        // Notes
        if !workout.notes.isEmpty {
            result += "    Notes: \(workout.notes)\n"
        }

        // Score for special workout types
        if let score = workout.score, !score.isEmpty {
            result += "    Score: \(score) (\(workout.workoutType.displayName))\n"
        }

        // Distance for cardio
        if let distance = workout.distance {
            result += "    Distance: \(String(format: "%.2f", distance)) miles\n"
        }

        return result
    }

    private func formatExerciseSets(_ exercise: Exercise) -> String {
        let sets = exercise.sets
        guard !sets.isEmpty else { return "performed" }

        // Group similar sets
        var setSummaries: [String] = []

        // Check if all sets are similar (same reps and weight)
        let uniquePatterns = Set(sets.map { "\($0.reps ?? 0)-\($0.weight ?? 0)" })

        if uniquePatterns.count == 1, let first = sets.first {
            // All sets the same - show as "5x5 @ 225 lbs"
            let count = sets.count
            if let reps = first.reps, let weight = first.weight, weight > 0 {
                return "\(count)x\(reps) @ \(Int(weight)) lbs"
            } else if let reps = first.reps {
                return "\(count)x\(reps)"
            } else if let duration = first.duration {
                return "\(count)x\(duration)s"
            }
        }

        // Different sets - summarize each
        for set in sets {
            var parts: [String] = []
            if let reps = set.reps {
                parts.append("\(reps) reps")
            }
            if let weight = set.weight, weight > 0 {
                parts.append("@ \(Int(weight)) lbs")
            }
            if let duration = set.duration {
                parts.append("\(duration)s")
            }
            if let distance = set.distance {
                parts.append("\(String(format: "%.2f", distance)) mi")
            }
            if !parts.isEmpty {
                setSummaries.append(parts.joined(separator: " "))
            }
        }

        if setSummaries.isEmpty {
            return "\(sets.count) sets"
        }

        return setSummaries.joined(separator: ", ")
    }

    private func formatDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MMM d, yyyy"
        return formatter.string(from: date)
    }
}

enum APIError: LocalizedError {
    case noAPIKey
    case invalidResponse
    case httpError(statusCode: Int, body: String)
    case parseError

    var errorDescription: String? {
        switch self {
        case .noAPIKey:
            return "No API key configured"
        case .invalidResponse:
            return "Invalid response from server"
        case .httpError(let code, let body):
            return "HTTP \(code): \(body)"
        case .parseError:
            return "Failed to parse response"
        }
    }
}
