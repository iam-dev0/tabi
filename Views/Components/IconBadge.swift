import SwiftUI

/// A colorful, rounded-square badge that represents a subscription's icon.
///
/// Supports three rendering modes driven by `IconType`:
/// - `.symbol`   → an SF Symbol tinted white over the colored background.
/// - `.remote`   → an async-loaded image (favicon / logo) with a symbol placeholder.
/// - `.monogram` → the first letter of the (supplied) name, bold white.
struct IconBadge: View {
    let iconType: IconType
    let iconName: String
    let iconURL: URL?
    let background: Color
    let size: CGFloat

    /// Optional letter used by the `.monogram` style. Falls back to the first
    /// character of `iconName` when not provided.
    private let monogram: String?

    init(
        iconType: IconType,
        iconName: String,
        iconURL: URL?,
        background: Color,
        size: CGFloat = 44,
        monogram: String? = nil
    ) {
        self.iconType = iconType
        self.iconName = iconName
        self.iconURL = iconURL
        self.background = background
        self.size = size
        self.monogram = monogram
    }

    /// Convenience initializer that derives every value from a `Subscription`.
    init(_ sub: Subscription, size: CGFloat = 44) {
        self.init(
            iconType: sub.iconType,
            iconName: sub.iconName,
            iconURL: sub.iconURLString.flatMap { URL(string: $0) },
            background: sub.iconBackgroundColor,
            size: size,
            monogram: sub.name
        )
    }

    // Continuous corner radius ~28% of the badge size for a soft squircle.
    private var cornerRadius: CGFloat { size * 0.28 }

    // Glyph / text scales relative to badge size for crisp results at any size.
    private var symbolSize: CGFloat { size * 0.46 }
    private var monogramSize: CGFloat { size * 0.44 }

    var body: some View {
        RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            .fill(backgroundGradient)
            .overlay(content)
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 0.5)
            )
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: background.opacity(0.28), radius: size * 0.12, x: 0, y: size * 0.07)
    }

    // A subtle top-light gradient gives the flat color a premium, dimensional feel.
    private var backgroundGradient: LinearGradient {
        LinearGradient(
            colors: [background.opacity(0.96), background],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    @ViewBuilder
    private var content: some View {
        switch iconType {
        case .symbol:
            symbolView(iconName)
        case .remote:
            remoteView
        case .monogram:
            monogramView
        }
    }

    private func symbolView(_ name: String) -> some View {
        Image(systemName: name.isEmpty ? "square.grid.2x2.fill" : name)
            .font(.system(size: symbolSize, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)
    }

    @ViewBuilder
    private var remoteView: some View {
        if let url = iconURL {
            AsyncImage(url: url, transaction: Transaction(animation: .easeInOut(duration: 0.25))) { phase in
                switch phase {
                case .success(let image):
                    // Hosted brand logos are opaque, square "app-icon" tiles, so
                    // render them edge-to-edge and let the badge's squircle do the
                    // clipping — no inner padding or colored backdrop.
                    image
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(width: size, height: size)
                        .clipped()
                case .failure:
                    symbolView(iconName)
                case .empty:
                    ProgressView()
                        .controlSize(.small)
                        .tint(.white)
                @unknown default:
                    symbolView(iconName)
                }
            }
        } else {
            symbolView(iconName)
        }
    }

    private var monogramView: some View {
        Text(monogramLetter)
            .font(.system(size: monogramSize, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.18), radius: 1, x: 0, y: 1)
    }

    private var monogramLetter: String {
        let source = (monogram?.isEmpty == false ? monogram : iconName) ?? ""
        let trimmed = source.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return "?" }
        return String(first).uppercased()
    }
}

#Preview {
    HStack(spacing: 16) {
        IconBadge(iconType: .symbol, iconName: "play.tv.fill", iconURL: nil, background: Theme.accent)
        IconBadge(iconType: .monogram, iconName: "N", iconURL: nil, background: Theme.mint, monogram: "Netflix")
        IconBadge(iconType: .remote, iconName: "globe", iconURL: URL(string: "https://simple-sub-tracker-803ac.web.app/logos/spotify.png"), background: Theme.warn)
        IconBadge(iconType: .symbol, iconName: "music.note", iconURL: nil, background: Theme.danger, size: 64)
    }
    .padding()
}
