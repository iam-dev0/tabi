#!/usr/bin/env python3
"""
Build the bundled services.json by merging:
  - curated full-color products (existing services.json) — kept verbatim, popular
  - all Simple Icons brands that have a generated tile — glyph logos, mostly
    non-popular, with a curated ~70 flagged popular + categorized.

Output: Resources/services.json  (the app's bundled catalog)
"""
import os, json

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.abspath(os.path.join(HERE, "..", ".."))
CATALOG = os.path.join(REPO, "Resources", "services.json")
META = "/tmp/si_all/meta.json"
LOGO_DIR = os.path.join(HERE, "public", "logos")
BASE = "https://simple-sub-tracker-803ac.web.app/logos"

CATEGORY_SYMBOL = {
    "streaming": "play.tv.fill", "music": "music.note", "cloud": "cloud.fill",
    "software": "app.badge.fill", "gaming": "gamecontroller.fill",
    "fitness": "figure.run", "food": "fork.knife", "education": "graduationcap.fill",
    "finance": "creditcard.fill", "other": "square.grid.2x2.fill",
}

# Simple Icons slugs to surface as popular (shown in the picker grid), with a
# category. Excludes slugs that duplicate a curated product (netflix, spotify,
# hbo/max, playstation, appletv, youtube, applemusic).
POPULAR_EXTRA = {
    # streaming
    "paramountplus": "streaming", "crunchyroll": "streaming", "mubi": "streaming",
    "plex": "streaming", "vimeo": "streaming",
    # music
    "tidal": "music", "deezer": "music", "pandora": "music", "soundcloud": "music",
    "youtubemusic": "music", "iheartradio": "music",
    # cloud
    "googledrive": "cloud", "box": "cloud", "mega": "cloud", "protondrive": "cloud",
    "backblaze": "cloud", "proton": "cloud",
    # software / productivity / dev / vpn
    "perplexity": "software", "githubcopilot": "software", "grammarly": "software",
    "obsidian": "software", "todoist": "software", "evernote": "software",
    "miro": "software", "airtable": "software", "zapier": "software",
    "bitwarden": "software", "lastpass": "software", "dashlane": "software",
    "framer": "software", "sketch": "software", "gitlab": "software",
    "vercel": "software", "netlify": "software", "digitalocean": "software",
    "cloudflare": "software", "mongodb": "software", "zoom": "software",
    "discord": "software", "telegram": "software", "googlemeet": "software",
    "loom": "software", "expressvpn": "software", "surfshark": "software",
    "protonvpn": "software", "mullvad": "software",
    # gaming
    "steam": "gaming", "epicgames": "gaming", "ea": "gaming", "ubisoft": "gaming",
    "roblox": "gaming",
    # news / reading -> other (no news category)
    "medium": "other", "substack": "other", "theguardian": "other",
    # fitness
    "strava": "fitness", "peloton": "fitness", "fitbit": "fitness",
    "headspace": "fitness", "garmin": "fitness", "nike": "fitness",
    # food
    "doordash": "food", "ubereats": "food", "instacart": "food", "hellofresh": "food",
    # education
    "coursera": "education", "udemy": "education", "skillshare": "education",
    "codecademy": "education", "khanacademy": "education",
}


def main():
    curated = json.load(open(CATALOG))
    curated_ids = {c["id"] for c in curated}
    meta = json.load(open(META))

    entries = list(curated)  # curated first, verbatim
    have_tile = lambda slug: os.path.exists(os.path.join(LOGO_DIR, slug + ".png"))

    added = 0
    for slug, m in sorted(meta.items()):
        if slug in curated_ids or not have_tile(slug):
            continue
        cat = POPULAR_EXTRA.get(slug, "other")
        entries.append({
            "id": slug,
            "name": m["title"],
            "category": cat,
            "icon_type": "remote",
            "symbol_name": CATEGORY_SYMBOL.get(cat, CATEGORY_SYMBOL["other"]),
            "icon_url": f"{BASE}/{slug}.png",
            "brand_color_hex": "#" + m["hex"],
            "website_url": None,
            "popular": slug in POPULAR_EXTRA,
            "aliases": list({m["title"].lower(), slug.lower()}),
        })
        added += 1

    json.dump(entries, open(CATALOG, "w"), indent=2, ensure_ascii=False)
    open(CATALOG, "a").write("\n")

    # Also emit the hosted catalog (Firebase Hosting). This is the "live" source
    # the app fetches at runtime; the bundled services.json is the offline seed.
    hosted = os.path.join(HERE, "public", "catalog.json")
    json.dump(entries, open(hosted, "w"), ensure_ascii=False)  # compact for transfer

    popular = sum(1 for e in entries if e.get("popular"))
    print(f"catalog: {len(entries)} entries ({added} from Simple Icons, "
          f"{popular} popular). bundled={os.path.getsize(CATALOG)//1024} KB "
          f"hosted={os.path.getsize(hosted)//1024} KB")


if __name__ == "__main__":
    main()
