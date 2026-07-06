import Foundation
import SwiftData

#if DEBUG
/// DEBUG-only demo seeding. Compiled out of Release builds entirely.
///
/// Activated only when the process is launched with the environment variable
/// `SEED_SAMPLE=1` (e.g. via an Xcode scheme or `simctl launch`). Used to
/// populate the dashboard for previews, demos, and screenshots. It is a no-op
/// if the store already contains subscriptions, so it never duplicates data.
enum SampleData {

    static var isRequested: Bool {
        ProcessInfo.processInfo.environment["SEED_SAMPLE"] == "1"
    }

    @MainActor
    static func seedIfNeeded(_ context: ModelContext) {
        // Don't seed twice.
        let existing = (try? context.fetch(FetchDescriptor<Subscription>())) ?? []
        guard existing.isEmpty else { return }

        for sub in makeSamples() {
            context.insert(sub)
        }
        try? context.save()
    }

    private static func day(_ offset: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: offset, to: .now) ?? .now
    }

    /// Base URL for the hosted brand logos (Firebase Hosting). Sample rows use
    /// the same `.remote` icons the catalog ships, so the demo dashboard shows
    /// real logos. `iconName` stays set as the SF Symbol fallback.
    private static let logoBase = "https://simple-sub-tracker-803ac.web.app/logos"

    private static func makeSamples() -> [Subscription] {
        [
            Subscription(
                name: "Netflix", price: 15.49, currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                startDate: day(-28), nextRenewalDate: day(0),
                categoryRaw: SubscriptionCategory.streaming.rawValue,
                iconTypeRaw: IconType.remote.rawValue,
                iconName: "play.tv.fill",
                iconURLString: "\(logoBase)/netflix.png",
                iconBackgroundHex: "#E50914",
                reminderEnabled: true, reminderOffsetDays: 1
            ),
            Subscription(
                name: "Spotify", price: 11.99, currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                startDate: day(-20), nextRenewalDate: day(3),
                categoryRaw: SubscriptionCategory.music.rawValue,
                iconTypeRaw: IconType.remote.rawValue,
                iconName: "music.note",
                iconURLString: "\(logoBase)/spotify.png",
                iconBackgroundHex: "#1DB954",
                reminderEnabled: true, reminderOffsetDays: 1
            ),
            Subscription(
                name: "iCloud+", price: 2.99, currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                startDate: day(-12), nextRenewalDate: day(6),
                categoryRaw: SubscriptionCategory.cloud.rawValue,
                iconTypeRaw: IconType.remote.rawValue,
                iconName: "cloud.fill",
                iconURLString: "\(logoBase)/icloud.png",
                iconBackgroundHex: "#3693F3",
                reminderEnabled: true, reminderOffsetDays: 3
            ),
            Subscription(
                name: "Notion", price: 96, currencyCode: "USD",
                billingCycleRaw: BillingCycle.yearly.rawValue,
                startDate: day(-90), nextRenewalDate: day(14),
                categoryRaw: SubscriptionCategory.software.rawValue,
                iconTypeRaw: IconType.remote.rawValue,
                iconName: "app.badge.fill",
                iconURLString: "\(logoBase)/notion.png",
                iconBackgroundHex: "#000000",
                reminderEnabled: true, reminderOffsetDays: 7
            ),
            Subscription(
                name: "Disney+", price: 13.99, currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                startDate: day(-5), nextRenewalDate: day(25),
                categoryRaw: SubscriptionCategory.streaming.rawValue,
                iconTypeRaw: IconType.remote.rawValue,
                iconName: "sparkles.tv.fill",
                iconURLString: "\(logoBase)/disney-plus.png",
                iconBackgroundHex: "#113CCF",
                reminderEnabled: false, reminderOffsetDays: 1
            ),
            Subscription(
                name: "ChatGPT Plus", price: 20, currencyCode: "USD",
                billingCycleRaw: BillingCycle.monthly.rawValue,
                startDate: day(-8), nextRenewalDate: day(9),
                categoryRaw: SubscriptionCategory.software.rawValue,
                iconTypeRaw: IconType.remote.rawValue,
                iconName: "bolt.fill",
                iconURLString: "\(logoBase)/chatgpt.png",
                iconBackgroundHex: "#10A37F",
                reminderEnabled: true, reminderOffsetDays: 1
            ),
        ]
    }
}
#endif
