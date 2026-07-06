import Foundation

/// A single entry in the subscription catalog of known services (e.g. Netflix,
/// Spotify). The same JSON shape backs both the bundled `services.json` file and
/// the Supabase `services` table, so this type decodes the snake_case payload
/// directly via `CodingKeys`.
///
/// Decoding is intentionally resilient: a partially-populated or slightly stale
/// row should never fail to decode. Missing optionals fall back to `nil`, and
/// the non-optional fields fall back to sensible defaults (see `init(from:)`).
///
/// `SubscriptionCategory` and `IconType` live in the app target
/// (`Models/Subscription.swift`) and are visible in-module, so `import Foundation`
/// is sufficient here.
struct CatalogService: Codable, Identifiable, Hashable {

    // MARK: Stored Properties

    /// Stable catalog identifier, e.g. `"netflix"`.
    var id: String
    /// Human-readable display name, e.g. `"Netflix"`.
    var name: String
    /// Raw category string; resolve via `resolvedCategory`.
    var category: String
    /// Raw icon-type string; resolve via `resolvedIconType`.
    var iconType: String
    /// Optional SF Symbol name used when no remote icon is available.
    var symbolName: String?
    /// Optional URL string for a remote brand logo/favicon.
    var iconURL: String?
    /// Brand color as a hex string (e.g. `"#E50914"`); defaults to the app accent.
    var brandColorHex: String
    /// Optional marketing/website URL string, e.g. `"netflix.com"`.
    var websiteURL: String?
    /// Whether the service is highlighted as popular in pickers.
    var popular: Bool
    /// Optional alternate search terms (lowercased lookups).
    var aliases: [String]?

    // MARK: Coding Keys (snake_case mapping)

    enum CodingKeys: String, CodingKey {
        case id = "id"
        case name = "name"
        case category = "category"
        case iconType = "icon_type"
        case symbolName = "symbol_name"
        case iconURL = "icon_url"
        case brandColorHex = "brand_color_hex"
        case websiteURL = "website_url"
        case popular = "popular"
        case aliases = "aliases"
    }

    // MARK: Memberwise Initializer

    init(
        id: String,
        name: String,
        category: String = "other",
        iconType: String = "remote",
        symbolName: String? = nil,
        iconURL: String? = nil,
        brandColorHex: String = "#5B6CFF",
        websiteURL: String? = nil,
        popular: Bool = false,
        aliases: [String]? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.iconType = iconType
        self.symbolName = symbolName
        self.iconURL = iconURL
        self.brandColorHex = brandColorHex
        self.websiteURL = websiteURL
        self.popular = popular
        self.aliases = aliases
    }

    // MARK: Resilient Decoding

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)

        // Required-ish identity fields. We still tolerate their absence so a
        // malformed row cannot crash catalog loading; empty strings are a safe
        // sentinel that callers can filter on if needed.
        self.id = (try container.decodeIfPresent(String.self, forKey: .id)) ?? ""
        self.name = (try container.decodeIfPresent(String.self, forKey: .name)) ?? ""

        // Non-optional fields with explicit fallbacks per the catalog contract.
        self.category = (try container.decodeIfPresent(String.self, forKey: .category)) ?? "other"
        self.iconType = (try container.decodeIfPresent(String.self, forKey: .iconType)) ?? "remote"
        self.brandColorHex = (try container.decodeIfPresent(String.self, forKey: .brandColorHex)) ?? "#5B6CFF"
        self.popular = (try container.decodeIfPresent(Bool.self, forKey: .popular)) ?? false

        // Optionals default to nil when missing.
        self.symbolName = try container.decodeIfPresent(String.self, forKey: .symbolName)
        self.iconURL = try container.decodeIfPresent(String.self, forKey: .iconURL)
        self.websiteURL = try container.decodeIfPresent(String.self, forKey: .websiteURL)
        self.aliases = try container.decodeIfPresent([String].self, forKey: .aliases)
    }

    // MARK: Computed Helpers

    /// The catalog category resolved to the app enum, defaulting to `.other`.
    var resolvedCategory: SubscriptionCategory {
        SubscriptionCategory(rawValue: category) ?? .other
    }

    /// The catalog icon type resolved to the app enum, defaulting to `.remote`.
    var resolvedIconType: IconType {
        IconType(rawValue: iconType) ?? .remote
    }

    /// The remote icon URL parsed from `iconURL`, if it is a valid URL.
    var remoteIconURL: URL? {
        iconURL.flatMap { URL(string: $0) }
    }

    /// Builds a `SubscriptionPrefill` to seed `SubscriptionFormView` when the
    /// user picks this service from the catalog.
    ///
    /// When a remote `iconURL` exists we prefer a `.remote` icon; otherwise we
    /// fall back to an SF Symbol (the explicit `symbolName` or the category's
    /// default symbol).
    func toPrefill() -> SubscriptionPrefill {
        SubscriptionPrefill(
            name: name,
            category: resolvedCategory,
            iconType: iconURL != nil ? .remote : .symbol,
            iconName: symbolName ?? resolvedCategory.symbol,
            iconURLString: iconURL,
            iconBackgroundHex: brandColorHex,
            websiteURLString: websiteURL
        )
    }

    /// Case-insensitive match used for catalog search. Compares the query against
    /// the display name, the stable id, and any aliases.
    func matches(_ query: String) -> Bool {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !needle.isEmpty else { return true }

        if name.lowercased().contains(needle) { return true }
        if id.lowercased().contains(needle) { return true }
        if let aliases {
            for alias in aliases where alias.lowercased().contains(needle) {
                return true
            }
        }
        return false
    }
}
