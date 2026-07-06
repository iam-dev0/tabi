import SwiftUI

// MARK: - FeedbackCategory

/// The kind of feedback a user is submitting. Drives the segmented picker in
/// `FeedbackView` and is stored as `type` on the Firestore document.
enum FeedbackCategory: String, CaseIterable, Identifiable {
    case bug
    case suggestion
    case other

    var id: String { rawValue }

    /// Value persisted to Firestore (`type` field). Kept in sync with the
    /// allow-list in `firebase/firestore.rules`.
    var firestoreValue: String { rawValue }

    var title: String {
        switch self {
        case .bug:        return "Bug"
        case .suggestion: return "Idea"
        case .other:      return "Other"
        }
    }

    var icon: String {
        switch self {
        case .bug:        return "ant.fill"
        case .suggestion: return "lightbulb.fill"
        case .other:      return "bubble.left.and.bubble.right.fill"
        }
    }

    var tint: Color {
        switch self {
        case .bug:        return Theme.danger
        case .suggestion: return Theme.warn
        case .other:      return Theme.accent
        }
    }

    /// One-line prompt shown under the message editor to set expectations.
    var prompt: String {
        switch self {
        case .bug:        return "What went wrong? Steps to reproduce help a lot."
        case .suggestion: return "What would make the app better for you?"
        case .other:      return "Anything else you'd like to tell us."
        }
    }
}

// MARK: - FeedbackDraft

/// An in-flight feedback submission, assembled by `FeedbackView` and handed to
/// `FeedbackService`. Device/app metadata is attached by the service at submit
/// time, not here.
struct FeedbackDraft {
    var category: FeedbackCategory
    var message: String
    var email: String

    /// Trimmed message with surrounding whitespace removed.
    var trimmedMessage: String {
        message.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Trimmed, lowercased contact email.
    var trimmedEmail: String {
        email.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }
}
