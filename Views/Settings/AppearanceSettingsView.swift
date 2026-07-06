import SwiftUI

/// Lets the user choose how the app picks its color scheme: follow the system
/// setting, or pin to Light or Dark.
///
/// The selection is read/written directly via `@AppStorage` against the shared
/// App Group store so the whole window re-themes live (see `RootView`).
struct AppearanceSettingsView: View {
    @Environment(\.colorScheme) private var scheme

    @AppStorage(SettingsKeys.appearance, store: AppGroup.defaults)
    private var appearanceMode: AppearanceMode = .system

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.spacing) {
                    headerCard

                    optionsSection
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("Appearance")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: - Header

    private var headerCard: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentSoft],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: 50, height: 50)
                Image(systemName: "paintbrush.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Appearance")
                    .font(.headline)
                Text("Choose how Tabi looks, or follow your device.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .softCard()
    }

    // MARK: - Options

    private var optionsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Theme")

            VStack(spacing: 0) {
                ForEach(Array(AppearanceMode.allCases.enumerated()), id: \.element.id) { index, mode in
                    Button {
                        select(mode)
                    } label: {
                        optionRow(for: mode)
                    }
                    .buttonStyle(.plain)

                    if index < AppearanceMode.allCases.count - 1 {
                        Divider()
                            .padding(.leading, 64)
                            .opacity(0.35)
                    }
                }
            }
            .softCard(padding: 6)
        }
    }

    private func optionRow(for mode: AppearanceMode) -> some View {
        let isSelected = appearanceMode == mode

        return HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(tint(for: mode).opacity(0.18))
                    .frame(width: 38, height: 38)
                Image(systemName: mode.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(tint(for: mode))
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(mode.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text(mode.subtitle)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 0)

            ZStack {
                if isSelected {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .transition(.scale.combined(with: .opacity))
                } else {
                    Circle()
                        .strokeBorder(Color.secondary.opacity(0.25), lineWidth: 1.5)
                        .frame(width: 22, height: 22)
                }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 12)
        .contentShape(Rectangle())
    }

    // MARK: - Helpers

    private func tint(for mode: AppearanceMode) -> Color {
        switch mode {
        case .system: return Theme.accent
        case .light:  return Theme.warn
        case .dark:   return Theme.accentSoft
        }
    }

    private func select(_ mode: AppearanceMode) {
        guard appearanceMode != mode else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
            appearanceMode = mode
        }
        Haptics.selection()
    }
}

#Preview {
    NavigationStack {
        AppearanceSettingsView()
    }
}
