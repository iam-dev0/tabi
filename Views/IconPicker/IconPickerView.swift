import SwiftUI

/// A premium picker that lets the user choose how a subscription is represented:
/// a tinted background color plus either a built-in SF Symbol, an online logo /
/// favicon, or (implicitly) a monogram fallback.
///
/// All selections are written straight back through the supplied bindings so the
/// owning form stays the single source of truth. A live `IconBadge` preview at
/// the top reflects every change instantly.
struct IconPickerView: View {
    @Binding var iconType: IconType
    @Binding var iconName: String
    @Binding var iconURLString: String?
    @Binding var backgroundHex: String

    @Environment(\.colorScheme) private var scheme

    // Online search state.
    @State private var searchQuery: String = ""
    @State private var websiteText: String = ""
    @State private var onlineResults: [OnlineIcon] = []
    @State private var isSearching: Bool = false
    @State private var didSearch: Bool = false
    @State private var searchTask: Task<Void, Never>?

    // Symbol grid layout: flexible columns that breathe on larger screens.
    private let symbolColumns = [GridItem(.adaptive(minimum: 56), spacing: 12)]
    private let swatchColumns = [GridItem(.adaptive(minimum: 48), spacing: 14)]
    private let onlineColumns = [GridItem(.adaptive(minimum: 64), spacing: 14)]

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(spacing: 22) {
                    previewSection
                    backgroundSection
                    symbolSection
                    onlineSection
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationTitle("Choose Icon")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { searchTask?.cancel() }
    }

    // MARK: - Live Preview

    private var previewSection: some View {
        VStack(spacing: 14) {
            IconBadge(
                iconType: iconType,
                iconName: iconName,
                iconURL: currentURL,
                background: selectedColor,
                size: 84,
                monogram: monogramSeed
            )
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: iconType)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: iconName)
            .animation(.spring(response: 0.35, dampingFraction: 0.75), value: backgroundHex)
            .animation(.easeInOut(duration: 0.25), value: iconURLString)

            Text(styleCaption)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .softCard(padding: 22)
    }

    // MARK: - Background Color

    private var backgroundSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader("Background")

            LazyVGrid(columns: swatchColumns, spacing: 14) {
                ForEach(Theme.iconPalette, id: \.self) { hex in
                    swatch(hex)
                }
            }
        }
    }

    private func swatch(_ hex: String) -> some View {
        let isSelected = backgroundHex.caseInsensitiveCompare(hex) == .orderedSame
        return Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                backgroundHex = hex
            }
        } label: {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: 44, height: 44)
                .overlay(
                    Circle()
                        .strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
                )
                .overlay(
                    Image(systemName: "checkmark")
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundStyle(.white)
                        .opacity(isSelected ? 1 : 0)
                )
                .overlay(
                    Circle()
                        .stroke(Color(hex: hex), lineWidth: 3)
                        .padding(-5)
                        .opacity(isSelected ? 1 : 0)
                )
                .shadow(color: Color(hex: hex).opacity(0.35), radius: isSelected ? 8 : 4, x: 0, y: 3)
                .scaleEffect(isSelected ? 1.06 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Background color")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Built-in Symbols

    private var symbolSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader("Symbols")

            LazyVGrid(columns: symbolColumns, spacing: 12) {
                ForEach(IconService.suggestedSymbols, id: \.self) { symbol in
                    symbolCell(symbol)
                }
            }
            .softCard(padding: 16)
        }
    }

    private func symbolCell(_ symbol: String) -> some View {
        let isSelected = iconType == .symbol && iconName == symbol
        return Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                iconType = .symbol
                iconName = symbol
                iconURLString = nil
            }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isSelected ? Color.white : Theme.accent)
                .frame(width: 56, height: 56)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .fill(isSelected ? AnyShapeStyle(Theme.accentGradient)
                                         : AnyShapeStyle(symbolCellBackground))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .strokeBorder(
                            isSelected ? Color.clear : Theme.accent.opacity(0.10),
                            lineWidth: 1
                        )
                )
                .scaleEffect(isSelected ? 1.04 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(symbol)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private var symbolCellBackground: Color {
        scheme == .dark ? Color.white.opacity(0.06) : Theme.accent.opacity(0.06)
    }

    // MARK: - Online Logos / Favicons

    private var onlineSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader("From the web")

            VStack(alignment: .leading, spacing: 16) {
                searchField
                websiteField

                if isSearching {
                    HStack(spacing: 10) {
                        ProgressView()
                            .controlSize(.small)
                        Text("Searching…")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 8)
                } else if !onlineResults.isEmpty {
                    LazyVGrid(columns: onlineColumns, spacing: 14) {
                        ForEach(onlineResults) { icon in
                            onlineCell(icon)
                        }
                    }
                } else if didSearch {
                    Text("No logos found. Try a website like “netflix.com”, or use a symbol above.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }

                Text("Tip: Logos load from the web. If one doesn’t appear, pick an SF Symbol — it always works offline.")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .softCard(padding: 18)
        }
    }

    private var searchField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Search a service")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: "magnifyingglass")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextField("Search Netflix, Spotify…", text: $searchQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .submitLabel(.search)
                    .onSubmit { runSearch(searchQuery) }

                if !searchQuery.isEmpty {
                    Button {
                        searchQuery = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .fieldChrome()
        }
    }

    private var websiteField: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Or paste a website")
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Image(systemName: "globe")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)

                TextField("example.com", text: $websiteText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .keyboardType(.URL)
                    .submitLabel(.go)
                    .onSubmit { useWebsite(websiteText) }

                Button("Use") { useWebsite(websiteText) }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.accent)
                    .buttonStyle(.plain)
                    .disabled(websiteText.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(websiteText.trimmingCharacters(in: .whitespaces).isEmpty ? 0.4 : 1)
            }
            .fieldChrome()
        }
    }

    private func onlineCell(_ icon: OnlineIcon) -> some View {
        let isSelected = iconType == .remote && iconURLString == icon.url.absoluteString
        return Button {
            Haptics.selection()
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                iconType = .remote
                iconURLString = icon.url.absoluteString
            }
        } label: {
            VStack(spacing: 6) {
                ZStack {
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .fill(scheme == .dark ? Color.white.opacity(0.06) : Color.white)
                        .overlay(
                            RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                                .strokeBorder(
                                    isSelected ? Theme.accent : Color.black.opacity(0.06),
                                    lineWidth: isSelected ? 2.5 : 1
                                )
                        )

                    AsyncImage(url: icon.url, transaction: Transaction(animation: .easeInOut(duration: 0.2))) { phase in
                        switch phase {
                        case .success(let image):
                            image
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .padding(10)
                        case .failure:
                            Image(systemName: "photo")
                                .font(.system(size: 18, weight: .regular))
                                .foregroundStyle(.secondary)
                        case .empty:
                            ProgressView()
                                .controlSize(.small)
                        @unknown default:
                            Image(systemName: "photo")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .frame(width: 60, height: 60)

                Text(icon.source)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .scaleEffect(isSelected ? 1.04 : 1.0)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(icon.source) logo")
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    // MARK: - Actions

    private func runSearch(_ query: String) {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        searchTask?.cancel()
        guard !trimmed.isEmpty else {
            onlineResults = []
            didSearch = false
            isSearching = false
            return
        }

        isSearching = true
        didSearch = true
        Haptics.tap()

        searchTask = Task {
            let results = await IconService.search(trimmed)
            if Task.isCancelled { return }
            await MainActor.run {
                self.onlineResults = results
                self.isSearching = false
            }
        }
    }

    /// Treat a pasted website as an explicit selection: build a favicon URL and
    /// also surface logo/favicon candidates in the results grid.
    private func useWebsite(_ raw: String) {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        Haptics.selection()

        if let favicon = IconService.faviconURL(forWebsite: trimmed) {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) {
                iconType = .remote
                iconURLString = favicon.absoluteString
            }
        }

        // Populate the results grid with all candidates so the user can pick a
        // sharper logo if available.
        runSearch(trimmed)
    }

    // MARK: - Derived Values

    private var selectedColor: Color { Color(hex: backgroundHex) }

    private var currentURL: URL? {
        iconType == .remote ? iconURLString.flatMap { URL(string: $0) } : nil
    }

    /// A stable seed for the monogram preview so an empty/symbol state still
    /// shows something sensible. Prefers any search text the user has typed.
    private var monogramSeed: String {
        let q = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        if iconType == .monogram { return q.isEmpty ? iconName : q }
        return q
    }

    private var styleCaption: String {
        switch iconType {
        case .symbol:   return "SF Symbol"
        case .remote:   return "Web logo"
        case .monogram: return "Monogram"
        }
    }
}

// MARK: - Field Chrome

private extension View {
    /// Shared input-field background used by the search and website fields.
    func fieldChrome() -> some View {
        self
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
            )
    }
}

// MARK: - Preview

#Preview {
    struct PreviewHost: View {
        @State private var iconType: IconType = .symbol
        @State private var iconName: String = "play.tv.fill"
        @State private var iconURLString: String? = nil
        @State private var backgroundHex: String = "#5B6CFF"

        var body: some View {
            NavigationStack {
                IconPickerView(
                    iconType: $iconType,
                    iconName: $iconName,
                    iconURLString: $iconURLString,
                    backgroundHex: $backgroundHex
                )
            }
        }
    }
    return PreviewHost()
}
