import SwiftUI

/// A horizontally-scrolling strip of the next handful of upcoming renewals,
/// rendered as small, premium cards. Each card shows the renewal day/month,
/// the subscription's colorful icon, its name, and the amount in its own currency.
///
/// The view hides itself entirely when there are no upcoming renewals so the
/// Home screen never shows an empty, dangling section.
struct RenewalTimelineView: View {
    let subs: [Subscription]

    init(subs: [Subscription]) {
        self.subs = subs
    }

    /// The next ~6 active renewals, sorted ascending by renewal date.
    private var items: [Subscription] {
        RenewalCalculator.upcoming(subs, limit: 6)
    }

    var body: some View {
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                header

                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(items) { sub in
                            RenewalTimelineCard(sub: sub)
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                }
                // Let cards breathe to the screen edges while keeping content padding.
                .padding(.horizontal, -2)
            }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "calendar")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.accent)

            Text("Renewal timeline")
                .font(.headline)
                .foregroundStyle(.primary)

            Spacer(minLength: 0)
        }
    }
}

// MARK: - Card

/// A single compact renewal card: date pill, icon, name, and amount.
private struct RenewalTimelineCard: View {
    @Environment(\.colorScheme) private var scheme

    let sub: Subscription

    private let cardWidth: CGFloat = 150

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Top row: icon (leading) + status chip (trailing), baseline-aligned.
            HStack(alignment: .top, spacing: 6) {
                IconBadge(sub, size: 40)
                Spacer(minLength: 4)
                StatusChip(sub.statusText, tone: StatusChip.tone(for: sub))
                    .fixedSize()
            }

            Spacer(minLength: 10)

            // Name.
            Text(sub.name.isEmpty ? "Subscription" : sub.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
                .truncationMode(.tail)

            // Date · amount, aligned across cards.
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(dateText)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text(amountText)
                    .font(.system(.subheadline, design: .rounded).weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.top, 5)
        }
        .padding(14)
        .frame(width: cardWidth, height: 132, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .fill(Theme.cardColor(scheme))
        )
        .overlay(
            RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                .strokeBorder(
                    Color.white.opacity(scheme == .dark ? 0.06 : 0),
                    lineWidth: 1
                )
        )
        .shadow(
            color: Color.black.opacity(scheme == .dark ? 0 : 0.06),
            radius: 14,
            x: 0,
            y: 8
        )
    }

    // MARK: Formatting

    /// Short renewal date, e.g. "Jun 20".
    private var dateText: String {
        sub.nextRenewalDate.formatted(.dateTime.month(.abbreviated).day())
    }

    /// Amount shown on the card, always in the subscription's OWN currency.
    /// Only the dashboard total converts.
    private var amountText: String {
        CurrencyService.shared.format(sub.price, currencyCode: sub.currencyCode)
    }
}

// MARK: - Preview

#Preview {
    let samples: [Subscription] = {
        let netflix = Subscription(
            name: "Netflix",
            price: 15.49,
            currencyCode: "USD",
            billingCycleRaw: BillingCycle.monthly.rawValue,
            nextRenewalDate: Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now,
            categoryRaw: SubscriptionCategory.streaming.rawValue,
            iconName: "play.tv.fill",
            iconBackgroundHex: "#FF5A6E"
        )
        let spotify = Subscription(
            name: "Spotify",
            price: 9.99,
            currencyCode: "USD",
            nextRenewalDate: Calendar.current.date(byAdding: .day, value: 4, to: .now) ?? .now,
            categoryRaw: SubscriptionCategory.music.rawValue,
            iconName: "music.note",
            iconBackgroundHex: "#34D8B0"
        )
        let icloud = Subscription(
            name: "iCloud+",
            price: 2.99,
            currencyCode: "USD",
            nextRenewalDate: Calendar.current.date(byAdding: .day, value: 12, to: .now) ?? .now,
            categoryRaw: SubscriptionCategory.cloud.rawValue,
            iconName: "cloud.fill",
            iconBackgroundHex: "#2DB7FF"
        )
        return [netflix, spotify, icloud]
    }()

    return ZStack {
        ScreenBackground()
        RenewalTimelineView(subs: samples)
            .padding()
    }
}
