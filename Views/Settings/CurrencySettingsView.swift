import SwiftUI
import SwiftData

/// Lets the user choose the app's default display currency and toggle automatic
/// conversion of every subscription's cost into that currency.
struct CurrencySettingsView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: Theme.spacing) {
                    headerCard

                    currencySection

                    conversionSection
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("Currency")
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
                Image(systemName: "dollarsign.circle.fill")
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Default Currency")
                    .font(.headline)
                Text("Pick the currency used across your totals and widgets.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .softCard()
    }

    // MARK: - Currency list

    private var currencySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Select Currency")

            VStack(spacing: 0) {
                ForEach(Array(SupportedCurrency.allCases.enumerated()), id: \.element.id) { index, currency in
                    Button {
                        select(currency)
                    } label: {
                        currencyRow(for: currency)
                    }
                    .buttonStyle(.plain)

                    if index < SupportedCurrency.allCases.count - 1 {
                        Divider()
                            .padding(.leading, 56)
                            .opacity(0.35)
                    }
                }
            }
            .softCard(padding: 6)
        }
    }

    private func currencyRow(for currency: SupportedCurrency) -> some View {
        let isSelected = settings.defaultCurrencyCode == currency.rawValue

        return HStack(spacing: 14) {
            Text(currency.flag)
                .font(.system(size: 28))
                .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text(currency.displayName)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Text("\(currency.rawValue) • \(currency.symbol)")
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

    // MARK: - Conversion toggle

    private var conversionSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader("Conversion")

            VStack(alignment: .leading, spacing: 14) {
                Toggle(isOn: conversionBinding) {
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Theme.mint.opacity(0.18))
                                .frame(width: 38, height: 38)
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Theme.mint)
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Convert dashboard total")
                                .font(.body.weight(.medium))
                            Text("Combine totals into \(settings.defaultCurrencyCode).")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .tint(Theme.accent)

                Divider().opacity(0.3)

                Label {
                    Text(settings.conversionEnabled
                         ? "Only the dashboard total is converted into \(settings.defaultCurrencyCode) using built-in reference rates. Each subscription still shows in its own currency."
                         : "Off: the dashboard total sums each subscription's raw amount, mixed currencies and all.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } icon: {
                    Image(systemName: "info.circle")
                        .font(.caption)
                        .foregroundStyle(Theme.accentSoft)
                }
            }
            .softCard()
        }
    }

    private var conversionBinding: Binding<Bool> {
        Binding(
            get: { settings.conversionEnabled },
            set: { newValue in
                settings.conversionEnabled = newValue
                Haptics.selection()
                refreshWidgets()
            }
        )
    }

    // MARK: - Actions

    private func select(_ currency: SupportedCurrency) {
        guard settings.defaultCurrencyCode != currency.rawValue else { return }
        withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
            settings.defaultCurrencyCode = currency.rawValue
        }
        Haptics.selection()
        refreshWidgets()
    }

    private func refreshWidgets() {
        let descriptor = FetchDescriptor<Subscription>(
            predicate: #Predicate { !$0.isArchived }
        )
        let subs = (try? modelContext.fetch(descriptor)) ?? []
        WidgetRefresher.refresh(subs: subs, settings: settings)
    }
}

#Preview {
    NavigationStack {
        CurrencySettingsView()
            .environmentObject(AppSettings())
    }
    .modelContainer(for: Subscription.self, inMemory: true)
}
