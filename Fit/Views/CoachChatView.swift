//
//  CoachChatView.swift
//  Fit
//

import SwiftUI
import SwiftData

// Chat message model
struct ChatMessage: Identifiable, Equatable {
    let id = UUID()
    let role: Role
    var content: String
    let timestamp: Date

    enum Role {
        case user
        case coach
    }
}

struct CoachChatView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Workout.date, order: .reverse) private var workouts: [Workout]
    @Query(sort: \WeightEntry.date, order: .reverse) private var weightEntries: [WeightEntry]

    @State private var messages: [ChatMessage] = []
    @State private var inputText = ""
    @State private var isLoading = false
    @FocusState private var isInputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Messages
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 16) {
                            if messages.isEmpty {
                                emptyState
                                    .padding(.top, 60)
                            } else {
                                ForEach(messages) { message in
                                    // Hide empty coach messages (still streaming)
                                    if !(message.role == .coach && message.content.isEmpty) {
                                        MessageBubble(message: message)
                                            .id(message.id)
                                    }
                                }

                                // Show typing indicator while loading OR while coach message is empty
                                if isLoading || (messages.last?.role == .coach && messages.last?.content.isEmpty == true) {
                                    HStack {
                                        TypingIndicator()
                                        Spacer()
                                    }
                                    .padding(.horizontal)
                                    .id("loading")
                                }
                            }
                        }
                        .padding()
                    }
                    .onChange(of: messages.count) {
                        scrollToBottom(proxy: proxy)
                    }
                    .onChange(of: messages.last?.content) {
                        scrollToBottom(proxy: proxy)
                    }
                    .onChange(of: isLoading) {
                        if isLoading {
                            scrollToBottom(proxy: proxy)
                        }
                    }
                }

                // Input bar
                inputBar
            }
            .navigationTitle("Coach")
            .navigationBarTitleDisplayMode(.inline)
            .onTapGesture {
                isInputFocused = false
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundStyle(.blue.opacity(0.6))

            Text("Ask your coach anything")
                .font(.title2)
                .fontWeight(.semibold)

            Text("Your coach has access to all your workout history and can help with training advice, progress analysis, and workout suggestions.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            VStack(alignment: .leading, spacing: 12) {
                SuggestionButton(text: "What should I do today?") {
                    sendMessage("What should I do today?")
                }
                SuggestionButton(text: "How's my progress lately?") {
                    sendMessage("How's my progress lately?")
                }
                SuggestionButton(text: "Am I training enough?") {
                    sendMessage("Am I training enough?")
                }
            }
            .padding(.top, 8)
        }
    }

    private var inputBar: some View {
        HStack(spacing: 12) {
            TextField("Ask your coach...", text: $inputText, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...5)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: CornerRadius.large)
                        .fill(Color(.systemGray6))
                )
                .focused($isInputFocused)
                .onSubmit {
                    if !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        sendMessage(inputText)
                    }
                }

            Button {
                sendMessage(inputText)
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? .gray : .blue)
            }
            .disabled(inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || isLoading)
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func scrollToBottom(proxy: ScrollViewProxy) {
        withAnimation {
            // If last message is empty (streaming), scroll to typing indicator
            if messages.last?.role == .coach && messages.last?.content.isEmpty == true {
                proxy.scrollTo("loading", anchor: .bottom)
            } else if let lastId = messages.last?.id {
                proxy.scrollTo(lastId, anchor: .bottom)
            }
        }
    }

    private func sendMessage(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Add user message
        let userMessage = ChatMessage(role: .user, content: trimmed, timestamp: Date())
        messages.append(userMessage)
        inputText = ""
        isInputFocused = false

        // Create coach message placeholder and start streaming
        isLoading = true
        let coachMessage = ChatMessage(role: .coach, content: "", timestamp: Date())
        messages.append(coachMessage)
        let coachMessageIndex = messages.count - 1

        Task {
            do {
                let stream = await APIClient.shared.streamChatWithCoach(
                    message: trimmed,
                    conversationHistory: messages.dropLast(2), // Exclude user message we just added and coach placeholder
                    allWorkouts: workouts,
                    weightEntries: Array(weightEntries)
                )

                // Hide loading indicator once streaming starts
                await MainActor.run {
                    isLoading = false
                }

                for try await chunk in stream {
                    await MainActor.run {
                        messages[coachMessageIndex].content += chunk
                    }
                }
            } catch {
                await MainActor.run {
                    messages[coachMessageIndex].content = "Sorry, I couldn't process that. Please try again."
                    isLoading = false
                }
            }
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let message: ChatMessage
    @Environment(\.openURL) private var openURL

    private var renderedContent: AttributedString {
        // Try to parse as markdown, fall back to plain text
        if let attributed = try? AttributedString(markdown: message.content, options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
            return attributed
        }
        return AttributedString(message.content)
    }

    var body: some View {
        HStack {
            if message.role == .user {
                Spacer(minLength: 60)
            }

            VStack(alignment: message.role == .user ? .trailing : .leading, spacing: 4) {
                Text(renderedContent)
                    .font(.body)
                    .foregroundStyle(message.role == .user ? .white : .primary)
                    .tint(message.role == .user ? .white : .blue)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        RoundedRectangle(cornerRadius: CornerRadius.large)
                            .fill(message.role == .user ? Color.blue : Color(.systemGray5))
                    )

                Text(message.timestamp, style: .time)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }

            if message.role == .coach {
                Spacer(minLength: 60)
            }
        }
    }
}

// MARK: - Typing Indicator

struct TypingIndicator: View {
    @State private var animationPhase = 0

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3) { index in
                Circle()
                    .fill(Color.gray)
                    .frame(width: 8, height: 8)
                    .opacity(animationPhase == index ? 1 : 0.4)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: CornerRadius.large)
                .fill(Color(.systemGray5))
        )
        .onAppear {
            withAnimation(.easeInOut(duration: 0.4).repeatForever(autoreverses: false)) {
                animationPhase = 3
            }
            Timer.scheduledTimer(withTimeInterval: 0.4, repeats: true) { _ in
                animationPhase = (animationPhase + 1) % 3
            }
        }
    }
}

// MARK: - Suggestion Button

struct SuggestionButton: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.blue)
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(
                    RoundedRectangle(cornerRadius: CornerRadius.large)
                        .stroke(Color.blue.opacity(0.3), lineWidth: 1)
                )
        }
    }
}

#Preview {
    CoachChatView()
        .modelContainer(for: Workout.self, inMemory: true)
}
