import Foundation
import SwiftUI

/// Single source of truth for the bundled + remote service catalog used by
/// `SelectSubscriptionView` (the "pick a known service" screen).
///
/// Design goals, in priority order:
/// 1. **Always usable offline.** A bundled `services.json` is loaded synchronously
///    on init so the picker has data the instant it appears, with zero network.
/// 2. **Forgiving.** Nothing here ever throws to the caller. A missing bundle, a
///    network failure, a malformed payload — all degrade quietly to "no extra
///    data" rather than surfacing an error.
/// 3. **Remote augments, never replaces.** `refreshRemote()` merges the Supabase
///    `services` table on top of the local seed: remote rows override matching
///    local rows (by `id`) and add new ones, but local-only entries are kept so
///    the catalog never shrinks when the network is flaky.
///
/// The remote layer talks to Supabase's auto-generated PostgREST API using the
/// **anon (publishable) key only**. That key is safe to embed because Row Level
/// Security on the `services` table grants `SELECT` to everyone while restricting
/// all writes to admins — the client can read the catalog but can never mutate it.
@MainActor
final class CatalogRepository: ObservableObject {

    /// Process-wide shared instance. The catalog is global, read-mostly state, so
    /// a singleton avoids re-decoding the bundle for every view that needs it.
    static let shared = CatalogRepository()

    /// The current catalog: bundled seed merged with whatever the most recent
    /// successful remote refresh returned. Read-only to the outside world.
    @Published private(set) var services: [CatalogService] = []

    /// `true` while a `refreshRemote()` call is in flight. Views can bind this to
    /// a progress indicator. Always reset in a `defer`, even on early return.
    @Published private(set) var isRefreshing = false

    /// The hosted catalog on Firebase Hosting. This is the *live* source of
    /// truth: editing the catalog (new services, fixed logos) is a single file
    /// redeploy — no app update. The bundled `services.json` is only the
    /// first-launch / offline seed.
    private static let hostedCatalogURL = URL(
        string: "https://simple-sub-tracker-803ac.web.app/catalog.json"
    )!

    /// On-disk cache of the last successfully fetched hosted catalog, so the full
    /// catalog is available instantly and offline on subsequent launches.
    private var cacheURL: URL? {
        FileManager.default
            .urls(for: .cachesDirectory, in: .userDomainMask).first?
            .appendingPathComponent("catalog.json")
    }

    // MARK: - Init

    init() {
        loadLocal()
        loadCachedHostedCatalog()
    }

    // MARK: - Local (bundled) catalog

    /// Loads and decodes the bundled `services.json` into `services`. If the
    /// resource is missing or fails to decode, the catalog is left untouched
    /// (empty on first launch) rather than crashing — the picker simply shows
    /// whatever it has, which may be nothing until a remote refresh succeeds.
    func loadLocal() {
        guard let url = Bundle.main.url(forResource: "services", withExtension: "json") else {
            return
        }
        do {
            let data = try Data(contentsOf: url)
            let decoded = try JSONDecoder().decode([CatalogService].self, from: data)
            services = decoded
        } catch {
            // Missing/corrupt bundle is non-fatal: keep the existing catalog.
        }
    }

    // MARK: - Hosted catalog (Firebase Hosting)

    /// Loads the cached copy of the hosted catalog (if a previous fetch
    /// succeeded), replacing the bundled seed. The hosted catalog is the complete
    /// source of truth, so a cached snapshot supersedes the bundle wholesale —
    /// this keeps the full, up-to-date catalog available instantly and offline.
    private func loadCachedHostedCatalog() {
        guard let cacheURL,
              let data = try? Data(contentsOf: cacheURL),
              let decoded = try? JSONDecoder().decode([CatalogService].self, from: data),
              !decoded.isEmpty else { return }
        services = decoded
    }

    /// Fetches the hosted `catalog.json` and adopts it as the catalog, caching it
    /// for offline use. Never throws: any network/decoding failure leaves the
    /// existing catalog intact, so the picker keeps working offline.
    ///
    /// The hosted file is the authoritative, complete catalog, so we *replace*
    /// rather than merge — additions, edits, and removals all propagate from a
    /// single redeploy with no app update. The bundled `services.json` is only
    /// the cold-start seed used before any successful fetch.
    func refreshHostedCatalog() async {
        isRefreshing = true
        defer { isRefreshing = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: Self.hostedCatalogURL)
            guard Self.isSuccess(response) else { return }
            let remote = try JSONDecoder().decode([CatalogService].self, from: data)
            guard !remote.isEmpty else { return }
            services = remote
            if let cacheURL { try? data.write(to: cacheURL, options: .atomic) }
        } catch {
            // Offline-safe: ignore the failure and keep the current catalog.
        }
    }

    // MARK: - Local queries (synchronous, network-free)

    /// The most "popular" services for the empty/initial state of the picker.
    ///
    /// Prefers entries explicitly flagged `popular`; if none are flagged (e.g. a
    /// seed file that omits the flag), falls back to the full catalog so the
    /// picker is never empty when data exists. Sorted by name and capped to
    /// `limit`.
    func popular(limit: Int = 12) -> [CatalogService] {
        let flagged = services.filter { $0.popular }
        let pool = flagged.isEmpty ? services : flagged
        return Array(
            pool
                .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
                .prefix(limit)
        )
    }

    /// Instant, offline, local search over the catalog.
    ///
    /// An empty query returns a generous slice of popular services (the resting
    /// state of the picker). Otherwise it filters via `CatalogService.matches(_:)`
    /// and ranks popular hits first, then alphabetically.
    func searchLocal(_ q: String) -> [CatalogService] {
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return popular(limit: 30) }

        return services
            .filter { $0.matches(trimmed) }
            .sorted { lhs, rhs in
                if lhs.popular != rhs.popular {
                    return lhs.popular && !rhs.popular   // popular first
                }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }
    }

    // MARK: - Remote refresh (merge into local)

    /// Pulls the full `services` table from Supabase and merges it into the local
    /// catalog. No-ops when Supabase isn't configured. Never throws: any network
    /// or decoding failure leaves the existing catalog intact.
    ///
    /// Merge semantics: remote rows win on `id` collisions (so an admin edit
    /// propagates), and local-only rows are preserved (so the catalog never
    /// shrinks if the remote set is smaller or a fetch partially fails).
    func refreshRemote() async {
        guard SupabaseConfig.isConfigured,
              let base = SupabaseConfig.urlString,
              let key = SupabaseConfig.anonKey else { return }

        isRefreshing = true
        defer { isRefreshing = false }

        let path = "/rest/v1/services?select=*&order=popular.desc,name.asc"
        guard let url = URL(string: base + path) else { return }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        applyAuthHeaders(to: &request, key: key)
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard Self.isSuccess(response) else { return }
            let remote = try JSONDecoder().decode([CatalogService].self, from: data)
            services = Self.merge(local: services, remote: remote)
        } catch {
            // Offline-safe: ignore the failure and keep the current catalog.
        }
    }

    /// Server-side search via the `search_services` RPC (Postgres function), for
    /// richer matching than the local filter can offer. Returns `[]` for an empty
    /// query, when Supabase isn't configured, or on any failure — callers fall
    /// back to `searchLocal(_:)`.
    func searchRemote(_ q: String) async -> [CatalogService] {
        let trimmed = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SupabaseConfig.isConfigured, !trimmed.isEmpty,
              let base = SupabaseConfig.urlString,
              let key = SupabaseConfig.anonKey else { return [] }

        guard let url = URL(string: base + "/rest/v1/rpc/search_services") else {
            return []
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        applyAuthHeaders(to: &request, key: key)
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: ["query": trimmed])

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard Self.isSuccess(response) else { return [] }
            return try JSONDecoder().decode([CatalogService].self, from: data)
        } catch {
            return []
        }
    }

    // MARK: - Helpers

    /// Adds the Supabase anon-key auth headers required by every PostgREST call.
    /// The anon key goes in both `apikey` and a Bearer `Authorization` header.
    private func applyAuthHeaders(to request: inout URLRequest, key: String) {
        request.setValue(key, forHTTPHeaderField: "apikey")
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
    }

    /// `true` for 2xx HTTP responses; treats a non-HTTP response as success so
    /// non-standard transports don't get rejected outright.
    private static func isSuccess(_ response: URLResponse) -> Bool {
        guard let http = response as? HTTPURLResponse else { return true }
        return (200..<300).contains(http.statusCode)
    }

    /// Merges `remote` on top of `local`, keyed by `CatalogService.id`. Remote
    /// rows override local rows with the same id and append new ones; local-only
    /// rows are retained. Result is sorted popular-first, then by name, to match
    /// the remote `order=` clause and keep ordering stable across sources.
    private static func merge(local: [CatalogService], remote: [CatalogService]) -> [CatalogService] {
        var byID: [String: CatalogService] = [:]
        var order: [String] = []

        func absorb(_ entry: CatalogService) {
            if byID[entry.id] == nil {
                order.append(entry.id)
            }
            byID[entry.id] = entry   // last writer wins -> remote overrides local
        }

        local.forEach(absorb)
        remote.forEach(absorb)

        let merged = order.compactMap { byID[$0] }
        return merged.sorted { lhs, rhs in
            if lhs.popular != rhs.popular {
                return lhs.popular && !rhs.popular
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }
}
