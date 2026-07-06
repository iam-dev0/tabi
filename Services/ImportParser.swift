import Foundation

// MARK: - Import Draft

/// A single editable, not-yet-saved subscription parsed from an external source
/// (Notion/Google Sheets CSV or a screenshot via OCR).
///
/// Drafts are reviewed by the user in `ImportPreviewView` before anything is
/// persisted. `include` lets the user opt individual rows in or out. Nothing is
/// ever auto-saved — `makeModel()` is only called for included drafts on tap.
struct ImportDraft: Identifiable, Hashable {
    var id = UUID()
    var name: String
    var price: Double
    var currencyCode: String
    var billingCycle: BillingCycle
    var customDays: Int = 30
    var renewalDate: Date
    var category: SubscriptionCategory
    var notes: String
    var include: Bool = true

    /// Materializes a SwiftData `Subscription` from this draft.
    ///
    /// The start date is assumed to be the renewal date (best available signal
    /// from an import). Sensible icon/reminder defaults are applied so the row
    /// looks complete the moment it lands in the tracker.
    func makeModel() -> Subscription {
        let now = Date.now
        return Subscription(
            id: UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            price: price,
            currencyCode: currencyCode,
            billingCycleRaw: billingCycle.rawValue,
            customBillingIntervalDays: max(1, customDays),
            startDate: renewalDate,
            nextRenewalDate: renewalDate,
            categoryRaw: category.rawValue,
            iconTypeRaw: IconType.symbol.rawValue,
            iconName: category.symbol,
            iconURLString: nil,
            iconBackgroundHex: "#5B6CFF",
            reminderEnabled: true,
            reminderOffsetDays: 1,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            isArchived: false,
            createdAt: now,
            updatedAt: now
        )
    }
}

// MARK: - Import Field

/// The logical columns an importer can map a source spreadsheet's headers onto.
enum ImportField: CaseIterable {
    case name
    case price
    case currency
    case billingCycle
    case renewalDate
    case category
    case notes
}

// MARK: - Import Parser

/// Stateless parsing utilities that turn arbitrary CSV (Notion / Google Sheets
/// exports) into reviewable `ImportDraft` values.
///
/// All parsers are forgiving: malformed or missing values fall back to safe
/// defaults rather than failing the whole import.
enum ImportParser {

    // MARK: Column Detection

    /// Fuzzily maps source header titles to `ImportField`s by lowercased
    /// substring matching. The first column matching a field wins; later
    /// duplicates are ignored so we never clobber an earlier, better match.
    ///
    /// Heuristics (case-insensitive `contains`):
    /// - name:      "name" / "service" / "subscription"
    /// - price:     "price" / "cost" / "amount"
    /// - currency:  "currency"
    /// - cycle:     "billing" / "cycle" / "period" / "frequency"
    /// - renewal:   "renew" / "next" / "date" / "due"
    /// - category:  "category" / "type"
    /// - notes:     "note"
    static func detectColumns(_ headers: [String]) -> [ImportField: Int] {
        var mapping: [ImportField: Int] = [:]

        for (index, rawHeader) in headers.enumerated() {
            let header = rawHeader
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .lowercased()
            guard !header.isEmpty else { continue }

            // Order matters: more specific fields (currency, billing, category)
            // are evaluated before the broad "date"/"name" buckets so a header
            // like "Billing Date" prefers the cycle/date intent correctly.
            if mapping[ImportField.currency] == nil,
               header.contains("currency") {
                mapping[.currency] = index
                continue
            }

            if mapping[ImportField.price] == nil,
               header.contains("price") || header.contains("cost") || header.contains("amount") {
                mapping[.price] = index
                continue
            }

            if mapping[ImportField.billingCycle] == nil,
               header.contains("billing")
                || header.contains("cycle")
                || header.contains("period")
                || header.contains("frequency") {
                mapping[.billingCycle] = index
                continue
            }

            if mapping[ImportField.renewalDate] == nil,
               header.contains("renew")
                || header.contains("next")
                || header.contains("date")
                || header.contains("due") {
                mapping[.renewalDate] = index
                continue
            }

            if mapping[ImportField.category] == nil,
               header.contains("category") || header.contains("type") {
                mapping[.category] = index
                continue
            }

            if mapping[ImportField.notes] == nil,
               header.contains("note") {
                mapping[.notes] = index
                continue
            }

            if mapping[ImportField.name] == nil,
               header.contains("name")
                || header.contains("service")
                || header.contains("subscription") {
                mapping[.name] = index
                continue
            }
        }

        return mapping
    }

    // MARK: Value Parsers

    /// Interprets a billing-cycle string from any spreadsheet vocabulary.
    ///
    /// month/monthly -> monthly, year/annual -> yearly, week/weekly -> weekly,
    /// day/daily/custom -> custom; anything unrecognized falls back to monthly.
    static func parseBillingCycle(_ s: String) -> BillingCycle {
        let value = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return .monthly }

        if value.contains("week") {
            return .weekly
        }
        if value.contains("year") || value.contains("annual") || value.contains("yr") {
            return .yearly
        }
        if value.contains("month") || value.contains("/mo") || value.contains("mo.") {
            return .monthly
        }
        if value.contains("custom") || value.contains("day") || value.contains("daily") {
            return .custom
        }
        return .monthly
    }

    /// Extracts a numeric price from a string that may carry currency symbols,
    /// letters, thousands separators, or surrounding text.
    ///
    /// Strategy: strip everything except digits, a single decimal separator, and
    /// a leading sign, then parse. Both `.` and `,` are tolerated as decimal
    /// separators (common in European exports) when no other separator is present.
    static func parsePrice(_ s: String) -> Double {
        let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return 0 }

        // Keep only digits, separators, and a sign.
        var allowed = CharacterSet.decimalDigits
        allowed.insert(charactersIn: ".,-")
        let filtered = String(trimmed.unicodeScalars.filter { allowed.contains($0) })
        guard !filtered.isEmpty else { return 0 }

        // Preserve a leading minus only.
        let isNegative = filtered.hasPrefix("-")
        var digits = filtered.replacingOccurrences(of: "-", with: "")

        let hasDot = digits.contains(".")
        let hasComma = digits.contains(",")

        if hasDot && hasComma {
            // Both present: the rightmost separator is the decimal point, the
            // other is a thousands grouping. e.g. "1,234.56" or "1.234,56".
            if let lastDot = digits.lastIndex(of: "."),
               let lastComma = digits.lastIndex(of: ",") {
                if lastDot > lastComma {
                    // "1,234.56" -> drop commas (grouping), keep dot.
                    digits = digits.replacingOccurrences(of: ",", with: "")
                } else {
                    // "1.234,56" -> drop dots (grouping), comma is decimal.
                    digits = digits.replacingOccurrences(of: ".", with: "")
                    digits = digits.replacingOccurrences(of: ",", with: ".")
                }
            }
        } else if hasComma {
            // Only commas. Treat the last comma as a decimal point if it looks
            // like one (1-2 trailing digits); otherwise treat all as grouping.
            if let lastComma = digits.lastIndex(of: ",") {
                let afterComma = digits.distance(from: digits.index(after: lastComma), to: digits.endIndex)
                let commaCount = digits.filter { $0 == "," }.count
                if commaCount == 1 && afterComma <= 2 {
                    digits = digits.replacingOccurrences(of: ",", with: ".")
                } else {
                    digits = digits.replacingOccurrences(of: ",", with: "")
                }
            }
        }
        // hasDot only or no separators: already in a parseable form.

        let value = Double(digits) ?? 0
        return isNegative ? -value : value
    }

    /// Parses a date from the common formats found in subscription exports,
    /// trying multiple patterns before falling back to today.
    ///
    /// Order: ISO8601 (with time), `yyyy-MM-dd`, `MM/dd/yyyy`, `dd/MM/yyyy`,
    /// `MMM d, yyyy`, `d MMM yyyy`, `MMMM d, yyyy`.
    static func parseDate(_ s: String) -> Date {
        let value = s.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty else { return .now }

        // Full ISO8601 with time component (e.g. Notion "2024-06-01T00:00:00Z").
        if value.contains("T") {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime]
            if let date = iso.date(from: value) {
                return date
            }
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: value) {
                return date
            }
        }

        for format in dateFormats {
            dateParser.dateFormat = format
            if let date = dateParser.date(from: value) {
                return date
            }
        }

        return .now
    }

    /// Maps an arbitrary category/type string onto a `SubscriptionCategory`,
    /// matching first on the canonical raw/label values, then on keyword hints
    /// for popular services. Unknown values become `.other`.
    static func parseCategory(_ s: String) -> SubscriptionCategory {
        let value = s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return .other }

        // Exact raw value / label match first.
        for category in SubscriptionCategory.allCases {
            if value == category.rawValue || value == category.label.lowercased() {
                return category
            }
        }

        // Keyword heuristics.
        if value.contains("stream") || value.contains("video") || value.contains("tv") || value.contains("movie") {
            return .streaming
        }
        if value.contains("music") || value.contains("audio") || value.contains("podcast") {
            return .music
        }
        if value.contains("cloud") || value.contains("storage") || value.contains("backup") || value.contains("drive") {
            return .cloud
        }
        if value.contains("software") || value.contains("app") || value.contains("saas") || value.contains("productivity") || value.contains("tool") {
            return .software
        }
        if value.contains("game") || value.contains("gaming") || value.contains("xbox") || value.contains("playstation") {
            return .gaming
        }
        if value.contains("fitness") || value.contains("gym") || value.contains("health") || value.contains("workout") {
            return .fitness
        }
        if value.contains("food") || value.contains("meal") || value.contains("drink") || value.contains("grocery") || value.contains("delivery") {
            return .food
        }
        if value.contains("education") || value.contains("learn") || value.contains("course") || value.contains("school") || value.contains("study") {
            return .education
        }
        if value.contains("finance") || value.contains("bank") || value.contains("invest") || value.contains("budget") || value.contains("money") {
            return .finance
        }

        return .other
    }

    // MARK: CSV -> Drafts

    /// Parses raw CSV text into reviewable drafts.
    ///
    /// Uses `CSVService.parse` for robust tokenization, `detectColumns` to map
    /// the header row, then builds one draft per non-empty data row. If no
    /// recognizable header is present we fall back to a positional assumption
    /// (Name, Price, Currency, Cycle, Date, Category, Notes). Rows without a
    /// usable name are skipped.
    static func drafts(fromCSV text: String, defaultCurrency: String) -> [ImportDraft] {
        let rows = CSVService.parse(text)
        guard !rows.isEmpty else { return [] }

        // Determine whether the first row is a header by checking if detection
        // finds at least a name or price column.
        let header = rows[0]
        let detected = detectColumns(header)
        let hasUsableHeader = detected[.name] != nil || detected[.price] != nil

        let mapping: [ImportField: Int]
        let dataRows: ArraySlice<[String]>

        if hasUsableHeader {
            mapping = detected
            dataRows = rows.dropFirst()
        } else {
            // Positional fallback for headerless exports.
            mapping = [
                .name: 0,
                .price: 1,
                .currency: 2,
                .billingCycle: 3,
                .renewalDate: 4,
                .category: 5,
                .notes: 6
            ]
            dataRows = rows[...]
        }

        var drafts: [ImportDraft] = []

        for row in dataRows {
            // Skip entirely blank rows.
            let isBlank = row.allSatisfy {
                $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            }
            if isBlank { continue }

            func field(_ key: ImportField) -> String {
                guard let column = mapping[key], column >= 0, column < row.count else {
                    return ""
                }
                return row[column].trimmingCharacters(in: .whitespacesAndNewlines)
            }

            let name = field(.name)
            // A draft is meaningless without a name; skip those rows.
            guard !name.isEmpty else { continue }

            let priceText = field(.price)
            let price = parsePrice(priceText)

            let currencyText = field(.currency).uppercased()
            let currency = currencyText.isEmpty ? defaultCurrency : currencyText

            let cycle = parseBillingCycle(field(.billingCycle))

            let dateText = field(.renewalDate)
            let renewalDate = dateText.isEmpty ? .now : parseDate(dateText)

            let category = parseCategory(field(.category))
            let notes = field(.notes)

            let draft = ImportDraft(
                name: name,
                price: price,
                currencyCode: currency,
                billingCycle: cycle,
                customDays: 30,
                renewalDate: renewalDate,
                category: category,
                notes: notes,
                include: true
            )
            drafts.append(draft)
        }

        return drafts
    }

    // MARK: - Private

    /// Date patterns tried in order by `parseDate`, most-standard first.
    private static let dateFormats: [String] = [
        "yyyy-MM-dd",
        "yyyy/MM/dd",
        "MM/dd/yyyy",
        "dd/MM/yyyy",
        "MM-dd-yyyy",
        "dd-MM-yyyy",
        "MMM d, yyyy",
        "MMMM d, yyyy",
        "d MMM yyyy",
        "d MMMM yyyy"
    ]

    /// Reused, locale-independent formatter for `parseDate`. Configured per call
    /// with one of `dateFormats`.
    private static let dateParser: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.isLenient = false
        return formatter
    }()
}
