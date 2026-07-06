import Foundation

// MARK: - Supported Currencies

/// The set of currencies the app ships with. Each case exposes the ISO 4217
/// code (via `rawValue`), a display symbol, a flag emoji and a human name.
enum SupportedCurrency: String, CaseIterable, Identifiable {
    case USD
    case EUR
    case GBP
    case PKR
    case INR
    case CAD
    case AUD
    case AED
    case SAR
    case JPY

    var id: String { rawValue }

    /// A short currency symbol suitable for inline display.
    var symbol: String {
        switch self {
        case .USD: return "$"
        case .EUR: return "€"
        case .GBP: return "£"
        case .PKR: return "₨"
        case .INR: return "₹"
        case .CAD: return "C$"
        case .AUD: return "A$"
        case .AED: return "د.إ"
        case .SAR: return "﷼"
        case .JPY: return "¥"
        }
    }

    /// Flag emoji for the currency's primary country.
    var flag: String {
        switch self {
        case .USD: return "🇺🇸"
        case .EUR: return "🇪🇺"
        case .GBP: return "🇬🇧"
        case .PKR: return "🇵🇰"
        case .INR: return "🇮🇳"
        case .CAD: return "🇨🇦"
        case .AUD: return "🇦🇺"
        case .AED: return "🇦🇪"
        case .SAR: return "🇸🇦"
        case .JPY: return "🇯🇵"
        }
    }

    /// A friendly, user-facing name for the currency.
    var displayName: String {
        switch self {
        case .USD: return "US Dollar"
        case .EUR: return "Euro"
        case .GBP: return "British Pound"
        case .PKR: return "Pakistani Rupee"
        case .INR: return "Indian Rupee"
        case .CAD: return "Canadian Dollar"
        case .AUD: return "Australian Dollar"
        case .AED: return "UAE Dirham"
        case .SAR: return "Saudi Riyal"
        case .JPY: return "Japanese Yen"
        }
    }
}

// MARK: - Exchange Rate Provider

/// Abstraction for fetching exchange rates. This is the seam that lets us swap
/// the bundled static table for a live-rate provider in the future without
/// touching call sites.
protocol ExchangeRateProvider {
    /// Returns the number of units of `code` that equal 1 USD, or `nil` if the
    /// currency is unknown to the provider.
    func ratePerUSD(_ code: String) -> Double?
}

/// Ships a small, hand-maintained table of rates per 1 USD. Good enough for
/// rough monthly/yearly estimates and works fully offline.
struct StaticRateProvider: ExchangeRateProvider {
    /// Units of the given currency per 1 USD.
    static let rates: [String: Double] = [
        "USD": 1,
        "EUR": 0.92,
        "GBP": 0.79,
        "PKR": 278,
        "INR": 83,
        "CAD": 1.36,
        "AUD": 1.51,
        "AED": 3.67,
        "SAR": 3.75,
        "JPY": 156
    ]

    func ratePerUSD(_ code: String) -> Double? {
        StaticRateProvider.rates[code.uppercased()]
    }
}

// MARK: - Currency Service

/// Central place for converting and formatting monetary amounts. Conversion is
/// done by normalizing through USD using the active `ExchangeRateProvider`.
final class CurrencyService {

    static let shared = CurrencyService()

    /// The provider used for conversions. Defaults to the bundled static table
    /// but can be replaced (e.g. with a live-rate provider) at runtime.
    var provider: ExchangeRateProvider = StaticRateProvider()

    /// Cache of configured formatters keyed by currency code so we don't rebuild
    /// `NumberFormatter` instances on every call.
    private let formatterCache = NSCache<NSString, NumberFormatter>()

    init() {}

    // MARK: Conversion

    /// Converts `amount` from one currency to another via USD. If either rate is
    /// missing (unknown currency) the original amount is returned unchanged.
    func convert(_ amount: Double, from: String, to: String) -> Double {
        let source = from.uppercased()
        let target = to.uppercased()

        // No-op when the currencies match.
        guard source != target else { return amount }

        guard
            let fromRate = provider.ratePerUSD(source),
            let toRate = provider.ratePerUSD(target),
            fromRate != 0
        else {
            return amount
        }

        let amountInUSD = amount / fromRate
        return amountInUSD * toRate
    }

    // MARK: Formatting

    /// Formats an amount as a localized currency string for the given code.
    /// Uses `NumberFormatter` in `.currency` style with the device locale.
    func format(_ amount: Double, currencyCode: String, fractionDigits: Int = 2) -> String {
        let code = currencyCode.uppercased()
        let cacheKey = "\(code)-\(fractionDigits)" as NSString

        let formatter: NumberFormatter
        if let cached = formatterCache.object(forKey: cacheKey) {
            formatter = cached
        } else {
            let new = NumberFormatter()
            new.numberStyle = .currency
            new.locale = .current
            new.currencyCode = code
            new.minimumFractionDigits = fractionDigits
            new.maximumFractionDigits = fractionDigits
            formatterCache.setObject(new, forKey: cacheKey)
            formatter = new
        }

        if let string = formatter.string(from: NSNumber(value: amount)) {
            return string
        }

        // Fallback: prefix our own symbol if the formatter fails for any reason.
        let symbolString = symbol(for: code)
        let rounded = String(format: "%.\(max(0, fractionDigits))f", amount)
        return "\(symbolString)\(rounded)"
    }

    /// Returns a display symbol for the given currency code. Prefers our curated
    /// `SupportedCurrency` symbol, falling back to a locale-derived symbol.
    func symbol(for code: String) -> String {
        let normalized = code.uppercased()

        if let supported = SupportedCurrency(rawValue: normalized) {
            return supported.symbol
        }

        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.locale = .current
        formatter.currencyCode = normalized
        if let symbol = formatter.currencySymbol, !symbol.isEmpty {
            return symbol
        }

        return normalized
    }
}
