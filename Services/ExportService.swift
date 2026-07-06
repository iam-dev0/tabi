import Foundation

/// File/data builders for exporting the user's subscriptions.
///
/// `ExportService` is a thin, pure-Foundation layer on top of `CSVService`
/// (for CSV) and `SubscriptionDTO` + `JSONEncoder` (for JSON). It produces
/// raw `Data` and, for sharing, writes that data to a temporary file whose
/// URL can be handed to a `ShareLink` / `UIActivityViewController` so the user
/// can save to Files or AirDrop.
///
/// Nothing here touches SwiftData beyond reading already-fetched `Subscription`
/// models passed in by the caller, and nothing throws to the call site — file
/// writes that fail simply return `nil`, which the UI treats as "couldn't
/// prepare the file."
enum ExportService {

    // MARK: - File names

    /// Canonical export file names, kept in one place so the data and file
    /// builders stay in sync.
    enum Filename {
        static let csv = "subscriptions.csv"
        static let json = "subscriptions.json"
    }

    // MARK: - Data builders

    /// CSV representation of the given subscriptions, UTF-8 encoded.
    ///
    /// Delegates field formatting and escaping to `CSVService.export(_:)`.
    static func csvData(_ subs: [Subscription]) -> Data {
        let text = CSVService.export(subs)
        // UTF-8 encoding of a Swift String never fails, but stay defensive so
        // we always return *some* data rather than crashing.
        return Data(text.utf8)
    }

    /// Pretty-printed JSON array of `SubscriptionDTO` for the given subscriptions.
    ///
    /// Uses ISO-8601 dates and sorted keys for a stable, human-readable,
    /// re-importable format. On the (practically impossible) chance encoding
    /// fails, an empty `[]` payload is returned instead of throwing.
    static func jsonData(_ subs: [Subscription]) -> Data {
        let dtos = subs.map(SubscriptionDTO.init)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        encoder.dateEncodingStrategy = .iso8601

        do {
            return try encoder.encode(dtos)
        } catch {
            // Fall back to a valid, empty JSON array so callers always receive
            // well-formed data.
            return Data("[]".utf8)
        }
    }

    // MARK: - Temp file writer

    /// Writes `data` to a file named `filename` in the system temporary
    /// directory, returning the file URL on success or `nil` on failure.
    ///
    /// Any existing file with the same name is replaced so repeated exports
    /// don't accumulate stale copies or fail on a pre-existing file.
    static func writeTempFile(data: Data, filename: String) -> URL? {
        let directory = FileManager.default.temporaryDirectory
        let url = directory.appendingPathComponent(filename)

        do {
            // Atomic write avoids a half-written file being shared if the
            // process is interrupted mid-write.
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    // MARK: - File builders

    /// Builds a temporary `subscriptions.csv` file for sharing.
    static func csvFile(_ subs: [Subscription]) -> URL? {
        writeTempFile(data: csvData(subs), filename: Filename.csv)
    }

    /// Builds a temporary `subscriptions.json` file for sharing.
    static func jsonFile(_ subs: [Subscription]) -> URL? {
        writeTempFile(data: jsonData(subs), filename: Filename.json)
    }
}
