import SwiftUI

/// Friendly empty state shown on Home when there are no subscriptions yet.
/// Premium, minimal, Apple-like: blurred accent glow behind a soft icon badge,
/// clear title + subtitle, primary "Add subscription" and secondary "Import".
struct EmptyStateView: View {
    @Environment(\.colorScheme) private var scheme

    let addAction: () -> Void
    var importAction: (() -> Void)? = nil

    @State private var appeared = false

    init(addAction: @escaping () -> Void, importAction: (() -> Void)? = nil) {
        self.addAction = addAction
        self.importAction = importAction
    }

    var body: some View {
        VStack(spacing: 28) {
            hero

            VStack(spacing: 10) {
                Text("No subscriptions yet")
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.center)

                Text("Add your first subscription to start tracking spending and never miss a renewal.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }

            VStack(spacing: 12) {
                Button {
                    Haptics.tap()
                    addAction()
                } label: {
                    Label("Add subscription", systemImage: "plus")
                }
                .buttonStyle(PrimaryButtonStyle())

                if let importAction {
                    Button {
                        Haptics.selection()
                        importAction()
                    } label: {
                        Label("Import", systemImage: "square.and.arrow.down")
                            .font(.headline)
                            .foregroundStyle(Theme.accent)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                    }
                    .background(
                        RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                            .fill(Theme.accent.opacity(scheme == .dark ? 0.16 : 0.10))
                    )
                }
            }
            .padding(.top, 4)
        }
        .padding(.vertical, 36)
        .padding(.horizontal, 22)
        .softCard(padding: 0)
        .padding(.horizontal, Theme.spacing)
        .opacity(appeared ? 1 : 0)
        .scaleEffect(appeared ? 1 : 0.96)
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: appeared)
        .onAppear { appeared = true }
    }

    private var hero: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: [Theme.accent.opacity(0.35), Theme.mint.opacity(0.30)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 120, height: 120)
                .blur(radius: 28)

            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.accent, Theme.accentSoft],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(width: 88, height: 88)
                .shadow(color: Theme.accent.opacity(0.35), radius: 16, x: 0, y: 10)
                .overlay(
                    Image(systemName: "tray.and.arrow.down.fill")
                        .font(.system(size: 36, weight: .semibold))
                        .foregroundStyle(.white)
                )
        }
        .padding(.top, 4)
    }
}

#Preview("Light") {
    ZStack {
        ScreenBackground()
        EmptyStateView(addAction: {}, importAction: {})
    }
}

#Preview("Dark") {
    ZStack {
        ScreenBackground()
        EmptyStateView(addAction: {}, importAction: {})
    }
    .preferredColorScheme(.dark)
}
