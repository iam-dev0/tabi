#!/usr/bin/env python3
"""
Turn a glossy 3D logo render into a clean, full-bleed 1024x1024 iOS app icon.

The render is a glossy rounded square (purple->blue gradient) with a white ring
and a pink dot, floating on a margin with an outer glow. Cropping the glossy
square directly drags in that glow/rim as a frosty halo, so instead we:

  1. Crop to the colored icon region.
  2. Rebuild a clean full-bleed gradient sampled from the image's own gradient
     (per row, from a column left of the central ring).
  3. Mask out just the glossy emblem (white ring + pink dot, with their soft
     cast shadows) and composite it onto the clean gradient.
  4. Flatten to opaque RGB at 1024 (app icons must have no alpha).

Usage: python3 process_logo.py <source.png>  ->  /tmp/appicon_1024.png
"""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageOps

src = Image.open(sys.argv[1]).convert("RGB")
W, H = src.size

# 1. Bounding box of the colored (saturated) icon, squared + centered.
hsv = src.convert("HSV").load()
minx, miny, maxx, maxy = W, H, 0, 0
for y in range(0, H, 3):
    for x in range(0, W, 3):
        _, s, v = hsv[x, y]
        if s > 55 and v > 40:
            minx, miny = min(minx, x), min(miny, y)
            maxx, maxy = max(maxx, x), max(maxy, y)
cxm, cym = (minx + maxx) // 2, (miny + maxy) // 2
half = max(maxx - minx, maxy - miny) // 2
crop = src.crop((cxm - half, cym - half, cxm + half, cym + half))
w, h = crop.size

# 2. Clean full-bleed gradient: sample two interior anchors (left of the ring,
#    away from the rim glow) and interpolate/extrapolate across the full height.
def avg(x0, x1, y0, y1):
    r = g = b = n = 0
    for yy in range(y0, y1, 2):
        for xx in range(x0, x1, 2):
            pr, pg, pb = crop.getpixel((xx, yy))
            r += pr; g += pg; b += pb; n += 1
    return (r / n, g / n, b / n)

xa, xb = int(w * 0.05), int(w * 0.13)
top = avg(xa, xb, int(h * 0.13), int(h * 0.18))
bot = avg(xa, xb, int(h * 0.82), int(h * 0.87))
ya, yb = 0.155, 0.845
grad = Image.new("RGB", (w, h))
gd = ImageDraw.Draw(grad)
for y in range(h):
    t = (y / h - ya) / (yb - ya)
    col = tuple(max(0, min(255, int(top[i] + (bot[i] - top[i]) * t))) for i in range(3))
    gd.line([(0, y), (w, y)], fill=col)

# 3. Feathered central mask: keep the crop's center (ring + dot, on its own
#    matching gradient) and let the glowy outer rim fall back to clean gradient.
inset = int(w * 0.11)
radius = int(w * 0.20)
core = Image.new("L", (w, h), 0)
ImageDraw.Draw(core).rounded_rectangle(
    [inset, inset, w - inset, h - inset], radius=radius, fill=255)
core = core.filter(ImageFilter.GaussianBlur(int(w * 0.05)))


def gradient_image(top_rgb, bot_rgb):
    g = Image.new("RGB", (w, h))
    d = ImageDraw.Draw(g)
    for y in range(h):
        t = (y / h - ya) / (yb - ya)
        d.line([(0, y), (w, y)],
               fill=tuple(max(0, min(255, int(top_rgb[i] + (bot_rgb[i] - top_rgb[i]) * t)))
                          for i in range(3)))
    return g


def save(img, name):
    img.resize((1024, 1024), Image.LANCZOS).convert("RGB").save(f"/tmp/{name}", "PNG")


# Light (Any): vibrant gradient + glossy emblem.
save(Image.composite(crop, grad, core), "AppIcon.png")

# Dark: a deeper indigo gradient, same glossy emblem (stays vibrant on dark home
# screens instead of iOS's washed-out auto-darkened version).
dark = gradient_image(tuple(c * 0.46 for c in top), tuple(c * 0.42 for c in bot))
save(Image.composite(crop, dark, core), "AppIcon-Dark.png")

# Tinted: grayscale emblem on a near-black base; iOS applies the user's tint
# based on luminance.
gray = ImageOps.grayscale(crop).convert("RGB")
base = Image.new("RGB", (w, h), (22, 22, 28))
save(Image.composite(gray, base, core), "AppIcon-Tinted.png")

print(f"wrote AppIcon / AppIcon-Dark / AppIcon-Tinted (crop {w}x{h})")
