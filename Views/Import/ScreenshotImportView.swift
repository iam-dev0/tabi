import SwiftUI
import PhotosUI

/// Import subscriptions from a screenshot.
///
/// Flow: the user picks an image with `PhotosPicker`, the image is loaded into a
/// `UIImage`, `OCRService.recognizeLines(in:)` runs on-device Vision OCR, and the
/// recognised lines are turned into `ImportDraft`s via `OCRService.drafts(...)`.
/// The user then reviews everything in `ImportPreviewView` before anything is
/// saved — nothing is ever auto-persisted here.
struct ScreenshotImportView: View {
    @EnvironmentObject private var settings: AppSettings
    @Environment(\.colorScheme) private var scheme

    /// The raw image the user picked from their photo library.
    @State private var pickedItem: PhotosPickerItem?
    @State private var pickedImage: UIImage?

    /// OCR + parsing state.
    @State private var isProcessing = false
    @State private var detectedLines: [String] = []
    @State private var drafts: [ImportDraft] = []
    @State private var showRawText = false
    @State private var errorMessage: String?

    /// Drives navigation into the review screen once drafts are ready.
    @State private var goToPreview = false

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(spacing: 18) {
                    headerCard
                    pickerCard

                    if let image = pickedImage {
                        previewCard(image)
                    }

                    if isProcessing {
                        processingCard
                    }

                    if let errorMessage {
                        errorCard(errorMessage)
                    }

                    if !drafts.isEmpty || !detectedLines.isEmpty {
                        resultsCard
                    }

                    if !detectedLines.isEmpty {
                        rawTextCard
                    }

                    tipsCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 40)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: pickedImage)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: isProcessing)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: drafts)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: detectedLines)
                .animation(.easeInOut(duration: 0.25), value: showRawText)
            }
        }
        .navigationTitle("From Screenshot")
        .navigationBarTitleDisplayMode(.inline)
        .navigationDestination(isPresented: $goToPreview) {
            ImportPreviewView(drafts: drafts)
        }
        .onChange(of: pickedItem) { _, newItem in
            guard let newItem else { return }
            Task { await loadAndProcess(newItem) }
        }
    }

    // MARK: - Header

    private var headerCard: some View {
        VStack(spacing: 14) {
            ZStack {
                RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                    .fill(Theme.accentGradient)
                    .frame(width: 64, height: 64)
                    .shadow(color: Theme.accent.opacity(0.30), radius: 14, x: 0, y: 8)
                Image(systemName: "text.viewfinder")
                    .font(.system(size: 30, weight: .semibold))
                    .foregroundStyle(.white)
            }

            VStack(spacing: 6) {
                Text("Scan a screenshot")
                    .font(.title3.weight(.bold))
                    .foregroundStyle(.primary)
                Text("Pick a screenshot of your subscriptions or a receipt. We read the text on-device and build a reviewable list — nothing is saved until you confirm.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .softCard(padding: 22)
    }

    // MARK: - Picker

    private var pickerCard: some View {
        VStack(spacing: 14) {
            PhotosPicker(
                selection: $pickedItem,
                matching: .images,
                photoLibrary: .shared()
            ) {
                Label(
                    pickedImage == nil ? "Choose a screenshot" : "Choose another",
                    systemImage: "photo.on.rectangle.angled"
                )
            }
            .buttonStyle(PrimaryButtonStyle())
            .disabled(isProcessing)
            .opacity(isProcessing ? 0.6 : 1)
        }
        .softCard(padding: 18)
    }

    // MARK: - Image preview

    private func previewCard(_ image: UIImage) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("SELECTED IMAGE")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)

            Image(uiImage: image)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: .infinity)
                .frame(maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
                )
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 16)
    }

    // MARK: - Processing

    private var processingCard: some View {
        HStack(spacing: 14) {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(Theme.accent)
            VStack(alignment: .leading, spacing: 2) {
                Text("Reading your screenshot…")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text("Recognising text on-device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 18)
    }

    // MARK: - Error

    private func errorCard(_ message: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.title3)
                .foregroundStyle(Theme.warn)
            VStack(alignment: .leading, spacing: 3) {
                Text("Couldn’t read this image")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 18)
    }

    // MARK: - Results summary

    private var resultsCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(drafts.isEmpty ? Theme.warn.opacity(0.15) : Theme.mint.opacity(0.18))
                        .frame(width: 44, height: 44)
                    Image(systemName: drafts.isEmpty ? "questionmark" : "checkmark")
                        .font(.headline.weight(.bold))
                        .foregroundStyle(drafts.isEmpty ? Theme.warn : Theme.mint)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(drafts.isEmpty ? "No subscriptions found" : resultTitle)
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(drafts.isEmpty
                         ? "We couldn’t spot a price in the text. Try a clearer screenshot."
                         : "Tap review to edit and confirm before adding.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }

            if !drafts.isEmpty {
                Button {
                    Haptics.tap()
                    goToPreview = true
                } label: {
                    Label("Review \(drafts.count) found", systemImage: "checklist")
                }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 18)
    }

    private var resultTitle: String {
        drafts.count == 1 ? "Found 1 subscription" : "Found \(drafts.count) subscriptions"
    }

    // MARK: - Raw detected text (expandable)

    private var rawTextCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                showRawText.toggle()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "doc.text.magnifyingglass")
                        .foregroundStyle(Theme.accent)
                    Text("Detected text")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text("\(detectedLines.count) lines")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .rotationEffect(.degrees(showRawText ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showRawText {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(detectedLines.enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(12)
                .background(
                    RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.06 : 0.035))
                )
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 18)
    }

    // MARK: - Tips

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("TIPS FOR BEST RESULTS")
                .font(.caption2.weight(.bold))
                .foregroundStyle(.secondary)
                .tracking(0.6)

            tipRow("creditcard", "Receipts and billing emails work great.")
            tipRow("list.bullet.rectangle", "A subscription list with prices is ideal.")
            tipRow("textformat.size", "Crisp, well-lit text reads best.")
            tipRow("hand.tap", "You’ll review and edit every row before saving.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .softCard(padding: 18)
    }

    private func tipRow(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline)
                .foregroundStyle(Theme.accent)
                .frame(width: 22, alignment: .center)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: - Load + OCR pipeline

    /// Loads the picked photo item into a `UIImage`, runs OCR, and builds drafts.
    @MainActor
    private func loadAndProcess(_ item: PhotosPickerItem) async {
        // Reset prior results for a clean run.
        errorMessage = nil
        drafts = []
        detectedLines = []
        showRawText = false
        pickedImage = nil
        isProcessing = true
        defer { isProcessing = false }

        // Load image data.
        let image: UIImage?
        do {
            if let data = try await item.loadTransferable(type: Data.self),
               let loaded = UIImage(data: data) {
                image = loaded
            } else {
                image = nil
            }
        } catch {
            image = nil
        }

        guard let image else {
            errorMessage = "We couldn’t open that photo. Please try a different screenshot."
            Haptics.warning()
            return
        }

        pickedImage = image

        // OCR (off the main actor inside the service) then build drafts.
        let lines = await OCRService.recognizeLines(in: image)
        let parsed = OCRService.drafts(fromLines: lines, defaultCurrency: settings.defaultCurrencyCode)

        detectedLines = lines
        drafts = parsed

        if lines.isEmpty {
            errorMessage = "No readable text was found. Try a clearer or higher-contrast screenshot."
            Haptics.warning()
        } else if parsed.isEmpty {
            Haptics.warning()
        } else {
            Haptics.success()
        }
    }
}

#Preview {
    NavigationStack {
        ScreenshotImportView()
            .environmentObject(AppSettings())
    }
}
