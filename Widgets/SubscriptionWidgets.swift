import WidgetKit
import SwiftUI

// MARK: - Mini Icon Badge
//
// A widget-local, lightweight version of the app's IconBadge. The widget target
// has no access to the `Subscription` @Model or the full `IconBadge` view, so we
// render the pre-formatted `WidgetItem` (symbol + background hex) directly.

private struct WidgetIconBadge: View {
    let symbol: String
    let bgHex: String
    var size: CGFloat = 34

    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
            .fill(
                LinearGradient(
                    colors: [Color(hex: bgHex), Color(hex: bgHex).opacity(0.82)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .frame(width: size, height: size)
            .overlay(
                Image(systemName: symbol.isEmpty ? "square.grid.2x2.fill" : symbol)
                    .font(.system(size: size * 0.46, weight: .semibold))
                    .foregroundStyle(.white)
            )
            .overlay(
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.5)
            )
    }
}

// MARK: - Shared building blocks

/// Soft tinted capsule used for the "in N days" / date chip on rows.
private struct WidgetChip: View {
    let text: String
    var tint: Color = Theme.accent

    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold, design: .rounded))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(
                Capsule(style: .continuous).fill(tint.opacity(0.16))
            )
    }
}

/// Determines the chip tint from the pre-formatted `daysText`.
private func chipTint(forDaysText text: String) -> Color {
    let lower = text.lowercased()
    if lower.contains("overdue") || lower.contains("today") {
        return Theme.danger
    }
    if lower.contains("tomorrow") {
        return Theme.warn
    }
    // "in N days" — treat small windows as warm.
    let digits = lower.filter(\.isNumber)
    if let n = Int(digits), n <= 3 {
        return Theme.warn
    }
    return Theme.accent
}

/// One upcoming-renewal row (icon + name/date + amount/chip), reused in medium/large.
private struct UpcomingRow: View {
    let item: WidgetItem
    var iconSize: CGFloat = 30

    var body: some View {
        HStack(spacing: 10) {
            WidgetIconBadge(symbol: item.symbol, bgHex: item.bgHex, size: iconSize)

            VStack(alignment: .leading, spacing: 1) {
                Text(item.name)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(item.dateText)
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 2) {
                Text(item.amountText)
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                WidgetChip(text: item.daysText, tint: chipTint(forDaysText: item.daysText))
            }
        }
    }
}

/// Hero monthly-total block used at the top of small/medium/large.
private struct MonthlyHero: View {
    let snapshot: WidgetSnapshot
    var compact: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 1 : 3) {
            Text("PER MONTH")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(Theme.accent.opacity(0.9))

            Text(snapshot.monthlyTotalText)
                .font(.system(size: compact ? 30 : 34, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.6)
                .lineLimit(1)
        }
    }
}

// MARK: - Small widget

private struct SmallWidgetView: View {
    let snapshot: WidgetSnapshot

    private var next: WidgetItem? { snapshot.upcoming.first }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                MonthlyHero(snapshot: snapshot, compact: true)
                Spacer(minLength: 0)
            }

            Spacer(minLength: 6)

            if let next {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 7) {
                        WidgetIconBadge(symbol: next.symbol, bgHex: next.bgHex, size: 26)
                        Text(next.name)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    HStack {
                        Text(next.amountText)
                            .font(.system(size: 15, weight: .bold, design: .rounded))
                            .foregroundStyle(.primary)
                        Spacer(minLength: 4)
                        WidgetChip(text: next.daysText, tint: chipTint(forDaysText: next.daysText))
                    }
                }
            } else {
                Label("No renewals", systemImage: "checkmark.seal.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Medium widget

private struct MediumWidgetView: View {
    let snapshot: WidgetSnapshot

    private var items: [WidgetItem] { Array(snapshot.upcoming.prefix(3)) }

    var body: some View {
        HStack(alignment: .top, spacing: 16) {
            // Left summary column
            VStack(alignment: .leading, spacing: 10) {
                MonthlyHero(snapshot: snapshot)

                Spacer(minLength: 0)

                HStack(spacing: 10) {
                    StatPip(value: "\(snapshot.activeCount)", label: "Active", tint: Theme.accent)
                    StatPip(value: "\(snapshot.renewalsThisWeek)", label: "This week", tint: Theme.mint)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            // Right upcoming column
            VStack(alignment: .leading, spacing: 8) {
                Text("UPCOMING")
                    .font(.system(size: 10, weight: .heavy, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(.secondary)

                if items.isEmpty {
                    Spacer(minLength: 0)
                    Label("Nothing due", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                } else {
                    ForEach(items) { item in
                        UpcomingRow(item: item, iconSize: 28)
                    }
                    Spacer(minLength: 0)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Compact metric pill for the medium-widget summary column.
private struct StatPip: View {
    let value: String
    let label: String
    var tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
            Text(label.uppercased())
                .font(.system(size: 9, weight: .bold, design: .rounded))
                .tracking(0.4)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 7)
        .padding(.horizontal, 9)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(tint.opacity(0.12))
        )
    }
}

// MARK: - Large widget

private struct LargeWidgetView: View {
    let snapshot: WidgetSnapshot

    private var items: [WidgetItem] { Array(snapshot.upcoming.prefix(5)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            // Totals hero
            HStack(alignment: .top) {
                MonthlyHero(snapshot: snapshot)
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("PER YEAR")
                        .font(.system(size: 10, weight: .heavy, design: .rounded))
                        .tracking(0.8)
                        .foregroundStyle(.secondary)
                    Text(snapshot.yearlyTotalText)
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.primary)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
            }

            HStack(spacing: 10) {
                StatPip(value: "\(snapshot.activeCount)", label: "Active", tint: Theme.accent)
                StatPip(value: "\(snapshot.renewalsThisWeek)", label: "This week", tint: Theme.mint)
            }

            Divider().opacity(0.5)

            Text("UPCOMING RENEWALS")
                .font(.system(size: 10, weight: .heavy, design: .rounded))
                .tracking(0.8)
                .foregroundStyle(.secondary)

            if items.isEmpty {
                Spacer(minLength: 0)
                HStack {
                    Spacer()
                    Label("Nothing due soon", systemImage: "checkmark.seal.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                Spacer(minLength: 0)
            } else {
                VStack(spacing: 12) {
                    ForEach(items) { item in
                        UpcomingRow(item: item, iconSize: 32)
                    }
                }
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Family router

private struct SubscriptionWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SubEntry

    private var snapshot: WidgetSnapshot { entry.snapshot }

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                SmallWidgetView(snapshot: snapshot)
            case .systemMedium:
                MediumWidgetView(snapshot: snapshot)
            case .systemLarge:
                LargeWidgetView(snapshot: snapshot)
            default:
                SmallWidgetView(snapshot: snapshot)
            }
        }
        .containerBackground(for: .widget) {
            WidgetBackground()
        }
    }
}

/// Adaptive widget background with a subtle blurred accent shape for depth.
private struct WidgetBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.appBackground(scheme)

            Circle()
                .fill(Theme.accent)
                .opacity(scheme == .dark ? 0.20 : 0.12)
                .frame(width: 220, height: 220)
                .blur(radius: 70)
                .offset(x: 90, y: -90)

            Circle()
                .fill(Theme.mint)
                .opacity(scheme == .dark ? 0.16 : 0.10)
                .frame(width: 180, height: 180)
                .blur(radius: 70)
                .offset(x: -100, y: 110)
        }
    }
}

// MARK: - Widget configuration

struct SubscriptionWidget: Widget {
    let kind: String = "SubscriptionWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SubProvider()) { entry in
            SubscriptionWidgetEntryView(entry: entry)
        }
        .configurationDisplayName("Subscriptions")
        .description("Track your monthly spend and upcoming renewals at a glance.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Previews

#Preview("Small", as: .systemSmall) {
    SubscriptionWidget()
} timeline: {
    SubEntry(date: .now, snapshot: .placeholder)
}

#Preview("Medium", as: .systemMedium) {
    SubscriptionWidget()
} timeline: {
    SubEntry(date: .now, snapshot: .placeholder)
}

#Preview("Large", as: .systemLarge) {
    SubscriptionWidget()
} timeline: {
    SubEntry(date: .now, snapshot: .placeholder)
}
