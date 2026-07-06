# Service logo pipeline

Generates and hosts the brand logos used by the subscription catalog
(`Resources/services.json`). Logos are served from **Firebase Hosting**
(`https://simple-sub-tracker-803ac.web.app/logos/<id>.png`) and loaded by the
app via `IconBadge`'s `.remote` path.

## Why hosted (not Clearbit)

The catalog originally pointed at `logo.clearbit.com`, whose free logo API was
shut down — every logo silently fell back to an SF Symbol. We now mirror logos
into our own Firebase Hosting so the app never depends on a third-party logo CDN
at runtime.

## Two tiers

1. **Curated full-color** (~30, the most common subscriptions) — real app-icon
   logos fetched from the **Brandfetch** Search API. See `fetch_logos.py`.
2. **Long tail** (~3,400 brands) — official brand glyph (white) composited on the
   brand's official color, from **Simple Icons** (CC0). See `gen_simpleicons.js`
   + `composite_tier2.py`.

Both render identically: opaque square PNGs, clipped to a squircle by the app.

## Catalog data

`build_catalog.py` writes the catalog to two places:

- `Resources/services.json` — bundled in the app as the cold-start / offline seed.
- `public/catalog.json` — deployed to Firebase Hosting; this is the **live source
  of truth**. At launch the app fetches it (`CatalogRepository.refreshHostedCatalog`),
  adopts it wholesale, and caches it for offline use. So adding/editing/removing a
  service is a single `firebase deploy` — no app update needed.

## Regenerate & redeploy

```bash
cd tools/logos
# 1. Curated full-color logos (needs a Brandfetch clientId in bf_clientid.txt)
python3 fetch_logos.py
# 2. The 3.4k Simple Icons branded tiles
npm install simple-icons --no-save
./run_tier2.sh
# 3. Merge everything into Resources/services.json
python3 build_catalog.py
# 4. Publish to Firebase Hosting
firebase deploy --only hosting --project simple-sub-tracker-803ac
```

## Files

| File | Purpose |
|------|---------|
| `fetch_logos.py` | Tier-1: Brandfetch → full-color PNG (with favicon overrides) |
| `gen_simpleicons.js` | Dump white-recolored Simple Icons SVGs + metadata |
| `composite_tier2.py` | Rasterized glyph → branded tile PNG |
| `run_tier2.sh` | Runs the Tier-2 pipeline end to end |
| `build_catalog.py` | Merge curated + Simple Icons into `services.json` |
| `preserve_ids.json` | Curated ids to keep full-color (not overwritten by Tier-2) |
| `public/logos/` | Generated PNGs deployed to Hosting (gitignored-friendly, ~52 MB) |

## Credentials

`bf_clientid.txt` holds the **public** Brandfetch clientId (used only to *fetch*
source logos, never embedded in the app). The secret Brandfetch API key is not
stored in the repo. Both credential files are gitignored.
