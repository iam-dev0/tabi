import SwiftUI
import SwiftData

// MARK: - Form Mode

/// Describes whether the form is creating a brand-new subscription or editing
/// an existing model.
enum SubscriptionFormMode {
    case add
    case addPrefilled(SubscriptionPrefill)
    case edit(Subscription)

    var isEditing: Bool {
        if case .edit = self { return true }
        return false
    }

    var prefill: SubscriptionPrefill? {
        if case let .addPrefilled(p) = self { return p }
        return nil
    }
}

// MARK: - SubscriptionFormView

/// A premium, custom-styled add / edit screen for a subscription.
///
/// Rather than a plain SwiftUI `Form`, this presents grouped `FormSectionCard`s
/// over the adaptive `ScreenBackground` for an Apple-like finance feel. All
/// fields are held as local `@State` so editing is non-destructive until the
/// user taps **Save**, at which point the model is created or mutated, the
/// renewal reminder is rescheduled, and widgets are refreshed.
struct SubscriptionFormView: View {
    let mode: SubscriptionFormMode

    /// Optional completion called after a successful save instead of a plain
    /// `dismiss()`. The add flow uses this to close the whole picker sheet.
    var onFinished: (() -> Void)? = nil

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var colorScheme
    @EnvironmentObject private var settings: AppSettings

    // MARK: Editable state

    @State private var name: String = ""
    @State private var priceText: String = ""
    @State private var currencyCode: String = "USD"
    @State private var billingCycle: BillingCycle = .monthly
    @State private var customDays: Int = 30
    @State private var startDate: Date = .now
    @State private var nextRenewalDate: Date = .now
    @State private var category: SubscriptionCategory = .other
    @State private var reminderEnabled: Bool = true
    @State private var reminderOffsetDays: Int = 1
    @State private var notes: String = ""
    @State private var websiteText: String = ""

    // Trial state
    @State private var isTrial: Bool = false
    @State private var trialStartDate: Date = .now
    @State private var trialLengthDays: Int = 7
    @State private var trialEndDate: Date = Calendar.current.date(byAdding: .day, value: 7, to: .now) ?? .now
    @State private var afterTrialRenews: Bool = true
    @State private var priceAfterTrialText: String = ""
    @State private var trialReminderEnabled: Bool = true
    @State private var trialReminderOffsetDays: Int = 2

    // Icon state (mirrors the model fields, bound into IconPickerView).
    @State private var iconType: IconType = .symbol
    @State private var iconName: String = "square.grid.2x2.fill"
    @State private var iconURLString: String? = nil
    @State private var iconBackgroundHex: String = "#5B6CFF"

    // Presentation / flow state
    @State private var showIconPicker = false
    @State private var showDeleteConfirm = false
    @State private var didPrefill = false

    @FocusState private var focusedField: Field?

    private enum Field: Hashable { case name, price, notes }

    /// Reminder timing options offered to the user (in days before renewal).
    private let reminderOptions: [Int] = [0, 1, 3, 7]
    /// Trial reminder timing options (days before the trial ends).
    private let trialReminderOptions: [Int] = [1, 2, 3, 7]
    /// Preset trial lengths offered in the menu (0 == custom end date).
    private let trialLengthOptions: [Int] = [3, 7, 14, 30, 0]

    init(mode: SubscriptionFormMode, onFinished: (() -> Void)? = nil) {
        self.mode = mode
        self.onFinished = onFinished
    }

    // MARK: Derived values

    private var editingSubscription: Subscription? {
        if case let .edit(sub) = mode { return sub }
        return nil
    }

    private var parsedPrice: Double {
        Double(priceText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var parsedPriceAfterTrial: Double {
        Double(priceAfterTrialText.replacingOccurrences(of: ",", with: ".")) ?? 0
    }

    private var trimmedName: String {
        name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var isNameValid: Bool { !trimmedName.isEmpty }
    private var isPriceValid: Bool { parsedPrice > 0 }
    // A trial may have a $0 (or "to be determined") post-trial price, so price is
    // only required for paid subscriptions.
    private var isFormValid: Bool { isNameValid && (isTrial ? true : isPriceValid) }

    /// The first charge happens the day after the trial ends (mirrors the App Store).
    private var firstPaymentDate: Date {
        Calendar.current.date(byAdding: .day, value: 1, to: trialEndDate) ?? trialEndDate
    }

    private var navigationTitle: String {
        mode.isEditing ? "Edit Subscription" : "New Subscription"
    }

    private var selectedCurrency: SupportedCurrency {
        SupportedCurrency(rawValue: currencyCode) ?? .USD
    }

    // A live model-shaped value purely for previewing the IconBadge.
    private var previewIconURL: URL? {
        iconURLString.flatMap { URL(string: $0) }
    }

    // MARK: Body

    var body: some View {
        NavigationStack {
            ZStack {
                ScreenBackground()

                ScrollView {
                    VStack(spacing: Theme.spacing) {
                        headerCard
                        typeCard
                        detailsCard
                        billingCard

                        if isTrial {
                            trialCard
                        } else {
                            scheduleCard
                            reminderCard
                        }

                        categoryAndIconCard
                        linkCard
                        notesCard

                        if mode.isEditing {
                            dangerZone
                        }

                        Color.clear.frame(height: 8)
                    }
                    .padding(.horizontal, Theme.spacing)
                    .padding(.top, 6)
                    .padding(.bottom, 24)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: save) {
                        Image(systemName: "checkmark")
                            .font(.body.weight(.semibold))
                    }
                    .accessibilityLabel("Save")
                    .disabled(!isFormValid)
                }
            }
            .safeAreaInset(edge: .bottom) {
                saveBar
            }
            .sheet(isPresented: $showIconPicker) {
                NavigationStack {
                    IconPickerView(
                        iconType: $iconType,
                        iconName: $iconName,
                        iconURLString: $iconURLString,
                        backgroundHex: $iconBackgroundHex
                    )
                }
            }
            .confirmationDialog(
                "Delete this subscription?",
                isPresented: $showDeleteConfirm,
                titleVisibility: .visible
            ) {
                Button("Cancel", role: .cancel) {}
                Button("Delete", role: .destructive, action: deleteSubscription)
            } message: {
                Text("This will remove it from your tracker. You can’t undo this.")
            }
            .onAppear(perform: prefillIfNeeded)
        }
    }

    // MARK: - Header / Live Preview

    private var headerCard: some View {
        VStack(spacing: 14) {
            Button {
                Haptics.tap()
                showIconPicker = true
            } label: {
                IconBadge(
                    iconType: iconType,
                    iconName: iconName,
                    iconURL: previewIconURL,
                    background: Color(hex: iconBackgroundHex),
                    size: 76,
                    monogram: trimmedName.isEmpty ? nil : trimmedName
                )
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "pencil.circle.fill")
                        .font(.system(size: 22))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(.white, Theme.accent)
                        .background(Circle().fill(Theme.cardColor(colorScheme)))
                        .clipShape(Circle())
                        .offset(x: 6, y: 6)
                }
            }
            .buttonStyle(.plain)

            VStack(spacing: 2) {
                Text(trimmedName.isEmpty ? "New Subscription" : trimmedName)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Text(previewPriceLine)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Button {
                Haptics.tap()
                showIconPicker = true
            } label: {
                Label("Change icon", systemImage: "paintpalette.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .softCard(padding: 20)
    }

    private var previewPriceLine: String {
        if isTrial {
            let amount = CurrencyService.shared.format(parsedPriceAfterTrial, currencyCode: currencyCode)
            return "Free trial • then \(amount)"
        }
        let amount = CurrencyService.shared.format(parsedPrice, currencyCode: currencyCode)
        return "\(amount) • \(billingCycle.label)"
    }

    // MARK: - Type (Paid / Free trial)

    private var typeCard: some View {
        FormSectionCard {
            Picker("Type", selection: $isTrial) {
                Text("Paid").tag(false)
                Text("Free trial").tag(true)
            }
            .pickerStyle(.segmented)
            .onChange(of: isTrial) { _, newValue in
                Haptics.selection()
                if newValue { recalcTrialEnd() }
            }
        }
    }

    // MARK: - Free Trial

    private var trialCard: some View {
        FormSectionCard("Free trial") {
            datePickerRow(title: "Start date", systemImage: "calendar.badge.clock", selection: $trialStartDate)
                .onChange(of: trialStartDate) { _, _ in recalcTrialEnd() }

            Divider().opacity(0.4)

            HStack {
                Label("Trial length", systemImage: "hourglass")
                    .font(.body)
                    .foregroundStyle(.primary)
                Spacer()
                trialLengthMenu
            }

            Divider().opacity(0.4)

            datePickerRow(title: "Trial ends", systemImage: "calendar", selection: $trialEndDate)
                .onChange(of: trialEndDate) { _, _ in syncLengthFromEnd() }

            Divider().opacity(0.4)

            // What happens after the trial.
            HStack(spacing: 12) {
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Renews after trial")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text(afterTrialRenews ? "Converts to a paid plan." : "Ends automatically, no charge.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $afterTrialRenews)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .onChange(of: afterTrialRenews) { _, _ in Haptics.selection() }
            }

            Divider().opacity(0.4)

            // Reminder before the trial ends.
            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Remind before trial ends")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("So you can cancel in time.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $trialReminderEnabled)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .onChange(of: trialReminderEnabled) { _, _ in Haptics.selection() }
            }

            if trialReminderEnabled {
                fieldLabel("Remind me", systemImage: "clock")
                Picker("Trial reminder timing", selection: $trialReminderOffsetDays) {
                    ForEach(trialReminderOptions, id: \.self) { offset in
                        Text(offset == 1 ? "1 day" : "\(offset) days").tag(offset)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: trialReminderOffsetDays) { _, _ in Haptics.selection() }
            }

            trialSummaryFooter
        }
    }

    private var trialLengthMenu: some View {
        Menu {
            ForEach(trialLengthOptions, id: \.self) { days in
                Button {
                    Haptics.selection()
                    applyTrialLength(days)
                } label: {
                    Text(days == 0 ? "Custom" : "\(days) days")
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text("\(max(1, trialLengthDays)) days")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var trialSummaryFooter: some View {
        let endStr = Self.mediumDateFormatter.string(from: trialEndDate)
        let payStr = Self.mediumDateFormatter.string(from: firstPaymentDate)
        let priceStr = CurrencyService.shared.format(parsedPriceAfterTrial, currencyCode: currencyCode)
        let text = afterTrialRenews
            ? "Trial ends on \(endStr). First payment on \(payStr) at \(priceStr)."
            : "Trial ends on \(endStr). It won’t renew automatically."
        return Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 2)
    }

    // MARK: - Link

    private var linkCard: some View {
        FormSectionCard("Link") {
            fieldLabel("Website or app link (optional)", systemImage: "link")
            TextField("e.g. netflix.com", text: $websiteText)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .styledFieldBackground(colorScheme)
        }
    }

    // MARK: - Details

    private var detailsCard: some View {
        FormSectionCard("Details") {
            fieldLabel("Name", systemImage: "textformat")
            TextField("e.g. Netflix, Spotify", text: $name)
                .textInputAutocapitalization(.words)
                .focused($focusedField, equals: .name)
                .submitLabel(.next)
                .onSubmit { focusedField = .price }
                .styledFieldBackground(colorScheme)

            if !isNameValid && !name.isEmpty {
                validationNote("Please enter a name.")
            }
        }
    }

    // MARK: - Price & Currency

    private var billingCard: some View {
        FormSectionCard("Price & Currency") {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    fieldLabel(isTrial ? "Price after trial" : "Price", systemImage: "dollarsign.circle")
                    HStack(spacing: 8) {
                        Text(CurrencyService.shared.symbol(for: currencyCode))
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(.secondary)
                        TextField(isTrial ? "Enter amount" : "0.00",
                                  text: isTrial ? $priceAfterTrialText : $priceText)
                            .keyboardType(.decimalPad)
                            .focused($focusedField, equals: .price)
                    }
                    .styledFieldBackground(colorScheme)
                }

                VStack(alignment: .leading, spacing: 8) {
                    fieldLabel("Currency", systemImage: "globe")
                    currencyMenu
                }
                .frame(width: 132)
            }

            if !isTrial && !isPriceValid && !priceText.isEmpty {
                validationNote("Enter a price greater than zero.")
            }

            Divider().opacity(0.4)

            fieldLabel("Billing cycle", systemImage: "arrow.triangle.2.circlepath")
            cyclePicker

            if billingCycle == .custom {
                customIntervalStepper
            }
        }
    }

    private var currencyMenu: some View {
        Menu {
            ForEach(SupportedCurrency.allCases) { cur in
                Button {
                    Haptics.selection()
                    currencyCode = cur.rawValue
                } label: {
                    Label("\(cur.flag)  \(cur.rawValue) — \(cur.displayName)", systemImage: currencyCode == cur.rawValue ? "checkmark" : "")
                }
            }
        } label: {
            HStack(spacing: 6) {
                Text(selectedCurrency.flag)
                Text(selectedCurrency.rawValue)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .styledFieldBackground(colorScheme)
        }
    }

    private var cyclePicker: some View {
        Picker("Billing cycle", selection: $billingCycle) {
            ForEach(BillingCycle.allCases) { cycle in
                Text(cycle.label).tag(cycle)
            }
        }
        .pickerStyle(.segmented)
        .onChange(of: billingCycle) { _, _ in
            Haptics.selection()
        }
    }

    private var customIntervalStepper: some View {
        HStack {
            Label("Every", systemImage: "calendar")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Spacer()
            Stepper(value: $customDays, in: 1...365) {
                Text("\(customDays) day\(customDays == 1 ? "" : "s")")
                    .font(.body.weight(.semibold))
                    .monospacedDigit()
            }
            .onChange(of: customDays) { _, _ in Haptics.selection() }
        }
        .padding(.top, 2)
    }

    // MARK: - Schedule

    private var scheduleCard: some View {
        FormSectionCard("Schedule") {
            datePickerRow(
                title: "Start date",
                systemImage: "calendar.badge.clock",
                selection: $startDate
            )

            Divider().opacity(0.4)

            datePickerRow(
                title: "Next renewal",
                systemImage: "arrow.clockwise.circle",
                selection: $nextRenewalDate
            )

            Button(action: autoCalcNextRenewal) {
                Label("Auto-calc next renewal", systemImage: "wand.and.stars")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
    }

    private func datePickerRow(title: String, systemImage: String, selection: Binding<Date>) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer()
            DatePicker("", selection: selection, displayedComponents: .date)
                .labelsHidden()
        }
    }

    // MARK: - Category & Icon

    private var categoryAndIconCard: some View {
        FormSectionCard("Category & Icon") {
            fieldLabel("Category", systemImage: "tag")
            categoryMenu

            Divider().opacity(0.4)

            Button {
                Haptics.tap()
                showIconPicker = true
            } label: {
                HStack(spacing: 14) {
                    IconBadge(
                        iconType: iconType,
                        iconName: iconName,
                        iconURL: previewIconURL,
                        background: Color(hex: iconBackgroundHex),
                        size: 44,
                        monogram: trimmedName.isEmpty ? nil : trimmedName
                    )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Icon")
                            .font(.body.weight(.medium))
                            .foregroundStyle(.primary)
                        Text(iconDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var iconDescription: String {
        switch iconType {
        case .symbol:   return "SF Symbol"
        case .remote:   return "Logo from the web"
        case .monogram: return "Monogram"
        }
    }

    private var categoryMenu: some View {
        Menu {
            ForEach(SubscriptionCategory.allCases) { cat in
                Button {
                    Haptics.selection()
                    category = cat
                } label: {
                    Label(cat.label, systemImage: cat.symbol)
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: category.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 24)
                Text(category.label)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                Spacer()
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.secondary)
            }
            .styledFieldBackground(colorScheme)
        }
    }

    // MARK: - Reminder

    private var reminderCard: some View {
        FormSectionCard("Reminder") {
            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Renewal reminder")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Text("Get a local notification before it renews.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Toggle("", isOn: $reminderEnabled)
                    .labelsHidden()
                    .tint(Theme.accent)
                    .onChange(of: reminderEnabled) { _, _ in Haptics.selection() }
            }

            if reminderEnabled {
                Divider().opacity(0.4)

                fieldLabel("Remind me", systemImage: "clock")
                Picker("Reminder timing", selection: $reminderOffsetDays) {
                    ForEach(reminderOptions, id: \.self) { offset in
                        Text(reminderLabel(for: offset)).tag(offset)
                    }
                }
                .pickerStyle(.segmented)
                .onChange(of: reminderOffsetDays) { _, _ in Haptics.selection() }
            }
        }
    }

    private func reminderLabel(for offset: Int) -> String {
        switch offset {
        case 0:  return "Same day"
        case 1:  return "1 day"
        default: return "\(offset) days"
        }
    }

    // MARK: - Notes

    private var notesCard: some View {
        FormSectionCard("Notes") {
            TextField("Add a note (optional)", text: $notes, axis: .vertical)
                .lineLimit(3...6)
                .focused($focusedField, equals: .notes)
                .styledFieldBackground(colorScheme)
        }
    }

    // MARK: - Danger Zone (edit only)

    private var dangerZone: some View {
        FormSectionCard {
            Button(action: toggleArchive) {
                HStack(spacing: 12) {
                    Image(systemName: isArchived ? "tray.and.arrow.up.fill" : "archivebox.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.warn)
                        .frame(width: 26)
                    Text(isArchived ? "Unarchive subscription" : "Archive subscription")
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                    Spacer()
                }
            }
            .buttonStyle(.plain)

            Divider().opacity(0.4)

            Button(role: .destructive) {
                Haptics.warning()
                showDeleteConfirm = true
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "trash.fill")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Theme.danger)
                        .frame(width: 26)
                    Text("Delete subscription")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Theme.danger)
                    Spacer()
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var isArchived: Bool {
        editingSubscription?.isArchived ?? false
    }

    // MARK: - Sticky Save Bar

    private var saveBar: some View {
        VStack(spacing: 0) {
            Button(action: save) {
                Text(mode.isEditing ? "Save Changes" : "Add Subscription")
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(!isFormValid)
            .opacity(isFormValid ? 1 : 0.55)
            .padding(.horizontal, Theme.spacing)
            .padding(.top, 12)
            .padding(.bottom, 10)
        }
        .background(.ultraThinMaterial)
    }

    // MARK: - Reusable field chrome

    private func fieldLabel(_ title: String, systemImage: String) -> some View {
        Label(title, systemImage: systemImage)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .labelStyle(.titleAndIcon)
    }

    private func validationNote(_ text: String) -> some View {
        Label(text, systemImage: "exclamationmark.triangle.fill")
            .font(.caption2.weight(.medium))
            .foregroundStyle(Theme.danger)
            .transition(.opacity)
    }

    // MARK: - Actions

    /// Rolls the renewal date forward from the start date using the configured
    /// cycle, so it lands on the next future renewal.
    private func autoCalcNextRenewal() {
        Haptics.tap()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            nextRenewalDate = RenewalCalculator.nextRenewal(
                from: startDate,
                cycle: billingCycle,
                customDays: customDays
            )
        }
    }

    private func prefillIfNeeded() {
        guard !didPrefill else { return }
        didPrefill = true

        guard let sub = editingSubscription else {
            // Add mode: seed sensible defaults from settings.
            currencyCode = settings.defaultCurrencyCode
            let stored = AppGroup.defaults.object(forKey: "defaultReminderOffset") as? Int
            reminderOffsetDays = stored ?? 1
            nextRenewalDate = RenewalCalculator.nextRenewal(
                from: startDate,
                cycle: billingCycle,
                customDays: customDays
            )
            recalcTrialEnd()

            // Seed identity/icon from a chosen catalog service, if any.
            if let prefill = mode.prefill {
                name = prefill.name
                category = prefill.category
                iconType = prefill.iconType
                iconName = prefill.iconName
                iconURLString = prefill.iconURLString
                iconBackgroundHex = prefill.iconBackgroundHex
                websiteText = prefill.websiteURLString ?? ""
            }
            return
        }

        // Edit mode: mirror every field from the model.
        name = sub.name
        priceText = formattedPriceText(sub.price)
        currencyCode = sub.currencyCode
        billingCycle = sub.billingCycle
        customDays = max(1, sub.customBillingIntervalDays)
        startDate = sub.startDate
        nextRenewalDate = sub.nextRenewalDate
        category = sub.category
        reminderEnabled = sub.reminderEnabled
        reminderOffsetDays = sub.reminderOffsetDays
        notes = sub.notes
        iconType = sub.iconType
        iconName = sub.iconName
        iconURLString = sub.iconURLString
        iconBackgroundHex = sub.iconBackgroundHex
        websiteText = sub.websiteURLString ?? ""

        // Trial fields.
        isTrial = sub.isTrial
        trialStartDate = sub.trialStartDate
        trialEndDate = sub.trialEndDate
        trialLengthDays = max(1, Calendar.current.dateComponents([.day], from: sub.trialStartDate, to: sub.trialEndDate).day ?? 7)
        afterTrialRenews = sub.afterTrialBehavior == .renews
        priceAfterTrialText = sub.priceAfterTrial > 0 ? formattedPriceText(sub.priceAfterTrial) : ""
        trialReminderOffsetDays = sub.trialReminderOffsetDays
        trialReminderEnabled = sub.reminderEnabled
    }

    // MARK: - Trial date helpers

    /// Recomputes the trial end from the start date + chosen length.
    private func recalcTrialEnd() {
        guard trialLengthDays > 0 else { return }
        trialEndDate = Calendar.current.date(byAdding: .day, value: trialLengthDays, to: trialStartDate) ?? trialEndDate
    }

    /// Applies a preset trial length (0 == keep the manually-set end date).
    private func applyTrialLength(_ days: Int) {
        guard days > 0 else { return }
        trialLengthDays = days
        recalcTrialEnd()
    }

    /// Keeps the length label in sync when the user edits the end date directly.
    private func syncLengthFromEnd() {
        let days = Calendar.current.dateComponents([.day], from: trialStartDate, to: trialEndDate).day ?? trialLengthDays
        trialLengthDays = max(1, days)
    }

    private func formattedPriceText(_ value: Double) -> String {
        if value == value.rounded() {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }

    private static let mediumDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .none
        return formatter
    }()

    /// Creates or updates the model, persists, reschedules the reminder, and
    /// refreshes widgets — then dismisses.
    private func save() {
        guard isFormValid else {
            Haptics.warning()
            return
        }

        let sub = editingSubscription ?? Subscription()

        // Shared identity / presentation fields.
        sub.name = trimmedName
        sub.currencyCode = currencyCode
        sub.billingCycle = billingCycle
        sub.customBillingIntervalDays = max(1, customDays)
        sub.startDate = startDate
        sub.category = category
        sub.iconType = iconType
        sub.iconName = iconName
        sub.iconURLString = iconURLString
        sub.iconBackgroundHex = iconBackgroundHex
        sub.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedWebsite = websiteText.trimmingCharacters(in: .whitespacesAndNewlines)
        sub.websiteURLString = trimmedWebsite.isEmpty ? nil : trimmedWebsite
        sub.updatedAt = .now

        sub.isTrial = isTrial
        if isTrial {
            // Trial: no charge yet; recurring price applies after the trial ends.
            sub.price = 0
            sub.priceAfterTrial = parsedPriceAfterTrial
            sub.trialStartDate = trialStartDate
            sub.trialEndDate = trialEndDate
            sub.afterTrialBehavior = afterTrialRenews ? .renews : .cancels
            sub.trialReminderOffsetDays = trialReminderOffsetDays
            sub.reminderEnabled = trialReminderEnabled
            // First charge lands the day after the trial ends.
            sub.nextRenewalDate = firstPaymentDate
        } else {
            sub.price = parsedPrice
            sub.priceAfterTrial = 0
            sub.nextRenewalDate = nextRenewalDate
            sub.reminderEnabled = reminderEnabled
            sub.reminderOffsetDays = reminderOffsetDays
        }

        if editingSubscription == nil {
            sub.createdAt = .now
            modelContext.insert(sub)
        }

        do {
            try modelContext.save()
        } catch {
            // Persistence failed — keep the user on the form to retry.
            Haptics.warning()
            return
        }

        NotificationService.shared.reschedule(for: sub)
        refreshWidgets()

        Haptics.success()
        finish()
    }

    /// Completes the flow: prefer the injected completion (used by the add
    /// picker to close the whole sheet) and fall back to a plain dismiss.
    private func finish() {
        if let onFinished {
            onFinished()
        } else {
            dismiss()
        }
    }

    private func toggleArchive() {
        guard let sub = editingSubscription else { return }
        Haptics.tap()
        sub.isArchived.toggle()
        sub.updatedAt = .now
        try? modelContext.save()

        if sub.isArchived {
            NotificationService.shared.cancel(for: sub)
        } else {
            NotificationService.shared.reschedule(for: sub)
        }
        refreshWidgets()
        dismiss()
    }

    private func deleteSubscription() {
        guard let sub = editingSubscription else { return }
        NotificationService.shared.cancel(for: sub)
        modelContext.delete(sub)
        try? modelContext.save()
        refreshWidgets()
        Haptics.success()
        dismiss()
    }

    /// Rebuilds the widget snapshot from all active subscriptions.
    private func refreshWidgets() {
        let descriptor = FetchDescriptor<Subscription>(
            predicate: #Predicate { !$0.isArchived }
        )
        let active = (try? modelContext.fetch(descriptor)) ?? []
        WidgetRefresher.refresh(subs: active, settings: settings)
    }
}

// MARK: - Field background helper

private extension View {
    /// Wraps an input in a soft, adaptive rounded field background that matches
    /// the premium form aesthetic.
    func styledFieldBackground(_ scheme: ColorScheme) -> some View {
        self
            .font(.body)
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.035))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(scheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05), lineWidth: 0.5)
            )
    }
}

#Preview("Add") {
    SubscriptionFormView(mode: .add)
        .environmentObject(AppSettings())
        .modelContainer(for: Subscription.self, inMemory: true)
}
