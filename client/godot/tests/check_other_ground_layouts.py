"""Verify the visual snapshot against authoritative TMJ ground layers.
Run from any directory: python3 client/godot/tests/check_other_ground_layouts.py
No server files are modified; no runtime server dependency is introduced.
"""
import json
from pathlib import Path

root = Path(__file__).resolve().parents[3]
layouts = json.loads((root / "client/godot/assets/other_ground_layouts.json").read_text())
for mid, layout in layouts.items():
    tmj = json.loads((root / f"server/configs/maps/{mid}.tmj").read_text())
    actual = next(layer["data"] for layer in tmj["layers"] if layer["name"] == "ground")
    decoded = [tile for tile, count in layout["runs"] for _ in range(count)]
    assert (layout["width"], layout["height"]) == (tmj["width"], tmj["height"])
    assert actual == decoded, f"{mid}: regenerate visual ground snapshot after mapgen changes"
    print(f"PASS: {mid}: {len(decoded)} ground tile IDs match TMJ exactly")
