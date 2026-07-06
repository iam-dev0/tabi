#!/usr/bin/env python3
"""
Generate the app icon: a purple→blue gradient squircle (full-bleed, iOS masks the
corners) with a thick white open ring (the recurring cycle) and a lavender dot
(the upcoming renewal) in the ring's opening at the upper right.

Renders supersampled for crisp anti-aliased edges, then downscales to 1024.
Output: /tmp/appicon_1024.png
"""
import math
from PIL import Image, ImageDraw, ImageFilter

S = 1024          # final size
SS = 4            # supersample factor
N = S * SS

# --- geometry (in final-size points, scaled by SS) ---
cx, cy = 505 * SS, 548 * SS      # ring center (slightly left/below center)
R = 300 * SS                     # ring radius
STROKE = 60 * SS                 # half stroke width (disk radius)
ARC_START, ARC_END = 26, 281     # degrees; gap (open) is the upper-right
DOT_ANGLE = -52                  # degrees, upper-right
DOT_R = 84 * SS

WHITE = (246, 247, 251, 255)
LAVENDER = (203, 139, 233, 255)

# --- gradient background (smooth diagonal via 2x2 upscale) ---
g = Image.new("RGB", (2, 2))
g.putpixel((0, 0), (0x6E, 0x5C, 0xE7))   # top-left  purple
g.putpixel((1, 0), (0x78, 0x5A, 0xE3))   # top-right
g.putpixel((0, 1), (0x39, 0x57, 0xEB))   # bot-left  blue
g.putpixel((1, 1), (0x40, 0x55, 0xE6))   # bot-right
grad = g.resize((S, S), Image.BICUBIC)


def disk(draw, x, y, r, fill):
    draw.ellipse([x - r, y - r, x + r, y + r], fill=fill)


# --- white ring + dot on a transparent supersampled layer ---
shapes = Image.new("RGBA", (N, N), (0, 0, 0, 0))
d = ImageDraw.Draw(shapes)

phi = ARC_START
while phi <= ARC_END:
    rad = math.radians(phi)
    disk(d, cx + R * math.cos(rad), cy + R * math.sin(rad), STROKE, WHITE)
    phi += 0.4

drad = math.radians(DOT_ANGLE)
disk(d, cx + R * math.cos(drad), cy + R * math.sin(drad), DOT_R, LAVENDER)

shapes = shapes.resize((S, S), Image.LANCZOS)

# --- soft drop shadow for depth ---
alpha = shapes.split()[3]
shadow_col = Image.new("RGBA", (S, S), (18, 22, 64, 255))
shadow = Image.composite(shadow_col, Image.new("RGBA", (S, S), (0, 0, 0, 0)), alpha)
shadow = shadow.filter(ImageFilter.GaussianBlur(16))
offset = Image.new("RGBA", (S, S), (0, 0, 0, 0))
offset.paste(shadow, (0, 14), shadow)
r, gg, b, a = offset.split()
offset = Image.merge("RGBA", (r, gg, b, a.point(lambda v: int(v * 0.33))))

# --- compose: gradient ← shadow ← white shapes ---
out = grad.convert("RGBA")
out.alpha_composite(offset)
out.alpha_composite(shapes)
out.convert("RGB").save("/tmp/appicon_1024.png", "PNG")
print("wrote /tmp/appicon_1024.png")
