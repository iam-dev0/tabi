#!/usr/bin/env python3
"""
Fetch real brand logos for the subscription catalog and stage them for
Firebase Hosting.

Source: Brandfetch Search API (uses the public clientId, NOT the secret key).
        The search response embeds ready-to-use logo CDN URLs which we download
        once and re-host ourselves, so the app never depends on Brandfetch at
        runtime.

Output: tools/logos/public/logos/<id>.png  (opaque, square brand icons)
        tools/logos/logo_manifest.json      (id -> {hosted path, source, dims})

Usage:  BF_CLIENT_ID=xxx python3 fetch_logos.py catalog.json
        (falls back to bf_clientid.txt next to this script, then /tmp)
"""
import sys, os, json, ssl, time, io, urllib.request, urllib.parse
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "public", "logos")
MANIFEST = os.path.join(HERE, "logo_manifest.json")
CTX = ssl.create_default_context()
CTX.check_hostname = False
CTX.verify_mode = ssl.CERT_NONE

# Some catalog website_urls are subdomains Brandfetch doesn't index as brands
# (e.g. music.apple.com). Map the catalog id to the query that resolves the
# correct brand logo instead.
LOGO_QUERY_OVERRIDES = {
    "google-one": "googleone.com",
    "notion": "notion.com",
    "apple-music": "applemusic.com",
    "apple-tv-plus": "apple.tv",
}

# Services whose Brandfetch "icon" is a promo banner or wrong mark. For these we
# pull the clean brand favicon (Google S2, up to 256px) keyed by the domain here.
FAVICON_OVERRIDES = {
    "xbox-game-pass": "xbox.com",
}


def client_id():
    cid = os.environ.get("BF_CLIENT_ID")
    if cid:
        return cid.strip()
    for p in (os.path.join(HERE, "bf_clientid.txt"), "/tmp/bf_clientid.txt"):
        if os.path.exists(p):
            return open(p).read().strip()
    sys.exit("No Brandfetch clientId (set BF_CLIENT_ID or bf_clientid.txt)")


def http_get(url, timeout=25):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    return urllib.request.urlopen(req, timeout=timeout, context=CTX).read()


def save_opaque_png(raw_bytes, png_path):
    """Decode any format (webp/png/ico/jpeg), flatten transparency onto white so
    every hosted logo is a uniform opaque square, and write a PNG. Returns the
    pixel width (square)."""
    im = Image.open(io.BytesIO(raw_bytes)).convert("RGBA")
    bg = Image.new("RGBA", im.size, (255, 255, 255, 255))
    bg.alpha_composite(im)
    bg.convert("RGB").save(png_path, "PNG")
    return im.size[0]


def favicon_url(domain):
    return f"https://www.google.com/s2/favicons?sz=256&domain={domain}"


def search_logo_url(domain, cid):
    """Return (logo_cdn_url, brandId) for the best match of `domain`."""
    url = f"https://api.brandfetch.io/v2/search/{urllib.parse.quote(domain)}?c={cid}"
    results = json.loads(http_get(url))
    if not results:
        return None, None
    hit = next((r for r in results if r.get("domain") == domain), results[0])
    icon = hit.get("icon")
    if not icon:
        return None, hit.get("brandId")
    # Ask the CDN for the largest square it has.
    icon = icon.replace("/w/128/h/128", "/w/512/h/512")
    return icon, hit.get("brandId")


def fetch_one(service, cid):
    sid = service["id"]
    png_path = os.path.join(OUT_DIR, sid + ".png")

    # 1. Forced-favicon services (Brandfetch icon is wrong/promo for these).
    if sid in FAVICON_OVERRIDES:
        src = favicon_url(FAVICON_OVERRIDES[sid])
        try:
            data = http_get(src)
            w = save_opaque_png(data, png_path)
        except Exception as e:
            return {"id": sid, "status": f"favicon-error: {str(e)[:60]}"}
        return {"id": sid, "status": "ok", "source_kind": "favicon",
                "dims": f"{w}x{w}", "w": w, "bytes": len(data),
                "hosted": f"/logos/{sid}.png", "source": src}

    # 2. Brandfetch (primary).
    domain = LOGO_QUERY_OVERRIDES.get(sid) or (service.get("website_url") or "").strip()
    if not domain:
        return {"id": sid, "status": "no-domain"}
    try:
        cdn_url, brand_id = search_logo_url(domain, cid)
    except Exception as e:
        return {"id": sid, "status": f"search-error: {str(e)[:60]}"}
    if not cdn_url:
        return {"id": sid, "status": "no-logo", "brandId": brand_id}
    try:
        data = http_get(cdn_url)
        w = save_opaque_png(data, png_path)
    except Exception as e:
        return {"id": sid, "status": f"download-error: {str(e)[:60]}"}
    return {
        "id": sid, "status": "ok", "source_kind": "brandfetch",
        "brandId": brand_id, "dims": f"{w}x{w}", "w": w, "bytes": len(data),
        "hosted": f"/logos/{sid}.png", "source": cdn_url,
    }


def main():
    catalog_path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(
        HERE, "..", "..", "Resources", "services.json")
    services = json.load(open(catalog_path))
    cid = client_id()
    os.makedirs(OUT_DIR, exist_ok=True)

    manifest = {}
    ok = small = fail = 0
    for i, svc in enumerate(services, 1):
        res = fetch_one(svc, cid)
        manifest[res["id"]] = res
        if res["status"] == "ok":
            ok += 1
            flag = "OK"
            if res["w"] and res["w"] < 128:
                small += 1
                flag = "OK(small)"
        else:
            fail += 1
            flag = "FAIL"
        print(f"[{i:>3}/{len(services)}] {flag:<10} {res['id']:<24} "
              f"{res.get('dims',''):<9} {res.get('status','')}")
        time.sleep(0.15)  # be polite to the API

    json.dump(manifest, open(MANIFEST, "w"), indent=2)
    print(f"\nDone: {ok} ok ({small} low-res), {fail} failed. Manifest -> {MANIFEST}")


if __name__ == "__main__":
    main()
