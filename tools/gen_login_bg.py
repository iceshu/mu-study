#!/usr/bin/env python3
"""Self-draw login vertical gradient matching MuTheme LOGIN_* palette (A9)."""
from __future__ import annotations

from pathlib import Path

from PIL import Image

OUT = Path(__file__).resolve().parents[1] / "client/godot/assets/ui/chrome"
OUT.mkdir(parents=True, exist_ok=True)

# MuTheme LOGIN_BG ≈ (0.04, 0.05, 0.09) — cooler gray-blue, no new hues.
LOGIN_TOP = (18, 22, 36, 255)  # slightly brighter deep blue
LOGIN_BOT = (6, 8, 14, 255)  # near-black bottom


def lerp(a: tuple[int, int, int, int], b: tuple[int, int, int, int], t: float) -> tuple[int, int, int, int]:
    return tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(4))  # type: ignore[return-value]


def make_login_bg(size: int = 512) -> None:
    img = Image.new("RGBA", (size, size))
    pix = img.load()
    for y in range(size):
        t = y / max(1, size - 1)
        # Ease toward darker bottom so mid-panel stays readable.
        eased = t * t * (3.0 - 2.0 * t)
        c = lerp(LOGIN_TOP, LOGIN_BOT, eased)
        for x in range(size):
            pix[x, y] = c
    path = OUT / "login_bg.png"
    img.save(path, "PNG", optimize=True)
    print(f"wrote {path.name} {img.size} mode={img.mode} bytes={path.stat().st_size}")


if __name__ == "__main__":
    make_login_bg()
