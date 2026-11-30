#!/usr/bin/env python3
"""The title logo, NIGHT GRAVE, as pixel art on one grid (docs/story.md, "Title").

Drawn at one logo pixel per image pixel and scaled in the game by whole steps only, so every
block stays square. The lettering is Tiny5 (assets/fonts/tiny5.ttf) at its own 8 px grid:
NIGHT at 2x, GRAVE at 3x. Behind them a leaning headstone with a carved cross and a
crack, a crescent moon, a strip of ground with grass, and a few embers.

    python3 tools/ui/make_logo.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
FONT = os.path.join(ROOT, "assets", "fonts", "tiny5.ttf")
OUT = os.path.join(ROOT, "assets", "ui", "logo.png")

W, H = 104, 78
BONE = (232, 226, 208, 255)
BONE_SHADE = (170, 160, 150, 255)
INK = (10, 8, 14, 255)
STONE = (30, 26, 38, 255)
STONE_LIT = (58, 51, 72, 255)
STONE_EDGE = (86, 76, 104, 255)
MOON = (226, 220, 196, 255)
EMBER_TOP = (244, 180, 92, 255)
EMBER_BOTTOM = (150, 46, 30, 255)
GRASS = (44, 52, 40, 255)


def text_mask(word: str, scale: int) -> Image.Image:
    """The word at the font's 8 px grid, each font pixel `scale` logo pixels."""
    font = ImageFont.truetype(FONT, 8)
    mask = Image.new("L", (8 * len(word), 10), 0)
    ImageDraw.Draw(mask).text((0, 0), word, fill=255, font=font)
    mask = mask.point(lambda v: 255 if v > 127 else 0)
    mask = mask.crop(mask.getbbox())
    return mask.resize((mask.size[0] * scale, mask.size[1] * scale), Image.NEAREST)


def stamp(img: Image.Image, mask: Image.Image, at: tuple, fill_rows) -> None:
    """Paints the mask with a 1 px ink outline and a drop shadow, its rows coloured by fill_rows."""
    x0, y0 = at
    px = img.load()
    m = mask.load()
    w, h = mask.size
    on = lambda x, y: 0 <= x < w and 0 <= y < h and m[x, y] > 0
    # Shadow one pixel down and right, then the outline, then the letters.
    for y in range(-1, h + 2):
        for x in range(-1, w + 2):
            if on(x - 1, y - 1) and not on(x, y):
                px[x0 + x, y0 + y] = INK
    for y in range(-1, h + 1):
        for x in range(-1, w + 1):
            if not on(x, y) and any(on(x + dx, y + dy) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1))):
                px[x0 + x, y0 + y] = INK
    for y in range(h):
        for x in range(w):
            if on(x, y):
                px[x0 + x, y0 + y] = fill_rows(y, h)


def lerp(a, b, t):
    return tuple(int(round(a[i] + (b[i] - a[i]) * t)) for i in range(4))


def main() -> None:
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    px = img.load()
    # Moon: a crescent up and to the right.
    cx, cy, r = 80, 10, 7
    for y in range(cy - r, cy + r + 1):
        for x in range(cx - r, cx + r + 1):
            inside = (x - cx) ** 2 + (y - cy) ** 2 <= r * r
            bite = (x - cx + 4) ** 2 + (y - cy + 2) ** 2 <= (r - 1) ** 2
            if inside and not bite:
                px[x, y] = MOON
    # Headstone: a round-topped slab, leaning a pixel per eight rows.
    top, bottom, left, right = 8, 66, 30, 72
    radius = (right - left) // 2
    for y in range(top, bottom):
        lean = (bottom - y) // 8
        for x in range(left, right):
            ox = x + lean
            if y < top + radius:
                dx = x - (left + radius - 0.5)
                dy = y - (top + radius)
                if dx * dx + dy * dy > radius * radius:
                    continue
            edge = x in (left, right - 1) or y == top or (y < top + radius and (x - (left + radius - 0.5)) ** 2 + (y + 1 - (top + radius)) ** 2 > radius * radius)
            lit = x < left + 3
            px[ox, y] = STONE_EDGE if edge else (STONE_LIT if lit else STONE)
    # Its whole outline catches the light (the round top as well as the sides).
    stone = {(x, y) for y in range(H) for x in range(W) if px[x, y] in (STONE, STONE_LIT, STONE_EDGE)}
    for (x, y) in stone:
        if any((x + dx, y + dy) not in stone and 0 <= y + dy < 66 for dx, dy in ((1, 0), (-1, 0), (0, -1))):
            px[x, y] = STONE_EDGE
    # Carved cross near the top.
    cx = (left + right) // 2 + (bottom - 20) // 8
    for y in range(14, 27):
        px[cx, y] = INK
        px[cx + 1, y] = INK
    for x in range(cx - 4, cx + 6):
        px[x, 18] = INK
        px[x, 19] = INK
    # A crack running down from the right shoulder.
    for i, (x, y) in enumerate([(68, 52), (67, 53), (67, 54), (66, 55), (66, 56), (65, 57), (66, 58), (66, 59), (65, 60), (65, 61)]):
        px[x + (bottom - y) // 8 - 5, y] = INK
    # Ground: dark earth with tufts of grass.
    for x in range(10, 96):
        for y in range(66, 70):
            px[x, y] = INK if y > 66 else STONE
    for x in (14, 15, 22, 27, 28, 75, 81, 82, 88):
        px[x, 65] = GRASS
        px[x, 64] = GRASS if x % 2 == 0 else (0, 0, 0, 0)
    # Words.
    night = text_mask("NIGHT", 2)
    stamp(img, night, ((W - night.size[0]) // 2, 30), lambda y, h: BONE if y < h - 2 else BONE_SHADE)
    grave = text_mask("GRAVE", 3)
    stamp(img, grave, ((W - grave.size[0]) // 2, 44), lambda y, h: lerp(EMBER_TOP, EMBER_BOTTOM, y / max(1, h - 1)))
    # Embers rising off the word.
    for x, y in ((24, 38), (79, 35), (85, 28), (18, 31), (60, 4)):
        px[x, y] = EMBER_TOP
    img.save(OUT)
    print("wrote", os.path.relpath(OUT, ROOT), img.size)


if __name__ == "__main__":
    main()
