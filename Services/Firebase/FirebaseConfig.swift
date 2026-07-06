import Foundation

// MARK: - Firebase Configuration

/// Read-only access to the Firebase credentials the app needs to write feedback
/// into Cloud Firestore via its REST API.
///
/// Credentials are loaded from a bundled property list named
/// `FirebaseConfig.plist` (keys `FirebaseProjectID` and `FirebaseAPIKey`). If
/// that file is absent the loader falls back to `Info.plist` keys of the same
/// name, which is handy for build-time injection.
///
/// Anything empty, or still containing a placeholder marker (`YOUR_` or `<`), is
/// treated as missing so a half-filled template never ships as if it were real
/// configuration.
///
/// ## Security
/// The value stored under `FirebaseAPIKey` is the **public Web API key** — the
/// same value Firebase prints into every web app's `firebaseConfig` snippet. It
/// is intentionally safe to embed in the shipped binary: it only identifies the
/// project to Google's APIs and grants nothing on its own. What a request may
/// actually do is decided server-side by **Firestore Security Rules** (see
/// `firebase/firestore.rules`), which deny all anonymous-internet writes and
/// allow only authenticated, shape-validated `create`s on the `feedback`
/// collection.
///
/// A Firebase **service-account private key** must **never** be placed here or
/// anywhere else in the app. It bypasses Security Rules and grants full project
/// admin; embedded in a client it can be extracted from the binary and used to
/// take over the entire project. Private-key writes belong only in a trusted
/// server (e.g. a Cloud Function), never in the device build.
enum FirebaseConfig {

    // MARK: Plist Keys

    private enum Key {
        static let projectID = "FirebaseProjectID"
        static let apiKey = "FirebaseAPIKey"
    }

    private static let plistName = "FirebaseConfig"

    /// The project this app already uses for static hosting (logos +
    /// `catalog.json`). Used as the default when no project id is configured so
    /// the only value a contributor must supply is the public Web API key.
    private static let defaultProjectID = "simple-sub-tracker-803ac"

    // MARK: Cached Values

    /// The merged credential dictionary, resolved once on first access.
    /// Prefers the dedicated `FirebaseConfig.plist`; falls back to the main
    /// bundle's `Info.plist`. Missing files yield an empty dictionary — no
    /// crashes, no fatal errors.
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
        for key in [Key.projectID, Key.apiKey] {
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

    /// The Firebase / Google Cloud project id, e.g. `simple-sub-tracker-803ac`.
    /// Falls back to the project already used for hosting.
    static var projectID: String {
        values[Key.projectID] ?? defaultProjectID
    }

    /// The **public Web API key** (Project settings → General → Web API key).
    /// `nil` when unconfigured. Safe to ship: access is constrained by Firestore
    /// Security Rules, never by this key. Never store a service-account key here.
    static var apiKey: String? {
        values[Key.apiKey]
    }

    /// `true` only when a non-empty Web API key and a project id are present.
    /// Callers should gate all Firebase networking on this flag.
    static var isConfigured: Bool {
        (apiKey?.isEmpty == false) && !projectID.isEmpty
    }
}
