//
//  Design.swift
//  Fit
//
//  Design system constants for consistent styling throughout the app.
//

import SwiftUI

// MARK: - Spacing

enum Spacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32
}

// MARK: - Corner Radius

enum CornerRadius {
    static let small: CGFloat = 8      // Thumbnails, small controls, buttons
    static let medium: CGFloat = 14    // Section backgrounds, detail sheets
    static let large: CGFloat = 20     // Cards, chat bubbles, modals
}

// MARK: - Shadows

extension View {
    func shadowSubtle() -> some View {
        shadow(color: .black.opacity(0.06), radius: 8, x: 0, y: 4)
    }

    func shadowMedium() -> some View {
        shadow(color: .black.opacity(0.1), radius: 12, x: 0, y: 6)
    }

    func shadowElevated() -> some View {
        shadow(color: .black.opacity(0.15), radius: 20, x: 0, y: 8)
    }
}

// MARK: - Pressable Modifier

struct PressableStyle: ViewModifier {
    @State private var isPressed = false
    let action: () -> Void

    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed ? 0.98 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: isPressed)
            .simultaneousGesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        if !isPressed {
                            isPressed = true
                        }
                    }
                    .onEnded { _ in
                        isPressed = false
                        action()
                    }
            )
    }
}

extension View {
    func pressable(action: @escaping () -> Void) -> some View {
        modifier(PressableStyle(action: action))
    }
}

// MARK: - App Colors

struct AppColors {
    // Primary accent - use sparingly
    static let accent = Color.blue

    // Semantic colors
    static let success = Color.green
    static let warning = Color.orange
    static let danger = Color.red

    // Workout classifications
    static let cardio = Color.red
    static let functional = Color.orange
    static let weights = Color.blue
    static let stretching = Color.green

    // Secondary accents for variety
    static let purple = Color.purple
    static let teal = Color.teal
}
