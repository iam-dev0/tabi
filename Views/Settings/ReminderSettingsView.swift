//
//  ReminderSettingsView.swift
//  Tabi
//
//  App-only settings screen for renewal reminders.
//
//  Responsibilities (per spec):
//   - Explain that reminders are local notifications (no account, no server).
//   - Let the user request notification authorization and surface the result.
//   - Persist a *default* reminder timing preference (Same day / 1 / 3 / 7 days
//     before) via @AppStorage("defaultReminderOffset", store: AppGroup.defaults).
//   - Note that reminders are configured per-subscription.
//

import SwiftUI
import UserNotifications

// MARK: - ReminderSettingsView

struct ReminderSettingsView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.scenePhase) private var scenePhase

    /// Default "days before renewal" preference for *new* subscriptions.
    /// Stored in the shared App Group so it stays consistent app-wide.
    /// Allowed values: 0 (same day), 1, 3, 7.
    @AppStorage("defaultReminderOffset", store: AppGroup.defaults)
    private var defaultReminderOffset: Int = 1

    /// Live authorization status, refreshed on appear and when returning to foreground.
    @State private var authStatus: UNAuthorizationStatus = .notDetermined
    @State private var isRequesting = false

    /// Offset options surfaced in the segmented timing control.
    private let offsetOptions: [Int] = [0, 1, 3, 7]

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(spacing: 22) {
                    heroCard
                    permissionCard
                    timingCard
                    perSubscriptionNote
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .task { await refreshStatus() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await refreshStatus() }
            }
        }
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

                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 28, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 6) {
                Text("Renewal reminders")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)

                Text("Get a gentle heads-up before a subscription renews so a trial or charge never catches you off guard.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .softCard(padding: 22)
    }

    // MARK: - Permission card

    private var permissionCard: some View {
        FormSectionCard("Notifications") {
            HStack(spacing: 12) {
                Image(systemName: statusIcon)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(statusTint)
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 2) {
                    Text(statusTitle)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(statusSubtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 8)

                statusBadge
            }

            Divider()
                .opacity(scheme == .dark ? 0.18 : 0.5)

            actionControl
        }
    }

    /// The bottom control of the permission card adapts to the current status:
    ///  - not determined: a primary "Enable notifications" button (requests auth)
    ///  - denied: an explainer + "Open Settings" deep link
    ///  - authorized/provisional/ephemeral: a confirmation line
    @ViewBuilder
    private var actionControl: some View {
        switch authStatus {
        case .notDetermined:
            Button {
                Task { await requestAuthorization() }
            } label: {
                HStack(spacing: 8) {
                    if isRequesting {
                        ProgressView()
                            .tint(.white)
                    } else {
                        Image(systemName: "bell.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    Text(isRequesting ? "Requesting…" : "Enable notifications")
                }
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isRequesting)

        case .denied:
            VStack(alignment: .leading, spacing: 10) {
                Text("Notifications are turned off for Tabi. Turn them on in Settings to receive renewal reminders.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                Button {
                    Haptics.tap()
                    openSystemSettings()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "arrow.up.forward.app.fill")
                            .font(.subheadline.weight(.semibold))
                        Text("Open Settings")
                            .font(.subheadline.weight(.semibold))
                    }
                    .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }

        default:
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                Text("You'll be reminded before each renewal.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer(minLength: 0)
            }
        }
    }

    private var statusBadge: some View {
        Text(badgeText)
            .font(.caption2.weight(.bold))
            .foregroundStyle(statusTint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(statusTint.opacity(scheme == .dark ? 0.20 : 0.14))
            )
    }

    // MARK: - Timing card

    private var timingCard: some View {
        FormSectionCard("Default reminder timing") {
            Text("Choose how far ahead new subscriptions remind you by default. You can fine-tune the timing on each subscription.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            Picker("Default timing", selection: $defaultReminderOffset) {
                ForEach(offsetOptions, id: \.self) { offset in
                    Text(shortLabel(for: offset)).tag(offset)
                }
            }
            .pickerStyle(.segmented)
            .onChange(of: defaultReminderOffset) { _, _ in
                Haptics.selection()
            }

            HStack(spacing: 8) {
                Image(systemName: "clock.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                Text(summaryLine(for: defaultReminderOffset))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer(minLength: 0)
            }
            .padding(.top, 2)
        }
    }

    // MARK: - Per-subscription note

    private var perSubscriptionNote: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "slider.horizontal.3")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.accentSoft)
                .frame(width: 26)

            VStack(alignment: .leading, spacing: 4) {
                Text("Per-subscription control")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Reminders are set individually for each subscription. Open any subscription to enable, disable, or change when it reminds you. Reminders fire at 9:00 AM, on-device — nothing leaves your phone.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    // MARK: - Actions

    private func requestAuthorization() async {
        guard !isRequesting else { return }
        isRequesting = true
        let granted = await NotificationService.shared.requestAuthorization()
        await refreshStatus()
        isRequesting = false

        if granted {
            Haptics.success()
        } else {
            Haptics.warning()
        }
    }

    private func refreshStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        authStatus = settings.authorizationStatus
    }

    private func openSystemSettings() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    // MARK: - Status presentation

    private var statusTitle: String {
        switch authStatus {
        case .authorized:   return "Notifications on"
        case .provisional:  return "Quiet notifications on"
        case .ephemeral:    return "Notifications on"
        case .denied:       return "Notifications off"
        case .notDetermined: return "Notifications not set up"
        @unknown default:   return "Notifications"
        }
    }

    private var statusSubtitle: String {
        switch authStatus {
        case .authorized, .ephemeral:
            return "Renewal reminders are active."
        case .provisional:
            return "Reminders arrive quietly in Notification Center."
        case .denied:
            return "Turn them on to receive renewal reminders."
        case .notDetermined:
            return "Enable to start receiving renewal reminders."
        @unknown default:
            return "Renewal reminders status."
        }
    }

    private var badgeText: String {
        switch authStatus {
        case .authorized, .ephemeral: return "ON"
        case .provisional:            return "QUIET"
        case .denied:                 return "OFF"
        case .notDetermined:          return "SET UP"
        @unknown default:             return "—"
        }
    }

    private var statusIcon: String {
        switch authStatus {
        case .authorized, .ephemeral: return "bell.fill"
        case .provisional:            return "bell.badge.fill"
        case .denied:                 return "bell.slash.fill"
        case .notDetermined:          return "bell"
        @unknown default:             return "bell"
        }
    }

    private var statusTint: Color {
        switch authStatus {
        case .authorized, .ephemeral: return Theme.mint
        case .provisional:            return Theme.accent
        case .denied:                 return Theme.danger
        case .notDetermined:          return Theme.warn
        @unknown default:             return Theme.accent
        }
    }

    // MARK: - Offset labels

    /// Compact label for the segmented control.
    private func shortLabel(for offset: Int) -> String {
        switch offset {
        case 0:  return "Same day"
        case 1:  return "1 day"
        default: return "\(offset) days"
        }
    }

    /// Friendly sentence describing the selected default offset.
    private func summaryLine(for offset: Int) -> String {
        switch offset {
        case 0:  return "Remind me on the renewal day."
        case 1:  return "Remind me 1 day before renewal."
        default: return "Remind me \(offset) days before renewal."
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ReminderSettingsView()
            .environmentObject(AppSettings())
    }
}
