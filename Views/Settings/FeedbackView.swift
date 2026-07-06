//
//  FeedbackView.swift
//  Tabi
//
//  App-only settings screen for sending feedback and bug reports.
//
//  The user picks a category (Bug / Idea / Other), writes a message, and leaves
//  an email so we can follow up. On submit the message is written into Cloud
//  Firestore via `FeedbackService` (anonymous-auth-gated REST — no account, no
//  SDK, no embedded secret). Matches the app's soft-card visual language.
//

import SwiftUI

// MARK: - FeedbackView

struct FeedbackView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dismiss) private var dismiss

    /// Remembers the contact email between submissions so repeat senders don't
    /// retype it. Stored in the shared App Group like the rest of app settings.
    @AppStorage("feedbackContactEmail", store: AppGroup.defaults)
    private var savedEmail: String = ""

    @State private var category: FeedbackCategory = .bug
    @State private var message: String = ""
    @State private var email: String = ""

    @State private var isSubmitting = false
    @State private var didSucceed = false
    @State private var errorMessage: String?

    @FocusState private var messageFocused: Bool

    /// Hard cap on the message length. Mirrors the size limit in the Firestore
    /// rules so the client never composes a document the server will reject.
    private let messageLimit = 4000

    var body: some View {
        ZStack {
            ScreenBackground()

            if didSucceed {
                successState
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            } else {
                form
            }
        }
        .navigationTitle("Send Feedback")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if email.isEmpty { email = savedEmail } }
        .animation(.spring(response: 0.4, dampingFraction: 0.85), value: didSucceed)
    }

    // MARK: - Form

    private var form: some View {
        ScrollView {
            VStack(spacing: 22) {
                heroCard
                categoryCard
                messageCard
                emailCard

                if let errorMessage {
                    errorBanner(errorMessage)
                }

                submitButton

                privacyNote
            }
            .padding(.horizontal, Theme.spacing)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
    }

    // MARK: - Hero

    private var heroCard: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentSoft],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 66, height: 66)
                    .shadow(color: Theme.accent.opacity(0.35), radius: 14, x: 0, y: 8)

                Image(systemName: "paperplane.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 6) {
                Text("We'd love your feedback")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text("Found a bug or have an idea? Tell us what's on your mind — every message reaches the maker of the app.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .softCard(padding: 22)
    }

    // MARK: - Category

    private var categoryCard: some View {
        FormSectionCard("What's this about?") {
            HStack(spacing: 10) {
                ForEach(FeedbackCategory.allCases) { item in
                    categoryChip(item)
                }
            }
        }
    }

    private func categoryChip(_ item: FeedbackCategory) -> some View {
        let isSelected = category == item
        return Button {
            Haptics.selection()
            category = item
        } label: {
            VStack(spacing: 7) {
                Image(systemName: item.icon)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : item.tint)
                Text(item.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(isSelected ? .white : .primary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(isSelected ? item.tint : item.tint.opacity(scheme == .dark ? 0.16 : 0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(item.tint.opacity(isSelected ? 0 : 0.20), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .animation(.spring(response: 0.3, dampingFraction: 0.8), value: isSelected)
    }

    // MARK: - Message

    private var messageCard: some View {
        FormSectionCard("Message") {
            ZStack(alignment: .topLeading) {
                if message.isEmpty {
                    Text(category.prompt)
                        .font(.body)
                        .foregroundStyle(.secondary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }

                TextEditor(text: $message)
                    .focused($messageFocused)
                    .font(.body)
                    .frame(minHeight: 130)
                    .scrollContentBackground(.hidden)
                    .onChange(of: message) { _, newValue in
                        if newValue.count > messageLimit {
                            message = String(newValue.prefix(messageLimit))
                        }
                    }
            }

            HStack {
                Spacer()
                Text("\(message.count)/\(messageLimit)")
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: - Email

    private var emailCard: some View {
        FormSectionCard("Your email") {
            TextField("you@example.com", text: $email)
                .font(.body)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.emailAddress)
                .padding(.vertical, 12)
                .padding(.horizontal, 14)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.06 : 0.04))
                )

            HStack(spacing: 6) {
                Image(systemName: "envelope.fill")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Text("So we can reply if your note needs a follow-up.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
    }

    // MARK: - Error banner

    private func errorBanner(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.danger)
            Text(text)
                .font(.caption)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(Theme.danger.opacity(scheme == .dark ? 0.18 : 0.10))
        )
    }

    // MARK: - Submit

    private var submitButton: some View {
        Button {
            Task { await submit() }
        } label: {
            HStack(spacing: 8) {
                if isSubmitting {
                    ProgressView().tint(.white)
                } else {
                    Image(systemName: "paperplane.fill")
                        .font(.subheadline.weight(.semibold))
                }
                Text(isSubmitting ? "Sending…" : "Send Feedback")
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canSubmit || isSubmitting)
        .opacity(canSubmit || isSubmitting ? 1 : 0.5)
        .animation(.easeInOut(duration: 0.15), value: canSubmit)
    }

    private var privacyNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "lock.shield.fill")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.mint)
                .frame(width: 24)
            Text("We attach your app version and device model to help us debug. No subscription data is ever included.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    // MARK: - Success

    private var successState: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(Theme.mint.opacity(scheme == .dark ? 0.22 : 0.16))
                    .frame(width: 110, height: 110)
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(Theme.mint)
            }

            VStack(spacing: 8) {
                Text("Thank you!")
                    .font(.title2.weight(.bold))
                Text("Your feedback is on its way. We read every message and really appreciate you taking the time.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }

            Button("Done") { dismiss() }
                .buttonStyle(PrimaryButtonStyle())
                .padding(.top, 4)
        }
        .padding(.horizontal, 28)
    }

    // MARK: - Validation & actions

    /// Submission requires a non-trivial message and a syntactically valid email.
    private var canSubmit: Bool {
        message.trimmingCharacters(in: .whitespacesAndNewlines).count >= 3
            && isValidEmail(email)
    }

    private func isValidEmail(_ value: String) -> Bool {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        // Pragmatic check: something@something.tld with no spaces.
        let pattern = #"^[^\s@]+@[^\s@]+\.[^\s@]+$"#
        return trimmed.range(of: pattern, options: .regularExpression) != nil
    }

    private func submit() async {
        guard canSubmit, !isSubmitting else { return }
        messageFocused = false
        isSubmitting = true
        errorMessage = nil

        let draft = FeedbackDraft(category: category, message: message, email: email)

        do {
            try await FeedbackService.shared.submit(draft)
            savedEmail = draft.trimmedEmail
            Haptics.success()
            didSucceed = true
        } catch {
            errorMessage = (error as? FeedbackService.SubmitError)?.errorDescription
                ?? "Something went wrong. Please try again."
            Haptics.warning()
        }

        isSubmitting = false
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        FeedbackView()
    }
}
