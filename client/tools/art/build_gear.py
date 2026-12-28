"""Build wing overlays and the new item icons.

    python3 client/tools/art/build_gear.py [art_dir]

Outputs
  art/wings_<tpl>_bg.png, art/wings_<tpl>_fg.png
      Classic 832x1344 LPC layout (lpc_compose.py). The client draws _bg
      behind the body and _fg in front of it, on the body's row and frame.
  art/items.png
      Grows from 8x4 to 8x6 cells of 32px. Cells 0-30 are kept byte for byte;
      32 祝福宝石, 33 灵魂宝石, 34 玛雅之石, 35-37 the three wings.

Sources
  401 精灵之翼  pixie wings, The Foreman, CC-BY-SA 4.0 (dual OGA-BY 4.0)
  402 天使之翼  lunar wings, The Foreman, CC-BY-SA 4.0 (dual OGA-BY 4.0)
  403 恶魔之翼  lizard wings, JaidynReiman, Nila122, bluecarrot16, CC-BY-SA 3.0
  via https://github.com/liberatedpixelcup/Universal-LPC-Spritesheet-Character-Generator
  Jewel icons are drawn here (CC0).
"""

import os
import sys

from PIL import Image, ImageDraw

from lpc_compose import CELL, Layer, compose

ART = sys.argv[1] if len(sys.argv) > 1 else "client/art"

WINGS = {
    401: ("body/wings/pixie/solid/{side}/", "green", {}),
    402: ("body/wings/lunar/{side}/", "white", dict(tint=(255, 235, 170), tint_amount=0.35)),
    403: ("body/wings/lizard/adult/{side}/", None, dict(hue=-120, sat=1.3, val=0.6)),
}


def wing_sheets(tpl):
    folder, variant, color = WINGS[tpl]
    return {side: compose([Layer(folder.format(side=side), 0, variant, **color)]) for side in ("bg", "fg")}


def gem(fill, light, dark):
    img = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(img)
    outline = [(16, 3), (27, 11), (24, 26), (16, 30), (8, 26), (5, 11)]
    d.polygon(outline, fill=fill, outline=dark)
    d.polygon([(16, 3), (27, 11), (16, 15), (5, 11)], fill=light, outline=dark)
    d.polygon([(16, 15), (24, 26), (16, 30)], fill=dark)
    d.line([(10, 9), (14, 6)], fill=(255, 255, 255, 230), width=2)
    return img


def chaos_stone():
    img = Image.new("RGBA", (32, 32))
    d = ImageDraw.Draw(img)
    d.ellipse((4, 5, 28, 29), fill=(96, 122, 100, 255), outline=(30, 44, 34, 255), width=2)
    d.ellipse((8, 8, 20, 17), fill=(140, 168, 140, 255))
    d.line([(16, 10), (12, 22), (20, 22), (16, 10)], fill=(200, 255, 190, 255), width=2)
    d.point([(16, 25)], fill=(200, 255, 190, 255))
    return img


def wing_icon(sheets):
    """Back view (walk up, frame 0) of both layers, scaled into a 32px cell."""
    row = 8 * CELL
    frame = Image.new("RGBA", (CELL, CELL))
    for side in ("bg", "fg"):
        frame.alpha_composite(sheets[side].crop((0, row, CELL, row + CELL)))
    bb = frame.getbbox()
    frame = frame.crop(bb)
    frame.thumbnail((30, 30), Image.NEAREST)
    cell = Image.new("RGBA", (32, 32))
    cell.alpha_composite(frame, ((32 - frame.width) // 2, (32 - frame.height) // 2))
    return cell


def main():
    icons = [
        gem((210, 90, 200, 255), (250, 170, 240, 255), (90, 30, 90, 255)),   # 32 祝福
        gem((240, 180, 40, 255), (255, 235, 140, 255), (120, 70, 10, 255)),  # 33 灵魂
        chaos_stone(),                                                      # 34 玛雅
    ]
    for tpl in sorted(WINGS):
        sheets = wing_sheets(tpl)
        for side, img in sheets.items():
            img.save(os.path.join(ART, f"wings_{tpl}_{side}.png"))
        icons.append(wing_icon(sheets))
        print(f"wings_{tpl}: bg+fg 832x1344")
    path = os.path.join(ART, "items.png")
    old = Image.open(path).convert("RGBA")
    grown = Image.new("RGBA", (256, 192))
    grown.paste(old.crop((0, 0, 256, 128)), (0, 0))
    for i, icon in enumerate(icons):
        idx = 32 + i
        grown.alpha_composite(icon, ((idx % 8) * 32, (idx // 8) * 32))
    grown.save(path)
    print("items.png", grown.size)


if __name__ == "__main__":
    main()
