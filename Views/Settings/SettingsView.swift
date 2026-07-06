//
//  SettingsView.swift
//  Tabi
//
//  The app's settings hub: a grouped, premium list of destinations for
//  currency, sync status, notifications, data import/export, app icon and
//  an "About" / privacy section. Light-mode-first, full dark mode.
//
//  APP TARGET ONLY.
//

import SwiftUI
import CloudKit

// MARK: - SettingsView

/// Premium grouped settings screen. Rendered over `ScreenBackground` inside a
/// `ScrollView` (not a plain `Form`) so the soft-card visual language matches
/// the rest of the app. All navigation uses `NavigationLink` to sibling views.
struct SettingsView: View {

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    /// Live iCloud account status, refreshed on appear.
    @State private var iCloudStatus: CloudKitStatus = .checking

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {

                // MARK: General
                settingsGroup(title: "General") {
                    NavigationLink {
                        CurrencySettingsView()
                    } label: {
                        SettingsRow(
                            icon: "dollarsign.circle.fill",
                            tint: Theme.mint,
                            title: "Default Currency",
                            subtitle: currencySubtitle,
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)

                    Divider().padding(.leading, 56)

                    NavigationLink {
                        AppearanceSettingsView()
                    } label: {
                        SettingsRow(
                            icon: "paintbrush.fill",
                            tint: Theme.accentSoft,
                            title: "Appearance",
                            subtitle: appearanceSubtitle,
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)

                    Divider().padding(.leading, 56)

                    NavigationLink {
                        ReminderSettingsView()
                    } label: {
                        SettingsRow(
                            icon: "bell.badge.fill",
                            tint: Theme.warn,
                            title: "Notifications",
                            subtitle: "Reminders before subscriptions renew.",
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)
                }

                // MARK: Sync
                settingsGroup(title: "Sync") {
                    SettingsRow(
                        icon: "icloud.fill",
                        tint: Theme.accent,
                        title: "iCloud Sync",
                        subtitle: "Sync your subscriptions across Apple devices.",
                        accessory: .status(iCloudStatus)
                    )
                }

                // MARK: Data
                settingsGroup(title: "Data") {
                    NavigationLink {
                        ExportView()
                    } label: {
                        SettingsRow(
                            icon: "square.and.arrow.up.fill",
                            tint: Theme.accentSoft,
                            title: "Export Data",
                            subtitle: "Save your subscriptions as CSV or JSON.",
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)

                    Divider().padding(.leading, 56)

                    NavigationLink {
                        ImportView()
                    } label: {
                        SettingsRow(
                            icon: "square.and.arrow.down.fill",
                            tint: Theme.mint,
                            title: "Import Data",
                            subtitle: "From Notion, Google Sheets or a screenshot.",
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)
                }

                // MARK: Support
                settingsGroup(title: "Support") {
                    NavigationLink {
                        FeedbackView()
                    } label: {
                        SettingsRow(
                            icon: "paperplane.fill",
                            tint: Theme.warn,
                            title: "Send Feedback",
                            subtitle: "Report a bug or share an idea.",
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)
                }

                // MARK: About
                settingsGroup(title: "About") {
                    NavigationLink {
                        AboutView()
                    } label: {
                        SettingsRow(
                            icon: "info.circle.fill",
                            tint: Theme.accent,
                            title: "About Tabi",
                            subtitle: "Version \(appVersionString)",
                            accessory: .disclosure
                        )
                    }
                    .buttonStyle(.plain)
                }

                // MARK: Privacy note
                privacyNote
                    .padding(.top, 4)

                // Footer credit
                Text("Made with care. No account. No ads.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, 8)
                    .padding(.bottom, 24)
            }
            .padding(.horizontal, Theme.spacing)
            .padding(.top, 8)
        }
        .background(ScreenBackground())
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .scrollIndicators(.hidden)
        .task {
            await refreshiCloudStatus()
        }
    }

    // MARK: - Group container

    /// A titled soft-card group that lays its rows out vertically.
    @ViewBuilder
    private func settingsGroup<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.uppercased())
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.6)
                .padding(.leading, 6)

            VStack(spacing: 0) {
                content()
            }
            .softCard(padding: 14)
        }
    }

    // MARK: - Privacy note

    private var privacyNote: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "lock.shield.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.mint)
                Text("Privacy")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.primary)
            }

            Text("Tabi does not require an account. Your subscriptions are stored locally and can sync with iCloud using your Apple ID.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .lineSpacing(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 16)
    }

    // MARK: - Derived values

    private var currencySubtitle: String {
        if let supported = SupportedCurrency(rawValue: settings.defaultCurrencyCode) {
            return "\(supported.flag) \(supported.displayName) • \(supported.symbol)"
        }
        return settings.defaultCurrencyCode
    }

    private var appearanceSubtitle: String {
        "\(settings.appearanceMode.title) • \(settings.appearanceMode.subtitle)"
    }

    private var appVersionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    // MARK: - iCloud status

    private func refreshiCloudStatus() async {
        // Crash-safe iCloud signal.
        //
        // `CKContainer.default().accountStatus` raises an *uncatchable* Objective-C
        // exception ("missing required entitlement…") whenever the iCloud container
        // isn't provisioned for the running build — which is always true for an
        // unsigned Simulator build, and for any build without the iCloud capability
        // configured. Swift cannot `try/catch` an NSException, so that aborts the app.
        //
        // We read the ubiquity identity token instead: it returns a non-nil token
        // when the user is signed into iCloud and the app is iCloud-enabled, and
        // returns nil safely otherwise. No exceptions, no crash.
        let token = FileManager.default.ubiquityIdentityToken
        await MainActor.run {
            iCloudStatus = (token != nil) ? .available : .unavailable
        }
    }
}

// MARK: - CloudKit status

/// A simplified, display-friendly representation of `CKAccountStatus`.
enum CloudKitStatus {
    case checking
    case available
    case unavailable
    case restricted

    init(accountStatus: CKAccountStatus) {
        switch accountStatus {
        case .available:
            self = .available
        case .restricted:
            self = .restricted
        case .noAccount, .couldNotDetermine, .temporarilyUnavailable:
            self = .unavailable
        @unknown default:
            self = .unavailable
        }
    }

    var label: String {
        switch self {
        case .checking:    return "Checking…"
        case .available:   return "On"
        case .unavailable: return "Off"
        case .restricted:  return "Restricted"
        }
    }

    var tint: Color {
        switch self {
        case .checking:    return .secondary
        case .available:   return Theme.mint
        case .unavailable: return .secondary
        case .restricted:  return Theme.warn
        }
    }

    var showsDot: Bool {
        switch self {
        case .checking: return false
        default:        return true
        }
    }
}

// MARK: - Settings Row

/// A single tappable / informational settings row with a colorful rounded-square
/// icon, a title, an optional subtitle, and a trailing accessory.
private struct SettingsRow: View {

    enum Accessory {
        case disclosure
        case status(CloudKitStatus)
        case none
    }

    let icon: String
    let tint: Color
    let title: String
    var subtitle: String?
    var accessory: Accessory = .disclosure

    var body: some View {
        HStack(spacing: 14) {
            SettingsIcon(systemName: icon, tint: tint)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)

                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Spacer(minLength: 8)

            accessoryView
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var accessoryView: some View {
        switch accessory {
        case .disclosure:
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
                .foregroundStyle(.tertiary)

        case .status(let status):
            HStack(spacing: 6) {
                if status.showsDot {
                    Circle()
                        .fill(status.tint)
                        .frame(width: 8, height: 8)
                }
                Text(status.label)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(status.tint)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(status.tint.opacity(0.12))
            )

        case .none:
            EmptyView()
        }
    }
}

// MARK: - Settings Icon

/// A small colorful rounded-square SF Symbol badge used at the leading edge of
/// settings rows. Matches the app's `IconBadge` corner language.
private struct SettingsIcon: View {
    let systemName: String
    let tint: Color

    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [tint, tint.opacity(0.78)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: 34, height: 34)
            .overlay(
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .shadow(color: tint.opacity(0.35), radius: 4, x: 0, y: 2)
    }
}

// MARK: - About View

/// A simple "About" destination with app identity and the privacy statement.
private struct AboutView: View {

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {

                // App identity hero
                VStack(spacing: 14) {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Theme.accent, Theme.accentSoft],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 84, height: 84)
                        .overlay(
                            Image(systemName: "creditcard.fill")
                                .font(.system(size: 36, weight: .semibold))
                                .foregroundStyle(.white)
                        )
                        .shadow(color: Theme.accent.opacity(0.4), radius: 12, x: 0, y: 8)

                    VStack(spacing: 4) {
                        Text("Tabi: Subscription Tracker")
                            .font(.title3.weight(.bold))
                            .multilineTextAlignment(.center)
                        Text("Version \(versionString)")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 12)

                // Description card
                VStack(alignment: .leading, spacing: 12) {
                    aboutLine(
                        icon: "eye.slash.fill",
                        tint: Theme.mint,
                        text: "No login, no backend, no payments. Just your subscriptions."
                    )
                    Divider()
                    aboutLine(
                        icon: "icloud.fill",
                        tint: Theme.accent,
                        text: "Optional iCloud sync keeps your data on your devices."
                    )
                    Divider()
                    aboutLine(
                        icon: "bell.fill",
                        tint: Theme.warn,
                        text: "Local reminders before each subscription renews."
                    )
                }
                .softCard(padding: 16)

                // Privacy statement card
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "lock.shield.fill")
                            .foregroundStyle(Theme.mint)
                        Text("Privacy")
                            .font(.subheadline.weight(.bold))
                    }
                    Text("Tabi does not require an account. Your subscriptions are stored locally and can sync with iCloud using your Apple ID.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .softCard(padding: 16)

                Spacer(minLength: 12)
            }
            .padding(.horizontal, Theme.spacing)
            .padding(.bottom, 24)
        }
        .background(ScreenBackground())
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .scrollIndicators(.hidden)
    }

    private func aboutLine(icon: String, tint: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint)
                .frame(width: 24)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.primary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var versionString: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        SettingsView()
            .environmentObject(AppSettings())
    }
}
