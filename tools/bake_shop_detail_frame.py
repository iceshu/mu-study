#!/usr/bin/env python3
"""Bake a shop-only detail_frame without corner gems.

Shared ``detail_frame.png`` keeps TL sapphire / TR emerald / BR sapphire for
item_detail. Shop uses ``detail_frame_shop.png`` so we never runtime-paint
VRAM-compressed textures (which left grey patch dots after bad samples).

Usage:
  python3 tools/bake_shop_detail_frame.py
"""
from __future__ import annotations

import pathlib

from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[1]
SRC = ROOT / "client/godot/assets/ui/chrome/detail_frame.png"
DST = ROOT / "client/godot/assets/ui/chrome/detail_frame_shop.png"

# Ornate red-gold border sample (matches outer rim of the source PNG).
BORDER_GOLD = (180, 130, 40, 235)


def is_gem(r: int, g: int, b: int, a: int) -> bool:
	"""Saturated sapphire/emerald or their near-white facet glow."""
	if a < 40:
		return False
	# Blue sapphire: B dominates R/G.
	if b > r + 30 and b > g + 12:
		return True
	# Green emerald: G dominates R/B.
	if g > r + 30 and g > b + 12:
		return True
	# Gem facet / soft glow: near-white (desaturates to grey dots if left).
	if r > 200 and g > 200 and b > 200 and abs(r - g) < 40 and abs(g - b) < 40:
		return True
	return False


def paint_corner(img: Image.Image, rect: tuple[int, int, int, int]) -> int:
	"""Replace gem (+1px fringe) pixels inside rect with border gold. Returns count."""
	x0, y0, x1, y1 = rect
	pixels = img.load()
	w, h = img.size
	marked: set[tuple[int, int]] = set()
	for y in range(y0, y1):
		for x in range(x0, x1):
			r, g, b, a = pixels[x, y]
			if is_gem(r, g, b, a):
				marked.add((x, y))
	# Expand one pixel so translucent gem fringes (often desaturate to grey) go too.
	fringe: set[tuple[int, int]] = set()
	for x, y in marked:
		for dy in (-1, 0, 1):
			for dx in (-1, 0, 1):
				nx, ny = x + dx, y + dy
				if x0 <= nx < x1 and y0 <= ny < y1 and 0 <= nx < w and 0 <= ny < h:
					if (nx, ny) not in marked:
						fringe.add((nx, ny))
	for x, y in marked | fringe:
		pixels[x, y] = BORDER_GOLD
	return len(marked)


def main() -> None:
	im = Image.open(SRC).convert("RGBA")
	w, h = im.size
	assert (w, h) == (512, 512), f"unexpected size {w}x{h}"
	patches = [
		(8, 8, 64, 64),  # TL sapphire
		(w - 64, 8, w - 8, 64),  # TR emerald
		(w - 64, h - 64, w - 8, h - 8),  # BR sapphire
	]
	total = 0
	for rect in patches:
		total += paint_corner(im, rect)
	DST.parent.mkdir(parents=True, exist_ok=True)
	im.save(DST, "PNG")
	print(f"Wrote {DST} (painted {total} gem pixels → border gold)")


if __name__ == "__main__":
	main()
