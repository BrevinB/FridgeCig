#!/usr/bin/env python3
"""App Store iPhone screenshots for FridgeCig, 1290x2796 (6.7"/6.9" slot).

Same look as the original red set, composed in code so text and app UI stay exact.
Captures come from the insta-scheduler capture rig (dark mode, 9:41).

Run from the repo root:  .venv-aso/bin/python .aso-tools/ios_compose.py
"""
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
CAPS = ROOT / "screenshots/marketing/captures"
OUT = ROOT / "screenshots/final-2.6.1"
FONT = "/Library/Fonts/SF-Pro-Display-Black.otf"
RED = (227, 29, 43)
W, H = 1290, 2796
SCREEN_W, TOP = 1000, 760

# (file, capture, big word, rest, breakout box in capture px or None, corner radius)
SHOTS = [
    ("01-friends", "latest/dark-leaderboard.png", "COMPETE", "WITH FRIENDS", (48, 1123, 1158, 1926), 66),
    ("02-badges", "latest/dark-badges.png", "UNLOCK", "90+ HILARIOUS BADGES", (48, 554, 1158, 1093), 66),
    ("03-wrapped", "wrapped-2026/summary.png", "SHARE", "YOUR YEAR IN\nDIET COKE", None, 0),
    ("04-streak", "dark/today.png", "TRACK", "YOUR DIET COKE STREAK", (48, 919, 1158, 1757), 66),
    ("05-global-feed", "dark/global.png", "SEE", "WHAT EVERYONE'S SIPPING", None, 0),
]


def font(size):
    return ImageFont.truetype(FONT, size)


def wrap(d, text, f, max_w):
    lines, cur = [], ""
    for word in text.split():
        test = f"{cur} {word}".strip()
        if d.textlength(test, font=f) <= max_w:
            cur = test
        else:
            lines.append(cur)
            cur = word
    return lines + [cur]


def headline(canvas, big, rest):
    d = ImageDraw.Draw(canvas)
    size = 256
    while d.textlength(big, font=font(size)) > W * 0.88:
        size -= 4
    f_big, f_rest = font(size), font(112)
    d.text((W / 2, 330), big, font=f_big, fill="white", anchor="ms")
    for i, line in enumerate(l for part in rest.split("\n") for l in wrap(d, part, f_rest, W * 0.88)):
        d.text((W / 2, 470 + i * 118), line, font=f_rest, fill="white", anchor="ms")


def rounded(size, radius):
    big = Image.new("L", (size[0] * 2, size[1] * 2), 0)
    ImageDraw.Draw(big).rounded_rectangle((0, 0, size[0] * 2 - 1, size[1] * 2 - 1), radius * 2, fill=255)
    return big.resize(size, Image.LANCZOS)


def block(canvas, box, radius, colour):
    x0, y0, x1, y1 = box
    canvas.paste(Image.new("RGB", (x1 - x0, y1 - y0), colour), (x0, y0), rounded((x1 - x0, y1 - y0), radius))


def shadow(canvas, box, radius, blur, opacity, dy):
    m = Image.new("L", canvas.size, 0)
    ImageDraw.Draw(m).rounded_rectangle((box[0], box[1] + dy, box[2], box[3] + dy), radius, fill=opacity)
    canvas.paste(Image.new("RGB", canvas.size, (30, 0, 4)), mask=m.filter(ImageFilter.GaussianBlur(blur)))


def compose(name, cap, big, rest, box, radius):
    shot = Image.open(CAPS / cap).convert("RGB")
    s = SCREEN_W / shot.width
    left, sh = (W - SCREEN_W) // 2, round(shot.height * s)
    canvas = Image.new("RGB", (W, H), RED)
    headline(canvas, big, rest)

    outer = (left - 28, TOP - 28, left + SCREEN_W + 28, TOP + sh + 28)
    shadow(canvas, outer, 150, 45, 130, 25)
    for y, h in ((330, 70), (450, 130), (610, 130)):                      # left buttons
        block(canvas, (outer[0] - 6, TOP + y, outer[0] + 10, TOP + y + h), 5, (70, 70, 76))
    block(canvas, (outer[2] - 10, TOP + 500, outer[2] + 6, TOP + 700), 5, (70, 70, 76))
    block(canvas, outer, 152, (112, 112, 120))                             # titanium rim
    block(canvas, tuple(v + d for v, d in zip(outer, (4, 4, -4, -4))), 148, (62, 62, 68))
    block(canvas, tuple(v + d for v, d in zip(outer, (9, 9, -9, -9))), 143, (5, 5, 7))
    screen = shot.resize((SCREEN_W, sh), Image.LANCZOS)
    canvas.paste(screen, (left, TOP), rounded(screen.size, 126))
    iw, ih = round(376 * s), round(112 * s)                               # Dynamic Island
    ix, iy = W // 2 - iw // 2, TOP + round(42 * s)
    block(canvas, (ix, iy, ix + iw, iy + ih), ih // 2, (0, 0, 0))

    if box:
        card = shot.crop(box)
        w = 1196
        h = round(card.height * w / card.width)
        card = card.resize((w, h), Image.LANCZOS)
        x, cy = (W - w) // 2, TOP + (box[1] + box[3]) / 2 * s
        y, r = round(cy - h / 2), round(radius * w / (box[2] - box[0]))
        shadow(canvas, (x, y, x + w, y + h), r, 40, 190, 30)
        canvas.paste(card, (x, y), rounded(card.size, r))
    canvas.save(OUT / f"{name}.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    only = sys.argv[1:]                       # optional: names to rebuild
    for spec in SHOTS:
        if only and spec[0] not in only:
            continue
        compose(*spec)
        print(spec[0])
