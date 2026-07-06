import WidgetKit
import SwiftUI

// MARK: - Lock Screen Widget
//
// Accessory widgets surfaced on the Lock Screen (and, on supported devices, in
// StandBy). These render from the shared `WidgetSnapshot` written by the app and
// must stay monochrome-friendly — the system tints accessory families with a
// vibrant material, so we lean on `.widgetAccentable()`, opacity and weight
// rather than literal colors.
//
// Reuses the `SubEntry` timeline entry and `SubProvider` timeline provider
// defined in `WidgetProvider.swift`. This file only defines its own views and
// the `LockScreenWidget` configuration.

// MARK: - Rectangular

/// `accessoryRectangular`: the next upcoming renewal — name, amount and date.
private struct LockRectangularView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let next = snapshot.upcoming.first {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.system(size: 11, weight: .bold))
                        .widgetAccentable()
                    Text("Next renewal")
                        .font(.system(size: 11, weight: .semibold))
                        .textCase(.uppercase)
                        .opacity(0.8)
                }

                Text(next.name)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                HStack(spacing: 5) {
                    Text(next.amountText)
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .widgetAccentable()
                    Text("·")
                        .opacity(0.5)
                    Text(next.dateText)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .opacity(0.85)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 14, weight: .bold))
                    .widgetAccentable()
                Text("All clear")
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                Text("No renewals scheduled")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .opacity(0.8)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Inline

/// `accessoryInline`: a single compact line, e.g. "Netflix · $15.49 Jun 21".
private struct LockInlineView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        if let next = snapshot.upcoming.first {
            // The inline family renders one line with a leading SF Symbol.
            Label {
                Text("\(next.name) · \(next.amountText) \(next.dateText)")
            } icon: {
                Image(systemName: "creditcard.fill")
            }
        } else {
            Label("No renewals due", systemImage: "checkmark.circle")
        }
    }
}

// MARK: - Circular

/// `accessoryCircular`: a gauge showing how many subscriptions renew this week.
private struct LockCircularView: View {
    let snapshot: WidgetSnapshot

    /// Total active subscriptions used as a soft denominator for the gauge so
    /// the ring fills proportionally. Clamped to avoid a zero/over-full ring.
    private var denominator: Double {
        Double(max(snapshot.activeCount, max(snapshot.renewalsThisWeek, 1)))
    }

    private var fraction: Double {
        guard denominator > 0 else { return 0 }
        return min(Double(snapshot.renewalsThisWeek) / denominator, 1)
    }

    var body: some View {
        Gauge(value: fraction) {
            Image(systemName: "calendar")
        } currentValueLabel: {
            Text("\(snapshot.renewalsThisWeek)")
                .font(.system(size: 18, weight: .bold, design: .rounded))
        }
        .gaugeStyle(.accessoryCircular)
        .widgetAccentable()
    }
}

// MARK: - Family Router

/// Routes the active accessory family to the matching lock-screen layout.
private struct LockScreenWidgetEntryView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SubEntry

    var body: some View {
        let snapshot = entry.snapshot

        switch family {
        case .accessoryInline:
            LockInlineView(snapshot: snapshot)
        case .accessoryCircular:
            LockCircularView(snapshot: snapshot)
        case .accessoryRectangular:
            LockRectangularView(snapshot: snapshot)
        default:
            LockRectangularView(snapshot: snapshot)
        }
    }
}

// MARK: - Widget Configuration

/// Lock Screen accessory widget bundle entry: rectangular, inline and circular.
struct LockScreenWidget: Widget {
    let kind: String = "LockScreenWidget"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: SubProvider()) { entry in
            LockScreenWidgetEntryView(entry: entry)
                .lockScreenContainerBackground()
        }
        .configurationDisplayName("Next Renewal")
        .description("Keep your next subscription renewal on your Lock Screen.")
        .supportedFamilies([
            .accessoryRectangular,
            .accessoryInline,
            .accessoryCircular
        ])
    }
}

// MARK: - Container Background

private extension View {
    /// Accessory widgets must declare a (transparent) container background on
    /// iOS 17+. The system supplies its own vibrant material, so we keep it clear.
    @ViewBuilder
    func lockScreenContainerBackground() -> some View {
        containerBackground(for: .widget) {
            Color.clear
        }
    }
}

// MARK: - Previews

#Preview("Rectangular", as: .accessoryRectangular) {
    LockScreenWidget()
} timeline: {
    SubEntry(date: .now, snapshot: .placeholder)
    SubEntry(date: .now, snapshot: WidgetSnapshot(
        monthlyTotalText: "$0.00",
        yearlyTotalText: "$0.00",
        activeCount: 0,
        renewalsThisWeek: 0,
        upcoming: [],
        generatedAt: .now
    ))
}

#Preview("Inline", as: .accessoryInline) {
    LockScreenWidget()
} timeline: {
    SubEntry(date: .now, snapshot: .placeholder)
}

#Preview("Circular", as: .accessoryCircular) {
    LockScreenWidget()
} timeline: {
    SubEntry(date: .now, snapshot: .placeholder)
}
