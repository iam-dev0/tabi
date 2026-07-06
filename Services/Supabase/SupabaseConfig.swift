import Foundation

// MARK: - Supabase Configuration

/// Read-only access to the Supabase credentials this app needs to talk to the
/// hosted catalog (`services` table).
///
/// Credentials are loaded from a bundled property list named
/// `SupabaseConfig.plist` (keys `SupabaseURL` and `SupabaseAnonKey`). If that
/// file is absent the loader falls back to `Info.plist` keys of the same name,
/// which is handy for build-time injection via xcconfig / `Info.plist`
/// substitution.
///
/// Anything empty, or still containing a placeholder marker (`YOUR_` or `<`),
/// is treated as missing so a half-filled template never ships as if it were
/// real configuration.
///
/// ## Security
/// The value stored under `SupabaseAnonKey` is the **anon / publishable** key.
/// It is intentionally safe to embed in the shipped binary: it grants only the
/// permissions allowed by Row Level Security. The `services` table allows
/// `SELECT` to everyone but restricts all writes to admins, so an anonymous
/// client can read the catalog and nothing more.
///
/// The `service_role` / secret key must **never** be placed here or anywhere
/// else in the app — it bypasses RLS and would expose full database access.
enum SupabaseConfig {

    // MARK: Plist Keys

    private enum Key {
        static let url = "SupabaseURL"
        static let anonKey = "SupabaseAnonKey"
    }

    private static let plistName = "SupabaseConfig"

    // MARK: Cached Values

    /// The merged credential dictionary, resolved once on first access.
    ///
    /// Prefers the dedicated `SupabaseConfig.plist`; falls back to the main
    /// bundle's `Info.plist`. Missing files simply yield an empty dictionary —
    /// no crashes, no fatal errors.
    private static let values: [String: String] = {
        var result: [String: String] = [:]

        // 1. Dedicated bundled property list, if present.
        if let url = Bundle.main.url(forResource: plistName, withExtension: "plist"),
           let data = try? Data(contentsOf: url),
           let plist = try? PropertyListSerialization.propertyList(
               from: data, options: [], format: nil
           ) as? [String: Any] {
            merge(plist, into: &result)
        }

        // 2. Info.plist fallback for any keys not already provided.
        if let info = Bundle.main.infoDictionary {
            merge(info, into: &result, overwrite: false)
        }

        return result
    }()

    /// Copies the recognised credential keys from `source` into `destination`,
    /// keeping only non-placeholder string values.
    private static func merge(
        _ source: [String: Any],
        into destination: inout [String: String],
        overwrite: Bool = true
    ) {
        for key in [Key.url, Key.anonKey] {
            if !overwrite, destination[key] != nil { continue }
            if let sanitized = sanitized(source[key]) {
                destination[key] = sanitized
            }
        }
    }

    /// Returns a trimmed, validated string, or `nil` when the value is empty or
    /// still a template placeholder (contains `YOUR_` or `<`).
    private static func sanitized(_ value: Any?) -> String? {
        guard let string = value as? String else { return nil }
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard !trimmed.contains("YOUR_"), !trimmed.contains("<") else { return nil }
        return trimmed
    }

    // MARK: Public Accessors

    /// The Supabase project base URL, e.g. `https://abcd1234.supabase.co`.
    /// `nil` when unconfigured.
    static var urlString: String? {
        values[Key.url]
    }

    /// The Supabase **anon / publishable** API key. `nil` when unconfigured.
    ///
    /// Safe to ship: access is constrained by Row Level Security. Never store
    /// the `service_role` secret key here.
    static var anonKey: String? {
        values[Key.anonKey]
    }

    /// The project base URL parsed from `urlString`, or `nil` if absent/invalid.
    static var baseURL: URL? {
        urlString.flatMap(URL.init(string:))
    }

    /// `true` only when both a valid base URL and a non-empty anon key are
    /// present. Callers should gate all Supabase networking on this flag and
    /// fall back to the bundled catalog when it is `false`.
    static var isConfigured: Bool {
        baseURL != nil && (anonKey?.isEmpty == false)
    }
}
