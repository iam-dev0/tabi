import Foundation

/// Robust CSV parsing and export utilities for subscription data.
///
/// The parser is a small state machine that correctly handles:
/// - Quoted fields (`"..."`)
/// - Escaped quotes inside quoted fields (`""` -> `"`)
/// - Commas, newlines, and carriage returns embedded inside quoted fields
/// - Mixed `\n`, `\r\n`, and lone `\r` line endings
/// - A trailing newline at the end of the file (no spurious empty final row)
enum CSVService {

    // MARK: - Parsing

    /// Parses CSV text into rows of string fields.
    ///
    /// The first row may be a header; this method does not interpret it — callers
    /// decide whether row 0 is a header. Empty input yields an empty array.
    static func parse(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var currentRow: [String] = []
        var field = ""
        var inQuotes = false
        var fieldStarted = false

        // Iterating over unicode scalars keeps the state machine simple and fast
        // while still correctly preserving every character inside the fields.
        let scalars = Array(text.unicodeScalars)
        var index = 0
        let count = scalars.count

        func endField() {
            currentRow.append(field)
            field = ""
            fieldStarted = false
        }

        func endRow() {
            endField()
            rows.append(currentRow)
            currentRow = []
        }

        while index < count {
            let scalar = scalars[index]
            let char = Character(scalar)

            if inQuotes {
                if char == "\"" {
                    // Possible escaped quote ("") or the closing quote.
                    let nextIndex = index + 1
                    if nextIndex < count && scalars[nextIndex] == "\"" {
                        field.append("\"")
                        index += 2
                        continue
                    } else {
                        inQuotes = false
                        index += 1
                        continue
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                    index += 1
                    continue
                }
            } else {
                switch char {
                case "\"":
                    // A quote at the start of a field opens a quoted section.
                    // A quote mid-field (rare/malformed) is treated literally.
                    if !fieldStarted && field.isEmpty {
                        inQuotes = true
                        fieldStarted = true
                        index += 1
                        continue
                    } else {
                        field.append("\"")
                        fieldStarted = true
                        index += 1
                        continue
                    }
                case ",":
                    endField()
                    index += 1
                    continue
                case "\n":
                    endRow()
                    index += 1
                    continue
                case "\r":
                    // Handle CRLF as a single line break; lone CR also ends the row.
                    endRow()
                    let nextIndex = index + 1
                    if nextIndex < count && scalars[nextIndex] == "\n" {
                        index += 2
                    } else {
                        index += 1
                    }
                    continue
                default:
                    field.unicodeScalars.append(scalar)
                    fieldStarted = true
                    index += 1
                    continue
                }
            }
        }

        // Flush any trailing field/row. We only emit a final row if there is
        // pending content, which avoids a spurious empty row when the input
        // ends with a newline.
        if !field.isEmpty || !currentRow.isEmpty || fieldStarted {
            endRow()
        }

        return rows
    }

    // MARK: - Export

    /// Header column titles used by `export(_:)`, in order.
    static let exportHeader: [String] = [
        "Name",
        "Price",
        "Currency",
        "Billing Cycle",
        "Start Date",
        "Next Renewal Date",
        "Category",
        "Reminder Enabled",
        "Reminder Offset Days",
        "Notes"
    ]

    /// Serializes subscriptions to a CSV string.
    ///
    /// Dates are emitted as `yyyy-MM-dd`. Any field containing a comma, double
    /// quote, or newline is wrapped in quotes with internal quotes doubled.
    static func export(_ subs: [Subscription]) -> String {
        var lines: [String] = []
        lines.append(row(exportHeader))

        for sub in subs {
            let fields: [String] = [
                sub.name,
                priceString(sub.price),
                sub.currencyCode,
                sub.billingCycle.rawValue,
                dateString(sub.startDate),
                dateString(sub.nextRenewalDate),
                sub.category.rawValue,
                sub.reminderEnabled ? "true" : "false",
                String(sub.reminderOffsetDays),
                sub.notes
            ]
            lines.append(row(fields))
        }

        // Use CRLF line endings for maximum spreadsheet compatibility.
        return lines.joined(separator: "\r\n")
    }

    // MARK: - Private helpers

    /// Builds a single CSV line from an array of raw field values.
    private static func row(_ fields: [String]) -> String {
        fields.map { escape($0) }.joined(separator: ",")
    }

    /// Quotes a field when it contains characters that would break CSV structure.
    private static func escape(_ value: String) -> String {
        let needsQuoting = value.contains(",")
            || value.contains("\"")
            || value.contains("\n")
            || value.contains("\r")

        guard needsQuoting else { return value }

        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        return "\"\(escaped)\""
    }

    /// Formats a price without locale-specific grouping/currency symbols so the
    /// exported value round-trips cleanly through import.
    private static func priceString(_ price: Double) -> String {
        // Trim trailing zeros but keep meaningful decimals.
        if price == price.rounded() {
            return String(format: "%.2f", price)
        }
        return String(price)
    }

    /// ISO8601-style calendar date (`yyyy-MM-dd`) in a fixed, locale-independent format.
    private static func dateString(_ date: Date) -> String {
        Self.exportDateFormatter.string(from: date)
    }

    private static let exportDateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone.current
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
