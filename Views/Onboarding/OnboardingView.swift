import SwiftUI

// MARK: - OnboardingView

struct OnboardingView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    @State private var selection: Int = 0

    private let pages: [OnboardingPage] = [
        OnboardingPage(
            symbol: "chart.pie.fill",
            symbolTint: Theme.accent,
            secondaryTint: Theme.accentSoft,
            title: "Track every subscription",
            subtitle: "See what renews next, how much you spend, and what you can cancel."
        ),
        OnboardingPage(
            symbol: "bell.badge.fill",
            symbolTint: Theme.warn,
            secondaryTint: Theme.accentSoft,
            title: "Never miss a renewal",
            subtitle: "Get simple reminders before trials and subscriptions renew."
        ),
        OnboardingPage(
            symbol: "lock.shield.fill",
            symbolTint: Theme.mint,
            secondaryTint: Theme.accent,
            title: "Private by design",
            subtitle: "No account. No payment. Your data stays on your device and syncs with iCloud."
        )
    ]

    private var isLastPage: Bool { selection == pages.count - 1 }

    var body: some View {
        ZStack {
            ScreenBackground()

            VStack(spacing: 0) {
                TabView(selection: $selection) {
                    ForEach(Array(pages.enumerated()), id: \.offset) { index, page in
                        OnboardingPageView(page: page, isActive: selection == index)
                            .tag(index)
                            .padding(.horizontal, Theme.spacing)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .animation(.spring(response: 0.45, dampingFraction: 0.85), value: selection)

                VStack(spacing: 22) {
                    PageDots(count: pages.count, current: selection)

                    Button {
                        advance()
                    } label: {
                        Text(isLastPage ? "Start Tracking" : "Continue")
                            .frame(maxWidth: .infinity)
                            .contentTransition(.identity)
                    }
                    .buttonStyle(PrimaryButtonStyle())

                    Button {
                        finish()
                    } label: {
                        Text("Skip")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .opacity(isLastPage ? 0 : 1)
                    }
                    .disabled(isLastPage)
                    .animation(.easeInOut(duration: 0.25), value: isLastPage)
                }
                .padding(.horizontal, Theme.spacing + 8)
                .padding(.bottom, 28)
            }
        }
    }

    // MARK: Actions

    private func advance() {
        Haptics.tap()
        if isLastPage {
            finish()
        } else {
            withAnimation(.spring(response: 0.45, dampingFraction: 0.85)) {
                selection += 1
            }
        }
    }

    private func finish() {
        Haptics.success()
        withAnimation(.spring(response: 0.5, dampingFraction: 0.9)) {
            settings.hasOnboarded = true
        }
    }
}

// MARK: - Page Model

private struct OnboardingPage: Identifiable {
    let id = UUID()
    let symbol: String
    let symbolTint: Color
    let secondaryTint: Color
    let title: String
    let subtitle: String
}

// MARK: - Page View

private struct OnboardingPageView: View {
    let page: OnboardingPage
    let isActive: Bool

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 24)

            OnboardingHero(
                symbol: page.symbol,
                tint: page.symbolTint,
                secondaryTint: page.secondaryTint,
                isActive: isActive
            )

            Spacer(minLength: 36)

            VStack(spacing: 14) {
                Text(page.title)
                    .font(.system(.largeTitle, design: .rounded).weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)

                Text(page.subtitle)
                    .font(.body)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12)
            }

            Spacer(minLength: 24)
        }
    }
}

// MARK: - Hero Graphic

private struct OnboardingHero: View {
    let symbol: String
    let tint: Color
    let secondaryTint: Color
    let isActive: Bool

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Circle()
                .fill(tint.opacity(scheme == .dark ? 0.18 : 0.12))
                .frame(width: 260, height: 260)
                .blur(radius: 6)

            Circle()
                .fill(secondaryTint.opacity(scheme == .dark ? 0.14 : 0.10))
                .frame(width: 200, height: 200)
                .offset(x: 40, y: -30)
                .blur(radius: 12)

            RoundedRectangle(cornerRadius: Theme.cornerLarge + 12, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [tint, secondaryTint],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 132, height: 132)
                .shadow(color: tint.opacity(0.45), radius: 28, x: 0, y: 18)
                .overlay(
                    Image(systemName: symbol)
                        .font(.system(size: 58, weight: .semibold))
                        .foregroundStyle(.white)
                        .symbolRenderingMode(.hierarchical)
                )
                .scaleEffect(isActive ? 1.0 : 0.86)
                .opacity(isActive ? 1.0 : 0.7)
                .rotationEffect(.degrees(isActive ? 0 : -6))
        }
        .frame(height: 280)
        .animation(.spring(response: 0.55, dampingFraction: 0.7), value: isActive)
    }
}

// MARK: - Page Dots

private struct PageDots: View {
    let count: Int
    let current: Int

    var body: some View {
        HStack(spacing: 8) {
            ForEach(0..<count, id: \.self) { index in
                Capsule(style: .continuous)
                    .fill(index == current ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Color.secondary.opacity(0.28)))
                    .frame(width: index == current ? 22 : 8, height: 8)
                    .animation(.spring(response: 0.4, dampingFraction: 0.8), value: current)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("Page \(current + 1) of \(count)")
    }
}

// MARK: - Preview

#Preview {
    OnboardingView()
        .environmentObject(AppSettings())
}
