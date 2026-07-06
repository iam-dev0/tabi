import SwiftUI

/// A single, clean subscription row used inside the Home list cards.
///
/// Layout: a colorful `IconBadge` on the leading edge, the service name and a
/// secondary "cycle • next date" line in the middle, and the formatted price
/// with a glanceable `StatusChip` trailing. No heavy dividers — the row is meant
/// to sit inside a soft card and feel airy and premium.
struct SubscriptionRowView: View {
    private let sub: Subscription

    /// - Parameter sub: The subscription to render. The price always shows in the
    ///   subscription's own currency; only the dashboard total converts.
    init(_ sub: Subscription) {
        self.sub = sub
    }

    var body: some View {
        HStack(spacing: 14) {
            IconBadge(sub, size: 46)

            VStack(alignment: .leading, spacing: 3) {
                Text(sub.name.isEmpty ? "Untitled" : sub.name)
                    .font(.headline)
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .truncationMode(.tail)

                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 6) {
                Text(priceText)
                    .font(.system(.subheadline, design: .rounded).weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .monospacedDigit()

                StatusChip(sub.statusText, tone: StatusChip.tone(for: sub))
            }
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
    }

    // MARK: - Derived Content

    /// "Monthly • Renews Jun 24" style secondary line.
    private var subtitle: String {
        "\(sub.billingCycle.label) • \(renewalDescription)"
    }

    /// A friendly description of when the next renewal happens.
    private var renewalDescription: String {
        let days = sub.daysUntilRenewal
        switch days {
        case ..<0:  return "Renewed \(formattedDate)"
        case 0:     return "Renews today"
        case 1:     return "Renews tomorrow"
        default:    return "Renews \(formattedDate)"
        }
    }

    private var formattedDate: String {
        sub.nextRenewalDate.formatted(.dateTime.month(.abbreviated).day())
    }

    /// The price, always shown in the subscription's OWN currency. Conversion is
    /// reserved for the dashboard total only — individual rows never convert, so
    /// each service reads exactly as you pay for it.
    private var priceText: String {
        CurrencyService.shared.format(sub.price, currencyCode: sub.currencyCode)
    }

    private var accessibilityLabel: String {
        "\(sub.name.isEmpty ? "Untitled" : sub.name), \(priceText), \(sub.billingCycle.label). \(sub.statusText)."
    }
}

// MARK: - Preview

#Preview("Subscription Rows") {
    let netflix = Subscription(
        name: "Netflix",
        price: 15.49,
        currencyCode: "USD",
        billingCycleRaw: BillingCycle.monthly.rawValue,
        nextRenewalDate: Calendar.current.date(byAdding: .day, value: 3, to: .now) ?? .now,
        categoryRaw: SubscriptionCategory.streaming.rawValue,
        iconTypeRaw: IconType.symbol.rawValue,
        iconName: "play.tv.fill",
        iconBackgroundHex: "#FF5A6E"
    )

    let spotify = Subscription(
        name: "Spotify",
        price: 9.99,
        currencyCode: "USD",
        billingCycleRaw: BillingCycle.monthly.rawValue,
        nextRenewalDate: .now,
        categoryRaw: SubscriptionCategory.music.rawValue,
        iconTypeRaw: IconType.monogram.rawValue,
        iconName: "S",
        iconBackgroundHex: "#34D8B0"
    )

    let icloud = Subscription(
        name: "iCloud+",
        price: 2.99,
        currencyCode: "USD",
        billingCycleRaw: BillingCycle.yearly.rawValue,
        nextRenewalDate: Calendar.current.date(byAdding: .day, value: 40, to: .now) ?? .now,
        categoryRaw: SubscriptionCategory.cloud.rawValue,
        iconTypeRaw: IconType.symbol.rawValue,
        iconName: "icloud.fill",
        iconBackgroundHex: "#5B6CFF"
    )

    return VStack(spacing: 0) {
        SubscriptionRowView(netflix)
            .softCard()
        SubscriptionRowView(spotify)
            .softCard()
        SubscriptionRowView(icloud)
            .softCard()
    }
    .padding()
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.appBackground(.light))
}
