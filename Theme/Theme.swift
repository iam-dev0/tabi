import SwiftUI

// MARK: - Color(hex:)

extension Color {
    /// Initialize a Color from a hex string. Supports #RGB, #RRGGBB, and #RRGGBBAA.
    /// The leading "#" is optional. Invalid strings fall back to opaque black.
    init(hex: String) {
        var sanitized = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if sanitized.hasPrefix("#") {
            sanitized.removeFirst()
        }

        var rgbaValue: UInt64 = 0
        Scanner(string: sanitized).scanHexInt64(&rgbaValue)

        let r, g, b, a: Double

        switch sanitized.count {
        case 3: // #RGB (4 bits per channel, expanded)
            let rBits = (rgbaValue & 0xF00) >> 8
            let gBits = (rgbaValue & 0x0F0) >> 4
            let bBits = (rgbaValue & 0x00F)
            r = Double(rBits) / 15.0
            g = Double(gBits) / 15.0
            b = Double(bBits) / 15.0
            a = 1.0
        case 6: // #RRGGBB
            r = Double((rgbaValue & 0xFF0000) >> 16) / 255.0
            g = Double((rgbaValue & 0x00FF00) >> 8) / 255.0
            b = Double(rgbaValue & 0x0000FF) / 255.0
            a = 1.0
        case 8: // #RRGGBBAA
            r = Double((rgbaValue & 0xFF000000) >> 24) / 255.0
            g = Double((rgbaValue & 0x00FF0000) >> 16) / 255.0
            b = Double((rgbaValue & 0x0000FF00) >> 8) / 255.0
            a = Double(rgbaValue & 0x000000FF) / 255.0
        default:
            r = 0
            g = 0
            b = 0
            a = 1.0
        }

        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }
}

// MARK: - Theme tokens

enum Theme {
    // Brand colors
    static let accent = Color(hex: "#5B6CFF")
    static let accentSoft = Color(hex: "#8E9BFF")
    static let mint = Color(hex: "#34D8B0")
    static let warn = Color(hex: "#FF8A4C")
    static let danger = Color(hex: "#FF5A6E")

    // Corner radii
    static let cornerLarge: CGFloat = 24
    static let corner: CGFloat = 18
    static let cornerSmall: CGFloat = 12

    // Spacing
    static let spacing: CGFloat = 16

    /// Curated palette for colorful rounded-square subscription icons.
    static let iconPalette: [String] = [
        "#5B6CFF", // indigo (accent)
        "#34D8B0", // mint
        "#FF8A4C", // warm orange
        "#FF5A6E", // danger / red-pink
        "#7C5CFF", // violet
        "#2DB7FF", // sky blue
        "#FFB23E", // amber
        "#FF6FB5", // pink
        "#21C07A", // green
        "#6E7BFF"  // soft indigo
    ]

    /// Adaptive screen background color.
    static func appBackground(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(hex: "#0C0D12") : Color(hex: "#F5F6FB")
    }

    /// Adaptive card surface color.
    static func cardColor(_ scheme: ColorScheme) -> Color {
        scheme == .dark ? Color(white: 0.12) : .white
    }

    /// Primary brand gradient used for hero cards and buttons.
    static var accentGradient: LinearGradient {
        LinearGradient(
            colors: [accent, accentSoft],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }
}

// MARK: - SoftCard

/// Rounded surface card: white in light with soft shadow, dark surface with hairline border in dark.
struct SoftCard: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    var padding: CGFloat = 18
    var cornerRadius: CGFloat = Theme.corner

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .fill(Theme.cardColor(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(
                        Color.white.opacity(scheme == .dark ? 0.06 : 0),
                        lineWidth: 1
                    )
            )
            .shadow(
                color: Color.black.opacity(scheme == .dark ? 0 : 0.06),
                radius: 18,
                x: 0,
                y: 10
            )
    }
}

extension View {
    /// Wraps the view in a premium soft card surface.
    func softCard(padding: CGFloat = 18) -> some View {
        modifier(SoftCard(padding: padding))
    }
}

// MARK: - ScreenBackground

/// Adaptive background with two subtle blurred accent/mint shapes for depth.
struct ScreenBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.appBackground(scheme)
                .ignoresSafeArea()

            GeometryReader { proxy in
                let w = proxy.size.width
                let h = proxy.size.height

                Circle()
                    .fill(Theme.accent)
                    .frame(width: w * 0.85, height: w * 0.85)
                    .opacity(scheme == .dark ? 0.22 : 0.16)
                    .blur(radius: 90)
                    .offset(x: -w * 0.28, y: -h * 0.10)

                Circle()
                    .fill(Theme.mint)
                    .frame(width: w * 0.75, height: w * 0.75)
                    .opacity(scheme == .dark ? 0.18 : 0.14)
                    .blur(radius: 100)
                    .offset(x: w * 0.45, y: h * 0.30)
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        }
    }
}

// MARK: - PrimaryButtonStyle

/// Full-width gradient accent button with press scale and white headline.
struct PrimaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.accentGradient)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
            )
            .shadow(
                color: Theme.accent.opacity(configuration.isPressed ? 0.18 : 0.30),
                radius: configuration.isPressed ? 8 : 16,
                x: 0,
                y: configuration.isPressed ? 4 : 10
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.96 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }
}
