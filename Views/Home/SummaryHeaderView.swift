import SwiftUI

/// Hero card shown at the top of `HomeView`. Surfaces the headline monthly spend,
/// the yearly equivalent, the active subscription count, and a glanceable "next up"
/// pill. Designed as a premium, soft, finance-app style card with a gentle accent
/// gradient that adapts to light and dark mode.
struct SummaryHeaderView: View {
    @Environment(\.colorScheme) private var scheme

    let summary: SubscriptionSummary
    let currencyCode: String
    let nextRenewalText: String

    private let currency: CurrencyService

    init(summary: SubscriptionSummary,
         currencyCode: String,
         nextRenewalText: String,
         currency: CurrencyService = .shared) {
        self.summary = summary
        self.currencyCode = currencyCode
        self.nextRenewalText = nextRenewalText
        self.currency = currency
    }

    // MARK: - Derived strings

    private var monthlyText: String {
        currency.format(summary.monthlyTotal, currencyCode: currencyCode)
    }

    private var yearlyText: String {
        currency.format(summary.yearlyTotal, currencyCode: currencyCode)
    }

    private var activeCountText: String {
        "\(summary.activeCount) active"
    }

    private var hasNext: Bool {
        summary.next != nil && !nextRenewalText.isEmpty
    }

    // MARK: - Body

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            header
            monthlyHero
            Divider()
                .overlay(Color.white.opacity(0.35))
            footer
        }
        .padding(22)
        .background(heroBackground)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cornerLarge, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cornerLarge, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
        .shadow(
            color: Theme.accent.opacity(scheme == .dark ? 0.0 : 0.28),
            radius: 22,
            x: 0,
            y: 14
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Monthly spend \(monthlyText), \(yearlyText) per year, \(activeCountText).")
    }

    // MARK: - Sections

    private var header: some View {
        HStack(spacing: 10) {
            Image(systemName: "creditcard.fill")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(
                    Circle().fill(Color.white.opacity(0.18))
                )
            Text("Monthly spend")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.white.opacity(0.92))
            Spacer()
            Text(currencyCode)
                .font(.caption.weight(.bold))
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule().fill(Color.white.opacity(0.18))
                )
        }
    }

    private var monthlyHero: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(monthlyText)
                    .font(.system(size: 44, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text("/mo")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.8))
            }
            Text("per month across your subscriptions")
                .font(.footnote)
                .foregroundStyle(.white.opacity(0.78))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var footer: some View {
        HStack(alignment: .center, spacing: 12) {
            // Yearly equivalent.
            VStack(alignment: .leading, spacing: 2) {
                Text("Per year")
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .foregroundStyle(.white.opacity(0.7))
                Text(yearlyText)
                    .font(.system(.headline, design: .rounded).weight(.bold))
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            // Next renewal pill (hidden when there is nothing upcoming).
            if hasNext {
                HStack(spacing: 6) {
                    Image(systemName: "calendar")
                        .font(.caption2.weight(.bold))
                    Text(nextPillText)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(
                    Capsule().fill(Color.white.opacity(0.2))
                )
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 1)
                )
            }
        }
    }

    /// Composes a compact "Next: <name> <when>" string for the upcoming pill.
    private var nextPillText: String {
        if let name = summary.next?.name, !name.isEmpty {
            return "\(name) • \(nextRenewalText)"
        }
        return nextRenewalText
    }

    // MARK: - Background

    /// Subtle indigo accent gradient with a faint highlight to keep it premium but quiet.
    private var heroBackground: some View {
        ZStack {
            LinearGradient(
                colors: scheme == .dark
                    ? [Color(hex: "#3D49C9"), Color(hex: "#5B6CFF")]
                    : [Theme.accent, Theme.accentSoft],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Soft radial highlight in the upper-right for depth.
            RadialGradient(
                colors: [Color.white.opacity(0.22), .clear],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 260
            )

            // Faint mint glow bottom-left to echo the brand palette.
            RadialGradient(
                colors: [Theme.mint.opacity(0.22), .clear],
                center: .bottomLeading,
                startRadius: 6,
                endRadius: 220
            )
        }
    }
}

// MARK: - Preview

#Preview("Summary Header") {
    ZStack {
        Color(hex: "#F5F6FB").ignoresSafeArea()
        SummaryHeaderView(
            summary: SubscriptionSummary(
                monthlyTotal: 48.30,
                yearlyTotal: 579.60,
                activeCount: 7,
                next: nil
            ),
            currencyCode: "USD",
            nextRenewalText: "in 3 days"
        )
        .padding()
    }
}
