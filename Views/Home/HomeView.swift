//
//  HomeView.swift
//  Tabi
//
//  APP TARGET ONLY ("SubscriptionTracker").
//
//  The flagship dashboard. Shows the spending hero summary, a row of stat cards,
//  the horizontal renewal timeline, and the live list of active subscriptions
//  with swipe actions and navigation into detail. Hosts the add sheet, the
//  settings entry point, the currency menu, the empty state, and pull-to-refresh
//  (which recomputes the widget snapshot). All mutations keep notifications and
//  the Home/Lock Screen widgets in sync.
//

import SwiftUI
import SwiftData

// MARK: - HomeView

struct HomeView: View {

    // Active (non-archived) subscriptions, soonest renewal first.
    @Query(
        filter: #Predicate<Subscription> { !$0.isArchived },
        sort: \Subscription.nextRenewalDate,
        order: .forward
    )
    private var subs: [Subscription]

    @EnvironmentObject private var settings: AppSettings
    @Environment(\.modelContext) private var modelContext
    @Environment(\.colorScheme) private var scheme

    // Presentation state.
    @State private var showingAddSheet = false
    @State private var showingSettings = false
    @State private var subscriptionToEdit: Subscription?

    // Delete confirmation.
    @State private var subscriptionPendingDelete: Subscription?
    @State private var showingDeleteConfirmation = false

    // Pull-to-refresh sync status banner.
    @State private var syncStatus: String?
    @State private var hideSyncTask: Task<Void, Never>?

    // MARK: Derived

    /// The single display currency the dashboard renders totals in.
    private var displayCurrency: String { settings.defaultCurrencyCode }

    /// Whether mixed-currency amounts are normalized to the display currency.
    private var converting: Bool { settings.conversionEnabled }

    /// Aggregated spending totals + the next upcoming renewal.
    private var summary: SubscriptionSummary {
        SummaryCalculator.summary(
            for: subs,
            displayCurrency: displayCurrency,
            converting: converting
        )
    }

    /// Count of active subscriptions renewing within the next 7 days.
    private var renewalsThisWeek: Int {
        RenewalCalculator.renewalsThisWeek(subs)
    }

    /// The soonest upcoming renewal, used for the hero "Next:" pill.
    private var nextRenewal: Subscription? {
        summary.next
    }

    /// Human phrasing for the "Next:" pill (e.g. "Netflix in 3 days").
    private var nextRenewalText: String {
        guard let next = nextRenewal else { return "Nothing scheduled" }
        let name = next.name.isEmpty ? "Subscription" : next.name
        let days = next.daysUntilRenewal
        let whenText: String
        if days < 0 {
            whenText = "overdue"
        } else if days == 0 {
            whenText = "today"
        } else if days == 1 {
            whenText = "tomorrow"
        } else {
            whenText = "in \(days) days"
        }
        return "\(name) \(whenText)"
    }

    // MARK: Body

    var body: some View {
        ZStack {
            ScreenBackground()

            if subs.isEmpty {
                emptyState
            } else {
                content
            }
        }
        .navigationTitle("Subscriptions")
        .navigationBarTitleDisplayMode(.large)
        .toolbar { toolbarContent }
        .sheet(isPresented: $showingAddSheet) {
            NavigationStack {
                SelectSubscriptionView()
                    .environmentObject(settings)
            }
        }
        .sheet(item: $subscriptionToEdit) { sub in
            SubscriptionFormView(mode: .edit(sub))
                .environmentObject(settings)
        }
        .navigationDestination(isPresented: $showingSettings) {
            SettingsView()
                .environmentObject(settings)
        }
        .confirmationDialog(
            "Delete this subscription?",
            isPresented: $showingDeleteConfirmation,
            titleVisibility: .visible,
            presenting: subscriptionPendingDelete
        ) { sub in
            Button("Delete", role: .destructive) {
                performDelete(sub)
            }
            Button("Cancel", role: .cancel) {
                subscriptionPendingDelete = nil
            }
        } message: { _ in
            Text("This will remove it from your tracker. You can’t undo this.")
        }
        .onDisappear { hideSyncTask?.cancel() }
    }

    // MARK: - Toolbar

    @ToolbarContentBuilder
    private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .topBarLeading) {
            Button {
                Haptics.tap()
                showingSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityLabel("Settings")
        }

        ToolbarItem(placement: .topBarTrailing) {
            currencyMenu
        }

        ToolbarItem(placement: .topBarTrailing) {
            Button {
                Haptics.tap()
                showingAddSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.accent)
            }
            .accessibilityLabel("Add subscription")
        }
    }

    /// Quick currency switcher; updates the display currency and refreshes widgets.
    private var currencyMenu: some View {
        Menu {
            Picker("Display currency", selection: currencyBinding) {
                ForEach(SupportedCurrency.allCases) { currency in
                    Text("\(currency.flag)  \(currency.rawValue) — \(currency.displayName)")
                        .tag(currency.rawValue)
                }
            }
        } label: {
            HStack(spacing: 4) {
                Text(displayCurrency)
                    .font(.subheadline.weight(.bold))
                Image(systemName: "chevron.down")
                    .font(.caption2.weight(.bold))
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(
                Capsule(style: .continuous)
                    .fill(Theme.accent.opacity(0.12))
            )
        }
        .accessibilityLabel("Display currency")
    }

    /// Binding that writes the chosen currency and recomputes the widget snapshot.
    private var currencyBinding: Binding<String> {
        Binding(
            get: { settings.defaultCurrencyCode },
            set: { newValue in
                guard newValue != settings.defaultCurrencyCode else { return }
                settings.defaultCurrencyCode = newValue
                Haptics.selection()
                refreshWidgets()
            }
        )
    }

    // MARK: - Content

    private var content: some View {
        ScrollView {
            VStack(spacing: Theme.spacing) {
                // Sync status banner (only while a refresh is settling).
                if let syncStatus {
                    syncBanner(syncStatus)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Hero spending summary.
                SummaryHeaderView(
                    summary: summary,
                    currencyCode: displayCurrency,
                    nextRenewalText: nextRenewalText
                )

                // Stat cards row.
                statCardsRow

                // Horizontal renewal timeline (hides itself when empty).
                RenewalTimelineView(subs: subs)

                // Subscriptions section.
                subscriptionsSection
            }
            .padding(.horizontal, Theme.spacing)
            .padding(.top, 4)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .refreshable { await handleRefresh() }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: syncStatus)
    }

    private var statCardsRow: some View {
        HStack(spacing: Theme.spacing) {
            StatCard(
                title: "Active",
                value: "\(summary.activeCount)",
                subtitle: summary.activeCount == 1 ? "subscription" : "subscriptions",
                systemImage: "checkmark.seal.fill",
                tint: Theme.accent
            )

            StatCard(
                title: "Upcoming",
                value: "\(renewalsThisWeek)",
                subtitle: "this week",
                systemImage: "calendar.badge.clock",
                tint: renewalsThisWeek > 0 ? Theme.warn : Theme.mint
            )
        }
    }

    private var subscriptionsSection: some View {
        VStack(spacing: 12) {
            SectionHeader("Subscriptions")
                .padding(.top, 4)

            LazyVStack(spacing: 12) {
                ForEach(subs) { sub in
                    subscriptionRow(sub)
                }
            }
        }
    }

    /// A single subscription card: a navigation link to detail, with edit/delete
    /// swipe actions and a context menu of the same actions.
    private func subscriptionRow(_ sub: Subscription) -> some View {
        NavigationLink {
            SubscriptionDetailView(sub)
                .environmentObject(settings)
        } label: {
            SubscriptionRowView(sub)
            .softCard(padding: 14)
            .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button(role: .destructive) {
                requestDelete(sub)
            } label: {
                Label("Delete", systemImage: "trash.fill")
            }

            Button {
                Haptics.tap()
                subscriptionToEdit = sub
            } label: {
                Label("Edit", systemImage: "pencil")
            }
            .tint(Theme.accent)
        }
        .contextMenu {
            Button {
                Haptics.tap()
                subscriptionToEdit = sub
            } label: {
                Label("Edit", systemImage: "pencil")
            }

            Button(role: .destructive) {
                requestDelete(sub)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        EmptyStateView(addAction: {
            Haptics.tap()
            showingAddSheet = true
        })
        .padding(.horizontal, Theme.spacing)
    }

    // MARK: - Sync Banner

    private func syncBanner(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark.icloud.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.mint)
            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .fill(Theme.mint.opacity(scheme == .dark ? 0.16 : 0.12))
        )
    }

    // MARK: - Actions

    /// Stage a subscription for deletion and present the confirmation dialog.
    private func requestDelete(_ sub: Subscription) {
        Haptics.warning()
        subscriptionPendingDelete = sub
        showingDeleteConfirmation = true
    }

    /// Actually remove the subscription, then keep notifications + widgets in sync.
    private func performDelete(_ sub: Subscription) {
        NotificationService.shared.cancel(for: sub)
        modelContext.delete(sub)
        try? modelContext.save()

        subscriptionPendingDelete = nil
        Haptics.success()
        refreshWidgets()
    }

    /// Rebuild the widget snapshot from the current subscription set + settings.
    private func refreshWidgets() {
        WidgetRefresher.refresh(subs: subs, settings: settings)
    }

    /// Pull-to-refresh: recompute the widget snapshot, reschedule reminders, and
    /// surface a brief sync confirmation banner.
    private func handleRefresh() async {
        NotificationService.shared.rescheduleAll(subs)
        refreshWidgets()

        // Brief, friendly settle so the spinner doesn't flash.
        try? await Task.sleep(nanoseconds: 450_000_000)

        let stamp = Self.timeFormatter.string(from: Date())
        syncStatus = "Up to date • \(stamp)"

        // Auto-dismiss the banner after a few seconds.
        hideSyncTask?.cancel()
        hideSyncTask = Task {
            try? await Task.sleep(nanoseconds: 2_600_000_000)
            if !Task.isCancelled {
                await MainActor.run { syncStatus = nil }
            }
        }
    }

    // MARK: - Formatters

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()
}

// MARK: - Preview

#Preview("Home") {
    let container = try! ModelContainer(
        for: Subscription.self,
        configurations: ModelConfiguration(isStoredInMemoryOnly: true)
    )

    let context = container.mainContext

    let sample: [Subscription] = [
        {
            let s = Subscription(
                name: "Netflix",
                price: 15.49,
                currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                nextRenewalDate: Calendar.current.date(byAdding: .day, value: 2, to: .now) ?? .now,
                categoryRaw: SubscriptionCategory.streaming.rawValue,
                iconName: "play.tv.fill",
                iconBackgroundHex: "#FF5A6E"
            )
            return s
        }(),
        {
            let s = Subscription(
                name: "Spotify",
                price: 11.99,
                currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                nextRenewalDate: Calendar.current.date(byAdding: .day, value: 6, to: .now) ?? .now,
                categoryRaw: SubscriptionCategory.music.rawValue,
                iconName: "music.note",
                iconBackgroundHex: "#34D8B0"
            )
            return s
        }(),
        {
            let s = Subscription(
                name: "iCloud+",
                price: 2.99,
                currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                nextRenewalDate: Calendar.current.date(byAdding: .day, value: 20, to: .now) ?? .now,
                categoryRaw: SubscriptionCategory.cloud.rawValue,
                iconName: "cloud.fill",
                iconBackgroundHex: "#5B6CFF"
            )
            return s
        }()
    ]

    for sub in sample { context.insert(sub) }

    return NavigationStack {
        HomeView()
    }
    .environmentObject(AppSettings())
    .modelContainer(container)
}
