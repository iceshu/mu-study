#!/usr/bin/env python3
"""Polish and repair UI chrome assets under client/godot/assets/ui/chrome/.

Fixes:
1. Replaces hollow/torn panel_frame.png with an opaque dark-obsidian + sculpted gold 9-slice frame.
2. Replaces debug-dot detail_frame.png & detail_frame_shop.png with opaque dark-crimson + clean gold filigree frames.
3. Replaces checkerboard-fringed attr_divider.png with a crisp metallic gold divider & ruby diamond crest.
4. Strips exterior alpha-checkerboard fringes from btn_normal, btn_pressed, panel_title_bar,
   slot_selected, btn_attack_frame, btn_skill_frame, btn_potion_frame, badge_enhance.
5. Generates btn_disabled.png for disabled button states.
6. Grades login_bg.png into a moody dark-fantasy twilight palette with smooth radial vignette.
"""
from __future__ import annotations

import math
import pathlib
import random
from collections import deque

from PIL import Image, ImageDraw, ImageEnhance, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[1]
CHROME = ROOT / "client/godot/assets/ui/chrome"


def _clamp(v: float, lo: int = 0, hi: int = 255) -> int:
    return max(lo, min(hi, int(round(v))))


def _lerp_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
    return (
        _clamp(c1[0] + (c2[0] - c1[0]) * t),
        _clamp(c1[1] + (c2[1] - c1[1]) * t),
        _clamp(c1[2] + (c2[2] - c1[2]) * t),
    )


def _draw_beveled_frame(
    size: int,
    margin: int,
    top_rgb: tuple[int, int, int],
    bot_rgb: tuple[int, int, int],
    inner_alpha: int,
    crimson_accent: bool = False,
    corner_studs: bool = True,
) -> Image.Image:
    """Build a crisp 512x512 dark-fantasy metallic gold frame with solid shaded interior."""
    w = h = size
    im = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    px = im.load()

    rng = random.Random(42 if not crimson_accent else 99)
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.5
    pad = 4  # outer transparent padding for clean anti-aliased shadow

    # 1. Fill interior + gold rim pixel-by-pixel with beveled shading
    rim_outer = pad
    rim_inner = pad + 18  # 18px sculpted metallic border
    groove_end = rim_inner + 4

    for y in range(h):
        ty = y / max(1, h - 1)
        bg_base = _lerp_rgb(top_rgb, bot_rgb, ty)
        for x in range(w):
            d_edge = min(x, w - 1 - x, y, h - 1 - y)
            if d_edge < rim_outer:
                # Soft drop shadow outside outer border
                if d_edge >= 1:
                    a = int(110 * (d_edge / rim_outer))
                    px[x, y] = (4, 4, 8, a)
                continue

            # Corner miter distance
            dx_c = min(x, w - 1 - x) - rim_outer
            dy_c = min(y, h - 1 - y) - rim_outer

            if d_edge < rim_inner:
                # Sculpted metallic gold bevel profile
                u = (d_edge - rim_outer) / max(1, rim_inner - rim_outer - 1)  # 0 outer -> 1 inner
                # Outer dark bronze line -> bright specular ridge at u~0.28 -> warm gold -> dark inner edge
                if d_edge == rim_outer:
                    col = (46, 30, 12)
                elif d_edge == rim_inner - 1:
                    col = (52, 34, 12)
                elif u < 0.25:
                    col = _lerp_rgb((118, 84, 30), (242, 210, 122), u / 0.25)
                elif u < 0.55:
                    col = _lerp_rgb((242, 210, 122), (186, 140, 56), (u - 0.25) / 0.30)
                else:
                    col = _lerp_rgb((186, 140, 56), (92, 64, 22), (u - 0.55) / 0.45)

                # Directional top-left light boost
                light = 1.0 + 0.14 * (1.0 - (x + y) / (w + h))
                # Subtle brushed metal micro-variation
                n = rng.randint(-5, 5)
                px[x, y] = (
                    _clamp(col[0] * light + n),
                    _clamp(col[1] * light + n),
                    _clamp(col[2] * light + n),
                    255,
                )
            elif d_edge < groove_end:
                # Recessed bronze-obsidian inner channel + thin inner gold hairline
                if d_edge == groove_end - 1:
                    px[x, y] = (158, 118, 44, 235)
                else:
                    px[x, y] = (14, 12, 16, 252)
            else:
                # Interior fill: subtle radial vignette + micro-grain
                nx = (x - cx) / (cx - groove_end)
                ny = (y - cy) / (cy - groove_end)
                r2 = min(1.0, nx * nx * 0.55 + ny * ny * 0.55)
                vig = 1.0 - 0.30 * r2
                # Inner shadow near frame border
                d_in = d_edge - groove_end
                if d_in < 18:
                    vig *= 0.72 + 0.28 * (d_in / 18.0)
                n = rng.randint(-3, 3)
                px[x, y] = (
                    _clamp(bg_base[0] * vig + n),
                    _clamp(bg_base[1] * vig + n),
                    _clamp(bg_base[2] * vig + n),
                    inner_alpha,
                )

    draw = ImageDraw.Draw(im)

    # 2. Corner ornate metallic brackets + optional sculpted ruby/gold studs
    bracket_len = 46
    bracket_w = 10
    gold_hi = (252, 224, 138, 255)
    gold_mid = (196, 150, 62, 255)
    gold_dark = (68, 46, 16, 255)

    corners = [
        (rim_outer, rim_outer, 1, 1),
        (w - 1 - rim_outer, rim_outer, -1, 1),
        (rim_outer, h - 1 - rim_outer, 1, -1),
        (w - 1 - rim_outer, h - 1 - rim_outer, -1, -1),
    ]
    for cx0, cy0, sx, sy in corners:
        # L-shaped raised plate
        pts_h = [
            (cx0, cy0),
            (cx0 + sx * bracket_len, cy0),
            (cx0 + sx * (bracket_len - 8), cy0 + sy * bracket_w),
            (cx0 + sx * bracket_w, cy0 + sy * bracket_w),
            (cx0 + sx * bracket_w, cy0 + sy * (bracket_len - 8)),
            (cx0, cy0 + sy * bracket_len),
        ]
        draw.polygon(pts_h, fill=gold_mid, outline=gold_dark)
        # Inner corner highlight bevel
        draw.line([(cx0 + sx * 3, cy0 + sy * 3), (cx0 + sx * (bracket_len - 6), cy0 + sy * 3)], fill=gold_hi, width=2)
        draw.line([(cx0 + sx * 3, cy0 + sy * 3), (cx0 + sx * 3, cy0 + sy * (bracket_len - 6))], fill=gold_hi, width=2)

        # Diagonal inner filigree spur
        spur_x = cx0 + sx * 24
        spur_y = cy0 + sy * 24
        draw.polygon(
            [
                (cx0 + sx * 14, cy0 + sy * 14),
                (spur_x + sx * 6, cy0 + sy * 16),
                (spur_x, spur_y),
                (cx0 + sx * 16, spur_y + sy * 6),
            ],
            fill=gold_mid,
            outline=gold_dark,
        )

        # Corner stud: gold diamond (or warm dark ruby if corner_studs)
        scx = cx0 + sx * 12
        scy = cy0 + sy * 12
        r_stud = 6
        diamond = [(scx, scy - r_stud), (scx + r_stud, scy), (scx, scy + r_stud), (scx - r_stud, scy)]
        if corner_studs:
            draw.polygon(diamond, fill=(168, 28, 34, 255), outline=gold_hi)
            draw.point((scx - 1, scy - 2), fill=(255, 210, 200, 255))
        else:
            draw.polygon(diamond, fill=gold_hi, outline=gold_dark)

    # 3. Mid-edge small sculpted diamond rivets (top/bottom/left/right)
    mid = w // 2
    for rx, ry in [(mid, rim_outer + 9), (mid, h - 1 - rim_outer - 9), (rim_outer + 9, mid), (w - 1 - rim_outer - 9, mid)]:
        d = [(rx, ry - 5), (rx + 5, ry), (rx, ry + 5), (rx - 5, ry)]
        draw.polygon(d, fill=gold_hi, outline=gold_dark)

    return im


def build_attr_divider(width: int = 512, height: int = 34) -> Image.Image:
    im = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    draw = ImageDraw.Draw(im)
    mid_y = height // 2
    mid_x = width // 2

    # Tapered gold bar
    pts = [
        (14, mid_y),
        (mid_x - 24, mid_y - 3),
        (mid_x + 24, mid_y - 3),
        (width - 14, mid_y),
        (mid_x + 24, mid_y + 3),
        (mid_x - 24, mid_y + 3),
    ]
    draw.polygon(pts, fill=(176, 132, 48, 240), outline=(62, 42, 14, 230))
    draw.line([(26, mid_y - 1), (width - 26, mid_y - 1)], fill=(252, 224, 138, 230), width=1)

    # Side filigree curls
    for sx in (-1, 1):
        bx = mid_x + sx * 26
        draw.arc([bx - 12 if sx < 0 else bx, mid_y - 9, bx if sx < 0 else bx + 12, mid_y + 1], 0, 180, fill=(214, 168, 72, 220), width=2)
        draw.arc([bx - 12 if sx < 0 else bx, mid_y - 1, bx if sx < 0 else bx + 12, mid_y + 9], 180, 360, fill=(214, 168, 72, 220), width=2)

    # Central sculpted diamond clasp + ruby core
    outer = [(mid_x, mid_y - 12), (mid_x + 14, mid_y), (mid_x, mid_y + 12), (mid_x - 14, mid_y)]
    draw.polygon(outer, fill=(210, 164, 68, 255), outline=(58, 38, 12, 255))
    inner = [(mid_x, mid_y - 7), (mid_x + 8, mid_y), (mid_x, mid_y + 7), (mid_x - 8, mid_y)]
    draw.polygon(inner, fill=(182, 28, 36, 255), outline=(255, 226, 148, 255))
    draw.point((mid_x - 2, mid_y - 2), fill=(255, 225, 220, 255))

    return im


def clean_checkerboard_fringe(path: pathlib.Path) -> int:
    """Flood-fill from edges to remove exterior semi-transparent / grey checkerboard halo pixels."""
    if not path.exists():
        return 0
    im = Image.open(path).convert("RGBA")
    w, h = im.size
    px = im.load()

    def is_fringe(r: int, g: int, b: int, a: int) -> bool:
        if a < 238:
            return True
        # Opaque grey/beige checkerboard squares baked on outer edge (low saturation, mid-bright)
        chroma = max(r, g, b) - min(r, g, b)
        lum = (r + g + b) / 3.0
        if chroma <= 28 and lum >= 85:
            return True
        return False

    visited = bytearray(w * h)
    q: deque[tuple[int, int]] = deque()
    for x in range(w):
        for y in (0, h - 1):
            idx = y * w + x
            if not visited[idx] and is_fringe(*px[x, y]):
                visited[idx] = 1
                q.append((x, y))
    for y in range(h):
        for x in (0, w - 1):
            idx = y * w + x
            if not visited[idx] and is_fringe(*px[x, y]):
                visited[idx] = 1
                q.append((x, y))

    removed = 0
    while q:
        x, y = q.popleft()
        if px[x, y][3] != 0:
            px[x, y] = (0, 0, 0, 0)
            removed += 1
        for nx, ny in ((x - 1, y), (x + 1, y), (x, y - 1), (x, y + 1)):
            if 0 <= nx < w and 0 <= ny < h:
                idx = ny * w + nx
                if not visited[idx] and is_fringe(*px[nx, ny]):
                    visited[idx] = 1
                    q.append((nx, ny))

    if removed > 0:
        im.save(path, "PNG")
    return removed


def build_disabled_button() -> None:
    src = CHROME / "btn_normal.png"
    dst = CHROME / "btn_disabled.png"
    if not src.exists():
        return
    im = Image.open(src).convert("RGBA")
    r, g, b, a = im.split()
    rgb = Image.merge("RGB", (r, g, b))
    # Desaturate + darken into muted carved slate-iron
    rgb = ImageEnhance.Color(rgb).enhance(0.22)
    rgb = ImageEnhance.Brightness(rgb).enhance(0.48)
    out = Image.merge("RGBA", (*rgb.split(), a))
    out.save(dst, "PNG")


def grade_login_bg() -> None:
    """Grade login_bg.png into a moody dark-fantasy twilight citadel with smooth vignette."""
    path = CHROME / "login_bg.png"
    if not path.exists():
        return
    im = Image.open(path).convert("RGB")
    if im.size[0] > 1280:
        im = im.resize((1280, 720), Image.Resampling.LANCZOS)
    w, h = im.size
    # Darken & cool down daylight tones while keeping golden highlights warm
    im = ImageEnhance.Color(im).enhance(0.75)
    im = ImageEnhance.Contrast(im).enhance(1.18)
    px = im.load()
    cx = (w - 1) * 0.5
    cy = (h - 1) * 0.48
    for y in range(h):
        ny = (y - cy) / (h * 0.55)
        for x in range(w):
            nx = (x - cx) / (w * 0.55)
            r2 = nx * nx + ny * ny
            # Smooth vignette: brighter warm-lit center (~0.52), deep midnight edges (~0.16)
            vig = 0.54 * math.exp(-0.55 * r2) + 0.12
            r, g, b = px[x, y]
            # Cool midnight shadow tint + warm gold preservation
            warmth = max(0, r - b) / 255.0
            nr = r * vig * (0.86 + 0.28 * warmth)
            ng = g * vig * (0.88 + 0.10 * warmth)
            nb = b * vig * (1.06 - 0.14 * warmth) + 5.0 * (1.0 - min(1.0, r2 * 0.4))
            px[x, y] = (_clamp(nr), _clamp(ng), _clamp(nb))
    im.save(path, "PNG", optimize=True)


def main() -> None:
    # 1. Clean checkerboard fringes on existing ornate frames/buttons
    for fname in [
        "btn_normal.png",
        "btn_pressed.png",
        "panel_title_bar.png",
        "slot_selected.png",
        "slot_empty.png",
        "btn_attack_frame.png",
        "btn_skill_frame.png",
        "btn_potion_frame.png",
        "badge_enhance.png",
    ]:
        n = clean_checkerboard_fringe(CHROME / fname)
        print(f"cleaned {fname}: {n} fringe px")

    # 2. Build opaque dark-obsidian panel_frame.png (512x512, clean 64px 9-slice)
    panel = _draw_beveled_frame(
        512, 64,
        top_rgb=(20, 26, 44),
        bot_rgb=(10, 13, 22),
        inner_alpha=246,
        crimson_accent=False,
        corner_studs=True,
    )
    panel.save(CHROME / "panel_frame.png", "PNG")
    print("wrote panel_frame.png 512x512")

    # 3. Build opaque dark-crimson-obsidian detail_frame.png & gem-free detail_frame_shop.png
    detail = _draw_beveled_frame(
        512, 64,
        top_rgb=(32, 14, 18),
        bot_rgb=(15, 9, 13),
        inner_alpha=248,
        crimson_accent=True,
        corner_studs=True,
    )
    detail.save(CHROME / "detail_frame.png", "PNG")
    detail_shop = _draw_beveled_frame(
        512, 64,
        top_rgb=(32, 14, 18),
        bot_rgb=(15, 9, 13),
        inner_alpha=248,
        crimson_accent=True,
        corner_studs=False,
    )
    detail_shop.save(CHROME / "detail_frame_shop.png", "PNG")
    print("wrote detail_frame.png & detail_frame_shop.png 512x512")

    # 4. Build crisp attr_divider.png
    div = build_attr_divider(512, 34)
    div.save(CHROME / "attr_divider.png", "PNG")
    print("wrote attr_divider.png 512x34")

    # 5. Disabled button variant
    build_disabled_button()
    print("wrote btn_disabled.png")

    # 6. Grade login_bg.png
    grade_login_bg()
    print("graded login_bg.png")


if __name__ == "__main__":
    main()
