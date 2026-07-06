import SwiftUI
import SwiftData

struct SubscriptionDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var settings: AppSettings

    @Bindable private var sub: Subscription

    @State private var showDeleteConfirm = false
    @State private var showArchiveConfirm = false
    @State private var showEditSheet = false

    init(_ sub: Subscription) {
        self.sub = sub
    }

    // MARK: - Derived values

    private var priceText: String {
        CurrencyService.shared.format(sub.price, currencyCode: sub.currencyCode)
    }

    // Per-subscription cost equivalents are always shown in the subscription's
    // OWN currency. Currency conversion applies only to the dashboard total.
    private var monthlyText: String {
        CurrencyService.shared.format(sub.monthlyCost, currencyCode: sub.currencyCode)
    }

    private var yearlyText: String {
        CurrencyService.shared.format(sub.yearlyCost, currencyCode: sub.currencyCode)
    }

    private var renewalDateText: String {
        sub.nextRenewalDate.formatted(.dateTime.weekday(.wide).month(.wide).day().year())
    }

    private var startDateText: String {
        sub.startDate.formatted(.dateTime.month(.wide).day().year())
    }

    private var reminderText: String {
        guard sub.reminderEnabled else { return "Off" }
        switch sub.reminderOffsetDays {
        case 0: return "On renewal day"
        case 1: return "1 day before"
        default: return "\(sub.reminderOffsetDays) days before"
        }
    }

    // MARK: - Body

    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                heroSection
                priceCycleCard
                renewalCard
                equivalentsCard
                reminderCard
                if !sub.notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    notesCard
                }
                actionButtons
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(ScreenBackground())
        .navigationTitle("Details")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit") {
                    Haptics.tap()
                    showEditSheet = true
                }
                .fontWeight(.semibold)
            }
        }
        .sheet(isPresented: $showEditSheet) {
            SubscriptionFormView(mode: .edit(sub))
                .environmentObject(settings)
        }
        .confirmationDialog(
            "Delete this subscription?",
            isPresented: $showDeleteConfirm,
            titleVisibility: .visible
        ) {
            Button("Delete", role: .destructive) { performDelete() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This will remove it from your tracker. You can’t undo this.")
        }
        .confirmationDialog(
            sub.isArchived ? "Unarchive this subscription?" : "Archive this subscription?",
            isPresented: $showArchiveConfirm,
            titleVisibility: .visible
        ) {
            Button(sub.isArchived ? "Unarchive" : "Archive") { performArchiveToggle() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(sub.isArchived
                 ? "It will show up in your active list again."
                 : "It will be hidden from your active list and reminders will stop.")
        }
    }

    // MARK: - Hero

    private var heroSection: some View {
        VStack(spacing: 14) {
            IconBadge(sub, size: 84)
                .shadow(color: sub.iconBackgroundColor.opacity(0.35), radius: 16, x: 0, y: 10)

            VStack(spacing: 6) {
                Text(sub.name.isEmpty ? "Untitled" : sub.name)
                    .font(.title.weight(.bold))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.primary)

                HStack(spacing: 8) {
                    StatusChip(sub.category.label, tone: .accent)
                    if sub.isArchived {
                        StatusChip("Archived", tone: .neutral)
                    } else {
                        StatusChip(sub.statusText, tone: StatusChip.tone(for: sub))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 26)
        .padding(.horizontal, 18)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerLarge, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [
                            sub.iconBackgroundColor.opacity(colorScheme == .dark ? 0.22 : 0.14),
                            Theme.cardColor(colorScheme)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cornerLarge, style: .continuous)
                        .strokeBorder(Color.white.opacity(colorScheme == .dark ? 0.06 : 0.0), lineWidth: 1)
                )
                .shadow(
                    color: Color.black.opacity(colorScheme == .dark ? 0.0 : 0.06),
                    radius: 16, x: 0, y: 8
                )
        )
    }

    // MARK: - Price & Cycle

    private var priceCycleCard: some View {
        FormSectionCard("Plan") {
            VStack(spacing: 0) {
                detailRow(
                    icon: "creditcard.fill",
                    tint: Theme.accent,
                    title: "Price",
                    value: priceText
                )
                divider
                detailRow(
                    icon: "arrow.triangle.2.circlepath",
                    tint: Theme.accentSoft,
                    title: "Billing cycle",
                    value: billingCycleValue
                )
                divider
                detailRow(
                    icon: "calendar.badge.plus",
                    tint: Theme.mint,
                    title: "Started",
                    value: startDateText
                )
            }
        }
    }

    private var billingCycleValue: String {
        if sub.billingCycle == .custom {
            let days = max(1, sub.customBillingIntervalDays)
            return "Every \(days) day\(days == 1 ? "" : "s")"
        }
        return sub.billingCycle.label
    }

    // MARK: - Renewal

    private var renewalCard: some View {
        FormSectionCard("Next renewal") {
            VStack(spacing: 14) {
                HStack(alignment: .center, spacing: 14) {
                    countdownBadge
                    VStack(alignment: .leading, spacing: 4) {
                        Text(renewalDateText)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(renewalSubtitle)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var countdownBadge: some View {
        let days = sub.daysUntilRenewal
        let tone = StatusChip.tone(for: sub)
        let tint: Color = {
            switch tone {
            case .urgent: return Theme.danger
            case .soon: return Theme.warn
            default: return Theme.accent
            }
        }()

        return VStack(spacing: 2) {
            if days <= 0 {
                Image(systemName: days < 0 ? "exclamationmark.circle.fill" : "bell.fill")
                    .font(.title2.weight(.bold))
            } else {
                Text("\(days)")
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                Text(days == 1 ? "day" : "days")
                    .font(.caption2.weight(.semibold))
            }
        }
        .foregroundStyle(tint)
        .frame(width: 64, height: 64)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
        )
    }

    private var renewalSubtitle: String {
        let days = sub.daysUntilRenewal
        if days < 0 { return "Overdue by \(-days) day\(-days == 1 ? "" : "s")" }
        if days == 0 { return "Renews today" }
        if days == 1 { return "Renews tomorrow" }
        return "Renews in \(days) days"
    }

    // MARK: - Equivalents

    private var equivalentsCard: some View {
        FormSectionCard("Cost breakdown") {
            HStack(spacing: 14) {
                costTile(label: "Per month", value: monthlyText, tint: Theme.accent)
                costTile(label: "Per year", value: yearlyText, tint: Theme.mint)
            }
        }
    }

    private func costTile(label: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label.uppercased())
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.secondary)
                .tracking(0.5)
            Text(value)
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.7)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(tint.opacity(colorScheme == .dark ? 0.14 : 0.09))
        )
    }

    // MARK: - Reminder

    private var reminderCard: some View {
        FormSectionCard("Reminder") {
            detailRow(
                icon: sub.reminderEnabled ? "bell.badge.fill" : "bell.slash.fill",
                tint: sub.reminderEnabled ? Theme.warn : .secondary,
                title: "Notify me",
                value: reminderText
            )
        }
    }

    // MARK: - Notes

    private var notesCard: some View {
        FormSectionCard("Notes") {
            Text(sub.notes)
                .font(.body)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: - Actions

    private var actionButtons: some View {
        VStack(spacing: 12) {
            Button {
                Haptics.tap()
                showArchiveConfirm = true
            } label: {
                Label(
                    sub.isArchived ? "Unarchive" : "Archive",
                    systemImage: sub.isArchived ? "tray.and.arrow.up.fill" : "archivebox.fill"
                )
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
            }
            .foregroundStyle(Theme.accent)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.accent.opacity(colorScheme == .dark ? 0.18 : 0.10))
            )

            Button {
                Haptics.warning()
                showDeleteConfirm = true
            } label: {
                Label("Delete", systemImage: "trash.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 16)
            }
            .foregroundStyle(Theme.danger)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.danger.opacity(colorScheme == .dark ? 0.18 : 0.10))
            )
        }
        .padding(.top, 6)
    }

    // MARK: - Reusable pieces

    private var divider: some View {
        Divider()
            .padding(.vertical, 12)
            .opacity(0.5)
    }

    private func detailRow(icon: String, tint: Color, title: String, value: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 32, height: 32)
                .background(
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(tint.opacity(colorScheme == .dark ? 0.18 : 0.12))
                )

            Text(title)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Spacer(minLength: 12)

            Text(value)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
        }
    }

    // MARK: - Mutations

    private func performDelete() {
        Haptics.success()
        NotificationService.shared.cancel(for: sub)
        modelContext.delete(sub)
        try? modelContext.save()
        refreshWidgets()
        dismiss()
    }

    private func performArchiveToggle() {
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            sub.isArchived.toggle()
        }
        sub.updatedAt = .now
        try? modelContext.save()

        if sub.isArchived {
            NotificationService.shared.cancel(for: sub)
        } else {
            NotificationService.shared.reschedule(for: sub)
        }
        refreshWidgets()
        Haptics.success()
    }

    private func refreshWidgets() {
        let descriptor = FetchDescriptor<Subscription>(
            predicate: #Predicate { !$0.isArchived }
        )
        let active = (try? modelContext.fetch(descriptor)) ?? []
        WidgetRefresher.refresh(subs: active, settings: settings)
    }
}
