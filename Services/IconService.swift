import Foundation

// MARK: - Online Icon

/// A single icon candidate fetched from the network (a remote image URL plus a
/// short, human-readable provenance string such as "DuckDuckGo" or "Favicon").
struct OnlineIcon: Identifiable, Hashable {
    let id = UUID()
    let url: URL
    let source: String
}

// MARK: - Icon Service

/// Best-effort helper for resolving subscription icons from the web. It builds
/// favicon and logo URLs from a website or query string and offers a curated set
/// of SF Symbols as an always-available fallback.
///
/// Everything here is intentionally forgiving: no API keys, no thrown errors and
/// no hard network dependency. Callers receive plain URLs and decide how (and
/// whether) to load them, typically via `AsyncImage` with a symbol placeholder.
enum IconService {

    // MARK: Favicon / Logo URLs

    /// Builds a Google S2 favicon URL for the given website string. Accepts loose
    /// input ("netflix", "netflix.com", "https://www.netflix.com/browse?x=1") and
    /// normalizes it to a bare host. Returns `nil` when no usable host can be
    /// extracted.
    static func faviconURL(forWebsite raw: String) -> URL? {
        guard let host = normalizedHost(from: raw) else { return nil }
        var components = URLComponents()
        components.scheme = "https"
        components.host = "www.google.com"
        components.path = "/s2/favicons"
        components.queryItems = [
            URLQueryItem(name: "sz", value: "256"),
            URLQueryItem(name: "domain", value: host)
        ]
        return components.url
    }

    /// Builds a logo URL for the given host using DuckDuckGo's icon service. The
    /// host is assumed to be a bare domain (e.g. "spotify.com"); it is lightly
    /// normalized for safety.
    ///
    /// DuckDuckGo is a keyless, reliable source that resolves a clean brand icon
    /// for most domains. (We previously used Clearbit's logo API, which was shut
    /// down and now fails to resolve.)
    static func logoURL(forDomain host: String) -> URL {
        let cleaned = normalizedHost(from: host) ?? host
        return URL(string: "https://icons.duckduckgo.com/ip3/\(cleaned).ico")
            ?? URL(string: "https://icons.duckduckgo.com/ip3/example.com.ico")!
    }

    // MARK: Search

    /// Best-effort icon search for a query like "Netflix", "spotify.com" or a
    /// full URL. Builds candidate domains, then returns a DuckDuckGo icon plus a
    /// Google favicon for each candidate. This never throws and never blocks on
    /// the network — it simply assembles likely URLs for the UI to attempt.
    ///
    /// The function is `async` so callers can adopt a richer (network-backed)
    /// implementation later without changing call sites.
    static func search(_ query: String) async -> [OnlineIcon] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        let domains = candidateDomains(for: trimmed)
        guard !domains.isEmpty else { return [] }

        var results: [OnlineIcon] = []
        var seen = Set<String>()

        for domain in domains {
            // Clean brand icon first.
            let logo = logoURL(forDomain: domain)
            if seen.insert(logo.absoluteString).inserted {
                results.append(OnlineIcon(url: logo, source: "DuckDuckGo"))
            }

            // Favicon as a reliable secondary that almost always resolves.
            if let favicon = faviconURL(forWebsite: domain),
               seen.insert(favicon.absoluteString).inserted {
                results.append(OnlineIcon(url: favicon, source: "Favicon"))
            }
        }

        return results
    }

    // MARK: Candidate Domains

    /// Derives a list of plausible domains for a query. Handles three shapes:
    /// a full URL/host, a known service name (mapped table) and a bare word
    /// (appended with ".com"). Returns domains in priority order, de-duplicated.
    static func candidateDomains(for query: String) -> [String] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var domains: [String] = []
        var seen = Set<String>()

        func append(_ domain: String?) {
            guard let domain, !domain.isEmpty else { return }
            let lowered = domain.lowercased()
            if seen.insert(lowered).inserted {
                domains.append(lowered)
            }
        }

        // 1. If the query already looks like a URL or host, trust that first.
        if let host = normalizedHost(from: trimmed) {
            append(host)
        }

        // 2. Look up a curated name -> domain mapping for popular services.
        let key = simplifiedKey(from: trimmed)
        if let mapped = Self.knownDomains[key] {
            append(mapped)
        } else {
            // Also try the first word alone (e.g. "Apple Music" -> "apple").
            if let firstWord = key.split(separator: " ").first.map(String.init),
               let mappedFirst = Self.knownDomains[firstWord] {
                append(mappedFirst)
            }
        }

        // 3. As a generic fallback, build "<query>.com" from alphanumerics.
        let slug = key.filter { $0.isLetter || $0.isNumber }
        if !slug.isEmpty {
            append("\(slug).com")
        }

        return domains
    }

    // MARK: - Suggested SF Symbols

    /// A curated set of ~40 SF Symbol names, loosely grouped by the kind of
    /// service they evoke (media, music, cloud, software, gaming, fitness, food,
    /// education, finance and a handful of versatile generics). Always available
    /// regardless of network state.
    static let suggestedSymbols: [String] = [
        // Streaming / media
        "play.tv.fill", "tv.fill", "film.fill", "popcorn.fill", "play.rectangle.fill",
        // Music / audio
        "music.note", "headphones", "waveform", "guitars.fill", "radio.fill",
        // Cloud / storage
        "cloud.fill", "externaldrive.fill", "internaldrive.fill", "icloud.fill", "tray.full.fill",
        // Software / productivity
        "app.badge.fill", "laptopcomputer", "terminal.fill", "envelope.fill", "calendar",
        // Gaming
        "gamecontroller.fill", "dpad.fill", "die.face.5.fill",
        // Fitness / health
        "figure.run", "dumbbell.fill", "heart.fill",
        // Food / drink
        "fork.knife", "cup.and.saucer.fill", "takeoutbag.and.cup.and.straw.fill",
        // Education / reading
        "graduationcap.fill", "books.vertical.fill", "book.fill", "newspaper.fill",
        // Finance
        "creditcard.fill", "banknote.fill", "dollarsign.circle.fill",
        // Creative / generic
        "paintbrush.fill", "camera.fill", "photo.fill", "bolt.fill", "globe",
        "bag.fill", "sparkles", "star.fill", "square.grid.2x2.fill"
    ]

    // MARK: - Internal Helpers

    /// Curated mapping of popular service names (simplified, lowercased) to their
    /// primary domains. Used by `search`/`candidateDomains` to produce great
    /// logos without any network lookup.
    private static let knownDomains: [String: String] = [
        "netflix": "netflix.com",
        "spotify": "spotify.com",
        "notion": "notion.so",
        "icloud": "icloud.com",
        "apple": "apple.com",
        "applemusic": "apple.com",
        "appletv": "apple.com",
        "applemusic+": "apple.com",
        "youtube": "youtube.com",
        "youtubepremium": "youtube.com",
        "youtubemusic": "youtube.com",
        "amazon": "amazon.com",
        "amazonprime": "amazon.com",
        "primevideo": "primevideo.com",
        "prime": "amazon.com",
        "disney": "disneyplus.com",
        "disneyplus": "disneyplus.com",
        "disney+": "disneyplus.com",
        "hulu": "hulu.com",
        "hbo": "max.com",
        "hbomax": "max.com",
        "max": "max.com",
        "paramount": "paramountplus.com",
        "paramountplus": "paramountplus.com",
        "peacock": "peacocktv.com",
        "crunchyroll": "crunchyroll.com",
        "twitch": "twitch.tv",
        "google": "google.com",
        "googleone": "one.google.com",
        "googledrive": "drive.google.com",
        "gmail": "gmail.com",
        "dropbox": "dropbox.com",
        "onedrive": "onedrive.com",
        "microsoft": "microsoft.com",
        "microsoft365": "microsoft.com",
        "office365": "microsoft.com",
        "office": "office.com",
        "github": "github.com",
        "githubcopilot": "github.com",
        "copilot": "github.com",
        "openai": "openai.com",
        "chatgpt": "openai.com",
        "anthropic": "anthropic.com",
        "claude": "claude.ai",
        "figma": "figma.com",
        "adobe": "adobe.com",
        "adobecreativecloud": "adobe.com",
        "creativecloud": "adobe.com",
        "canva": "canva.com",
        "slack": "slack.com",
        "zoom": "zoom.us",
        "dropboxplus": "dropbox.com",
        "evernote": "evernote.com",
        "todoist": "todoist.com",
        "1password": "1password.com",
        "lastpass": "lastpass.com",
        "dashlane": "dashlane.com",
        "nordvpn": "nordvpn.com",
        "expressvpn": "expressvpn.com",
        "surfshark": "surfshark.com",
        "audible": "audible.com",
        "kindle": "amazon.com",
        "kindleunlimited": "amazon.com",
        "medium": "medium.com",
        "substack": "substack.com",
        "patreon": "patreon.com",
        "linkedin": "linkedin.com",
        "linkedinpremium": "linkedin.com",
        "duolingo": "duolingo.com",
        "duolingoplus": "duolingo.com",
        "coursera": "coursera.org",
        "udemy": "udemy.com",
        "skillshare": "skillshare.com",
        "masterclass": "masterclass.com",
        "grammarly": "grammarly.com",
        "headspace": "headspace.com",
        "calm": "calm.com",
        "peloton": "onepeloton.com",
        "strava": "strava.com",
        "fitbit": "fitbit.com",
        "myfitnesspal": "myfitnesspal.com",
        "playstation": "playstation.com",
        "psplus": "playstation.com",
        "playstationplus": "playstation.com",
        "xbox": "xbox.com",
        "xboxgamepass": "xbox.com",
        "gamepass": "xbox.com",
        "nintendo": "nintendo.com",
        "nintendoswitchonline": "nintendo.com",
        "steam": "steampowered.com",
        "epicgames": "epicgames.com",
        "discord": "discord.com",
        "discordnitro": "discord.com",
        "nitro": "discord.com",
        "twitter": "twitter.com",
        "x": "x.com",
        "reddit": "reddit.com",
        "redditpremium": "reddit.com",
        "tidal": "tidal.com",
        "deezer": "deezer.com",
        "pandora": "pandora.com",
        "soundcloud": "soundcloud.com",
        "soundcloudgo": "soundcloud.com",
        "siriusxm": "siriusxm.com",
        "uber": "uber.com",
        "uberone": "uber.com",
        "doordash": "doordash.com",
        "dashpass": "doordash.com",
        "instacart": "instacart.com",
        "hellofresh": "hellofresh.com",
        "walmart": "walmart.com",
        "walmartplus": "walmart.com",
        "costco": "costco.com",
        "spotifypremium": "spotify.com",
        "applearcade": "apple.com",
        "applefitness": "apple.com",
        "applefitnessplus": "apple.com",
        "applenews": "apple.com",
        "appleone": "apple.com",
        "applecare": "apple.com",
        "icloudplus": "icloud.com"
    ]

    /// Normalizes loose website input down to a bare host. Returns `nil` if the
    /// input has no host-like component at all. Strips schemes, "www.", paths,
    /// query strings and stray whitespace.
    private static func normalizedHost(from raw: String) -> String? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !text.isEmpty else { return nil }

        // Drop a scheme if present.
        if let schemeRange = text.range(of: "://") {
            text = String(text[schemeRange.upperBound...])
        }

        // Drop anything from the first path/query/fragment separator onward.
        if let slash = text.firstIndex(where: { $0 == "/" || $0 == "?" || $0 == "#" }) {
            text = String(text[..<slash])
        }

        // Drop userinfo (user:pass@host) and any port suffix.
        if let at = text.lastIndex(of: "@") {
            text = String(text[text.index(after: at)...])
        }
        if let colon = text.firstIndex(of: ":") {
            text = String(text[..<colon])
        }

        // Strip a leading "www." for a cleaner, canonical host.
        if text.hasPrefix("www.") {
            text = String(text.dropFirst(4))
        }

        text = text.trimmingCharacters(in: CharacterSet(charactersIn: "."))
        guard !text.isEmpty else { return nil }

        // A real host must contain a dot (e.g. "netflix.com"); single words like
        // "netflix" are handled by the name-mapping path instead.
        guard text.contains(".") else { return nil }

        // Validate the characters are host-legal.
        let allowed = CharacterSet(charactersIn:
            "abcdefghijklmnopqrstuvwxyz0123456789.-")
        guard text.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }

        return text
    }

    /// Produces a simplified lookup key from a query: lowercased, trimmed and
    /// with surrounding punctuation collapsed to single spaces. Used to match
    /// against `knownDomains` (which stores keys without spaces too).
    private static func simplifiedKey(from raw: String) -> String {
        let lowered = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        // Map any non-alphanumeric run to a single space, then trim.
        var result = ""
        var lastWasSeparator = false
        for character in lowered {
            if character.isLetter || character.isNumber || character == "+" {
                result.append(character)
                lastWasSeparator = false
            } else if !lastWasSeparator {
                result.append(" ")
                lastWasSeparator = true
            }
        }
        let spaced = result.trimmingCharacters(in: .whitespaces)
        // Also expose a space-free variant for keys like "youtubemusic".
        let compact = spaced.replacingOccurrences(of: " ", with: "")
        // Prefer the compact form when it matches a known key directly.
        if Self.knownDomains[compact] != nil { return compact }
        return spaced.isEmpty ? compact : spaced
    }
}
