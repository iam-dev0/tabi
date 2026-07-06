//
//  ImportPreviewView.swift
//  Tabi
//
//  APP TARGET ONLY ("SubscriptionTracker").
//
//  The final review step of every import path (Notion CSV, Google Sheets CSV /
//  link, and screenshot OCR). The user is handed a list of parsed `ImportDraft`
//  rows that they can edit inline and individually opt in or out of.
//
//  IMPORTANT: nothing is ever auto-saved. Subscriptions are only materialized
//  and inserted into SwiftData when the user explicitly taps the "Import N"
//  button at the bottom of the screen.
//

import SwiftUI
import SwiftData

// MARK: - ImportPreviewView

/// Editable, opt-in preview of parsed import drafts.
///
/// Each row exposes the fields that matter for a subscription (name, price,
/// currency, billing cycle, renewal date, category) as inline editors. The
/// header shows how many rows are currently selected, and the primary action
/// inserts only the included drafts — explicitly, on tap.
struct ImportPreviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var settings: AppSettings

    /// Working copy of the drafts. Edits and include-toggles mutate this list;
    /// the original parse result is never touched until the user imports.
    @State private var drafts: [ImportDraft]

    /// Drives a brief celebratory state on the button while saving.
    @State private var isImporting = false

    init(drafts: [ImportDraft]) {
        _drafts = State(initialValue: drafts)
    }

    // MARK: Derived

    /// Number of drafts the user currently has selected for import.
    private var includedCount: Int {
        drafts.filter(\.include).count
    }

    /// Whether the import action should be enabled.
    private var canImport: Bool {
        includedCount > 0 && !isImporting
    }

    // MARK: Body

    var body: some View {
        ZStack {
            ScreenBackground()

            if drafts.isEmpty {
                emptyState
            } else {
                content
            }
        }
        .navigationTitle("Review Import")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !drafts.isEmpty {
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            setAll(included: true)
                        } label: {
                            Label("Select all", systemImage: "checkmark.circle")
                        }
                        Button {
                            setAll(included: false)
                        } label: {
                            Label("Deselect all", systemImage: "circle")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(Theme.accent)
                    }
                }
            }
        }
    }

    // MARK: Content

    private var content: some View {
        ScrollView {
            VStack(spacing: Theme.spacing) {
                summaryHeader

                ForEach($drafts) { $draft in
                    DraftRowCard(draft: $draft)
                }

                importButton
                    .padding(.top, 4)

                disclaimer
                    .padding(.top, 2)
            }
            .padding(.horizontal, Theme.spacing)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollDismissesKeyboard(.interactively)
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: drafts.count)
    }

    // MARK: Summary header

    private var summaryHeader: some View {
        HStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Theme.accent, Theme.accentSoft],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                Image(systemName: "tray.and.arrow.down.fill")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 3) {
                Text(headerTitle)
                    .font(.headline)
                    .foregroundStyle(.primary)
                Text("Edit anything, then choose what to import. Nothing is saved until you tap Import.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .softCard()
    }

    private var headerTitle: String {
        let total = drafts.count
        if includedCount == total {
            return "Review \(total) subscription\(total == 1 ? "" : "s")"
        }
        return "\(includedCount) of \(total) selected"
    }

    // MARK: Import button

    private var importButton: some View {
        Button {
            performImport()
        } label: {
            HStack(spacing: 8) {
                if isImporting {
                    ProgressView()
                        .tint(.white)
                } else {
                    Image(systemName: "square.and.arrow.down.fill")
                        .font(.headline)
                }
                Text(importButtonTitle)
            }
        }
        .buttonStyle(PrimaryButtonStyle())
        .disabled(!canImport)
        .opacity(canImport ? 1 : 0.55)
        .animation(.easeInOut(duration: 0.2), value: canImport)
    }

    private var importButtonTitle: String {
        includedCount == 0 ? "Select at least one" : "Import \(includedCount)"
    }

    private var disclaimer: some View {
        Label(
            "Imported subscriptions are stored on your device and can sync with iCloud.",
            systemImage: "lock.shield"
        )
        .font(.caption2)
        .foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .center)
        .multilineTextAlignment(.center)
        .padding(.horizontal, 8)
    }

    // MARK: Empty state

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "doc.text.magnifyingglass")
                .font(.system(size: 52, weight: .regular))
                .foregroundStyle(Theme.accent)
            Text("Nothing to import")
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)
            Text("We couldn’t find any subscriptions to review. Check the file or screenshot and try again.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 32)

            Button {
                Haptics.tap()
                dismiss()
            } label: {
                Text("Go Back")
            }
            .buttonStyle(PrimaryButtonStyle())
            .padding(.horizontal, 40)
            .padding(.top, 8)
        }
        .padding()
    }

    // MARK: Actions

    private func setAll(included: Bool) {
        Haptics.selection()
        for index in drafts.indices {
            drafts[index].include = included
        }
    }

    /// Materialize and persist only the included drafts. This is the one and only
    /// place the import is committed — explicitly, in response to a tap.
    private func performImport() {
        guard includedCount > 0, !isImporting else {
            Haptics.warning()
            return
        }

        isImporting = true

        let included = drafts.filter(\.include)
        var insertedModels: [Subscription] = []

        for draft in included {
            // Skip rows the user emptied out entirely while editing.
            let trimmedName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedName.isEmpty else { continue }

            let model = draft.makeModel()
            modelContext.insert(model)
            insertedModels.append(model)
        }

        guard !insertedModels.isEmpty else {
            isImporting = false
            Haptics.warning()
            return
        }

        do {
            try modelContext.save()
        } catch {
            // Even if the explicit save throws, the objects remain in the context
            // and SwiftData will persist them on the next autosave. We continue so
            // notifications and the widget reflect the new set.
        }

        // Schedule renewal reminders for every newly imported subscription.
        NotificationService.shared.rescheduleAll(insertedModels)

        // Refresh widgets from the full, current active set.
        refreshWidgets()

        Haptics.success()
        isImporting = false
        dismiss()
    }

    /// Re-derives the widget snapshot from all non-archived subscriptions.
    private func refreshWidgets() {
        let descriptor = FetchDescriptor<Subscription>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\.nextRenewalDate, order: .forward)]
        )
        let active = (try? modelContext.fetch(descriptor)) ?? []
        WidgetRefresher.refresh(subs: active, settings: settings)
    }
}

// MARK: - DraftRowCard

/// A single editable draft row presented as a soft card. All fields write
/// directly back into the bound `ImportDraft`, and the include toggle controls
/// whether the row participates in the final import.
private struct DraftRowCard: View {
    @Binding var draft: ImportDraft

    /// Local text buffer for the price field so the user can type freely; it is
    /// committed back to `draft.price` on change/submit.
    @State private var priceText: String = ""
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            header

            Divider()
                .opacity(0.5)

            // Price + currency.
            HStack(spacing: 12) {
                fieldLabel("Price", systemImage: "creditcard")
                Spacer(minLength: 8)
                TextField("0.00", text: $priceText)
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .frame(maxWidth: 110)
                    .onChange(of: priceText) { _, newValue in
                        draft.price = ImportParser.parsePrice(newValue)
                    }
                currencyMenu
            }

            // Billing cycle.
            HStack(spacing: 12) {
                fieldLabel("Cycle", systemImage: "arrow.triangle.2.circlepath")
                Spacer(minLength: 8)
                cycleMenu
            }

            // Renewal date.
            HStack(spacing: 12) {
                fieldLabel("Next renewal", systemImage: "calendar")
                Spacer(minLength: 8)
                DatePicker(
                    "",
                    selection: $draft.renewalDate,
                    displayedComponents: .date
                )
                .labelsHidden()
                .datePickerStyle(.compact)
            }

            // Category.
            HStack(spacing: 12) {
                fieldLabel("Category", systemImage: "tag")
                Spacer(minLength: 8)
                categoryMenu
            }
        }
        .softCard()
        .opacity(draft.include ? 1 : 0.5)
        .animation(.easeInOut(duration: 0.2), value: draft.include)
        .onAppear { syncPriceText() }
    }

    // MARK: Header (icon + name + include toggle)

    private var header: some View {
        HStack(spacing: 12) {
            IconBadge(
                iconType: .symbol,
                iconName: draft.category.symbol,
                iconURL: nil,
                background: Theme.accent,
                size: 40,
                monogram: draft.name
            )

            VStack(alignment: .leading, spacing: 2) {
                TextField("Name", text: $draft.name)
                    .font(.headline)
                    .textInputAutocapitalization(.words)
                    .focused($nameFocused)
                    .submitLabel(.done)
                Text(draft.category.label)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 8)

            Toggle("", isOn: $draft.include)
                .labelsHidden()
                .tint(Theme.mint)
                .onChange(of: draft.include) { _, _ in
                    Haptics.selection()
                }
        }
    }

    // MARK: Field label

    private func fieldLabel(_ title: String, systemImage: String) -> some View {
        Label {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)
        } icon: {
            Image(systemName: systemImage)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.accent)
        }
    }

    // MARK: Currency menu

    private var currencyMenu: some View {
        Menu {
            ForEach(SupportedCurrency.allCases) { currency in
                Button {
                    Haptics.selection()
                    draft.currencyCode = currency.rawValue
                } label: {
                    if draft.currencyCode == currency.rawValue {
                        Label("\(currency.flag) \(currency.rawValue) — \(currency.displayName)", systemImage: "checkmark")
                    } else {
                        Text("\(currency.flag) \(currency.rawValue) — \(currency.displayName)")
                    }
                }
            }
        } label: {
            menuChip(text: draft.currencyCode)
        }
    }

    // MARK: Cycle menu

    private var cycleMenu: some View {
        Menu {
            ForEach(BillingCycle.allCases) { cycle in
                Button {
                    Haptics.selection()
                    draft.billingCycle = cycle
                } label: {
                    if draft.billingCycle == cycle {
                        Label(cycle.label, systemImage: "checkmark")
                    } else {
                        Text(cycle.label)
                    }
                }
            }
        } label: {
            menuChip(text: draft.billingCycle.label)
        }
    }

    // MARK: Category menu

    private var categoryMenu: some View {
        Menu {
            ForEach(SubscriptionCategory.allCases) { category in
                Button {
                    Haptics.selection()
                    draft.category = category
                } label: {
                    Label(category.label, systemImage: category == draft.category ? "checkmark" : category.symbol)
                }
            }
        } label: {
            menuChip(text: draft.category.label, icon: draft.category.symbol)
        }
    }

    // MARK: Menu chip

    private func menuChip(text: String, icon: String? = nil) -> some View {
        HStack(spacing: 5) {
            if let icon {
                Image(systemName: icon)
                    .font(.caption2.weight(.semibold))
            }
            Text(text)
                .font(.subheadline.weight(.semibold))
                .lineLimit(1)
            Image(systemName: "chevron.up.chevron.down")
                .font(.caption2.weight(.bold))
                .opacity(0.6)
        }
        .foregroundStyle(Theme.accent)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill(Theme.accent.opacity(0.12))
        )
    }

    // MARK: Helpers

    private func syncPriceText() {
        // Show a clean numeric string; avoid trailing ".0" noise for whole values.
        if draft.price == 0 {
            priceText = ""
        } else if draft.price == draft.price.rounded() {
            priceText = String(format: "%.0f", draft.price)
        } else {
            priceText = String(format: "%.2f", draft.price)
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ImportPreviewView(drafts: [
            ImportDraft(
                name: "Netflix",
                price: 15.49,
                currencyCode: "USD",
                billingCycle: .monthly,
                renewalDate: .now.addingTimeInterval(86_400 * 5),
                category: .streaming,
                notes: ""
            ),
            ImportDraft(
                name: "Spotify",
                price: 119,
                currencyCode: "USD",
                billingCycle: .yearly,
                renewalDate: .now.addingTimeInterval(86_400 * 40),
                category: .music,
                notes: "Family plan"
            )
        ])
    }
    .environmentObject(AppSettings())
}
