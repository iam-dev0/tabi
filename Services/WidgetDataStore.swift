import Foundation

// MARK: - Widget Item

/// A single glanceable upcoming-renewal entry surfaced to the widget timeline.
/// Pre-formatted strings only — the widget target has no access to the
/// `Subscription` @Model type or `CurrencyService`, so the app prepares text here.
struct WidgetItem: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let amountText: String
    let dateText: String
    let daysText: String
    let symbol: String
    let bgHex: String

    init(
        id: String,
        name: String,
        amountText: String,
        dateText: String,
        daysText: String,
        symbol: String,
        bgHex: String
    ) {
        self.id = id
        self.name = name
        self.amountText = amountText
        self.dateText = dateText
        self.daysText = daysText
        self.symbol = symbol
        self.bgHex = bgHex
    }
}

// MARK: - Widget Snapshot

/// Immutable snapshot of the user's subscription state, written by the app
/// (see `WidgetRefresher`) and read by the widget extension. Everything is
/// pre-computed and pre-formatted so the widget can render without business logic.
struct WidgetSnapshot: Codable {
    let monthlyTotalText: String
    let yearlyTotalText: String
    let activeCount: Int
    let renewalsThisWeek: Int
    let upcoming: [WidgetItem]
    let generatedAt: Date

    init(
        monthlyTotalText: String,
        yearlyTotalText: String,
        activeCount: Int,
        renewalsThisWeek: Int,
        upcoming: [WidgetItem],
        generatedAt: Date
    ) {
        self.monthlyTotalText = monthlyTotalText
        self.yearlyTotalText = yearlyTotalText
        self.activeCount = activeCount
        self.renewalsThisWeek = renewalsThisWeek
        self.upcoming = upcoming
        self.generatedAt = generatedAt
    }

    /// Sample data used for widget galleries, previews and the empty/first-run state.
    static var placeholder: WidgetSnapshot {
        WidgetSnapshot(
            monthlyTotalText: "$48.30",
            yearlyTotalText: "$579.60",
            activeCount: 6,
            renewalsThisWeek: 2,
            upcoming: [
                WidgetItem(
                    id: "placeholder-netflix",
                    name: "Netflix",
                    amountText: "$15.49",
                    dateText: "Jun 21",
                    daysText: "in 4 days",
                    symbol: "play.tv.fill",
                    bgHex: "#FF5A6E"
                ),
                WidgetItem(
                    id: "placeholder-spotify",
                    name: "Spotify",
                    amountText: "$10.99",
                    dateText: "Jun 23",
                    daysText: "in 6 days",
                    symbol: "music.note",
                    bgHex: "#34D8B0"
                ),
                WidgetItem(
                    id: "placeholder-icloud",
                    name: "iCloud+",
                    amountText: "$2.99",
                    dateText: "Jun 28",
                    daysText: "in 11 days",
                    symbol: "cloud.fill",
                    bgHex: "#5B6CFF"
                )
            ],
            generatedAt: Date(timeIntervalSince1970: 1_718_582_400)
        )
    }
}

// MARK: - Widget Data Store

/// Bridge between the app and the widget extension, backed by the shared
/// App Group `UserDefaults`. The app encodes a `WidgetSnapshot` here on any
/// data change; the widget timeline provider decodes it.
enum WidgetDataStore {
    static let key = "widget_snapshot_v1"

    /// Encodes and persists the snapshot into the shared App Group defaults.
    static func save(_ snapshot: WidgetSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }
        AppGroup.defaults.set(data, forKey: key)
    }

    /// Decodes the most recently saved snapshot, or `nil` if none exists yet.
    static func load() -> WidgetSnapshot? {
        guard let data = AppGroup.defaults.data(forKey: key) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(WidgetSnapshot.self, from: data)
    }
}
