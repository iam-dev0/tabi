import SwiftUI
import SwiftData

/// Root of the app. Gates onboarding, then presents the Home experience
/// wrapped in a `NavigationStack`. Requests local-notification authorization
/// once the user has moved past onboarding.
struct RootView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.scenePhase) private var scenePhase

    /// The chosen color scheme. Read directly from the shared store so the whole
    /// window updates live the moment the user changes it in Appearance settings.
    @AppStorage(SettingsKeys.appearance, store: AppGroup.defaults)
    private var appearanceMode: AppearanceMode = .system

    /// Tracks whether we've already asked for notification permission this launch
    /// so we don't spam the request when views re-appear.
    @State private var didRequestNotifications = false

    var body: some View {
        ZStack {
            if settings.hasOnboarded {
                NavigationStack {
                    HomeView()
                }
                .transition(.opacity.combined(with: .move(edge: .trailing)))
            } else {
                OnboardingView()
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
        }
        .preferredColorScheme(appearanceMode.colorScheme)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: settings.hasOnboarded)
        .task(id: settings.hasOnboarded) {
            await requestNotificationsIfNeeded()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                Task { await requestNotificationsIfNeeded() }
            }
        }
    }

    /// Requests notification authorization a single time, only after the user
    /// has finished onboarding (so the system prompt arrives in a meaningful
    /// context rather than on first launch).
    private func requestNotificationsIfNeeded() async {
        #if DEBUG
        // Skip the system prompt during seeded demo/screenshot runs.
        if SampleData.isRequested { return }
        #endif
        guard settings.hasOnboarded, !didRequestNotifications else { return }
        didRequestNotifications = true
        _ = await NotificationService.shared.requestAuthorization()
    }
}

#Preview("Onboarded") {
    RootView()
        .environmentObject({
            let s = AppSettings()
            s.hasOnboarded = true
            return s
        }())
        .modelContainer(for: Subscription.self, inMemory: true)
}

#Preview("Fresh") {
    RootView()
        .environmentObject({
            let s = AppSettings()
            s.hasOnboarded = false
            return s
        }())
        .modelContainer(for: Subscription.self, inMemory: true)
}
