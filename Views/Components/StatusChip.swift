import SwiftUI

// MARK: - Chip Tone

/// Semantic tone for a status chip. Drives the foreground and tinted background colors.
enum ChipTone {
    case urgent   // overdue / today
    case soon     // renewing within a week
    case neutral  // normal cadence
    case trial    // trial / promotional
    case accent   // brand-highlighted

    /// Base color the tone is built from.
    private var base: Color {
        switch self {
        case .urgent:  return Theme.danger
        case .soon:    return Theme.warn
        case .neutral: return Color.secondary
        case .trial:   return Theme.mint
        case .accent:  return Theme.accent
        }
    }

    /// Foreground (text/symbol) color.
    var fg: Color {
        switch self {
        case .neutral: return Color.secondary
        default:       return base
        }
    }

    /// Soft tinted background fill color.
    var bg: Color {
        switch self {
        case .neutral: return Color.secondary.opacity(0.12)
        default:       return base.opacity(0.14)
        }
    }
}

// MARK: - Status Chip

/// A compact capsule label that communicates a subscription's renewal status
/// with a soft tinted background. Designed to be glanceable inside rows and cards.
struct StatusChip: View {
    private let text: String
    private let tone: ChipTone

    init(_ text: String, tone: ChipTone) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(tone.fg)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule(style: .continuous)
                    .fill(tone.bg)
            )
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(tone.fg.opacity(0.18), lineWidth: 1)
            )
            .fixedSize(horizontal: true, vertical: false)
    }
}

// MARK: - Tone Helper

extension StatusChip {
    /// Picks the most appropriate tone for a subscription based on how soon it renews.
    /// Overdue and same-day renewals are urgent, anything within a week is "soon",
    /// and everything else is neutral.
    static func tone(for sub: Subscription) -> ChipTone {
        if sub.isActiveTrial { return .trial }
        let days = sub.daysUntilRenewal
        if days <= 0 {
            return .urgent
        } else if days <= 7 {
            return .soon
        } else {
            return .neutral
        }
    }
}

// MARK: - Preview

#Preview("Status Chips") {
    VStack(alignment: .leading, spacing: 12) {
        StatusChip("Overdue", tone: .urgent)
        StatusChip("Today", tone: .urgent)
        StatusChip("3 days", tone: .soon)
        StatusChip("Monthly", tone: .neutral)
        StatusChip("Trial", tone: .trial)
        StatusChip("New", tone: .accent)
    }
    .padding(40)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(Theme.appBackground(.light))
}
