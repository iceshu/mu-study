"""Build the map art: ground textures and the props atlas.

    python3 client/tools/art/build_world.py [art_dir] [ts_out]

Outputs
  art/ground/<kind>.png   64x64 seamless fills, one per ground kind of the
                          generated maps (server/tools/mapgen/grid.go).
  art/props.png           every prop sprite, shelf-packed.
  game/propAtlas.ts       PROP_FRAMES: prop type -> variant rects in props.png.

A prop sprite is drawn with its bottom centre on the bottom centre of the
prop's footprint, at native LPC scale (LPC tiles are 32px; map tiles are 48px).
wall_h is tiled along a horizontal run, wall_v along a vertical run.

Sources (all CC-BY-SA 3.0 unless noted; authors in art/CREDITS.md):
  LPC Base Assets (Lanea Zimmerman/Sharm; castle sheets by Daniel Armstrong/
      HughSpectrum): house, castlewalls, castle_outside, castle_lightsources,
      bridges, water, rock, barrel, signs.
  [LPC] Terrains (bluecarrot16 and others): terrain-v7 fill swatches.
  [LPC] Walls (bluecarrot16 and others): walls.png faces.
  [LPC] Trees, Conifers, Flowers/Plants/Fungi/Wood (bluecarrot16 and others).
  Fountain, well, crate and altar are drawn here from those textures.
"""

import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from lpc_compose import recolor

ART = sys.argv[1] if len(sys.argv) > 1 else "client/art"
TS_OUT = sys.argv[2] if len(sys.argv) > 2 else "client/art/prop_atlas.json"
LPC = "/tmp/lpc/"
BASE = LPC + "base/LPC Base Assets/tiles/"


def load(path):
    return Image.open(path).convert("RGBA")


TERRAIN = load(LPC + "terrains/lpc-terrains/terrain-v7.png")
HOUSE = load(BASE + "house.png")
CASTLEWALLS = load(BASE + "castlewalls.png")
OUTSIDE = load(BASE + "castle_outside.png")
LIGHTS = load(BASE + "castle_lightsources.png")
BRIDGES = load(BASE + "bridges.png")
ROCK = load(BASE + "rock.png")
BARREL = load(BASE + "barrel.png")
SIGNS = load(BASE + "signs.png")
WALLS = load(LPC + "lpc-walls/lpc-walls/walls.png")
TREES = load(LPC + "lpc-trees/lpc-trees/trees-green.png")
CONIFERS = load(LPC + "lpc-conifers/lpc-conifers/conifers.png")
PLANTS = load(LPC + "lpc-flowers/lpc-flowers-plants-fungi-wood/plants.png")


def tile(sheet, index, cols, size=32):
    x, y = (index % cols) * size, (index // cols) * size
    return sheet.crop((x, y, x + size, y + size))


# ---------------- ground ----------------

# kind name -> (x, y) of three 32px variant fills in terrain-v7.png, or a tile source.
GROUND = {
    "grass": (288, 1856), "road": (384, 1824), "floor": (896, 1824), "water": (288, 1920),
    "dirt": (512, 1856), "snow": (288, 1888), "ice": (0, 1984), "dungeon": (0, 1856),
    "sand": (192, 1888), "forest": (0, 1888), "moss": (384, 1856), "dsfloor": (0, 1952),
    "lava": (192, 1952),
}


def fill64(x0, y0, seed):
    rng = np.random.default_rng(seed)
    out = Image.new("RGBA", (64, 64))
    for ty in range(2):
        for tx in range(2):
            v = int(rng.integers(3))
            out.paste(TERRAIN.crop((x0 + v * 32, y0, x0 + v * 32 + 32, y0 + 32)), (tx * 32, ty * 32))
    return out


def build_ground():
    out = {name: fill64(x, y, i) for i, (name, (x, y)) in enumerate(GROUND.items())}
    plank = tile(BRIDGES, 28, 6)
    bridge = Image.new("RGBA", (64, 64))
    for ty in range(2):
        for tx in range(2):
            bridge.paste(plank, (tx * 32, ty * 32))
    out["bridge"] = bridge
    out["bcfloor"] = recolor(fill64(0, 1856, 7), val=1.3, tint=(200, 40, 40), tint_amount=0.75)
    out["rock"] = recolor(fill64(96, 1856, 9), val=0.55)
    # Brick face drawn on rock that has open floor right below it (dungeon,
    # castle and arena walls); the client tints it per theme.
    brick = load(BASE + "dungeon.png")
    face = Image.new("RGBA", (64, 64))
    for ty in range(2):
        for tx in range(2):
            face.paste(tile(brick, 14, 13), (tx * 32, ty * 32))
    out["rockface"] = recolor(face, sat=0.15, val=0.95)
    return out


def tile3(img):
    """3x3 copies of a 64px fill: every 48px map tile is then a whole sub-rect
    at ((x % 4) * 48, (y % 4) * 48) of one 192px texture."""
    out = Image.new("RGBA", (192, 192))
    for ty in range(3):
        for tx in range(3):
            out.paste(img, (tx * 64, ty * 64))
    return out


# ---------------- props ----------------

def crop(sheet, box):
    x, y, w, h = box
    return sheet.crop((x, y, x + w, y + h))


def trim(img):
    bb = img.getbbox()
    return img.crop(bb) if bb else img


def tower():
    """Round tower with a blue cone roof, 96x352 (castle_outside cols 1-3)."""
    return trim(OUTSIDE.crop((32, 0, 128, 352)))


def wall_h():
    """128x128 tileable castle wall face: crenels over grey stone bricks."""
    img = Image.new("RGBA", (128, 128))
    img.paste(WALLS.crop((0, 928, 128, 1024)), (0, 32))
    for i in range(4):
        img.alpha_composite(tile(CASTLEWALLS, 74 + i % 2, 12), (i * 32, 0))
    return img


def wall_v():
    """48x48 wall top seen from above, tiled down a north-south wall run."""
    img = Image.new("RGBA", (48, 48))
    top = tile(CASTLEWALLS, 14, 12)
    for y in range(0, 48, 32):
        for x in range(0, 48, 32):
            img.paste(top, (x, y))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 4, 47), fill=(150, 160, 150, 255))
    d.rectangle((43, 0, 47, 47), fill=(150, 160, 150, 255))
    d.line((5, 0, 5, 47), fill=(80, 86, 90, 255))
    d.line((42, 0, 42, 47), fill=(80, 86, 90, 255))
    return img


def wall_face(name):
    faces = {
        "brick": None,  # house.png red brick block
        "stone": (0, 928), "plaster": (256, 736), "timber": (640, 736),
    }
    if name == "brick":
        face = Image.new("RGBA", (96, 64))
        face.paste(tile(HOUSE, 10, 9), (0, 0))
        face.paste(tile(HOUSE, 10, 9), (32, 0))
        face.paste(tile(HOUSE, 10, 9), (64, 0))
        for i, t in enumerate((18, 19, 20)):
            face.paste(tile(HOUSE, 19, 9), (i * 32, 32))
        return face
    x, y = faces[name]
    return WALLS.crop((x, y + 32, x + 128, y + 96))


def roof_block(width, height, **color):
    """Slate roof seen from the front: shingles with eaves left, right, bottom."""
    img = Image.new("RGBA", (width, height))
    for y in range(0, height, 32):
        for x in range(0, width, 32):
            img.alpha_composite(tile(HOUSE, 46, 9), (x, y))
    for y in range(0, height - 32, 32):
        img.alpha_composite(tile(HOUSE, 36, 9), (0, y))
        img.alpha_composite(tile(HOUSE, 38, 9), (width - 32, y))
    img.alpha_composite(tile(HOUSE, 45, 9), (0, height - 32))
    img.alpha_composite(tile(HOUSE, 47, 9), (width - 32, height - 32))
    img.alpha_composite(tile(HOUSE, 27, 9), (0, 0))
    img.alpha_composite(tile(HOUSE, 29, 9), (width - 32, 0))
    d = ImageDraw.Draw(img)
    d.line((32, 2, width - 33, 2), fill=(40, 40, 52, 255), width=3)
    return recolor(img, **color) if color else img


def house(width, face, roof_color=None, sign=None, chimney=False, roof_h=96, door_x=None, windows=2):
    """A house front: roof on top of a 64px wall with a door and windows."""
    wall_h_px = 64
    img = Image.new("RGBA", (width, roof_h + wall_h_px + 24))
    top = 24
    src = wall_face(face)
    for x in range(0, width, src.width):
        img.alpha_composite(src.crop((0, 0, min(src.width, width - x), wall_h_px)), (x, top + roof_h))
    # stone corners and a footing line
    d = ImageDraw.Draw(img)
    for x in (0, width - 6):
        d.rectangle((x, top + roof_h, x + 5, top + roof_h + wall_h_px - 1), fill=(170, 165, 150, 255), outline=(90, 86, 80, 255))
    d.line((0, img.height - 2, width, img.height - 2), fill=(70, 60, 50, 255), width=3)
    img.alpha_composite(roof_block(width, roof_h, **(roof_color or {})), (0, top))
    dx = width // 2 - 16 if door_x is None else door_x
    img.alpha_composite(tile(HOUSE, 3, 9), (dx, top + roof_h))
    img.alpha_composite(tile(HOUSE, 12, 9), (dx, top + roof_h + 32))
    slots = [width // 4 - 16, width * 3 // 4 - 16][:windows]
    for wx in slots:
        if abs(wx - dx) >= 36:
            img.alpha_composite(tile(HOUSE, 7, 9), (wx, top + roof_h + 8))
    if chimney:
        img.alpha_composite(tile(HOUSE, 6, 9), (width - 72, top - 16))
        img.alpha_composite(tile(HOUSE, 15, 9), (width - 72, top + 16))
        smoke = Image.new("RGBA", img.size)
        sd = ImageDraw.Draw(smoke)
        for i, (sx, sy, r) in enumerate(((width - 56, top - 18, 7), (width - 50, top - 28, 9), (width - 44, top - 38, 11))):
            sd.ellipse((sx - r, sy - r + 24, sx + r, sy + r + 24), fill=(200, 200, 205, 120 - i * 25))
        img = Image.alpha_composite(smoke.filter(ImageFilter.GaussianBlur(2)), img)
    if sign is not None:
        img.alpha_composite(tile(SIGNS, sign, 3), (dx + 34, top + roof_h + 4))
    return trim(img)


def fountain():
    """3x3 stone fountain with water and a spout, 144x150."""
    w, h = 144, 150
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    d.ellipse((4, 54, w - 5, h - 4), fill=(120, 118, 112, 255), outline=(60, 58, 54, 255), width=3)
    water = Image.new("RGBA", (w, h))
    tex = fill64(288, 1920, 3)
    for y in range(0, h, 64):
        for x in range(0, w, 64):
            water.paste(tex, (x, y))
    mask = Image.new("L", (w, h), 0)
    ImageDraw.Draw(mask).ellipse((16, 64, w - 17, h - 16), fill=255)
    img.paste(water, (0, 0), mask)
    d.ellipse((16, 64, w - 17, h - 16), outline=(80, 78, 72, 255), width=2)
    d.rectangle((w // 2 - 9, 40, w // 2 + 8, 108), fill=(150, 148, 140, 255), outline=(70, 68, 62, 255), width=2)
    d.ellipse((w // 2 - 22, 30, w // 2 + 21, 52), fill=(150, 148, 140, 255), outline=(70, 68, 62, 255), width=2)
    spray = Image.new("RGBA", (w, h))
    sd = ImageDraw.Draw(spray)
    for k in range(-2, 3):
        sd.arc((w // 2 - 34 + k * 6, 2, w // 2 + 34 + k * 6, 92), 200, 340, fill=(190, 230, 255, 200), width=2)
    sd.ellipse((w // 2 - 6, 8, w // 2 + 5, 30), fill=(220, 245, 255, 230))
    img.alpha_composite(spray.filter(ImageFilter.GaussianBlur(0.6)))
    return img


def well():
    """2x2 stone well under a small slate roof, 96x124."""
    w, h = 96, 124
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    d.rectangle((14, 34, 19, 100), fill=(110, 80, 50, 255), outline=(60, 40, 24, 255))
    d.rectangle((76, 34, 81, 100), fill=(110, 80, 50, 255), outline=(60, 40, 24, 255))
    d.ellipse((6, 70, w - 7, h - 4), fill=(130, 128, 122, 255), outline=(60, 58, 54, 255), width=3)
    d.ellipse((20, 78, w - 21, h - 16), fill=(20, 30, 45, 255))
    roof = roof_block(96, 40)
    img.alpha_composite(roof, (0, 0))
    d.line((17, 50, 78, 50), fill=(90, 64, 40, 255), width=3)
    d.rectangle((44, 50, 51, 66), fill=(120, 90, 55, 255), outline=(60, 40, 24, 255))
    return img


def crate():
    plank = tile(BRIDGES, 28, 6)
    img = Image.new("RGBA", (40, 40))
    img.paste(plank.resize((40, 40), Image.NEAREST))
    d = ImageDraw.Draw(img)
    d.rectangle((0, 0, 39, 39), outline=(60, 38, 20, 255), width=3)
    d.line((3, 3, 36, 36), fill=(90, 60, 30, 255), width=3)
    return img


def altar():
    """3x3 demonic altar: dark stone dais, red rune circle, candles. 144x140."""
    w, h = 144, 140
    img = Image.new("RGBA", (w, h))
    d = ImageDraw.Draw(img)
    d.ellipse((2, 40, w - 3, h - 3), fill=(46, 30, 52, 255), outline=(20, 12, 24, 255), width=3)
    d.ellipse((18, 52, w - 19, h - 15), fill=(66, 44, 74, 255), outline=(30, 18, 34, 255), width=2)
    glow = Image.new("RGBA", (w, h))
    gd = ImageDraw.Draw(glow)
    gd.ellipse((30, 60, w - 31, h - 24), outline=(255, 40, 30, 255), width=3)
    pts = [(w // 2 + int(40 * np.cos(a)), 88 + int(22 * np.sin(a))) for a in np.linspace(-np.pi / 2, 1.5 * np.pi, 6)[:-1]]
    for i in range(5):
        gd.line((pts[i], pts[(i + 2) % 5]), fill=(255, 60, 40, 255), width=2)
    img.alpha_composite(glow.filter(ImageFilter.GaussianBlur(1.5)))
    img.alpha_composite(glow)
    d.rectangle((w // 2 - 20, 28, w // 2 + 19, 78), fill=(80, 60, 88, 255), outline=(26, 16, 30, 255), width=2)
    d.rectangle((w // 2 - 26, 22, w // 2 + 25, 32), fill=(96, 74, 104, 255), outline=(26, 16, 30, 255), width=2)
    for cx in (w // 2 - 16, w // 2 + 12):
        d.rectangle((cx, 8, cx + 4, 22), fill=(230, 220, 200, 255))
        d.ellipse((cx - 1, 0, cx + 5, 9), fill=(255, 190, 60, 255))
    return img


def rock(color):
    return trim(recolor(ROCK.crop((0, 0, 32, 32)), **color))


def rock_pile(color):
    base = ROCK.crop((0, 0, 32, 32))
    img = Image.new("RGBA", (96, 72))
    for (x, y, s) in ((8, 26, 1.4), (46, 20, 1.5), (26, 6, 1.6)):
        r = base.resize((int(32 * s), int(32 * s)), Image.NEAREST)
        img.alpha_composite(r, (x, y))
    return trim(recolor(img, **color))


GREY = dict(sat=0.25, val=0.9)
ICY = dict(hue=180, sat=0.5, val=1.1)


def props():
    """type -> list of variant images."""
    return {
        "tower": [tower()],
        "wall_h": [wall_h()],
        "wall_v": [wall_v()],
        "house_smith": [house(240, "stone", sign=1, chimney=True)],
        "house_bar": [house(288, "timber", sign=0, roof_color=dict(tint=(190, 70, 40), tint_amount=0.7), door_x=180, windows=2)],
        "house_storage": [house(240, "brick", sign=2)],
        "house_small": [house(192, "plaster", roof_color=dict(tint=(170, 90, 50), tint_amount=0.6)), house(192, "brick")],
        "house_noria": [house(192, "plaster", roof_color=dict(tint=(70, 160, 70), tint_amount=0.75))],
        "snowhouse": [house(240, "stone", roof_color=dict(sat=0.2, val=2.6, tint=(225, 240, 255), tint_amount=0.3), chimney=True)],
        "fountain": [fountain()],
        "well": [well()],
        "tree": [crop(TREES, b) for b in ((128, 104, 95, 118), (583, 224, 115, 127), (418, 352, 125, 151), (544, 96, 96, 120))],
        "tree_s": [crop(TREES, b) for b in ((65, 0, 58, 96), (131, 2, 55, 58), (200, 7, 48, 54))],
        "bigtree": [crop(TREES, b) for b in ((301, 512, 165, 188), (491, 515, 170, 189), (835, 533, 155, 170))],
        "pine": [crop(CONIFERS, b) for b in ((590, 101, 38, 80), (240, 160, 36, 64), (321, 163, 30, 59))],
        "snowpine": [crop(CONIFERS, b) for b in ((590, 325, 38, 80), (240, 384, 36, 64), (321, 387, 30, 59))],
        "snowpine_big": [crop(CONIFERS, b) for b in ((487, 226, 74, 158), (391, 225, 82, 157))],
        "bush": [crop(PLANTS, b) for b in ((193, 716, 59, 40), (256, 708, 59, 50), (256, 772, 59, 50))],
        "rock": [rock(GREY)],
        "rockbig": [rock_pile(GREY)],
        "icerock": [rock_pile(ICY)],
        "barrel": [trim(BARREL.crop((2, 10, 30, 48)))],
        "crate": [crate()],
        "mushroom": [crop(PLANTS, b) for b in ((66, 736, 28, 30), (66, 705, 28, 29))],
        "log": [trim(crop(PLANTS, (64, 928, 96, 34)))],
        "pillar": [trim(OUTSIDE.crop((128, 32, 160, 192)))],
        "torch": [trim(LIGHTS.crop((64, 0, 96, 64)))],
        "altar": [altar()],
    }


def pack(images, width=1024):
    """Shelf-pack (type, index, image) triples; returns atlas and rects."""
    items = sorted(images, key=lambda t: -t[2].height)
    x = y = shelf = 0
    rects = {}
    placed = []
    for name, i, img in items:
        if x + img.width > width:
            x, y, shelf = 0, y + shelf + 2, 0
        placed.append((name, i, img, x, y))
        rects.setdefault(name, {})[i] = (x, y, img.width, img.height)
        x += img.width + 2
        shelf = max(shelf, img.height)
    atlas = Image.new("RGBA", (width, y + shelf))
    for name, i, img, px, py in placed:
        atlas.alpha_composite(img, (px, py))
    return atlas, rects


def main():
    os.makedirs(os.path.join(ART, "ground"), exist_ok=True)
    for name, img in build_ground().items():
        tile3(img).save(os.path.join(ART, "ground", name + ".png"))
    catalog = props()
    variants = [(name, i, img) for name, imgs in catalog.items() for i, img in enumerate(imgs)]
    atlas, rects = pack(variants)
    atlas.save(os.path.join(ART, "props.png"))
    lines = [
        "// Generated by client/tools/art/build_world.py. Do not edit.",
        "// Prop type -> variant rects [x, y, w, h] in art/props.png. A sprite's bottom",
        "// centre sits on the bottom centre of the prop footprint (core/mapData.ts).",
        "export const PROP_FRAMES: Readonly<Record<string, readonly (readonly [number, number, number, number])[]>> = {",
    ]
    for name in catalog:
        rs = ", ".join(f"[{x}, {y}, {w}, {h}]" for _, (x, y, w, h) in sorted(rects[name].items()))
        lines.append(f"  {name}: [{rs}],")
    lines.append("};")
    with open(TS_OUT, "w") as f:
        f.write("\n".join(lines) + "\n")
    print("props atlas", atlas.size, "types", len(rects), "variants", len(variants))


if __name__ == "__main__":
    main()
