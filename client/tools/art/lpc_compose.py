"""Shared helpers for the art build scripts in this folder.

Layers come from the Universal LPC Spritesheet Character Generator
(https://github.com/liberatedpixelcup/Universal-LPC-Spritesheet-Character-Generator),
one PNG per animation, and are downloaded into $LPC_CACHE (default
/tmp/lpcgen) on first use. compose() stacks layers by zPos and lays the
animations out in the classic 832x1344 LPC sheet the client slices:

    rows 0-3   spellcast  7 frames   (up, left, down, right)
    rows 4-7   thrust     8 frames
    rows 8-11  walk       9 frames
    rows 12-15 slash      6 frames
    rows 16-19 shoot     13 frames
    row  20    hurt       6 frames

Every layer used by the build scripts is licensed CC-BY-SA 3.0, CC-BY or
CC0 (see the credits table in each build script and art/CREDITS.md).
"""

import os
import urllib.error
import urllib.parse
import urllib.request

import numpy as np
from PIL import Image

RAW = "https://raw.githubusercontent.com/liberatedpixelcup/Universal-LPC-Spritesheet-Character-Generator/master/spritesheets/"
CACHE = os.environ.get("LPC_CACHE", "/tmp/lpcgen")
CELL = 64
ANIMS = {"spellcast": (0, 7), "thrust": (4, 8), "walk": (8, 9), "slash": (12, 6), "shoot": (16, 13), "hurt": (20, 6)}
SHEET_W, SHEET_H = 13 * CELL, 21 * CELL

_missing = set()


def fetch(path):
    """Local path of spritesheets/<path>, or None when the file does not exist."""
    dst = os.path.join(CACHE, "spritesheets", path)
    if os.path.exists(dst):
        return dst
    if path in _missing:
        return None
    os.makedirs(os.path.dirname(dst), exist_ok=True)
    try:
        urllib.request.urlretrieve(RAW + urllib.parse.quote(path), dst)
    except urllib.error.HTTPError as e:
        if e.code == 404:
            _missing.add(path)
            return None
        raise
    return dst


def layer_image(folder, anim, variant=None):
    """One animation of one layer: <folder><anim>.png or <folder><anim>/<variant>.png."""
    for p in [folder + anim + ".png"] + ([folder + anim + "/" + variant + ".png"] if variant else []):
        local = fetch(p)
        if local:
            return Image.open(local).convert("RGBA")
    return None


def _rgb_to_hsv(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    mx, mn = rgb.max(-1), rgb.min(-1)
    d = mx - mn
    safe = np.where(d == 0, 1, d)
    h = np.where(mx == r, ((g - b) / safe) % 6, 0.0)
    h = np.where(mx == g, (b - r) / safe + 2, h)
    h = np.where(mx == b, (r - g) / safe + 4, h)
    h = np.where(d == 0, 0, h) / 6.0
    s = np.where(mx == 0, 0, d / np.where(mx == 0, 1, mx))
    return np.stack([h, s, mx], -1)


def _hsv_to_rgb(hsv):
    h, s, v = hsv[..., 0] * 6.0, hsv[..., 1], hsv[..., 2]
    i = np.floor(h).astype(int) % 6
    f = h - np.floor(h)
    p, q, t = v * (1 - s), v * (1 - s * f), v * (1 - s * (1 - f))
    out = np.zeros(hsv.shape)
    for k, c in enumerate(((v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q))):
        out = np.where((i == k)[..., None], np.stack(c, -1), out)
    return out


def recolor(img, hue=0.0, sat=1.0, val=1.0, tint=None, tint_amount=0.0):
    """Shift hue (degrees), scale saturation/value, then blend toward tint."""
    a = np.asarray(img).astype(np.float64) / 255.0
    rgb, alpha = a[..., :3], a[..., 3:]
    if hue or sat != 1.0 or val != 1.0:
        hsv = _rgb_to_hsv(rgb)
        hsv[..., 0] = (hsv[..., 0] + hue / 360.0) % 1.0
        hsv[..., 1] = np.clip(hsv[..., 1] * sat, 0, 1)
        hsv[..., 2] = np.clip(hsv[..., 2] * val, 0, 1)
        rgb = _hsv_to_rgb(hsv)
    if tint is not None and tint_amount > 0:
        t = np.array(tint, dtype=np.float64) / 255.0
        lum = rgb.mean(axis=-1, keepdims=True)
        rgb = rgb * (1 - tint_amount) + (lum * 1.6 * t).clip(0, 1) * tint_amount
    out = np.concatenate([rgb, alpha], axis=-1)
    return Image.fromarray((out * 255).round().astype(np.uint8), "RGBA")


class Layer:
    """One generator layer. folder is relative to spritesheets/ and ends in '/'."""

    def __init__(self, folder, z, variant=None, anims=None, **color):
        self.folder, self.z, self.variant, self.anims, self.color = folder, z, variant, anims, color


def compose(layers):
    """Stack layers per animation into one 832x1344 sheet. A layer without a
    file for an animation is simply absent from it (a bow has no slash)."""
    sheet = Image.new("RGBA", (SHEET_W, SHEET_H), (0, 0, 0, 0))
    for anim, (row, frames) in ANIMS.items():
        canvas = None
        for layer in sorted(layers, key=lambda l: l.z):
            if layer.anims is not None and anim not in layer.anims:
                continue
            img = layer_image(layer.folder, anim, layer.variant)
            if img is None:
                continue
            if layer.color:
                img = recolor(img, **layer.color)
            if canvas is None:
                canvas = Image.new("RGBA", img.size, (0, 0, 0, 0))
            canvas.alpha_composite(img.crop((0, 0) + canvas.size))
        if canvas is None:
            continue
        rows = 1 if anim == "hurt" else 4
        sheet.alpha_composite(canvas.crop((0, 0, frames * CELL, rows * CELL)), (0, row * CELL))
    return sheet


def row_counts(sheet, cell_w=CELL, cell_h=CELL):
    """Non-empty frames per row, to document and check each sheet."""
    out = []
    for y in range(0, sheet.height, cell_h):
        n = 0
        for x in range(0, sheet.width, cell_w):
            if sheet.crop((x, y, x + cell_w, y + cell_h)).getbbox():
                n += 1
        out.append(n)
    return out
