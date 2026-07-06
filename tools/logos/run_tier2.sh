#!/bin/bash
set -e
cd "$(dirname "$0")"
echo "[1/3] dumping white SVGs from simple-icons..."
node gen_simpleicons.js /tmp/si_all
echo "[2/3] rasterizing glyphs (parallel)..."
mkdir -p /tmp/si_glyphs
ls /tmp/si_all/*.svg | xargs -P 8 -I{} sh -c 'b=$(basename "{}" .svg); rsvg-convert -w 300 -h 300 "{}" -o "/tmp/si_glyphs/$b.png" 2>/dev/null || echo "raster-fail $b"'
echo "rasterized: $(ls /tmp/si_glyphs/*.png 2>/dev/null | wc -l | tr -d ' ')"
echo "[3/3] compositing branded tiles..."
python3 composite_tier2.py preserve_ids.json
echo "DONE. total logos in public/logos: $(ls public/logos/*.png | wc -l | tr -d ' ')"
