import SwiftUI
import SwiftData

/// Lets the user export their subscriptions as a CSV or JSON file and share it
/// out to Files / AirDrop / any share-sheet destination.
///
/// The screen reads every subscription (archived included) via `@Query`, builds
/// the export files on demand with `ExportService`, and hands the resulting file
/// URLs to a `ShareLink` so the user can save them anywhere. Nothing is mutated
/// here — export is a read-only operation.
struct ExportView: View {
    @Environment(\.colorScheme) private var scheme

    /// All subscriptions, sorted by name for a stable, readable export order.
    @Query(sort: \Subscription.name) private var subs: [Subscription]

    var body: some View {
        ZStack {
            ScreenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    introCard

                    VStack(spacing: 16) {
                        ExportFormatCard(
                            title: "CSV",
                            subtitle: "Spreadsheet-friendly. Opens in Numbers, Excel, Google Sheets, or Notion.",
                            systemImage: "tablecells.fill",
                            tint: Theme.mint,
                            count: subs.count,
                            fileURL: csvFileURL,
                            shareFilename: "subscriptions.csv"
                        )

                        ExportFormatCard(
                            title: "JSON",
                            subtitle: "Structured backup that re-imports cleanly into Tabi.",
                            systemImage: "curlybraces",
                            tint: Theme.accent,
                            count: subs.count,
                            fileURL: jsonFileURL,
                            shareFilename: "subscriptions.json"
                        )
                    }

                    fieldsSummaryCard
                }
                .padding(.horizontal, Theme.spacing)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
        }
        .navigationTitle("Export Data")
        .navigationBarTitleDisplayMode(.large)
    }

    // MARK: - File builders

    /// Freshly built CSV file URL (nil if the temp write fails).
    private var csvFileURL: URL? {
        ExportService.csvFile(subs)
    }

    /// Freshly built JSON file URL (nil if the temp write fails).
    private var jsonFileURL: URL? {
        ExportService.jsonFile(subs)
    }

    // MARK: - Intro

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: "square.and.arrow.up.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                            .fill(Theme.accentGradient)
                    )

                VStack(alignment: .leading, spacing: 3) {
                    Text("Your data, your way")
                        .font(.headline)
                        .foregroundStyle(.primary)
                    Text(subscriptionCountText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }

                Spacer(minLength: 0)
            }

            Text("Save a copy of your subscriptions to Files or AirDrop it to another device. Exports include archived items so nothing is lost.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .softCard()
    }

    private var subscriptionCountText: String {
        let active = subs.filter { !$0.isArchived }.count
        let archived = subs.count - active
        if subs.isEmpty {
            return "No subscriptions to export yet."
        }
        if archived == 0 {
            return "^[\(subs.count) subscription](inflect: true) ready to export."
        }
        return "\(active) active • \(archived) archived"
    }

    // MARK: - Fields summary

    private var fieldsSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            SectionHeader("What gets exported")

            VStack(alignment: .leading, spacing: 10) {
                ForEach(Self.exportedFields, id: \.self) { field in
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.footnote)
                            .foregroundStyle(Theme.mint)
                        Text(field)
                            .font(.subheadline)
                            .foregroundStyle(.primary)
                        Spacer(minLength: 0)
                    }
                }
            }
            .softCard()

            Text("Dates are written in ISO format (YYYY-MM-DD). Amounts use each subscription's own currency.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 4)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// The set of human-readable fields included in every export.
    /// Mirrors the columns produced by `CSVService.export`.
    private static let exportedFields: [String] = [
        "Name",
        "Price & currency",
        "Billing cycle",
        "Start date",
        "Next renewal date",
        "Category",
        "Reminder settings",
        "Notes"
    ]
}

// MARK: - ExportFormatCard

/// A single premium export option (CSV or JSON) with a share action.
private struct ExportFormatCard: View {
    @Environment(\.colorScheme) private var scheme

    let title: String
    let subtitle: String
    let systemImage: String
    let tint: Color
    let count: Int
    /// Lazily-built file URL for the share sheet (nil if it couldn't be written).
    let fileURL: URL?
    /// Suggested filename presented to the share sheet.
    let shareFilename: String

    private var isEmpty: Bool { count == 0 }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: systemImage)
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(tint)
                    .frame(width: 50, height: 50)
                    .background(
                        RoundedRectangle(cornerRadius: Theme.cornerSmall, style: .continuous)
                            .fill(tint.opacity(scheme == .dark ? 0.22 : 0.14))
                    )

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(title)
                            .font(.title3.weight(.bold))
                            .foregroundStyle(.primary)

                        Text("\(count)")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(tint)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill(tint.opacity(scheme == .dark ? 0.22 : 0.14))
                            )
                    }

                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            shareControl
        }
        .softCard()
    }

    @ViewBuilder
    private var shareControl: some View {
        if isEmpty {
            // Nothing to export — show a disabled, explanatory affordance.
            Label("Nothing to export yet", systemImage: "tray")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                        .fill(Color.primary.opacity(scheme == .dark ? 0.06 : 0.04))
                )
        } else if let url = fileURL {
            ShareLink(
                item: url,
                preview: SharePreview(shareFilename, image: Image(systemName: systemImage))
            ) {
                Label("Export \(title)", systemImage: "square.and.arrow.up")
            }
            .buttonStyle(PrimaryButtonStyle())
            .simultaneousGesture(TapGesture().onEnded { Haptics.tap() })
        } else {
            // File write failed — surface a calm, non-blocking error state.
            Label("Couldn't prepare file. Try again.", systemImage: "exclamationmark.triangle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.warn)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(
                    RoundedRectangle(cornerRadius: Theme.corner, style: .continuous)
                        .fill(Theme.warn.opacity(scheme == .dark ? 0.16 : 0.10))
                )
        }
    }
}
