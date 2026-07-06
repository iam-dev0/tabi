import SwiftUI
import SwiftData

// MARK: - Navigation Route

/// Where a tap inside `SelectSubscriptionView` should take the user next.
///
/// We use a small `Hashable` enum (rather than making `SubscriptionPrefill`
/// `Identifiable`) so navigation stays value-typed and the shared
/// `SubscriptionPrefill` contract is left untouched.
private enum SelectSubscriptionRoute: Hashable {
    /// Open the form pre-populated from a catalog entry or a web logo.
    case prefill(SubscriptionPrefill)
    /// Open the blank "create custom subscription" form.
    case custom
}

// MARK: - SelectSubscriptionView

/// The first step of adding a subscription: a premium, searchable catalog
/// browser. Presented inside a `NavigationStack` provided by the caller.
///
/// Behaviour:
/// - Empty search → a "Popular" grid of well-known services plus a compact
///   list of the rest of the local catalog.
/// - Active search → local catalog matches, an on-demand "search the web"
///   affordance backed by `IconService.search`, and (when Supabase is
///   configured) remote catalog matches merged in.
/// - A pinned "Create Custom Subscription" action always sits at the bottom.
///
/// Everything works fully offline; remote calls are strictly additive and
/// never block the local experience.
struct SelectSubscriptionView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var settings: AppSettings

    /// The catalog repository the orchestrator wires up. Drives both the local
    /// (bundled `services.json`) and remote (Supabase `services` table) data.
    @ObservedObject private var repo = CatalogRepository.shared

    @State private var searchText: String = ""
    @State private var webResults: [OnlineIcon] = []
    @State private var isSearchingWeb: Bool = false
    @State private var didWebSearch: Bool = false
    @State private var route: SelectSubscriptionRoute?
    @State private var searchTask: Task<Void, Never>?

    private let columns = [
        GridItem(.flexible(), spacing: Theme.spacing),
        GridItem(.flexible(), spacing: Theme.spacing)
    ]

    // MARK: Derived

    private var trimmedQuery: String {
        searchText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isSearching: Bool { !trimmedQuery.isEmpty }

    /// Local catalog matches for the current query.
    private var localMatches: [CatalogService] {
        repo.searchLocal(trimmedQuery)
    }

    /// Catalog matches for the current query. Remote (Supabase) rows are merged
    /// into `repo.services` by `refreshRemote()`, so `searchLocal(_:)` already
    /// includes them — no synchronous async call is needed here.
    private var mergedMatches: [CatalogService] {
        localMatches
    }

    // MARK: Body

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                LazyVStack(alignment: .leading, spacing: Theme.spacing * 1.25, pinnedViews: []) {
                    if isSearching {
                        searchResultsSection
                    } else {
                        browseSection
                    }

                    Color.clear.frame(height: 88)
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 4)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Add Subscription")
        .navigationBarTitleDisplayMode(.large)
        .searchable(
            text: $searchText,
            placement: .navigationBarDrawer(displayMode: .always),
            prompt: "Search Netflix, Spotify, Claude…"
        )
        .onChange(of: searchText) { _, _ in
            // Reset the web affordance whenever the query changes.
            webResults = []
            didWebSearch = false
            searchTask?.cancel()
            if isSearching {
                kickOffRemoteRefresh()
            }
        }
        .safeAreaInset(edge: .bottom) {
            customSubscriptionBar
        }
        .navigationDestination(item: $route) { route in
            destination(for: route)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    Haptics.tap()
                    dismiss()
                }
            }
        }
        .task {
            // The bundled catalog loads on init; this pulls the live hosted
            // catalog (Firebase Hosting) and merges any updates in. Offline-safe:
            // a failed fetch leaves the seed/cached catalog intact.
            await repo.refreshHostedCatalog()
            // Also merge the Supabase catalog when configured (no-op otherwise).
            await repo.refreshRemote()
        }
    }

    // MARK: - Browse (empty search)

    @ViewBuilder
    private var browseSection: some View {
        // Show the curated popular grid. The full catalog is thousands of
        // services, so the rest is reachable through search rather than an
        // (unbounded) scrolling list.
        let popular = repo.popular(limit: 100)
        let total = repo.services.count

        if popular.isEmpty {
            emptyCatalogState
        } else {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("Popular")
                LazyVGrid(columns: columns, spacing: Theme.spacing) {
                    ForEach(popular) { service in
                        popularCard(service)
                    }
                }
            }

            searchMoreHint(total: total)
        }
    }

    /// A footer affordance shown while browsing: the catalog has thousands of
    /// services beyond the popular grid, all reachable via the search field.
    private func searchMoreHint(total: Int) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.body.weight(.semibold))
                .foregroundStyle(.white)
                .frame(width: 38, height: 38)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .fill(Theme.accent)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text("Search \(total.formatted()) more services")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text("Type any brand name to find its logo")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
        }
        .padding(14)
        .frame(maxWidth: .infinity)
        .softCard(padding: 0)
    }

    private var emptyCatalogState: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 40, weight: .semibold))
                .foregroundStyle(Theme.accent.opacity(0.8))
            Text("Search to find a service")
                .font(.headline)
                .foregroundStyle(.primary)
            Text("Type a name like Netflix or Spotify, or create a custom subscription below.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 36)
        .softCard(padding: 24)
        .padding(.top, 24)
    }

    /// A tappable card for a popular catalog service: a brand-colored icon
    /// badge over the service name.
    private func popularCard(_ service: CatalogService) -> some View {
        Button {
            select(service)
        } label: {
            VStack(spacing: 12) {
                IconBadge(
                    iconType: service.toPrefill().iconType,
                    iconName: service.toPrefill().iconName,
                    iconURL: service.remoteIconURL,
                    background: Color(hex: service.brandColorHex),
                    size: 56,
                    monogram: service.name
                )
                Text(service.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 18)
            .padding(.horizontal, 12)
        }
        .buttonStyle(CatalogCardButtonStyle())
    }

    // MARK: - Search results

    /// Cap on rendered catalog matches. The catalog is thousands of entries, so
    /// a broad query could match hundreds — show the strongest slice and let the
    /// user refine rather than building an unbounded list.
    private static let maxRenderedMatches = 60

    @ViewBuilder
    private var searchResultsSection: some View {
        let allMatches = mergedMatches
        let matches = Array(allMatches.prefix(Self.maxRenderedMatches))

        if !matches.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader("Services")
                VStack(spacing: 0) {
                    ForEach(Array(matches.enumerated()), id: \.element.id) { index, service in
                        serviceRow(service)
                        if index < matches.count - 1 {
                            Divider().opacity(0.35)
                                .padding(.leading, 58)
                        }
                    }
                }
                .softCard(padding: 8)

                if allMatches.count > matches.count {
                    Text("Showing \(matches.count) of \(allMatches.count) — keep typing to narrow it down.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
            }
        } else {
            noLocalMatchesState
        }

        webSearchSection
    }

    private var noLocalMatchesState: some View {
        VStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 30, weight: .semibold))
                .foregroundStyle(.secondary)
            Text("No matches in the catalog")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
            Text("Try searching the web for a logo, or create it as a custom subscription.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 24)
        .softCard(padding: 20)
    }

    /// The "Search the web for '<query>'" affordance plus its results row.
    @ViewBuilder
    private var webSearchSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("From the web")

            if isSearchingWeb {
                HStack(spacing: 12) {
                    ProgressView()
                        .controlSize(.small)
                    Text("Searching the web…")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .softCard(padding: 16)
            } else if !webResults.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 14) {
                        ForEach(webResults) { icon in
                            webIconChip(icon)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.horizontal, 2)
                }
                .softCard(padding: 12)
            } else if didWebSearch {
                Text("No logos found for “\(trimmedQuery)”. You can still create it as a custom subscription.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .softCard(padding: 16)
            } else {
                Button {
                    Task { await performWebSearch() }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "globe")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(
                                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                                    .fill(Color(hex: "#3A3F55"))
                            )
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Search the web for “\(trimmedQuery)”")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Text("Find a logo to use as the icon")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 8)
                        Image(systemName: "chevron.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(14)
                }
                .buttonStyle(CatalogCardButtonStyle())
            }
        }
    }

    /// One web logo candidate: tapping it builds a `.remote` prefill from the
    /// query + the chosen logo URL and opens the form.
    private func webIconChip(_ icon: OnlineIcon) -> some View {
        Button {
            selectWebIcon(icon)
        } label: {
            VStack(spacing: 8) {
                IconBadge(
                    iconType: .remote,
                    iconName: "globe",
                    iconURL: icon.url,
                    background: Color(hex: "#3A3F55"),
                    size: 56
                )
                Text(icon.source)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: 76)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Catalog row

    /// A compact catalog list row: icon badge + name (+ category) and a trailing
    /// "+" affordance.
    private func serviceRow(_ service: CatalogService) -> some View {
        Button {
            select(service)
        } label: {
            HStack(spacing: 14) {
                IconBadge(
                    iconType: service.toPrefill().iconType,
                    iconName: service.toPrefill().iconName,
                    iconURL: service.remoteIconURL,
                    background: Color(hex: service.brandColorHex),
                    size: 40,
                    monogram: service.name
                )
                VStack(alignment: .leading, spacing: 2) {
                    Text(service.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(service.toPrefill().category.label)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                    .foregroundStyle(Theme.accent)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    // MARK: - Pinned custom-subscription action

    private var customSubscriptionBar: some View {
        VStack(spacing: 0) {
            Button {
                Haptics.selection()
                route = .custom
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3.weight(.semibold))
                    Text("Create Custom Subscription")
                        .font(.headline)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .opacity(0.9)
                }
                .foregroundStyle(.white)
                .padding(.vertical, 16)
                .padding(.horizontal, 18)
                .background(
                    RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                        .fill(Theme.accentGradient)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                        .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
                )
                .shadow(color: Theme.accent.opacity(0.30), radius: 16, x: 0, y: 10)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Theme.spacing)
            .padding(.top, 10)
            .padding(.bottom, 12)
        }
        .background(.ultraThinMaterial)
    }

    // MARK: - Navigation destination

    @ViewBuilder
    private func destination(for route: SelectSubscriptionRoute) -> some View {
        switch route {
        case .prefill(let prefill):
            SubscriptionFormView(
                mode: .addPrefilled(prefill),
                onFinished: { dismiss() }
            )
            .environmentObject(settings)
        case .custom:
            SubscriptionFormView(
                mode: .add,
                onFinished: { dismiss() }
            )
            .environmentObject(settings)
        }
    }

    // MARK: - Actions

    private func select(_ service: CatalogService) {
        Haptics.selection()
        route = .prefill(service.toPrefill())
    }

    private func selectWebIcon(_ icon: OnlineIcon) {
        Haptics.selection()
        let prefill = SubscriptionPrefill(
            name: trimmedQuery.capitalized,
            category: .other,
            iconType: .remote,
            iconName: "globe",
            iconURLString: icon.url.absoluteString,
            iconBackgroundHex: "#3A3F55",
            websiteURLString: nil
        )
        route = .prefill(prefill)
    }

    /// Runs the best-effort web icon search for the current query.
    private func performWebSearch() async {
        let query = trimmedQuery
        guard !query.isEmpty else { return }

        Haptics.tap()
        isSearchingWeb = true
        defer { isSearchingWeb = false }

        let results = await IconService.search(query)

        // Bail if the query changed underneath us while awaiting.
        guard query == trimmedQuery else { return }
        webResults = results
        didWebSearch = true
    }

    /// Kicks off a remote catalog refresh so Supabase results merge in as they
    /// arrive. The published change re-renders the view, which re-reads
    /// `repo.searchRemote(_:)`. Safe (and a no-op) when Supabase isn't
    /// configured.
    private func kickOffRemoteRefresh() {
        searchTask?.cancel()
        searchTask = Task {
            await repo.refreshRemote()
        }
    }
}

// MARK: - Card Button Style

/// A soft, press-responsive card surface used for catalog grid cards and the
/// web-search affordance. Mirrors `softCard()` chrome with a subtle press scale.
private struct CatalogCardButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.cardColor(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(scheme == .dark ? 0.06 : 0), lineWidth: 1)
            )
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0 : 0.06),
                radius: configuration.isPressed ? 8 : 16,
                x: 0,
                y: configuration.isPressed ? 4 : 10
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        SelectSubscriptionView()
    }
    .environmentObject(AppSettings())
    .modelContainer(for: Subscription.self, inMemory: true)
}
