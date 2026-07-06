import SwiftUI

// MARK: - StatCard

/// A premium stat tile used in the Home dashboard summary row.
///
/// Renders a soft card with a small uppercase title, a tinted SF Symbol badge,
/// a large rounded-bold value, and an optional secondary subtitle. The icon tint
/// defaults to `Theme.accent` but can be customized per stat (e.g. mint for
/// upcoming renewals, warn for soon-due counts).
struct StatCard: View {
    let title: String
    let value: String
    let subtitle: String?
    let systemImage: String
    let tint: Color

    init(
        title: String,
        value: String,
        subtitle: String? = nil,
        systemImage: String,
        tint: Color = Theme.accent
    ) {
        self.title = title
        self.value = value
        self.subtitle = subtitle
        self.systemImage = systemImage
        self.tint = tint
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 10) {
                Text(title)
                    .font(.caption2.weight(.semibold))
                    .textCase(.uppercase)
                    .kerning(0.6)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)

                Spacer(minLength: 4)

                iconBadge
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())

                if let subtitle, !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard()
    }

    private var iconBadge: some View {
        Image(systemName: systemImage)
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(tint.opacity(0.14))
            )
    }
}

// MARK: - Preview

#Preview("StatCards") {
    ZStack {
        ScreenBackground()

        HStack(spacing: Theme.spacing) {
            StatCard(
                title: "Active",
                value: "12",
                subtitle: "subscriptions",
                systemImage: "checkmark.seal.fill",
                tint: Theme.accent
            )

            StatCard(
                title: "Upcoming",
                value: "3",
                subtitle: "this week",
                systemImage: "calendar.badge.clock",
                tint: Theme.mint
            )
        }
        .padding()
    }
}
