#!/usr/bin/env python3
"""The itch.io cover (630 x 500, and 1260 x 1000 for sharp screens) from an in-game frame.

press/cover_source.png is a frame of the Thornwood's clearing: the hero under the moon, the
bonfire's spear to the right. The moon is painted out with the night sky beside it, the frame
is lifted a little so the hero reads at thumbnail size, cropped to 63:50 around him, and the
title is set over him in the logo's lettering (tools/ui/make_logo.py: Tiny5 on its own pixel
grid, NIGHT in bone, GRAVE in ember), without the headstone, scaled by whole steps.

    python3 tools/ui/make_cover.py
"""
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
from make_logo import BONE, BONE_SHADE, EMBER_BOTTOM, EMBER_TOP, lerp, stamp, text_mask  # noqa: E402

ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
SOURCE = os.path.join(ROOT, "press", "cover_source.png")
OUT = os.path.join(ROOT, "press", "cover.png")
OUT_2X = os.path.join(ROOT, "press", "cover@2x.png")
SIZE = (630, 500)
# In the source frame: the moon's glow, and the hero's middle (the crop centres on him).
MOON = (977, 221, 175)
HERO_X = 1000


def paint_out_moon(frame: np.ndarray) -> np.ndarray:
    """Covers the moon's glow with the sky a little to its left, blended in over a soft edge."""
    cx, cy, r = MOON
    out = frame.copy()
    shift = 2 * r + 60
    h, w, _ = frame.shape
    ys, xs = np.mgrid[0:h, 0:w]
    d = np.sqrt((xs - cx) ** 2 + (ys - cy) ** 2)
    alpha = np.clip((r * 1.25 - d) / (r * 0.35), 0.0, 1.0)[..., None]
    patch = np.roll(frame, shift, axis=1)
    # The patch's own brightness is matched to the sky around the glow's rim.
    ring = (d > r * 1.3) & (d < r * 1.6)
    gain = frame[ring].mean(axis=0) / np.maximum(patch[ring].mean(axis=0), 1e-3)
    out = out * (1 - alpha) + np.clip(patch * gain, 0, 255) * alpha
    return out


def lift(frame: np.ndarray) -> np.ndarray:
    """A gentle lift of the darks and a touch of contrast: the hero stands clear of the night."""
    x = frame / 255.0
    x = x ** 0.72
    x = np.clip((x - 0.5) * 1.1 + 0.5 + 0.015, 0.0, 1.0)
    return x * 255.0


def title(scale: int) -> Image.Image:
    """NIGHT over GRAVE, the logo's lettering alone, at one logo pixel per `scale` pixels."""
    night = text_mask("NIGHT", 2)
    grave = text_mask("GRAVE", 3)
    w = max(night.size[0], grave.size[0]) + 4
    h = night.size[1] + grave.size[1] + 10
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    stamp(img, night, ((w - night.size[0]) // 2, 1), lambda y, hh: BONE if y < hh - 2 else BONE_SHADE)
    stamp(img, grave, ((w - grave.size[0]) // 2, night.size[1] + 5),
          lambda y, hh: lerp(EMBER_TOP, EMBER_BOTTOM, y / max(1, hh - 1)))
    return img.resize((w * scale, h * scale), Image.NEAREST)


def cover(frame: Image.Image, size: tuple, scale: int) -> Image.Image:
    fw, fh = frame.size
    crop_w = round(fh * size[0] / size[1])
    left = int(np.clip(HERO_X - crop_w / 2, 0, fw - crop_w))
    img = frame.crop((left, 0, left + crop_w, fh)).resize(size, Image.LANCZOS)
    words = title(scale)
    # Centred over the hero, where the moon was.
    hero = (HERO_X - left) * size[0] / crop_w
    at = (int(round(hero - words.size[0] / 2)), int(size[1] * 0.17))
    # A faint dark breath behind the words so the ember reads on the sky.
    glow = Image.new("RGBA", words.size, (0, 0, 0, 0))
    glow.putalpha(words.getchannel("A").point(lambda v: 110 if v else 0))
    glow = glow.filter(ImageFilter.GaussianBlur(6 * scale // 4))
    img = img.convert("RGBA")
    img.alpha_composite(glow, at)
    img.alpha_composite(words, at)
    return img.convert("RGB")


def main() -> None:
    frame = np.asarray(Image.open(SOURCE).convert("RGB")).astype(np.float64)
    frame = lift(paint_out_moon(frame))
    frame = Image.fromarray(frame.round().astype(np.uint8))
    cover(frame, SIZE, 4).save(OUT)
    cover(frame, (SIZE[0] * 2, SIZE[1] * 2), 8).save(OUT_2X)
    print("wrote", os.path.relpath(OUT, ROOT), "and", os.path.relpath(OUT_2X, ROOT))


if __name__ == "__main__":
    main()
