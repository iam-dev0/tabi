import Foundation

// MARK: - FirebaseAuthClient

/// Mints short-lived Firebase **Anonymous Authentication** ID tokens via the
/// Identity Toolkit REST API, with no Firebase SDK and no embedded secret.
///
/// ## Why anonymous auth?
/// We want feedback writes to be restricted — *not everyone on the internet* may
/// write to the `feedback` collection. The secure way to enforce that from a
/// client (without shipping a private key, which would be catastrophic — see
/// `FirebaseConfig`) is to gate writes behind authentication and let Firestore
/// Security Rules require `request.auth != null`. The app signs in anonymously,
/// receives a signed ID token, and presents it as a Bearer token on each
/// Firestore write. Rules then deny any unauthenticated request and validate the
/// document shape (`firebase/firestore.rules`). The only embedded credential is
/// the **public** Web API key.
///
/// ## Token lifecycle
/// Tokens are valid for ~1 hour. We:
///   1. Reuse an in-memory token while it is still fresh.
///   2. Otherwise refresh it using a persisted refresh token (Secure Token API),
///      so repeat submitters reuse the *same* anonymous user instead of creating
///      a new one every time.
///   3. Otherwise sign up a brand-new anonymous user (Identity Toolkit API) and
///      persist its refresh token.
///
/// Nothing here ever throws to the caller of `idToken()`; failures resolve to
/// `nil` and the feedback flow surfaces a friendly error.
@MainActor
final class FirebaseAuthClient {

    static let shared = FirebaseAuthClient()

    /// A live, non-expired anonymous session.
    private struct Session {
        let idToken: String
        let uid: String
        let expiry: Date
    }

    private var session: Session?

    /// Persisted refresh token + uid, so the anonymous identity survives app
    /// launches and we don't mint a new user per submission.
    private enum StoreKey {
        static let refreshToken = "firebaseAnonRefreshToken"
        static let uid = "firebaseAnonUID"
    }

    private var store: UserDefaults { AppGroup.defaults }

    // MARK: - Public API

    /// Returns a fresh `(idToken, uid)` pair, or `nil` if Firebase is
    /// unconfigured or every auth attempt fails. Never throws.
    func idToken() async -> (token: String, uid: String)? {
        guard FirebaseConfig.isConfigured, let apiKey = FirebaseConfig.apiKey else {
            return nil
        }

        // 1. Reuse an in-memory token with comfortable headroom before expiry.
        if let session, session.expiry > Date().addingTimeInterval(120) {
            return (session.idToken, session.uid)
        }

        // 2. Try to refresh using a persisted refresh token.
        if let refreshToken = store.string(forKey: StoreKey.refreshToken),
           let refreshed = await refresh(refreshToken: refreshToken, apiKey: apiKey) {
            return refreshed
        }

        // 3. Fall back to a fresh anonymous sign-up.
        return await signUpAnonymously(apiKey: apiKey)
    }

    // MARK: - Identity Toolkit: anonymous sign-up

    private func signUpAnonymously(apiKey: String) async -> (token: String, uid: String)? {
        let endpoint = "https://identitytoolkit.googleapis.com/v1/accounts:signUp?key=\(apiKey)"
        guard let url = URL(string: endpoint) else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(
            withJSONObject: ["returnSecureToken": true]
        )

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard Self.isSuccess(response) else { return nil }
            let decoded = try JSONDecoder().decode(SignUpResponse.self, from: data)
            return adopt(
                idToken: decoded.idToken,
                refreshToken: decoded.refreshToken,
                uid: decoded.localId,
                expiresIn: decoded.expiresIn
            )
        } catch {
            return nil
        }
    }

    // MARK: - Secure Token API: refresh

    private func refresh(refreshToken: String, apiKey: String) async -> (token: String, uid: String)? {
        let endpoint = "https://securetoken.googleapis.com/v1/token?key=\(apiKey)"
        guard let url = URL(string: endpoint) else { return nil }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        let form = "grant_type=refresh_token&refresh_token=\(refreshToken)"
        request.httpBody = form.data(using: .utf8)

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            // A revoked/invalid refresh token returns 4xx — clear it so the next
            // attempt re-signs-up cleanly rather than looping on a dead token.
            guard Self.isSuccess(response) else {
                store.removeObject(forKey: StoreKey.refreshToken)
                return nil
            }
            let decoded = try JSONDecoder().decode(RefreshResponse.self, from: data)
            return adopt(
                idToken: decoded.idToken,
                refreshToken: decoded.refreshToken,
                uid: decoded.userId,
                expiresIn: decoded.expiresIn
            )
        } catch {
            return nil
        }
    }

    // MARK: - Helpers

    /// Stores a freshly-minted token in memory + persists the refresh token/uid.
    private func adopt(
        idToken: String,
        refreshToken: String,
        uid: String,
        expiresIn: String
    ) -> (token: String, uid: String) {
        let seconds = TimeInterval(expiresIn) ?? 3600
        session = Session(
            idToken: idToken,
            uid: uid,
            expiry: Date().addingTimeInterval(seconds)
        )
        store.set(refreshToken, forKey: StoreKey.refreshToken)
        store.set(uid, forKey: StoreKey.uid)
        return (idToken, uid)
    }

    private static func isSuccess(_ response: URLResponse) -> Bool {
        guard let http = response as? HTTPURLResponse else { return true }
        return (200..<300).contains(http.statusCode)
    }

    // MARK: - Response shapes

    private struct SignUpResponse: Decodable {
        let idToken: String
        let refreshToken: String
        let localId: String
        let expiresIn: String
    }

    /// The Secure Token API returns snake_case keys.
    private struct RefreshResponse: Decodable {
        let idToken: String
        let refreshToken: String
        let userId: String
        let expiresIn: String

        enum CodingKeys: String, CodingKey {
            case idToken = "id_token"
            case refreshToken = "refresh_token"
            case userId = "user_id"
            case expiresIn = "expires_in"
        }
    }
}
