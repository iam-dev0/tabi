import Foundation
import UIKit

// MARK: - FeedbackService

/// Submits user feedback (bug reports / ideas) into Cloud Firestore using the
/// Firestore REST API, authenticated with a short-lived Firebase Anonymous Auth
/// token.
///
/// ## Security posture
/// - The only embedded credential is the **public** Web API key (`FirebaseConfig`).
/// - Every write carries a Bearer ID token from `FirebaseAuthClient`, so
///   Firestore Security Rules can require `request.auth != null` and reject the
///   open internet.
/// - Rules (`firebase/firestore.rules`) further restrict the `feedback`
///   collection to *create-only*, validate the document shape, and forbid reads,
///   updates and deletes from clients. The collection is therefore append-only
///   from the app and readable only by you (Firebase console / Admin SDK).
///
/// Writes a document shaped like:
/// ```
/// feedback/{autoId} = {
///   type, message, email, appVersion, platform, device, locale, uid, createdAt
/// }
/// ```
@MainActor
final class FeedbackService {

    static let shared = FeedbackService()

    // MARK: - Errors

    enum SubmitError: LocalizedError {
        case notConfigured
        case authFailed
        case requestFailed
        case server(Int)

        var errorDescription: String? {
            switch self {
            case .notConfigured:
                return "Feedback isn't set up yet. Please try again later."
            case .authFailed:
                return "Couldn't reach the feedback service. Check your connection and try again."
            case .requestFailed:
                return "Something went wrong sending your feedback. Please try again."
            case .server(let code):
                return "The feedback service returned an error (\(code)). Please try again."
            }
        }
    }

    // MARK: - Submit

    /// Sends `draft` to Firestore. Throws a `SubmitError` on any failure so the
    /// UI can show a friendly message and keep the user's typed text.
    func submit(_ draft: FeedbackDraft) async throws {
        guard FirebaseConfig.isConfigured else {
            throw SubmitError.notConfigured
        }

        // Authenticate (anonymous) so Security Rules accept the write.
        guard let auth = await FirebaseAuthClient.shared.idToken() else {
            throw SubmitError.authFailed
        }

        let projectID = FirebaseConfig.projectID
        let endpoint = "https://firestore.googleapis.com/v1/projects/\(projectID)/databases/(default)/documents/feedback"
        guard let url = URL(string: endpoint) else {
            throw SubmitError.requestFailed
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(auth.token)", forHTTPHeaderField: "Authorization")
        request.httpBody = try? JSONSerialization.data(
            withJSONObject: documentBody(for: draft, uid: auth.uid)
        )

        do {
            let (_, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw SubmitError.requestFailed
            }
            guard (200..<300).contains(http.statusCode) else {
                throw SubmitError.server(http.statusCode)
            }
        } catch let error as SubmitError {
            throw error
        } catch {
            throw SubmitError.requestFailed
        }
    }

    // MARK: - Firestore document encoding

    /// Builds the Firestore REST document payload (typed `fields` map). Keys here
    /// must stay in sync with the `hasOnly([...])` allow-list in the rules.
    private func documentBody(for draft: FeedbackDraft, uid: String) -> [String: Any] {
        var fields: [String: Any] = [
            "type":       ["stringValue": draft.category.firestoreValue],
            "message":    ["stringValue": draft.trimmedMessage],
            "email":      ["stringValue": draft.trimmedEmail],
            "appVersion": ["stringValue": Self.appVersion],
            "platform":   ["stringValue": Self.platform],
            "device":     ["stringValue": Self.deviceModel],
            "locale":     ["stringValue": Locale.current.identifier],
            "uid":        ["stringValue": uid],
        ]
        fields["createdAt"] = ["timestampValue": Self.timestamp.string(from: Date())]
        return ["fields": fields]
    }

    // MARK: - Metadata

    private static let timestamp: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    private static var appVersion: String {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(version) (\(build))"
    }

    private static var platform: String {
        "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)"
    }

    /// Hardware model identifier, e.g. "iPhone15,2". Falls back to the generic
    /// `UIDevice.model` ("iPhone") on the simulator or if `uname` is unavailable.
    private static var deviceModel: String {
        var systemInfo = utsname()
        uname(&systemInfo)
        let identifier = withUnsafeBytes(of: &systemInfo.machine) { raw -> String in
            let bytes = raw.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
        let trimmed = identifier.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? UIDevice.current.model : trimmed
    }
}
