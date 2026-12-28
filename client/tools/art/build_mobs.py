"""Build monster sheets art/mob_<tplId>.png for tplIds 9-32.

    python3 client/tools/art/build_mobs.py [out_dir]

Two kinds of sheet come out (game/art.ts MOB_SHEETS mirrors this table):

* "lpc": the classic 832x1344 LPC layout (see lpc_compose.py), composed from
  Universal LPC Spritesheet Character Generator layers. Attack rows are the
  ones named in ATTACK below.
* "simple": cell W x H, rows 0-3 walk (down, left, right, up), rows 4-7
  attack in the same order when the source has one. Converted from LPC-style
  creature sheets that use their own layouts.

Sources and licenses (all CC-BY-SA 3.0, CC-BY 3.0/4.0, or CC0):
  Universal LPC generator layers  CC-BY-SA 3.0 (bodies, plate, leather, pants,
      robe, hood, crown, horns, horned helmet, dagger, spear), CC-BY 3.0 (troll
      head), CC-BY 4.0 (goblin head; normal bow), CC0 (simple staff).
      Per-layer authors: art/CREDITS.md.
  LPC Base Assets monsters (ghost, man-eater flower) by Charles Sanchez
      (CharlesGabriel), CC-BY-SA 3.0.
  [LPC] bears, deer, lions and more, tapatilorenzo; giant rat and walking
      mushroom by Sevarihk. CC-BY 4.0.
"""

import os
import sys

import numpy as np
from PIL import Image

from lpc_compose import Layer, compose, recolor, row_counts

OUT = sys.argv[1] if len(sys.argv) > 1 else "client/art"
ANIMALS = "/tmp/mobsrc/animals/lpc animals 2022 v1.1/individual creature spritesheets/"
BASE_MOBS = "/tmp/lpc/base/LPC Base Assets/sprites/monsters/"

M, MUS, F, SKEL = "body/bodies/male/", "body/bodies/muscular/", "body/bodies/female/", "body/bodies/skeleton/"
GREEN = dict(hue=78, sat=0.8, val=0.9)
ICE = dict(hue=185, sat=0.45, val=1.15)
DEMON_RED = dict(hue=-28, sat=1.3, val=0.7)
DEMON_PURPLE = dict(hue=245, sat=0.9, val=0.75)
BLOOD = dict(tint=(220, 40, 40), tint_amount=0.6)
DARK_STEEL = dict(val=0.6, tint=(90, 90, 120), tint_amount=0.3)
PURPLE_STEEL = dict(val=0.7, tint=(150, 60, 200), tint_amount=0.55)
ICE_STEEL = dict(tint=(170, 220, 255), tint_amount=0.5)
GOLD = dict(tint=(255, 200, 60), tint_amount=0.5)


def staff():
    return [Layer("weapon/magic/simple/foreground/", 140, "simple"), Layer("weapon/magic/simple/background/", 9, "simple")]


def bow():
    return [Layer("weapon/ranged/bow/normal/universal/foreground/", 140), Layer("weapon/ranged/bow/normal/universal/background/", -1)]


def spear():
    return [Layer("weapon/polearm/spear/foreground/", 140, "spear"), Layer("weapon/polearm/spear/background/", 9, "spear")]


def dagger():
    return [Layer("weapon/sword/dagger/", 140, "dagger")]


def plate(**color):
    return [Layer("torso/armour/plate/male/", 60, **color), Layer("arms/armour/plate/male/", 61, **color),
            Layer("legs/armour/plate/male/", 20, **color), Layer("feet/armour/plate/male/", 15, **color)]


def sorceress(robe, skin=None, hood=None, extra=()):
    skin = skin or {}
    layers = [Layer(F, 10, **skin), Layer("head/heads/human/female/", 100, **skin),
              Layer("torso/clothes/robe/female/", 35, robe)] + staff()
    if hood is not None:
        layers.append(Layer("hat/cloth/hood/adult/", 130, **hood))
    return layers + list(extra)


# tplId -> (layers, attack animation)
LPC_MOBS = {
    9: ([Layer(M, 10, **GREEN), Layer("head/heads/goblin/adult/", 100), Layer("legs/pants/male/", 20, val=0.5),
         Layer("torso/armour/leather/male/", 60)] + dagger(), "slash"),
    13: ([Layer(MUS, 10, **GREEN), Layer("head/heads/goblin/adult/", 100, val=0.85), Layer("legs/pants/male/", 20, val=0.4),
          Layer("hat/formal/crown/adult/", 130)] + dagger(), "slash"),
    16: ([Layer(MUS, 10, **ICE), Layer("head/heads/troll/adult/", 100, hue=110, sat=0.4, val=1.2),
          Layer("legs/pants/male/", 20, **ICE)], "slash"),
    17: (sorceress("white", skin=dict(sat=0.4, val=1.1), hood=dict(tint=(150, 210, 255), tint_amount=0.6)), "spellcast"),
    18: ([Layer(MUS, 10, hue=185, sat=0.3, val=1.25), Layer("head/heads/wartotaur/adult/", 100, hue=180, sat=0.35, val=1.4),
          Layer("legs/pants/male/", 20, **ICE), Layer("head/horns/curled/adult/", 126, **ICE_STEEL)], "slash"),
    20: ([Layer(SKEL, 10), Layer("head/heads/skeleton/adult/", 100)] + bow(), "shoot"),
    22: ([Layer(M, 10, val=0.8)] + plate(**DARK_STEEL) + [Layer("hat/helmet/horned/adult/", 130, **DARK_STEEL)] + spear(), "thrust"),
    23: ([Layer(SKEL, 10, val=0.95), Layer("head/heads/skeleton/adult/", 100)] + plate(**GOLD)
         + [Layer("hat/formal/crown/adult/", 130)] + spear(), "thrust"),
    24: ([Layer(SKEL, 10, **BLOOD), Layer("head/heads/skeleton/adult/", 100, **BLOOD)] + dagger(), "slash"),
    25: ([Layer(SKEL, 10, **BLOOD), Layer("head/heads/skeleton/adult/", 100, **BLOOD)] + bow(), "shoot"),
    28: (sorceress("red", skin=dict(sat=0.5, val=0.95), hood=dict(tint=(200, 30, 30), tint_amount=0.7)), "spellcast"),
    30: ([Layer(M, 10, **DEMON_RED)] + plate(**PURPLE_STEEL) + [Layer("hat/helmet/horned/adult/", 130, **PURPLE_STEEL)] + spear(), "thrust"),
    31: (sorceress("purple", skin=DEMON_PURPLE, extra=[Layer("head/horns/curled/adult/", 126, val=0.5)]), "spellcast"),
    32: ([Layer(MUS, 10, **DEMON_PURPLE), Layer("head/heads/minotaur/male/", 100, hue=230, sat=0.8, val=0.7),
          Layer("legs/pants/male/", 20, val=0.3), Layer("head/horns/curled/adult/", 126, val=0.4)], "slash"),
}


def no_magenta(img):
    a = np.asarray(img.convert("RGBA")).copy()
    mag = (a[..., 0] > 240) & (a[..., 1] < 20) & (a[..., 2] > 240)
    a[mag, 3] = 0
    return Image.fromarray(a, "RGBA")


def simple_sheet(src, cell_w, cell_h, walk_rows, walk_frames, attack_rows=None, attack_frames=0, attack_col=0, **color):
    """Re-lay a creature sheet: walk_rows/attack_rows are the source rows for
    (down, left, right, up); attack frames start at column attack_col."""
    img = no_magenta(Image.open(src))
    if color:
        img = recolor(img, **color)
    frames = max(walk_frames, attack_frames)
    rows = 8 if attack_rows else 4
    out = Image.new("RGBA", (frames * cell_w, rows * cell_h), (0, 0, 0, 0))
    for d, r in enumerate(walk_rows):
        for f in range(walk_frames):
            out.alpha_composite(img.crop((f * cell_w, r * cell_h, (f + 1) * cell_w, (r + 1) * cell_h)), (f * cell_w, d * cell_h))
    for d, r in enumerate(attack_rows or []):
        for f in range(attack_frames):
            c = attack_col + f
            out.alpha_composite(img.crop((c * cell_w, r * cell_h, (c + 1) * cell_w, (r + 1) * cell_h)), (f * cell_w, (4 + d) * cell_h))
    return out


# Source row order of the animal sheets: bears and the lion are (up, left,
# right, down); the fox and the giant rat are (down, left, right, up).
UP_FIRST = [3, 1, 2, 0]
DOWN_FIRST = [0, 1, 2, 3]
SIMPLE_MOBS = {
    10: dict(src=ANIMALS + "mushroom walker, fly amanita (Sevarihk).png", cell_w=32, cell_h=32, walk_rows=[0, 1, 2, 3], walk_frames=4),
    11: dict(src=ANIMALS + "bear, black.png", cell_w=64, cell_h=64, walk_rows=UP_FIRST, walk_frames=4,
             attack_rows=[7, 5, 6, 4], attack_frames=4),
    12: dict(src=BASE_MOBS + "man_eater_flower.png", cell_w=60, cell_h=76, walk_rows=[1, 2, 2, 3], walk_frames=3),
    14: dict(src=ANIMALS + "fox, arctic.png", cell_w=64, cell_h=64, walk_rows=[0, 1, 2, 3], walk_frames=4),
    15: dict(src=ANIMALS + "bear, polar.png", cell_w=64, cell_h=64, walk_rows=UP_FIRST, walk_frames=4,
             attack_rows=[7, 5, 6, 4], attack_frames=4),
    19: dict(src=BASE_MOBS + "ghost.png", cell_w=40, cell_h=46, walk_rows=[0, 1, 2, 3], walk_frames=3),
    21: dict(src=ANIMALS + "giant rat (Sevarihk).png", cell_w=64, cell_h=64, walk_rows=DOWN_FIRST, walk_frames=4,
             attack_rows=DOWN_FIRST, attack_frames=4, attack_col=4),
    29: dict(src=ANIMALS + "lion.png", cell_w=64, cell_h=64, walk_rows=UP_FIRST, walk_frames=5,
             hue=-25, sat=1.1, val=0.45),
}

CASTLE = "/tmp/lpc/base/LPC Base Assets/tiles/"


def tile(sheet, index, cols):
    return sheet.crop(((index % cols) * 32, (index // cols) * 32, (index % cols + 1) * 32, (index // cols + 1) * 32))


def castle_gate():
    """城门 (tpl 26): a 240x208 stone gatehouse with a portcullis, one frame.
    Bricks and crenels from castlewalls.png, lattice from castle_outside.png
    (LPC Base Assets, Daniel Armstrong / HughSpectrum, CC-BY-SA 3.0)."""
    from PIL import ImageDraw
    walls = Image.open(CASTLE + "castlewalls.png").convert("RGBA")
    outside = Image.open(CASTLE + "castle_outside.png").convert("RGBA")
    w, h = 240, 208
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    for y in range(32, h, 32):
        for x in range(0, w, 32):
            img.alpha_composite(tile(walls, 85 + (x // 32 + y // 32) % 2, 12), (x, y))
    for x in range(0, w, 32):
        img.alpha_composite(tile(walls, 73 + (x // 32) % 2, 12), (x, 0))
    # The opening: lattice tiles under a round arch, dark behind the bars.
    mask = Image.new("L", (w, h), 0)
    md = ImageDraw.Draw(mask)
    md.rectangle((44, 100, w - 45, h), fill=255)
    md.ellipse((44, 40, w - 45, 160), fill=255)
    gate = Image.new("RGBA", (w, h), (24, 16, 16, 255))
    for y in range(40, h, 32):
        for x in range(44, w - 44, 32):
            gate.alpha_composite(tile(outside, 149, 17), (x, y))
    img.paste(gate, (0, 0), mask)
    d = ImageDraw.Draw(img)
    d.arc((40, 36, w - 41, 164), 180, 360, fill=(70, 70, 80, 255), width=4)
    d.line((42, 100, 42, h), fill=(70, 70, 80, 255), width=4)
    d.line((w - 43, 100, w - 43, h), fill=(70, 70, 80, 255), width=4)
    return img


def crystal(frames=4):
    """大天使水晶 (tpl 27): a glowing crystal on a stone base, 96x144 cells,
    pulsing over 4 frames. Drawn by this script (CC0)."""
    from PIL import ImageDraw, ImageFilter
    w, h = 96, 144
    out = Image.new("RGBA", (w * frames, h), (0, 0, 0, 0))
    for f in range(frames):
        pulse = 0.6 + 0.4 * np.sin(f / frames * 2 * np.pi)
        cell = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        glow = Image.new("RGBA", (w, h), (0, 0, 0, 0))
        ImageDraw.Draw(glow).ellipse((10, 14, w - 10, 118), fill=(255, 230, 140, int(150 * pulse)))
        cell.alpha_composite(glow.filter(ImageFilter.GaussianBlur(10)))
        d = ImageDraw.Draw(cell)
        d.ellipse((14, 116, w - 14, 140), fill=(70, 66, 74, 255), outline=(30, 28, 34, 255), width=2)
        d.ellipse((20, 112, w - 20, 132), fill=(110, 104, 116, 255), outline=(40, 38, 44, 255), width=2)
        cx = w // 2
        body = [(cx, 10), (cx + 22, 36), (cx + 18, 112), (cx, 124), (cx - 18, 112), (cx - 22, 36)]
        d.polygon(body, fill=(170, 230, 255, 255), outline=(30, 60, 110, 255))
        d.polygon([(cx, 10), (cx + 22, 36), (cx + 4, 46), (cx, 124), (cx - 4, 46), (cx - 22, 36)], fill=(215, 245, 255, 255))
        d.polygon([(cx - 22, 36), (cx - 4, 46), (cx, 124), (cx - 18, 112)], fill=(120, 190, 240, 255))
        d.line([(cx, 12), (cx + 2, 44), (cx, 120)], fill=(255, 255, 255, 255), width=2)
        for (sx, sy, s) in ((cx - 30, 84, 12), (cx + 28, 90, 10)):
            d.polygon([(sx, sy - s * 2), (sx + s // 2, sy), (sx, sy + s // 2), (sx - s // 2, sy)], fill=(150, 215, 250, 255), outline=(30, 60, 110, 255))
        sparkle = int(255 * pulse)
        d.line([(cx - 8, 28), (cx + 8, 28)], fill=(255, 255, 255, sparkle), width=1)
        d.line([(cx, 20), (cx, 36)], fill=(255, 255, 255, sparkle), width=1)
        out.alpha_composite(cell, (f * w, 0))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    for tpl, (layers, attack) in sorted(LPC_MOBS.items()):
        sheet = compose(layers)
        sheet.save(os.path.join(OUT, f"mob_{tpl}.png"))
        print(f"mob_{tpl} lpc attack={attack} rows={row_counts(sheet)}")
    for tpl, spec in sorted(SIMPLE_MOBS.items()):
        sheet = simple_sheet(**spec)
        sheet.save(os.path.join(OUT, f"mob_{tpl}.png"))
        print(f"mob_{tpl} simple {spec['cell_w']}x{spec['cell_h']} rows={row_counts(sheet, spec['cell_w'], spec['cell_h'])}")
    castle_gate().save(os.path.join(OUT, "mob_26.png"))
    crystal().save(os.path.join(OUT, "mob_27.png"))
    print("mob_26 static 240x208 x1, mob_27 static 96x144 x4")


if __name__ == "__main__":
    main()
