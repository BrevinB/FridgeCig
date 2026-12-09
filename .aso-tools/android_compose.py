#!/usr/bin/env python3
"""Google Play store assets for FridgeCig Android.

Builds, from emulator captures in screenshots-android/raw/:
  final/0N-*.png      phone screenshots, 1440x2560 (9:16)
  final/feature-graphic.png   1024x500
  final/icon-512.png  512x512 store icon (matches the white adaptive launcher icon)

Same look as the iOS set (Diet Coke red, heavy white headline, the hero card
"breaking out" of the phone) but with an Android phone frame, drawn here so it
is exact and repeatable. Headline font is Inter Black (OFL, fonts/): SF Pro's
licence covers Apple platforms only.

Captures come from a debug build seeded with
  adb shell am broadcast -a co.brevinb.fridgecig.debug.SEED_SCREENSHOTS -p co.brevinb.fridgecig
in dark mode with System UI demo mode (9:41, full battery).

Run from the repo root:  .venv-aso/bin/python .aso-tools/android_compose.py
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
RAW = ROOT / "screenshots-android" / "raw"
OUT = ROOT / "screenshots-android" / "final"
FONT = str(Path(__file__).resolve().parent / "fonts" / "Inter-Black.ttf")

RED = (227, 29, 43)
DEEP_RED = (184, 15, 31)
W, H = 1440, 2560

# (file, big word, rest of headline, hero card box in capture px or None, card corner radius)
SHOTS = [
    ("01-track-your-streak", "home.png", "TRACK", "YOUR DIET COKE STREAK", (42, 352, 1038, 1087), 64),
    ("02-badges", "badges.png", "UNLOCK", "80+ HILARIOUS BADGES", (42, 331, 1038, 659), 64),
    ("03-state-cans", "states.png", "COLLECT", "EVERY STATE CAN", None, 0),
    ("04-stats", "stats.png", "SEE", "YOUR DIET COKE STATS", (42, 352, 1038, 669), 64),
    ("05-history", "history.png", "LOG", "EVERY DIET COKE", (42, 352, 1038, 995), 64),
]


def font(size):
    return ImageFont.truetype(FONT, size)


def fit(draw, text, max_w, start, minimum):
    size = start
    while size > minimum and draw.textlength(text, font=font(size)) > max_w:
        size -= 4
    return font(size)


def wrap(draw, text, f, max_w):
    lines, cur = [], ""
    for word in text.split():
        test = f"{cur} {word}".strip()
        if draw.textlength(test, font=f) <= max_w:
            cur = test
        else:
            lines.append(cur)
            cur = word
    lines.append(cur)
    return lines


def background(w, h):
    """Flat brand red with a soft lighter centre so it doesn't read as a block of paint."""
    bg = Image.new("RGB", (w, h), RED)
    glow = Image.new("L", (w, h), 0)
    ImageDraw.Draw(glow).ellipse((-w * 0.2, h * 0.05, w * 1.2, h * 0.75), fill=60)
    glow = glow.filter(ImageFilter.GaussianBlur(w // 4))
    bg.paste(Image.new("RGB", (w, h), (240, 60, 70)), mask=glow)
    edge = Image.new("L", (w, h), 0)
    ImageDraw.Draw(edge).rectangle((0, int(h * 0.8), w, h), fill=90)
    edge = edge.filter(ImageFilter.GaussianBlur(h // 10))
    bg.paste(Image.new("RGB", (w, h), DEEP_RED), mask=edge)
    return bg


def rounded_mask(size, radius):
    m = Image.new("L", size, 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, size[0] - 1, size[1] - 1), radius, fill=255)
    return m


def shadow(canvas, box, radius, blur, opacity, offset=(0, 30)):
    layer = Image.new("L", canvas.size, 0)
    x0, y0, x1, y1 = box
    ImageDraw.Draw(layer).rounded_rectangle(
        (x0 + offset[0], y0 + offset[1], x1 + offset[0], y1 + offset[1]), radius, fill=opacity)
    layer = layer.filter(ImageFilter.GaussianBlur(blur))
    canvas.paste(Image.new("RGB", canvas.size, (40, 0, 5)), mask=layer)


def phone(canvas, shot, left, top, screen_w):
    """Generic modern Android phone: thin black bezel, metal rim, punch-hole camera.
    Returns the scale from capture px to canvas px and the screen origin."""
    s = screen_w / shot.width
    screen_h = round(shot.height * s)
    bezel = round(screen_w * 0.028)
    rim = round(screen_w * 0.008)
    r_screen = round(screen_w * 0.095)
    outer = (left - bezel - rim, top - bezel - rim, left + screen_w + bezel + rim, top + screen_h + bezel + rim)

    shadow(canvas, outer, r_screen + bezel, 50, 150, (0, 40))
    d = ImageDraw.Draw(canvas)
    d.rounded_rectangle(outer, r_screen + bezel + rim, fill=(58, 58, 64))            # metal rim
    d.rounded_rectangle((outer[0] + rim // 2, outer[1] + rim // 2, outer[2] - rim // 2, outer[3] - rim // 2),
                        r_screen + bezel + rim // 2, fill=(96, 96, 104))   # rim highlight
    d.rounded_rectangle((outer[0] + rim, outer[1] + rim, outer[2] - rim, outer[3] - rim),
                        r_screen + bezel, fill=(8, 8, 10))                             # bezel
    # side buttons (right edge): power + volume
    bx = outer[2] - 2
    d.rounded_rectangle((bx, top + screen_h * 0.17, bx + rim + 6, top + screen_h * 0.23), 6, fill=(70, 70, 76))
    d.rounded_rectangle((bx, top + screen_h * 0.27, bx + rim + 6, top + screen_h * 0.38), 6, fill=(70, 70, 76))

    scr = shot.convert("RGB").resize((screen_w, screen_h), Image.LANCZOS)
    canvas.paste(scr, (left, top), rounded_mask(scr.size, r_screen))
    # punch-hole camera, centred in the status bar
    cam_r = round(screen_w * 0.022)
    cx, cy = left + screen_w // 2, top + round(70 * s)
    d.ellipse((cx - cam_r, cy - cam_r, cx + cam_r, cy + cam_r), fill=(4, 4, 6))
    d.ellipse((cx - cam_r * 0.45, cy - cam_r * 0.45, cx + cam_r * 0.1, cy + cam_r * 0.1), fill=(22, 26, 40))
    return s


def breakout(canvas, shot, box, radius, s, left, top, grow=1.1):
    """Lift a card out of the screen: same centre, bigger, with a drop shadow."""
    card = shot.convert("RGB").crop(box)
    w = round(card.width * s * grow)
    h = round(card.height * s * grow)
    card = card.resize((w, h), Image.LANCZOS)
    cx = left + (box[0] + box[2]) / 2 * s
    cy = top + (box[1] + box[3]) / 2 * s
    x0, y0 = round(cx - w / 2), round(cy - h / 2)
    r = round(radius * s * grow)
    shadow(canvas, (x0, y0, x0 + w, y0 + h), r, 45, 170, (0, 36))
    canvas.paste(card, (x0, y0), rounded_mask(card.size, r))


def headline(canvas, big, rest, top=150):
    d = ImageDraw.Draw(canvas)
    max_w = W - 220
    f_big = fit(d, big, max_w, 300, 120)
    f_rest = fit(d, max(rest.split(), key=len), max_w, 128, 70)
    y = top
    bw = d.textlength(big, font=f_big)
    d.text(((W - bw) / 2, y), big, font=f_big, fill="white")
    asc, desc = f_big.getmetrics()
    y += asc + 10
    for line in wrap(d, rest, f_rest, max_w):
        lw = d.textlength(line, font=f_rest)
        d.text(((W - lw) / 2, y), line, font=f_rest, fill="white")
        y += f_rest.getmetrics()[0] + 14
    return y


def screenshot(name, raw, big, rest, box, radius):
    shot = Image.open(RAW / raw)
    canvas = background(W, H)
    # Phone sits at the same height on every shot; the headline is centred in the space above it.
    top = 860
    text_h = headline(Image.new("RGB", (W, H)), big, rest, top=0)
    headline(canvas, big, rest, top=max(110, (top - text_h) // 2 - 20))
    screen_w = 1080
    left = (W - screen_w) // 2
    s = phone(canvas, shot, left, top, screen_w)
    if box:
        breakout(canvas, shot, box, radius, s, left, top)
    canvas.save(OUT / f"{name}.png", optimize=True)
    return canvas


def icon():
    """Store icon = the launcher icon: the pack on white. Play applies its own rounded mask."""
    pack = Image.open(ROOT / "DietCokeTracker/Assets.xcassets/AppIconImage.imageset/app-icon.png").convert("RGBA")
    pack = pack.crop(pack.getbbox())
    target_h = round(512 * 0.80)
    pack = pack.resize((round(pack.width * target_h / pack.height), target_h), Image.LANCZOS)
    out = Image.new("RGBA", (512, 512), (255, 255, 255, 255))
    out.alpha_composite(pack, ((512 - pack.width) // 2, (512 - pack.height) // 2))
    out.save(OUT / "icon-512.png", optimize=True)
    return pack


def feature_graphic():
    fw, fh = 1024, 500
    canvas = background(fw, fh)
    d = ImageDraw.Draw(canvas)
    # phone peeking in from the right, top of the Today screen
    shot = Image.open(RAW / "home.png")
    phone(canvas, shot, 700, 60, 300)
    # pack + wordmark on the left
    pack = Image.open(ROOT / "DietCokeTracker/Assets.xcassets/AppIconImage.imageset/app-icon.png").convert("RGBA")
    pack = pack.crop(pack.getbbox())
    ph = 250
    pack = pack.resize((round(pack.width * ph / pack.height), ph), Image.LANCZOS)
    glow = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(glow).ellipse((40, 90, 40 + pack.width + 60, 90 + ph + 60), fill=110)
    glow = glow.filter(ImageFilter.GaussianBlur(40))
    canvas.paste(Image.new("RGB", canvas.size, (255, 235, 235)), mask=glow)
    canvas_rgba = canvas.convert("RGBA")
    canvas_rgba.alpha_composite(pack, (70, (fh - ph) // 2))
    canvas = canvas_rgba.convert("RGB")
    d = ImageDraw.Draw(canvas)
    tx = 70 + pack.width + 40
    d.text((tx, 150), "FridgeCig", font=font(70), fill="white")
    sub = font(31)
    for i, line in enumerate(["TRACK YOUR", "DIET COKE STREAK"]):
        d.text((tx, 260 + i * 44), line, font=sub, fill=(255, 225, 228))
    canvas.save(OUT / "feature-graphic.png", optimize=True)


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for spec in SHOTS:
        screenshot(*spec)
    icon()
    feature_graphic()
    for p in sorted(OUT.glob("*.png")):
        print(p.relative_to(ROOT), Image.open(p).size)


if __name__ == "__main__":
    main()
