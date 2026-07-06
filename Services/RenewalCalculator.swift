import Foundation

// MARK: - RenewalCalculator

/// Date math for subscription renewal cycles and upcoming-renewal queries.
enum RenewalCalculator {

    /// Advance a date forward by exactly one billing cycle.
    /// - weekly: +1 week, monthly: +1 month, yearly: +1 year, custom: +customDays days.
    static func advance(_ date: Date, cycle: BillingCycle, customDays: Int) -> Date {
        let calendar = Calendar.current
        var components = DateComponents()
        switch cycle {
        case .weekly:
            components.weekOfYear = 1
        case .monthly:
            components.month = 1
        case .yearly:
            components.year = 1
        case .custom:
            components.day = max(1, customDays)
        }
        return calendar.date(byAdding: components, to: date) ?? date.addingTimeInterval(86_400 * max(1, Double(cycle == .custom ? customDays : 1)))
    }

    /// Roll forward from a start date until the renewal is strictly after the reference date
    /// (comparing by start-of-day). Returns the first renewal that is in the future.
    static func nextRenewal(from start: Date,
                            cycle: BillingCycle,
                            customDays: Int,
                            after reference: Date = .now) -> Date {
        let calendar = Calendar.current
        let referenceDay = calendar.startOfDay(for: reference)
        var candidate = start

        // If the start is already in the future (or today's a future renewal), still roll
        // forward until strictly greater than the reference day.
        var guardCounter = 0
        while calendar.startOfDay(for: candidate) <= referenceDay {
            let advanced = advance(candidate, cycle: cycle, customDays: customDays)
            // Defensive: if advancing does not move the date forward, break to avoid an
            // infinite loop (should not happen with valid cycles/customDays).
            if advanced <= candidate { break }
            candidate = advanced
            guardCounter += 1
            if guardCounter > 100_000 { break }
        }
        return candidate
    }

    /// Active (non-archived) subscriptions sorted by next renewal ascending.
    /// - within: optional window in days from today (inclusive of `days` days out).
    /// - limit: optional maximum number of results.
    static func upcoming(_ subs: [Subscription], within days: Int? = nil, limit: Int? = nil) -> [Subscription] {
        var result = subs
            .filter { !$0.isArchived }
            .sorted { $0.nextRenewalDate < $1.nextRenewalDate }

        if let days {
            let calendar = Calendar.current
            let today = calendar.startOfDay(for: .now)
            guard let windowEnd = calendar.date(byAdding: .day, value: days, to: today) else {
                return Array(result.prefix(limit ?? result.count))
            }
            result = result.filter { sub in
                let renewalDay = calendar.startOfDay(for: sub.nextRenewalDate)
                return renewalDay <= windowEnd
            }
        }

        if let limit {
            result = Array(result.prefix(max(0, limit)))
        }
        return result
    }

    /// Count of active subscriptions renewing within the next 7 days (inclusive of today).
    static func renewalsThisWeek(_ subs: [Subscription]) -> Int {
        upcoming(subs, within: 7).count
    }
}

// MARK: - SubscriptionSummary

/// Aggregated spending totals across a set of subscriptions.
struct SubscriptionSummary {
    let monthlyTotal: Double
    let yearlyTotal: Double
    let activeCount: Int
    let next: Subscription?
}

// MARK: - SummaryCalculator

/// Builds a `SubscriptionSummary` from a set of subscriptions, optionally converting
/// each subscription's normalized cost into a single display currency.
enum SummaryCalculator {

    static func summary(for subs: [Subscription],
                        displayCurrency: String,
                        converting: Bool,
                        currency: CurrencyService = .shared) -> SubscriptionSummary {
        let active = subs.filter { !$0.isArchived }

        var monthlyTotal: Double = 0
        var yearlyTotal: Double = 0

        for sub in active {
            let monthly = sub.monthlyCost
            let yearly = sub.yearlyCost
            if converting {
                monthlyTotal += currency.convert(monthly, from: sub.currencyCode, to: displayCurrency)
                yearlyTotal += currency.convert(yearly, from: sub.currencyCode, to: displayCurrency)
            } else {
                // Not converting: sum raw amounts (potentially mixed currencies).
                monthlyTotal += monthly
                yearlyTotal += yearly
            }
        }

        let next = RenewalCalculator.upcoming(active).first

        return SubscriptionSummary(
            monthlyTotal: monthlyTotal,
            yearlyTotal: yearlyTotal,
            activeCount: active.count,
            next: next
        )
    }
}
