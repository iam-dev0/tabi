#!/usr/bin/env python3
"""
Composite each rasterized white glyph onto its official brand color, producing an
opaque square "app-icon" PNG in public/logos/<slug>.png.

Skips any slug that already has a curated full-color logo (those are kept) — the
set of curated ids is passed as a JSON file of ids to preserve.

Inputs:
  /tmp/si_all/meta.json        slug -> {title, hex}
  /tmp/si_glyphs/<slug>.png    white glyph on transparent (rasterized by rsvg)
Output:
  public/logos/<slug>.png      opaque branded tile
"""
import os, sys, json
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
GLYPHS = "/tmp/si_glyphs"
META = "/tmp/si_all/meta.json"
OUT_DIR = os.path.join(HERE, "public", "logos")
TILE = 512
GLYPH_FRAC = 0.56  # glyph occupies ~56% of the tile


def hex_to_rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def main():
    preserve = set()
    if len(sys.argv) > 1 and os.path.exists(sys.argv[1]):
        preserve = set(json.load(open(sys.argv[1])))
    meta = json.load(open(META))
    os.makedirs(OUT_DIR, exist_ok=True)

    made = skipped = missing = 0
    box = int(TILE * GLYPH_FRAC)
    for slug, m in meta.items():
        if slug in preserve:
            skipped += 1
            continue
        glyph_path = os.path.join(GLYPHS, slug + ".png")
        if not os.path.exists(glyph_path):
            missing += 1
            continue
        try:
            rgb = hex_to_rgb(m["hex"])
            tile = Image.new("RGBA", (TILE, TILE), rgb + (255,))
            glyph = Image.open(glyph_path).convert("RGBA")
            glyph.thumbnail((box, box))
            tile.alpha_composite(glyph, ((TILE - glyph.width) // 2,
                                         (TILE - glyph.height) // 2))
            tile.convert("RGB").save(os.path.join(OUT_DIR, slug + ".png"), "PNG")
            made += 1
        except Exception as e:
            missing += 1
            if missing < 10:
                print("  err", slug, str(e)[:50])

    print(f"tiles: made={made} skipped(curated)={skipped} missing={missing}")


if __name__ == "__main__":
    main()
