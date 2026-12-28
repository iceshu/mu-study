#!/usr/bin/env python3
"""P2-2: project-owned empty-state glyphs for bag / mail / quest panels.

Dark-fantasy muted gold on transparent; no text. 128×128 PNG.
"""
from __future__ import annotations

from pathlib import Path

from PIL import Image, ImageDraw

OUT = Path(__file__).resolve().parents[1] / "client/godot/assets/ui/chrome"
OUT.mkdir(parents=True, exist_ok=True)

GOLD = (198, 162, 74, 230)
GOLD_DIM = (140, 110, 50, 160)
LINE = (220, 190, 100, 255)
FILL = (20, 28, 55, 200)


def _base() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    img = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def empty_bag() -> None:
    img, d = _base()
    # Chest body
    d.rounded_rectangle((28, 48, 100, 100), radius=8, fill=FILL, outline=GOLD, width=3)
    d.rectangle((28, 62, 100, 72), fill=GOLD_DIM)
    d.ellipse((58, 66, 70, 78), outline=LINE, width=2)
    # Lid arc
    d.arc((28, 28, 100, 70), 200, 340, fill=GOLD, width=3)
    path = OUT / "empty_bag.png"
    img.save(path, "PNG", optimize=True)
    print(f"wrote {path.name} {img.size}")


def empty_mail() -> None:
    img, d = _base()
    # Envelope
    d.rounded_rectangle((24, 40, 104, 96), radius=6, fill=FILL, outline=GOLD, width=3)
    d.line([(24, 40), (64, 72), (104, 40)], fill=LINE, width=3)
    d.line([(24, 96), (52, 70)], fill=GOLD_DIM, width=2)
    d.line([(104, 96), (76, 70)], fill=GOLD_DIM, width=2)
    path = OUT / "empty_mail.png"
    img.save(path, "PNG", optimize=True)
    print(f"wrote {path.name} {img.size}")


def empty_quest() -> None:
    img, d = _base()
    # Scroll
    d.rounded_rectangle((40, 28, 88, 100), radius=4, fill=FILL, outline=GOLD, width=3)
    d.ellipse((34, 24, 94, 40), fill=GOLD_DIM, outline=GOLD, width=2)
    d.ellipse((34, 92, 94, 108), fill=GOLD_DIM, outline=GOLD, width=2)
    for y in (48, 60, 72):
        d.line([(48, y), (80, y)], fill=LINE, width=2)
    path = OUT / "empty_quest.png"
    img.save(path, "PNG", optimize=True)
    print(f"wrote {path.name} {img.size}")


if __name__ == "__main__":
    empty_bag()
    empty_mail()
    empty_quest()
