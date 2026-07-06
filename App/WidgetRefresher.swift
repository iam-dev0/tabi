//
//  WidgetRefresher.swift
//  Tabi
//
//  APP TARGET ONLY ("SubscriptionTracker").
//
//  Bridges live SwiftData `Subscription` models into the codable
//  `WidgetSnapshot` that lives in the shared App Group, then asks WidgetKit to
//  reload its timelines. Call `WidgetRefresher.refresh(...)` after any mutation
//  to the subscription set (add / edit / delete / archive / import) so the
//  Home Screen and Lock Screen widgets stay in sync.
//

import Foundation
import SwiftData
import WidgetKit

// MARK: - WidgetRefresher

/// Builds a `WidgetSnapshot` from the current subscriptions + user settings and
/// publishes it to the shared store, then reloads all widget timelines.
enum WidgetRefresher {

    /// Recompute the widget snapshot and refresh every widget timeline.
    ///
    /// - Parameters:
    ///   - subs: The current subscriptions (archived ones are filtered out by
    ///           the summary / upcoming calculators).
    ///   - settings: The app settings, used for the display currency and whether
    ///               mixed currencies are converted to that single currency.
    ///   - currency: Currency service used for formatting and conversion.
    @MainActor
    static func refresh(subs: [Subscription],
                        settings: AppSettings,
                        currency: CurrencyService = .shared) {
        let snapshot = makeSnapshot(subs: subs, settings: settings, currency: currency)
        WidgetDataStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    // MARK: - Snapshot Construction

    /// Pure builder that maps live models into the codable snapshot. Split out so
    /// it can be unit-tested without touching WidgetKit.
    @MainActor
    static func makeSnapshot(subs: [Subscription],
                             settings: AppSettings,
                             currency: CurrencyService = .shared) -> WidgetSnapshot {
        let displayCurrency = settings.defaultCurrencyCode
        let converting = settings.conversionEnabled

        // Aggregated totals (respecting the convert-to-default-currency setting).
        let summary = SummaryCalculator.summary(
            for: subs,
            displayCurrency: displayCurrency,
            converting: converting,
            currency: currency
        )

        // The totals are always presented in the user's display currency. When
        // conversion is off the totals are raw mixed-currency sums, but showing
        // them under the default currency symbol keeps the glanceable widget
        // consistent and uncluttered.
        let monthlyText = currency.format(summary.monthlyTotal, currencyCode: displayCurrency)
        let yearlyText = currency.format(summary.yearlyTotal, currencyCode: displayCurrency)

        let renewalsThisWeek = RenewalCalculator.renewalsThisWeek(subs)

        // Up to five soonest upcoming renewals (active only, ascending by date).
        let upcomingSubs = RenewalCalculator.upcoming(subs, limit: 5)
        let upcomingItems = upcomingSubs.map { sub in
            makeItem(for: sub, currency: currency)
        }

        return WidgetSnapshot(
            monthlyTotalText: monthlyText,
            yearlyTotalText: yearlyText,
            activeCount: summary.activeCount,
            renewalsThisWeek: renewalsThisWeek,
            upcoming: upcomingItems,
            generatedAt: Date()
        )
    }

    // MARK: - Item Mapping

    /// Maps a single subscription into a flat, codable `WidgetItem`.
    @MainActor
    private static func makeItem(for sub: Subscription,
                                 currency: CurrencyService) -> WidgetItem {
        // Per-row amount is always in the subscription's OWN currency. Only the
        // widget's monthly total (the dashboard figure) is ever converted.
        let amountText = currency.format(sub.price, currencyCode: sub.currencyCode)

        // A short, glanceable date for the next renewal (e.g. "Jun 24").
        let dateText = Self.shortDateFormatter.string(from: sub.nextRenewalDate)

        // Resolve a symbol the widget can render with SF Symbols. Remote/monogram
        // icons fall back to the subscription's category symbol since widgets
        // cannot perform async image loads in the shared snapshot.
        let symbolName: String
        switch sub.iconType {
        case .symbol:
            symbolName = sub.iconName.isEmpty ? sub.category.symbol : sub.iconName
        case .remote, .monogram:
            symbolName = sub.category.symbol
        }

        return WidgetItem(
            id: sub.id.uuidString,
            name: sub.name.isEmpty ? "Subscription" : sub.name,
            amountText: amountText,
            dateText: dateText,
            daysText: sub.statusText,
            symbol: symbolName,
            bgHex: sub.iconBackgroundHex
        )
    }

    // MARK: - Formatters

    /// Reused short-date formatter (e.g. "Jun 24") for renewal dates.
    private static let shortDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.setLocalizedDateFormatFromTemplate("MMM d")
        return formatter
    }()
}
