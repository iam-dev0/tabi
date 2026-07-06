import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - ImportView

/// The entry point for bringing existing subscriptions into the tracker without
/// any login or API key. Three forgiving, no-account methods are offered:
///
/// 1. **From Notion (CSV)** — pick a CSV exported from a Notion database.
/// 2. **From Google Sheets** — pick a downloaded CSV *or* paste a public CSV link.
/// 3. **From Screenshot** — OCR a screenshot of a billing/email/app screen.
///
/// All paths converge on `ImportPreviewView`, where the user reviews and edits
/// drafts before anything is ever saved. Nothing here writes to the store.
struct ImportView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    /// Drafts produced by the most recent successful parse, used to drive the
    /// programmatic navigation into the preview screen.
    @State private var parsedDrafts: [ImportDraft] = []
    @State private var showPreview = false

    /// File-importer presentation + result handling.
    @State private var showFileImporter = false

    /// Public Google Sheets CSV link flow.
    @State private var sheetURLText = ""
    @State private var isFetchingLink = false

    /// Surfaced, user-friendly error messaging for any failed import attempt.
    @State private var errorMessage: String?
    @State private var showError = false

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    introHeader

                    notionCard

                    googleSheetsCard

                    screenshotCard

                    privacyFooter
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)

            if isFetchingLink {
                fetchingOverlay
            }
        }
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.large)
        .navigationDestination(isPresented: $showPreview) {
            ImportPreviewView(drafts: parsedDrafts)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.commaSeparatedText, .plainText, .text],
            allowsMultipleSelection: false
        ) { result in
            handleFileImport(result)
        }
        .alert("Couldn’t import", isPresented: $showError) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(errorMessage ?? "Something went wrong while reading that file.")
        }
    }

    // MARK: Intro

    private var introHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bring your subscriptions in")
                .font(.title3.weight(.bold))
                .foregroundStyle(.primary)

            Text("No account needed. Import from a spreadsheet you already keep, or scan a screenshot. You’ll review everything before it’s saved.")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 2)
    }

    // MARK: Notion card

    private var notionCard: some View {
        ImportMethodCard(
            symbol: "doc.text.fill",
            tint: Theme.accent,
            title: "From Notion (CSV)",
            subtitle: "Export your subscriptions database as CSV, then pick the file."
        ) {
            VStack(alignment: .leading, spacing: 12) {
                StepList(steps: [
                    "Open your Notion database",
                    "•••  →  Export  →  Markdown & CSV",
                    "Unzip, then choose the .csv file here"
                ])

                Button {
                    Haptics.tap()
                    showFileImporter = true
                } label: {
                    Label("Choose CSV file", systemImage: "folder.fill")
                }
                .buttonStyle(SecondaryImportButtonStyle())
            }
        }
    }

    // MARK: Google Sheets card

    private var googleSheetsCard: some View {
        ImportMethodCard(
            symbol: "tablecells.fill",
            tint: Theme.mint,
            title: "From Google Sheets",
            subtitle: "Pick a downloaded CSV, or paste a public CSV link."
        ) {
            VStack(alignment: .leading, spacing: 16) {
                StepList(steps: [
                    "File  →  Download  →  Comma-separated values (.csv)",
                    "Or: Share  →  Anyone with the link, then paste it below"
                ])

                Button {
                    Haptics.tap()
                    showFileImporter = true
                } label: {
                    Label("Choose CSV file", systemImage: "folder.fill")
                }
                .buttonStyle(SecondaryImportButtonStyle())

                VStack(alignment: .leading, spacing: 8) {
                    Text("Public CSV link")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)

                    HStack(spacing: 10) {
                        Image(systemName: "link")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.secondary)

                        TextField("https://docs.google.com/…/export?format=csv", text: $sheetURLText)
                            .font(.subheadline)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .keyboardType(.URL)
                            .submitLabel(.go)
                            .onSubmit { fetchFromLink() }

                        if !sheetURLText.isEmpty {
                            Button {
                                sheetURLText = ""
                                Haptics.selection()
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.tertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 12)
                    .padding(.horizontal, 14)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                            .fill(fieldFill)
                    )

                    Button {
                        Haptics.tap()
                        fetchFromLink()
                    } label: {
                        if isFetchingLink {
                            HStack(spacing: 8) {
                                ProgressView()
                                    .tint(.white)
                                Text("Fetching…")
                            }
                        } else {
                            Label("Fetch from link", systemImage: "arrow.down.circle.fill")
                        }
                    }
                    .buttonStyle(SecondaryImportButtonStyle(prominent: true))
                    .disabled(isFetchingLink || trimmedLink.isEmpty)
                    .opacity((isFetchingLink || trimmedLink.isEmpty) ? 0.55 : 1)
                }
            }
        }
    }

    // MARK: Screenshot card

    private var screenshotCard: some View {
        ImportMethodCard(
            symbol: "text.viewfinder",
            tint: Theme.warn,
            title: "From Screenshot",
            subtitle: "Scan a billing email, bank statement, or app screen with on-device OCR."
        ) {
            NavigationLink {
                ScreenshotImportView()
            } label: {
                Label("Scan a screenshot", systemImage: "photo.on.rectangle.angled")
            }
            .buttonStyle(SecondaryImportButtonStyle())
            .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
        }
    }

    // MARK: Privacy footer

    private var privacyFooter: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "lock.shield.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.mint)

            Text("Imports stay on your device. Files and screenshots are processed locally and are never uploaded.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 6)
        .padding(.top, 4)
    }

    // MARK: Fetching overlay

    private var fetchingOverlay: some View {
        ZStack {
            Color.black.opacity(0.18)
                .ignoresSafeArea()

            VStack(spacing: 14) {
                ProgressView()
                    .controlSize(.large)
                    .tint(Theme.accent)
                Text("Fetching spreadsheet…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
            }
            .padding(28)
            .background(
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.cardColor(scheme))
            )
            .shadow(color: .black.opacity(0.18), radius: 24, y: 12)
        }
        .transition(.opacity)
    }

    // MARK: Derived

    private var trimmedLink: String {
        sheetURLText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var fieldFill: Color {
        scheme == .dark ? Color.white.opacity(0.06) : Color.black.opacity(0.04)
    }

    // MARK: File import

    /// Reads the selected CSV/text file (handling the security-scoped resource
    /// dance) and routes the parsed drafts into the preview.
    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else {
                presentError("No file was selected.")
                return
            }
            do {
                let needsAccess = url.startAccessingSecurityScopedResource()
                defer { if needsAccess { url.stopAccessingSecurityScopedResource() } }

                let text = try readText(from: url)
                routeParsedCSV(text)
            } catch {
                presentError("That file couldn’t be read. Make sure it’s a plain CSV exported from your spreadsheet.")
            }

        case .failure:
            // A user-cancelled picker also lands here on some OS versions; don't
            // alarm the user in that case — only surface a real read failure.
            break
        }
    }

    /// Decodes file contents robustly, tolerating non-UTF8 exports.
    private func readText(from url: URL) throws -> String {
        let data = try Data(contentsOf: url)
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        if let utf16 = String(data: data, encoding: .utf16) {
            return utf16
        }
        if let latin = String(data: data, encoding: .isoLatin1) {
            return latin
        }
        throw ImportError.unreadable
    }

    // MARK: Public CSV link

    /// Fetches a public Google Sheets (or any) CSV URL, parses it, and presents
    /// the preview. Includes light normalization for the common "edit" share
    /// link so users don't have to hand-craft the export URL.
    private func fetchFromLink() {
        let raw = trimmedLink
        guard !raw.isEmpty else { return }
        guard let url = normalizedCSVURL(from: raw) else {
            presentError("That doesn’t look like a valid link. Paste a full https:// URL to a public CSV.")
            return
        }

        withAnimation(.easeInOut(duration: 0.2)) { isFetchingLink = true }

        Task {
            defer { Task { @MainActor in withAnimation(.easeInOut(duration: 0.2)) { isFetchingLink = false } } }
            do {
                var request = URLRequest(url: url)
                request.timeoutInterval = 25
                request.setValue("text/csv,text/plain,*/*", forHTTPHeaderField: "Accept")

                let (data, response) = try await URLSession.shared.data(for: request)

                if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                    await MainActor.run {
                        presentError("The link returned an error (\(http.statusCode)). Make sure the sheet is shared as “Anyone with the link.”")
                    }
                    return
                }

                guard let text = decodeText(data), looksLikeCSV(text) else {
                    await MainActor.run {
                        presentError("That link didn’t return CSV data. In Google Sheets use File → Download → CSV, or a published-to-web CSV link.")
                    }
                    return
                }

                await MainActor.run { routeParsedCSV(text) }
            } catch {
                await MainActor.run {
                    presentError("Couldn’t reach that link. Check your connection and that the sheet is public.")
                }
            }
        }
    }

    /// Normalizes a pasted Google Sheets link into a CSV export URL when we can,
    /// otherwise returns the URL as-is (it may already be a direct CSV link).
    private func normalizedCSVURL(from raw: String) -> URL? {
        guard let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              url.host != nil else {
            return nil
        }

        let lower = raw.lowercased()
        // Already a direct/export CSV link.
        if lower.contains("format=csv") || lower.contains("output=csv") || lower.hasSuffix(".csv") {
            return url
        }

        // Convert a standard Google Sheets edit link to a CSV export link, e.g.
        // https://docs.google.com/spreadsheets/d/<ID>/edit#gid=<GID>
        if lower.contains("docs.google.com/spreadsheets/d/") {
            let parts = raw.components(separatedBy: "/spreadsheets/d/")
            if parts.count > 1 {
                let after = parts[1]
                let sheetID = after.components(separatedBy: CharacterSet(charactersIn: "/?#")).first ?? after
                if !sheetID.isEmpty {
                    var exportString = "https://docs.google.com/spreadsheets/d/\(sheetID)/export?format=csv"
                    if let gidRange = lower.range(of: "gid=") {
                        let gidTail = raw[gidRange.upperBound...]
                        let gid = gidTail.prefix { $0.isNumber }
                        if !gid.isEmpty {
                            exportString += "&gid=\(gid)"
                        }
                    }
                    return URL(string: exportString)
                }
            }
        }

        // Unknown host — try it directly; the response check will catch HTML.
        return url
    }

    /// Decodes response bytes tolerantly.
    private func decodeText(_ data: Data) -> String? {
        String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .utf16)
            ?? String(data: data, encoding: .isoLatin1)
    }

    /// Cheap guard to reject an HTML login/error page returned in place of CSV.
    private func looksLikeCSV(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        let head = trimmed.prefix(256).lowercased()
        if head.contains("<!doctype html") || head.contains("<html") || head.hasPrefix("<") {
            return false
        }
        return true
    }

    // MARK: Routing & errors

    /// Parses CSV text into drafts and navigates to the preview, or reports an
    /// empty/unrecognized result.
    private func routeParsedCSV(_ text: String) {
        let drafts = ImportParser.drafts(fromCSV: text, defaultCurrency: settings.defaultCurrencyCode)
        guard !drafts.isEmpty else {
            presentError("We couldn’t find any subscriptions in that file. Make sure it has a header row with at least a name and price.")
            return
        }
        Haptics.success()
        parsedDrafts = drafts
        showPreview = true
    }

    private func presentError(_ message: String) {
        Haptics.warning()
        errorMessage = message
        showError = true
    }
}

// MARK: - ImportError

/// Local, lightweight error type for file decoding failures.
private enum ImportError: Error {
    case unreadable
}

// MARK: - ImportMethodCard

/// A premium method card: colorful icon badge, title + subtitle, and a slot for
/// method-specific controls. Used for each of the three import paths.
private struct ImportMethodCard<Content: View>: View {
    let symbol: String
    let tint: Color
    let title: String
    let subtitle: String
    @ViewBuilder var content: Content

    init(
        symbol: String,
        tint: Color,
        title: String,
        subtitle: String,
        @ViewBuilder content: () -> Content
    ) {
        self.symbol = symbol
        self.tint = tint
        self.title = title
        self.subtitle = subtitle
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [tint, tint.opacity(0.78)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 48, height: 48)
                        .shadow(color: tint.opacity(0.35), radius: 10, y: 6)

                    Image(systemName: symbol)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(.primary)

                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 18)
    }
}

// MARK: - StepList

/// A compact, numbered list of short instructions shown inside a method card.
private struct StepList: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 10) {
                    Text("\(index + 1)")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 18, height: 18)
                        .background(
                            Circle().fill(Theme.accent.opacity(0.14))
                        )

                    Text(step)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.leading, 2)
    }
}

// MARK: - SecondaryImportButtonStyle

/// A soft, tinted secondary button used for the per-method actions. A
/// `prominent` variant fills with the accent gradient for the primary action.
private struct SecondaryImportButtonStyle: ButtonStyle {
    @Environment(\.colorScheme) private var scheme
    var prominent: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(prominent ? Color.white : Theme.accent)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(background)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(
                        prominent ? Color.white.opacity(0.12) : Theme.accent.opacity(0.18),
                        lineWidth: 1
                    )
            )
            .scaleEffect(configuration.isPressed ? 0.98 : 1.0)
            .opacity(configuration.isPressed ? 0.95 : 1.0)
            .animation(.spring(response: 0.3, dampingFraction: 0.7), value: configuration.isPressed)
    }

    @ViewBuilder private var background: some View {
        if prominent {
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Theme.accent, Theme.accentSoft],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                )
        } else {
            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                .fill(Theme.accent.opacity(scheme == .dark ? 0.16 : 0.10))
        }
    }
}

// MARK: - Preview

#Preview {
    NavigationStack {
        ImportView()
            .environmentObject(AppSettings())
    }
}
