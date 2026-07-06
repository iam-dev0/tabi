#!/usr/bin/env python3
"""
Tabi — premium App Store preview screens (Subo-style, v4).

Panels 1-2 : whole app screens in a titanium iPhone frame.
Panels 3-6 : floating UI *elements* (real brand logos + redrawn brand cards),
             Subo-style, NOT whole screens.
All panels sit on Higgsfield-generated backgrounds (tools/appstore/bg/).

Output: AppStore/preview/NN-name-6.9.png  (1320x2868)
"""

import os
from PIL import Image, ImageDraw, ImageFont, ImageFilter, ImageChops

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "AppStore", "screenshots")
BG = os.path.join(ROOT, "tools", "appstore", "bg")
LOGODIR = os.path.join(ROOT, "tools", "logos", "public", "logos")
OUT = os.path.join(ROOT, "AppStore", "preview")
os.makedirs(OUT, exist_ok=True)

W, H = 1320, 2868

ACCENT = (0x5B, 0x6C, 0xFF)
ACCENT_SOFT = (0x8E, 0x9B, 0xFF)
MINT = (0x34, 0xD8, 0xB0)
WARN = (0xFF, 0x8A, 0x4C)
DANGER = (0xFF, 0x5A, 0x6E)
INK = (0x1C, 0x1C, 0x22)
MUTED = (0x8A, 0x8A, 0x93)
TITAN = [(208, 191, 165), (236, 224, 203), (150, 131, 104),
         (190, 172, 145), (130, 111, 86), (214, 198, 174), (120, 102, 78)]

_FONTS = {}


def font(size, weight="Bold"):
    key = (size, weight)
    if key in _FONTS:
        return _FONTS[key]
    f = None
    sf = "/System/Library/Fonts/SFNS.ttf"
    if os.path.exists(sf):
        try:
            f = ImageFont.truetype(sf, size)
            try:
                f.set_variation_by_name(weight)
            except Exception:
                w = {"Regular": 400, "Medium": 510, "Semibold": 600,
                     "Bold": 700, "Heavy": 800, "Black": 900}.get(weight, 700)
                try:
                    f.set_variation_by_axes([w])
                except Exception:
                    pass
        except Exception:
            f = None
    if f is None:
        f = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", size)
    _FONTS[key] = f
    return f


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(3))


def rmask(size, r):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, size[0] - 1, size[1] - 1], radius=r, fill=255)
    return m


def diagonal(w, h, c0, c1):
    gw = 60
    gh = max(1, int(60 * h / w))
    g = Image.new("RGB", (gw, gh))
    px = g.load()
    for y in range(gh):
        for x in range(gw):
            t = (x / (gw - 1) + y / (gh - 1)) / 2
            px[x, y] = lerp(c0, c1, t)
    return g.resize((w, h), Image.BICUBIC)


def load_bg(name, scrim=None):
    im = Image.open(os.path.join(BG, name)).convert("RGB")
    s = max(W / im.width, H / im.height)
    im = im.resize((int(im.width * s) + 1, int(im.height * s) + 1), Image.LANCZOS)
    im = im.crop(((im.width - W) // 2, 0, (im.width - W) // 2 + W, H)).convert("RGBA")
    if scrim:
        ov = Image.new("RGBA", (W, H), scrim)
        im.alpha_composite(ov)
    return im


def drop(bg, layer, x, y, blur=46, alpha=120, dy=26):
    tmp = Image.new("RGBA", bg.size, (0, 0, 0, 0))
    tmp.paste((0, 0, 0, alpha), (x, y + dy), layer.split()[3])
    bg.alpha_composite(tmp.filter(ImageFilter.GaussianBlur(blur)))
    bg.alpha_composite(layer, (x, y))


def logo(name, size, rad=None, ring=False):
    p = os.path.join(LOGODIR, name + ".png")
    im = Image.open(p).convert("RGB").resize((size, size), Image.LANCZOS).convert("RGBA")
    r = rad if rad is not None else int(size * 0.225)
    im.putalpha(rmask((size, size), r))
    if ring:
        ImageDraw.Draw(im).rounded_rectangle([0, 0, size - 1, size - 1], radius=r,
                                             outline=(0, 0, 0, 28), width=2)
    return im


# ---------- titanium phone (whole-screen panels) ----------
def vgrad(w, h, stops):
    col = Image.new("RGB", (1, h))
    p = col.load()
    n = len(stops) - 1
    for y in range(h):
        t = y / (h - 1)
        seg = min(int(t * n), n - 1)
        p[0, y] = lerp(stops[seg], stops[seg + 1], t * n - seg)
    return col.resize((w, h))


def make_phone(shot):
    sw, sh = shot.size
    sr = round(sw * 0.085)
    rim = max(7, round(sw * 0.010))
    metal = max(14, round(sw * 0.020))
    pad = rim + metal
    btn = round(metal * 0.55)
    ow, oh = sw + pad * 2 + btn * 2, sh + pad * 2
    outer_r = sr + pad
    ox = btn
    ph = Image.new("RGBA", (ow, oh), (0, 0, 0, 0))
    bw = sw + pad * 2
    ph.paste(vgrad(bw, oh, TITAN), (ox, 0), rmask((bw, oh), outer_r))
    d = ImageDraw.Draw(ph)
    d.rounded_rectangle([ox + 1, 1, ox + bw - 2, oh - 2], radius=outer_r,
                        outline=(245, 233, 214, 150), width=2)
    d.rounded_rectangle([ox + metal, metal, ox + bw - metal, oh - metal],
                        radius=outer_r - metal, fill=(7, 7, 9, 255))

    def button(x0, y0, x1, y1):
        bw2, bh2 = int(x1 - x0), int(y1 - y0)
        g = vgrad(max(1, bw2), max(1, bh2), [(150, 132, 105), (205, 189, 164), (138, 120, 94)])
        ph.paste(g, (int(x0), int(y0)), rmask((bw2, bh2), min(bw2, bh2) // 2))

    le, re = ox + 1, ox + bw - 1
    button(le - btn, oh * 0.155, le + metal * 0.35, oh * 0.205)
    button(le - btn, oh * 0.255, le + metal * 0.35, oh * 0.345)
    button(le - btn, oh * 0.365, le + metal * 0.35, oh * 0.455)
    button(re - metal * 0.35, oh * 0.265, re + btn, oh * 0.40)
    s = shot.copy()
    s.putalpha(rmask((sw, sh), sr))
    ph.alpha_composite(s, (ox + pad, pad))
    return ph


# ---------- element cards ----------
def card_spend(w=1150):
    pad = int(w * 0.072)
    chip = int(w * 0.080)
    fbig = font(int(w * 0.122), "Bold")
    # top-down layout (snug height, no dead gaps)
    y_head = pad
    amount_base = y_head + chip + int(w * 0.125)
    sub_y = amount_base + int(w * 0.028)
    div_y = sub_y + int(w * 0.072)
    py_y = div_y + int(w * 0.040)
    h = py_y + int(w * 0.105) + pad
    c = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c.paste(diagonal(w, h, ACCENT, ACCENT_SOFT), (0, 0), rmask((w, h), int(w * 0.058)))
    d = ImageDraw.Draw(c)
    # header: credit-card glyph + label
    d.rounded_rectangle([pad, y_head, pad + chip, y_head + chip], radius=int(chip * 0.30), fill=(255, 255, 255, 55))
    d.rounded_rectangle([pad + chip * 0.20, y_head + chip * 0.30, pad + chip * 0.80, y_head + chip * 0.70],
                        radius=5, fill=(255, 255, 255, 235))
    d.rectangle([pad + chip * 0.20, y_head + chip * 0.45, pad + chip * 0.80, y_head + chip * 0.53], fill=ACCENT_SOFT)
    d.text((pad + chip + int(w * 0.028), y_head + chip * 0.5), "Monthly spend",
           font=font(int(w * 0.034), "Semibold"), fill=(255, 255, 255, 240), anchor="lm")
    pw, ph = int(w * 0.105), int(w * 0.054)
    d.rounded_rectangle([w - pad - pw, y_head + (chip - ph) // 2, w - pad, y_head + (chip - ph) // 2 + ph],
                        radius=ph // 2, fill=(255, 255, 255, 48))
    d.text((w - pad - pw / 2, y_head + chip / 2), "USD", font=font(int(w * 0.026), "Semibold"),
           fill=(255, 255, 255, 235), anchor="mm")
    # amount + /mo (shared baseline)
    d.text((pad, amount_base), "US$72.46", font=fbig, fill=(255, 255, 255, 255), anchor="ls")
    aw = d.textlength("US$72.46", font=fbig)
    d.text((pad + aw + 16, amount_base), "/mo", font=font(int(w * 0.046), "Semibold"),
           fill=(255, 255, 255, 215), anchor="ls")
    # subtitle
    d.text((pad, sub_y), "per month across your subscriptions",
           font=font(int(w * 0.031), "Medium"), fill=(255, 255, 255, 215), anchor="la")
    # divider
    d.line([(pad, div_y), (w - pad, div_y)], fill=(255, 255, 255, 50), width=2)
    # per-year (left)  +  next-renewal pill (right)
    d.text((pad, py_y), "PER YEAR", font=font(int(w * 0.025), "Semibold"), fill=(255, 255, 255, 200), anchor="la")
    d.text((pad, py_y + int(w * 0.032)), "US$869.54", font=font(int(w * 0.052), "Bold"),
           fill=(255, 255, 255, 250), anchor="la")
    rpw, rph = int(w * 0.40), int(w * 0.078)
    rpx, rpy = w - pad - rpw, py_y + int(w * 0.018)
    d.rounded_rectangle([rpx, rpy, rpx + rpw, rpy + rph], radius=rph // 2, fill=(255, 255, 255, 42))
    nl = logo("netflix", int(rph * 0.70), rad=int(rph * 0.22))
    c.alpha_composite(nl, (rpx + int(rph * 0.18), rpy + int(rph * 0.15)))
    d.text((rpx + rph, rpy + rph / 2), "Netflix · today", font=font(int(w * 0.027), "Semibold"),
           fill=(255, 255, 255, 240), anchor="lm")
    return c


def card_stat(label, value, sub, accent, glyph_bg, w=520):
    h = int(w * 0.62)
    c = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c.paste((255, 255, 255, 255), (0, 0), rmask((w, h), int(w * 0.10)))
    d = ImageDraw.Draw(c)
    pad = int(w * 0.10)
    d.text((pad, pad), label, font=font(int(w * 0.054), "Semibold"), fill=MUTED, anchor="la")
    ch = int(w * 0.14)
    d.rounded_rectangle([w - pad - ch, pad - 4, w - pad, pad - 4 + ch], radius=int(ch * 0.32), fill=glyph_bg)
    d.text((w - pad - ch / 2, pad - 4 + ch / 2), "✓" if accent == ACCENT else "›",
           font=font(int(ch * 0.6), "Bold"), fill=(255, 255, 255, 255), anchor="mm")
    d.text((pad, h - int(pad * 1.15)), value, font=font(int(w * 0.21), "Bold"), fill=INK, anchor="ls")
    d.text((pad, h - int(pad * 0.62)), sub, font=font(int(w * 0.054), "Medium"), fill=(120, 120, 130, 255), anchor="la")
    return c


def card_renewal(logo_name, name, when, when_tone, price, plan, w=940):
    h = int(w * 0.205)
    c = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c.paste((255, 255, 255, 255), (0, 0), rmask((w, h), int(h * 0.30)))
    d = ImageDraw.Draw(c)
    pad = int(h * 0.26)
    chip = h - pad * 2
    c.alpha_composite(logo(logo_name, chip, ring=True), (pad, pad))
    tx = pad + chip + int(w * 0.03)
    d.text((tx, h * 0.30), name, font=font(int(h * 0.235), "Bold"), fill=INK, anchor="lm")
    d.text((tx, h * 0.66), plan, font=font(int(h * 0.16), "Medium"), fill=MUTED, anchor="lm")
    d.text((w - pad, h * 0.30), price, font=font(int(h * 0.235), "Bold"), fill=INK, anchor="rm")
    bw = d.textlength(when, font=font(int(h * 0.15), "Semibold")) + int(w * 0.05)
    bh = int(h * 0.30)
    tone = {"danger": (DANGER, (255, 235, 238)), "warn": (WARN, (255, 240, 230)),
            "muted": (MUTED, (240, 240, 244))}[when_tone]
    d.rounded_rectangle([w - pad - bw, h * 0.66 - bh / 2, w - pad, h * 0.66 + bh / 2],
                        radius=bh // 2, fill=tone[1])
    d.text((w - pad - bw / 2, h * 0.66), when, font=font(int(h * 0.15), "Semibold"), fill=tone[0], anchor="mm")
    return c


def draw_cloud(d, x, y, s, col):
    by = y + 0.30 * s
    d.ellipse([x + 0.02 * s, by - 0.30 * s, x + 0.42 * s, by + 0.06 * s], fill=col)
    d.ellipse([x + 0.24 * s, by - 0.48 * s, x + 0.76 * s, by + 0.04 * s], fill=col)
    d.ellipse([x + 0.58 * s, by - 0.28 * s, x + 0.98 * s, by + 0.06 * s], fill=col)
    d.rounded_rectangle([x + 0.10 * s, by - 0.12 * s, x + 0.90 * s, by + 0.06 * s],
                        radius=0.08 * s, fill=col)


def check_badge(c, cx, cy, r, bg):
    d = ImageDraw.Draw(c)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=bg)
    d.line([(cx - r * 0.44, cy + r * 0.02), (cx - r * 0.10, cy + r * 0.36), (cx + r * 0.48, cy - r * 0.40)],
           fill=(255, 255, 255, 255), width=max(4, int(r * 0.26)), joint="curve")


def card_icloud(w=1060):
    h = int(w * 0.225)
    c = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c.paste((255, 255, 255, 255), (0, 0), rmask((w, h), int(h * 0.26)))
    d = ImageDraw.Draw(c)
    pad = int(h * 0.26)
    ch = h - pad * 2
    chip = Image.new("RGBA", (ch, ch), (0, 0, 0, 0))
    chip.paste(diagonal(ch, ch, ACCENT, ACCENT_SOFT), (0, 0), rmask((ch, ch), int(ch * 0.30)))
    draw_cloud(ImageDraw.Draw(chip), ch * 0.18, ch * 0.30, ch * 0.64, (255, 255, 255, 255))
    c.alpha_composite(chip, (pad, pad))
    tx = pad + ch + int(w * 0.04)
    d.text((tx, h * 0.36), "iCloud Sync", font=font(int(h * 0.30), "Bold"), fill=INK, anchor="lm")
    d.text((tx, h * 0.66), "Synced across your Apple devices",
           font=font(int(h * 0.17), "Medium"), fill=MUTED, anchor="lm")
    tw, tgh = int(w * 0.115), int(w * 0.062)
    tgx, tgy = w - pad - tw, (h - tgh) // 2
    d.rounded_rectangle([tgx, tgy, tgx + tw, tgy + tgh], radius=tgh // 2, fill=MINT)
    d.ellipse([tgx + tw - tgh + 5, tgy + 5, tgx + tw - 5, tgy + tgh - 5], fill=(255, 255, 255, 255))
    return c


def card_checklist(w=1060):
    rows = ["No account or login required", "No ads, ever",
            "No third-party tracking or analytics", "Everything is processed on-device",
            "Private sync through your own iCloud"]
    pad = int(w * 0.062)
    rowh = int(w * 0.118)
    h = pad * 2 + rowh * len(rows)
    c = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    c.paste((255, 255, 255, 255), (0, 0), rmask((w, h), int(w * 0.05)))
    d = ImageDraw.Draw(c)
    r = int(rowh * 0.26)
    for i, txt in enumerate(rows):
        cy = pad + rowh * i + rowh // 2
        if i:
            d.line([(pad, pad + rowh * i), (w - pad, pad + rowh * i)], fill=(0, 0, 0, 14), width=2)
        check_badge(c, pad + r, cy, r, MINT)
        d.text((pad + r * 2 + int(w * 0.03), cy), txt, font=font(int(rowh * 0.30), "Semibold"),
               fill=INK, anchor="lm")
    return c


# ---------- headline ----------
def headline(bg, lines, sub, color, subcolor, shadow=None):
    d = ImageDraw.Draw(bg)
    y = 138
    hf = font(106, "Black")
    for ln in lines:
        if shadow:
            d.text((W / 2 + 2, y + 3), ln, font=hf, fill=shadow, anchor="ma")
        d.text((W / 2, y), ln, font=hf, fill=color, anchor="ma")
        y += 122
    y += 14
    sf = font(44, "Semibold")
    for ln in sub:
        d.text((W / 2, y), ln, font=sf, fill=subcolor, anchor="ma")
        y += 62
    return y


# ---------- panel builders ----------
def panel_phone(out, shot_name, bgname, theme, lines, sub):
    scrim = (0, 0, 0, 40) if theme == "dark" else (255, 255, 255, 18)
    bg = load_bg(bgname, scrim)
    col = (255, 255, 255, 255) if theme == "dark" else INK + (255,)
    subc = (255, 255, 255, 205) if theme == "dark" else (90, 90, 100, 255)
    sh = (0, 0, 0, 70) if theme == "dark" else (0, 0, 0, 22)
    headline(bg, lines, sub, col, subc, sh)
    shot = Image.open(os.path.join(SRC, shot_name)).convert("RGB")
    scale = 1040 / shot.width
    shot = shot.resize((1040, round(shot.height * scale)), Image.LANCZOS)
    ph = make_phone(shot)
    drop(bg, ph, (W - ph.width) // 2, 600, blur=60, alpha=135, dy=40)
    bg.convert("RGB").save(os.path.join(OUT, out))
    print("wrote", out)


def panel_spend(out):
    bg = load_bg("dark.png", (0, 0, 0, 30))
    headline(bg, ["See exactly", "what you spend"], ["Monthly and yearly totals,", "always in view"],
             (255, 255, 255, 255), (255, 255, 255, 205), (0, 0, 0, 70))
    spend = card_spend(1150)
    sy = 860
    drop(bg, spend, (W - spend.width) // 2, sy, blur=72, alpha=155, dy=44)
    a = card_stat("ACTIVE", "6", "subscriptions", ACCENT, (0x5B, 0x6C, 0xFF, 255), 551)
    u = card_stat("UPCOMING", "3", "this week", WARN, (0xFF, 0x8A, 0x4C, 255), 551)
    gap = 48
    total = a.width + u.width + gap
    sx = (W - total) // 2
    sy2 = sy + spend.height + 50
    drop(bg, a, sx, sy2, blur=50, alpha=120, dy=28)
    drop(bg, u, sx + a.width + gap, sy2, blur=50, alpha=120, dy=28)
    bg.convert("RGB").save(os.path.join(OUT, out))
    print("wrote", out)


def panel_renewals(out):
    bg = load_bg("light.png", (255, 255, 255, 10))
    headline(bg, ["Never miss", "a renewal"], ["Reminders land before", "every charge hits"],
             INK + (255,), (90, 90, 100, 255), (0, 0, 0, 18))
    cards = [
        card_renewal("netflix", "Netflix", "Today", "danger", "US$15.49", "Monthly · renews today"),
        card_renewal("spotify", "Spotify", "3 days", "warn", "US$11.99", "Monthly · 26 Jun"),
        card_renewal("chatgpt", "ChatGPT", "in 5 days", "muted", "US$20.00", "Monthly · 29 Jun"),
        card_renewal("notion", "Notion", "1 week", "muted", "US$10.00", "Monthly · 1 Jul"),
    ]
    y = 800
    offs = [60, -40, 50, -30]
    for c, ox in zip(cards, offs):
        drop(bg, c, (W - c.width) // 2 + ox, y, blur=44, alpha=70, dy=22)
        y += c.height + 60
    bg.convert("RGB").save(os.path.join(OUT, out))
    print("wrote", out)


def panel_logos(out):
    bg = load_bg("light.png", (255, 255, 255, 6))
    headline(bg, ["3,000+ services,", "real logos"], ["From streaming and music", "to AI tools and more"],
             INK + (255,), (90, 90, 100, 255), (0, 0, 0, 18))
    names = ["netflix", "spotify", "applemusic", "chatgpt", "youtube",
             "notion", "dropbox", "adobe", "disney-plus", "amazon-prime",
             "icloud", "hbomax"]
    cols, size, gap = 3, 300, 56
    grid_w = cols * size + (cols - 1) * gap
    x0 = (W - grid_w) // 2
    y0 = 880
    for i, n in enumerate(names):
        r, cidx = divmod(i, cols)
        try:
            chip = logo(n, size, rad=int(size * 0.24), ring=True)
        except Exception:
            continue
        x = x0 + cidx * (size + gap) + (28 if r % 2 else -28)
        y = y0 + r * (size + gap)
        drop(bg, chip, x, y, blur=40, alpha=60, dy=20)
    bg.convert("RGB").save(os.path.join(OUT, out))
    print("wrote", out)


def panel_private(out):
    bg = load_bg("dark.png", (0, 0, 0, 25))
    headline(bg, ["Private", "by design"], ["No account. No tracking.", "Synced through your iCloud."],
             (255, 255, 255, 255), (255, 255, 255, 205), (0, 0, 0, 70))
    ic = card_icloud(1060)
    cl = card_checklist(1060)
    x = (W - ic.width) // 2
    y = 720
    drop(bg, ic, x, y, blur=60, alpha=150, dy=38)
    drop(bg, cl, x, y + ic.height + 58, blur=58, alpha=130, dy=34)
    bg.convert("RGB").save(os.path.join(OUT, out))
    print("wrote", out)


def export_upload():
    """App Store Connect rejects 1320x2868 in the 6.5"/6.7" slot. Emit a
    1284x2778 set (accepted size) by scaling to width and centre-trimming a
    few px of background — no distortion."""
    up = os.path.join(ROOT, "AppStore", "upload")
    os.makedirs(up, exist_ok=True)
    TW, TH = 1284, 2778
    for f in sorted(os.listdir(OUT)):
        if not f.endswith(".png"):
            continue
        im = Image.open(os.path.join(OUT, f)).convert("RGB")
        s = TW / im.width
        im = im.resize((TW, round(im.height * s)), Image.LANCZOS)
        top = (im.height - TH) // 2
        im = im.crop((0, top, TW, top + TH))
        im.save(os.path.join(up, f.replace("-6.9", "")))
    print("upload set ->", up, f"({TW}x{TH})")


def main():
    panel_phone("01-overview-6.9.png", "01-home-6.9.png", "dark.png", "dark",
                ["All your subscriptions,", "in one place"],
                ["Everything you pay for,", "at a single glance"])
    panel_phone("02-add-6.9.png", "02-catalog-6.9.png", "light.png", "light",
                ["Add subscriptions", "in seconds"],
                ["Pick from popular services", "and save in a few taps"])
    panel_spend("03-spend-6.9.png")
    panel_renewals("04-renewals-6.9.png")
    panel_logos("05-logos-6.9.png")
    panel_private("06-private-6.9.png")
    export_upload()


if __name__ == "__main__":
    main()
