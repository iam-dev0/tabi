import Foundation
import Vision
import UIKit

/// On-device OCR for subscription screenshots.
///
/// `recognizeLines(in:)` runs an accurate Vision text request and returns the
/// recognised strings ordered roughly top-to-bottom / left-to-right.
/// `drafts(fromLines:defaultCurrency:)` turns those raw lines into `ImportDraft`
/// values using lightweight heuristics (price tokens, billing-cycle keywords,
/// nearby names and dates). Everything is best-effort and never throws.
enum OCRService {

    // MARK: - Recognition

    /// Recognise text in an image and return lines top-to-bottom, left-to-right.
    static func recognizeLines(in image: UIImage) async -> [String] {
        guard let cgImage = image.cgImage else { return [] }

        return await withCheckedContinuation { (continuation: CheckedContinuation<[String], Never>) in
            let request = VNRecognizeTextRequest { request, _ in
                guard let observations = request.results as? [VNRecognizedTextObservation] else {
                    continuation.resume(returning: [])
                    return
                }

                // Sort by vertical position (top first), then horizontal position.
                // Vision's coordinate origin is bottom-left, so a larger `y`
                // means higher on the page.
                let sorted = observations.sorted { lhs, rhs in
                    let ly = lhs.boundingBox.origin.y
                    let ry = rhs.boundingBox.origin.y
                    if abs(ly - ry) > 0.012 {
                        return ly > ry
                    }
                    return lhs.boundingBox.origin.x < rhs.boundingBox.origin.x
                }

                let lines: [String] = sorted.compactMap { observation in
                    let text = observation.topCandidates(1).first?.string ?? ""
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? nil : trimmed
                }

                continuation.resume(returning: lines)
            }

            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            if #available(iOS 16.0, *) {
                request.automaticallyDetectsLanguage = true
            }

            let handler = VNImageRequestHandler(cgImage: cgImage, orientation: cgImageOrientation(from: image.imageOrientation), options: [:])

            // Vision is synchronous-on-call; hop to a background queue so we don't
            // block the calling actor while the request runs.
            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try handler.perform([request])
                } catch {
                    continuation.resume(returning: [])
                }
            }
        }
    }

    // MARK: - Heuristic drafts

    /// Build import drafts from recognised lines.
    ///
    /// Heuristic: each line that contains a price token becomes (or augments) a
    /// draft. The subscription name is taken from the same line (text before the
    /// price) when present, otherwise from the nearest preceding non-price line.
    /// Billing cycle and renewal dates are detected from the same line and a
    /// small neighbourhood of surrounding lines.
    static func drafts(fromLines lines: [String], defaultCurrency: String) -> [ImportDraft] {
        let cleaned = lines
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }

        guard !cleaned.isEmpty else { return [] }

        var drafts: [ImportDraft] = []

        for (index, line) in cleaned.enumerated() {
            guard let priceMatch = firstPrice(in: line) else { continue }

            // --- Name ---
            var name = nameFragment(before: priceMatch.range, in: line)
            if name.isEmpty {
                name = nearestName(before: index, in: cleaned)
            }
            if name.isEmpty {
                name = "Subscription"
            }

            // --- Currency ---
            let currency = detectedCurrency(in: line) ?? defaultCurrency

            // --- Billing cycle: look at this line and immediate neighbours ---
            let neighbourhood = neighbourhoodText(around: index, in: cleaned)
            let cycle = detectCycle(in: line) ?? detectCycle(in: neighbourhood) ?? .monthly

            // --- Renewal date ---
            let renewal = detectDate(in: line)
                ?? detectDate(in: neighbourhood)
                ?? .now

            // --- Category guessed from the name ---
            let category = guessCategory(from: name)

            let draft = ImportDraft(
                name: name,
                price: priceMatch.value,
                currencyCode: currency,
                billingCycle: cycle,
                renewalDate: renewal,
                category: category,
                notes: "Imported from screenshot"
            )
            drafts.append(draft)
        }

        return drafts
    }

    // MARK: - Price parsing

    private struct PriceMatch {
        let value: Double
        let range: Range<String.Index>
    }

    /// Currency symbols we recognise inline.
    private static let currencySymbols = "$€£₨₹¥﷼"

    /// Find the first plausible price token in a line.
    ///
    /// Matches things like `$9.99`, `€12,50`, `Rs 1,499`, `1299 PKR`, `12.00/mo`.
    private static func firstPrice(in line: String) -> PriceMatch? {
        // Pattern: optional currency symbol, then a number. The integer part is
        // either a separator-grouped form ("1,299" / "1.299") or a plain digit
        // run, each with an optional 1–2 digit decimal tail. The surrounding
        // `(?<![\\d.,])` / `(?![\\d])` boundaries keep a long digit run (e.g. the
        // year "2025") as one whole token instead of a spurious "202" + "5"
        // split, so the year/bare-integer guards below can reject it.
        let pattern = "[\(NSRegularExpression.escapedPattern(for: currencySymbols))]?\\s?(?<![\\d.,])(?:\\d{1,3}(?:[.,]\\d{3})+(?:[.,]\\d{1,2})?|\\d+(?:[.,]\\d{1,2})?)(?![\\d])"
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }

        let nsRange = NSRange(line.startIndex..., in: line)
        let matches = regex.matches(in: line, range: nsRange)

        for match in matches {
            guard let range = Range(match.range, in: line) else { continue }
            let token = String(line[range])
            guard let value = priceValue(from: token), value > 0 else { continue }

            // Reject obvious non-prices: a bare integer with no currency symbol,
            // no decimal, and that looks like a year (1900–2099) or a plain
            // standalone day number is more likely a date fragment than a price.
            let hasSymbol = token.contains { currencySymbols.contains($0) }
            let hasDecimal = token.contains(".") || (token.contains(",") && isDecimalComma(token))
            if !hasSymbol && !hasDecimal {
                let intValue = Int(value.rounded())
                // A bare 4-digit integer with no symbol/decimal is almost always
                // a year (e.g. "Renews 2025"), not a subscription price.
                if (1900...2099).contains(intValue) { continue }
                // Likewise reject any large bare integer with no currency context.
                if value >= 1000 && !lineHasCurrencyContext(line) { continue }
                // A lone small number (like "3" or "12") without context is too
                // ambiguous unless a currency code sits next to it.
                if value < 100 && !lineHasCurrencyContext(line) { continue }
            }

            return PriceMatch(value: value, range: range)
        }
        return nil
    }

    /// Convert a matched price token into a Double, handling `,`/`.` separators.
    private static func priceValue(from token: String) -> Double? {
        var digits = token.unicodeScalars
            .filter { CharacterSet(charactersIn: "0123456789.,").contains($0) }
            .map(String.init)
            .joined()
        guard !digits.isEmpty else { return nil }

        let hasComma = digits.contains(",")
        let hasDot = digits.contains(".")

        if hasComma && hasDot {
            // The right-most separator is the decimal separator.
            if let lastComma = digits.lastIndex(of: ","),
               let lastDot = digits.lastIndex(of: ".") {
                if lastComma > lastDot {
                    // European: "1.299,50" -> dots are thousands, comma decimal.
                    digits = digits.replacingOccurrences(of: ".", with: "")
                    digits = digits.replacingOccurrences(of: ",", with: ".")
                } else {
                    // US: "1,299.50" -> commas are thousands.
                    digits = digits.replacingOccurrences(of: ",", with: "")
                }
            }
        } else if hasComma {
            // Only commas: treat as decimal if exactly 1 or 2 digits trail the
            // last comma, else as thousands separators.
            if let lastComma = digits.lastIndex(of: ",") {
                let after = digits.distance(from: digits.index(after: lastComma), to: digits.endIndex)
                if after == 1 || after == 2 {
                    digits = digits.replacingOccurrences(of: ",", with: ".")
                } else {
                    digits = digits.replacingOccurrences(of: ",", with: "")
                }
            }
        }
        // Only dots, or no separators: already valid.
        return Double(digits)
    }

    /// Whether a comma in a token is acting as a decimal separator (1–2 trailing digits).
    private static func isDecimalComma(_ token: String) -> Bool {
        guard let lastComma = token.lastIndex(of: ",") else { return false }
        let after = token.distance(from: token.index(after: lastComma), to: token.endIndex)
        return after == 1 || after == 2
    }

    private static func lineHasCurrencyContext(_ line: String) -> Bool {
        detectedCurrency(in: line) != nil
    }

    // MARK: - Currency detection

    private static let currencyCodes = ["USD", "EUR", "GBP", "PKR", "INR", "CAD", "AUD", "AED", "SAR", "JPY"]

    private static func detectedCurrency(in line: String) -> String? {
        let upper = line.uppercased()
        for code in currencyCodes where upper.contains(code) {
            return code
        }
        // Symbol mapping (only unambiguous symbols).
        if line.contains("€") { return "EUR" }
        if line.contains("£") { return "GBP" }
        if line.contains("₹") { return "INR" }
        if line.contains("₨") || upper.contains("RS") { return "PKR" }
        if line.contains("¥") { return "JPY" }
        if line.contains("﷼") { return "SAR" }
        if line.contains("$") {
            if upper.contains("CA$") || upper.contains("C$") { return "CAD" }
            if upper.contains("A$") || upper.contains("AU$") { return "AUD" }
            return "USD"
        }
        return nil
    }

    // MARK: - Name extraction

    /// Text appearing before the price token on the same line, cleaned up.
    private static func nameFragment(before priceRange: Range<String.Index>, in line: String) -> String {
        let prefix = String(line[line.startIndex..<priceRange.lowerBound])
        return sanitizeName(prefix)
    }

    /// Walk backwards to the nearest preceding line that looks like a name
    /// (text-heavy, no price token).
    private static func nearestName(before index: Int, in lines: [String]) -> String {
        guard index > 0 else { return "" }
        var i = index - 1
        while i >= 0 {
            let candidate = lines[i]
            if firstPrice(in: candidate) == nil {
                let sanitized = sanitizeName(candidate)
                if !sanitized.isEmpty && sanitized.count >= 2 {
                    return sanitized
                }
            }
            i -= 1
        }
        return ""
    }

    /// Remove trailing cycle words, currency symbols and stray punctuation from
    /// a candidate name and title-case-trim it.
    private static func sanitizeName(_ raw: String) -> String {
        var text = raw

        // Strip currency symbols.
        text = text.filter { !currencySymbols.contains($0) }

        // Drop trailing billing descriptors like "- Monthly", "/ month", "plan".
        let lowered = text.lowercased()
        for keyword in ["monthly", "yearly", "annually", "annual", "weekly",
                        "per month", "per year", "per week", "/mo", "/yr", "/month", "/year", "/week",
                        "subscription", "plan", "renews", "renewal", "billed", "next payment", "due"] {
            if let range = lowered.range(of: keyword) {
                let cutIndex = text.index(text.startIndex, offsetBy: lowered.distance(from: lowered.startIndex, to: range.lowerBound))
                text = String(text[text.startIndex..<cutIndex])
            }
        }

        // Trim separator punctuation and whitespace.
        let separators = CharacterSet(charactersIn: " -•·:|,.")
        text = text.trimmingCharacters(in: separators.union(.whitespacesAndNewlines))

        // Collapse internal runs of whitespace.
        let parts = text.split(whereSeparator: { $0.isWhitespace })
        return parts.joined(separator: " ")
    }

    // MARK: - Cycle detection

    private static func detectCycle(in text: String) -> BillingCycle? {
        let lower = text.lowercased()
        if lower.contains("week") || lower.contains("wk") || lower.contains("/w ") || lower.range(of: "/w$", options: .regularExpression) != nil {
            return .weekly
        }
        if lower.contains("year") || lower.contains("annual") || lower.contains("/yr") || lower.contains("/year") || lower.contains("p.a") || lower.contains("per annum") {
            return .yearly
        }
        if lower.contains("month") || lower.contains("/mo") || lower.contains("/month") || lower.contains("mo.") || lower.contains("monthly") {
            return .monthly
        }
        return nil
    }

    // MARK: - Date detection

    private static let dateFormatters: [DateFormatter] = {
        let formats = ["yyyy-MM-dd", "MM/dd/yyyy", "dd/MM/yyyy", "MMM d, yyyy", "MMMM d, yyyy", "d MMM yyyy", "MMM d", "MMMM d"]
        return formats.map { format in
            let df = DateFormatter()
            df.locale = Locale(identifier: "en_US_POSIX")
            df.dateFormat = format
            return df
        }
    }()

    private static func detectDate(in text: String) -> Date? {
        // Try NSDataDetector first — robust across many natural phrasings.
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
            let range = NSRange(text.startIndex..., in: text)
            if let match = detector.matches(in: text, range: range).first(where: { $0.date != nil }),
               let date = match.date {
                return normalizeYear(date)
            }
        }

        // Fall back to explicit formatters over each whitespace-trimmed token group.
        for formatter in dateFormatters {
            if let date = formatter.date(from: text) {
                return normalizeYear(date)
            }
        }
        return nil
    }

    /// If a parsed date lacks a year (defaults to year 2000 from `MMM d`), roll
    /// it into the current or next occurrence relative to today.
    private static func normalizeYear(_ date: Date) -> Date {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: date)
        guard year < 2015 else { return date }

        var components = calendar.dateComponents([.month, .day], from: date)
        let currentYear = calendar.component(.year, from: .now)
        components.year = currentYear
        guard let thisYear = calendar.date(from: components) else { return date }
        if thisYear < calendar.startOfDay(for: .now) {
            components.year = currentYear + 1
            return calendar.date(from: components) ?? thisYear
        }
        return thisYear
    }

    // MARK: - Category guessing

    private static let categoryKeywords: [(SubscriptionCategory, [String])] = [
        (.streaming, ["netflix", "disney", "hulu", "hbo", "max", "prime video", "paramount", "peacock", "apple tv", "tv+", "stream"]),
        (.music, ["spotify", "apple music", "tidal", "deezer", "pandora", "soundcloud", "youtube music", "music"]),
        (.cloud, ["icloud", "dropbox", "google one", "google drive", "onedrive", "backblaze", "mega", "storage", "cloud"]),
        (.software, ["adobe", "creative cloud", "microsoft 365", "office", "notion", "figma", "github", "slack", "1password", "setapp", "canva", "grammarly", "app"]),
        (.gaming, ["xbox", "playstation", "psn", "game pass", "nintendo", "steam", "ea play", "twitch", "game"]),
        (.fitness, ["peloton", "strava", "fitbit", "whoop", "calm", "headspace", "gym", "fitness", "yoga", "workout"]),
        (.food, ["hellofresh", "doordash", "uber eats", "instacart", "blue apron", "meal", "coffee", "food"]),
        (.education, ["duolingo", "coursera", "udemy", "skillshare", "masterclass", "audible", "kindle", "nytimes", "medium", "course", "learn", "education"]),
        (.finance, ["quickbooks", "ynab", "mint", "robinhood", "bank", "invest", "finance"])
    ]

    private static func guessCategory(from name: String) -> SubscriptionCategory {
        let lower = name.lowercased()
        for (category, keywords) in categoryKeywords {
            if keywords.contains(where: { lower.contains($0) }) {
                return category
            }
        }
        return .other
    }

    // MARK: - Line neighbourhood

    /// Concatenate a small window of lines around `index` for context-aware
    /// cycle/date detection.
    private static func neighbourhoodText(around index: Int, in lines: [String]) -> String {
        let lower = max(0, index - 1)
        let upper = min(lines.count - 1, index + 1)
        return lines[lower...upper].joined(separator: " ")
    }

    // MARK: - Orientation

    private static func cgImageOrientation(from orientation: UIImage.Orientation) -> CGImagePropertyOrientation {
        switch orientation {
        case .up: return .up
        case .down: return .down
        case .left: return .left
        case .right: return .right
        case .upMirrored: return .upMirrored
        case .downMirrored: return .downMirrored
        case .leftMirrored: return .leftMirrored
        case .rightMirrored: return .rightMirrored
        @unknown default: return .up
        }
    }
}
