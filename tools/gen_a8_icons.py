#!/usr/bin/env python3
"""Generate A8 missing item/skill icons via OpenAI gpt-image-1-mini.

Replaces placeholder-copy item_30–34 / item_411–413 and adds skill_1.webp.
Fallback: PIL self-drawn muted-gold silhouettes (project-owned), like A3.
"""
from __future__ import annotations

import json
import pathlib
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[1]
ICON_OUT = ROOT / "client/godot/assets/ui/icons"
SKILL_OUT = ROOT / "client/godot/assets/ui/skills"
WORK = pathlib.Path.home() / "workspace/verification/ui-art/a8/gen"
TOOL = pathlib.Path.home() / "workspace/custom-connectors/custom.openai/bin/openai_image.py"
SUFFIX = (
    "mobile RPG item icon, dark fantasy, muted gold rim, centered subject, "
    "soft rim light, solid transparent background, no text, no watermark, square composition"
)
GOLD = (198, 162, 74, 255)
GOLD_SOFT = (198, 162, 74, 160)
BRONZE = (166, 120, 64, 230)
BRONZE_SOFT = (166, 120, 64, 170)

# tplId → (dest stem, English prompt subject, Chinese name for logs)
ITEM_JOBS = [
    (30, "item_30", "ornate bronze knight helmet icon", "青铜盔"),
    (31, "item_31", "ornate bronze chest plate armor icon", "青铜甲"),
    (32, "item_32", "ornate bronze armored leggings icon", "青铜裤"),
    (33, "item_33", "ornate bronze armored gauntlets icon", "青铜手套"),
    (34, "item_34", "ornate bronze armored boots icon", "青铜靴"),
    (
        411,
        "item_411",
        "grand fairy spirit wings II icon, double layered emerald feather wings, "
        "larger and more ornate than simple fairy wings, gold filigree tips, "
        "visibly upgraded tier",
        "精灵之翼Ⅱ",
    ),
    (
        412,
        "item_412",
        "grand angelic wings II icon, triple layered radiant white feather wings, "
        "larger and more ornate than simple angel wings, muted gold trim, "
        "visibly upgraded tier",
        "天使之翼Ⅱ",
    ),
    (
        413,
        "item_413",
        "grand demonic wings II icon, double layered crimson bat membrane wings "
        "with extra bone spikes, larger and more ornate than simple demon wings, "
        "visibly upgraded tier",
        "恶魔之翼Ⅱ",
    ),
]

SKILL_PROMPT = (
    "dash skill icon, warrior charging forward with wind trail streaks, "
    "motion blur speed lines, centered subject with generous margin from edges, "
    "dark fantasy, muted gold rim, soft rim light, solid dark background, "
    "no text, no watermark, square composition"
)


def run_gpt(prompt: str, raw_path: pathlib.Path) -> bool:
    raw_path.parent.mkdir(parents=True, exist_ok=True)
    for attempt in range(2):
        p = subprocess.run(
            [
                "python3",
                str(TOOL),
                "--model",
                "gpt-image-1-mini",
                "--size",
                "1024x1024",
                "--prompt",
                prompt,
                "--out",
                str(raw_path),
            ],
            capture_output=True,
            text=True,
        )
        log = WORK / f"{raw_path.stem}-{attempt}.log"
        log.write_text(p.stdout + "\n" + p.stderr)
        print(p.stdout.strip() or p.stderr.strip())
        if p.returncode == 0 and raw_path.exists() and raw_path.stat().st_size > 1000:
            return True
    return False


def key_out_background(im: Image.Image, thr: int = 38) -> Image.Image:
    """Make near-corner / near-black / near-white pixels transparent (A3 legacy)."""
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    samples = [px[2, 2], px[w - 3, 2], px[2, h - 3], px[w - 3, h - 3]]
    bg = tuple(sorted(samples, key=lambda c: sum(c[:3]))[len(samples) // 2])
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            dist = abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2])
            dark = r < 28 and g < 32 and b < 48
            light = r > 235 and g > 235 and b > 235
            if dist <= thr or dark or light:
                opx[x, y] = (r, g, b, 0)
            else:
                opx[x, y] = (r, g, b, a)
    return out


def flood_key_background(im: Image.Image, thr: int = 52) -> Image.Image:
    """Corner flood-fill keying — keeps dark bronze subjects that global dark-punch would eat."""
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    samples = [px[2, 2], px[w - 3, 2], px[2, h - 3], px[w - 3, h - 3]]
    bg = tuple(sorted(samples, key=lambda c: sum(c[:3]))[len(samples) // 2])[:3]
    visited = [[False] * w for _ in range(h)]
    stack = [
        (2, 2),
        (w - 3, 2),
        (2, h - 3),
        (w - 3, h - 3),
        (w // 2, 2),
        (w // 2, h - 3),
        (2, h // 2),
        (w - 3, h // 2),
    ]
    mark: set[tuple[int, int]] = set()
    while stack:
        x, y = stack.pop()
        if x < 0 or y < 0 or x >= w or y >= h or visited[y][x]:
            continue
        r, g, b, _a = px[x, y]
        dist = abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2])
        light = r > 235 and g > 235 and b > 235
        if dist > thr and not light:
            continue
        visited[y][x] = True
        mark.add((x, y))
        stack.extend([(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)])
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            if (x, y) in mark:
                continue
            opx[x, y] = px[x, y]
    return out


def autocrop_alpha(im: Image.Image, pad: int = 8) -> Image.Image:
    bbox = im.getbbox()
    if not bbox:
        return im
    l, t, r, b = bbox
    l = max(0, l - pad)
    t = max(0, t - pad)
    r = min(im.size[0], r + pad)
    b = min(im.size[1], b + pad)
    return im.crop((l, t, r, b))


def fit_canvas(im: Image.Image, size: tuple[int, int], scale: float = 0.88) -> Image.Image:
    tw, th = size
    im = im.convert("RGBA")
    iw, ih = im.size
    s = min((tw * scale) / max(1, iw), (th * scale) / max(1, ih))
    nw, nh = max(1, int(iw * s)), max(1, int(ih * s))
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.paste(im, ((tw - nw) // 2, (th - nh) // 2), im)
    return canvas


def usable_subject(im: Image.Image, min_px: int = 800) -> bool:
    if im.mode != "RGBA":
        im = im.convert("RGBA")
    alpha = im.getchannel("A")
    hist = alpha.histogram()
    opaque = sum(hist[32:])
    return opaque >= min_px and im.getbbox() is not None


def pil_item_icon(tpl_id: int, size: int = 128) -> Image.Image:
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = cy = size // 2
    d.ellipse((6, 6, size - 7, size - 7), outline=(198, 162, 74, 120), width=2)
    if tpl_id == 30:  # helmet
        d.ellipse((36, 34, 92, 88), fill=BRONZE_SOFT)
        d.rectangle((38, 62, 90, 92), fill=BRONZE_SOFT)
        d.polygon([(cx, 22), (cx - 22, 48), (cx + 22, 48)], fill=GOLD)
        d.rectangle((54, 70, 74, 86), fill=(40, 30, 20, 200))
    elif tpl_id == 31:  # armor
        d.rounded_rectangle((36, 28, 92, 104), radius=12, fill=BRONZE_SOFT)
        d.polygon([(cx, 28), (36, 52), (92, 52)], fill=GOLD)
        d.rectangle((58, 56, 70, 92), fill=GOLD)
    elif tpl_id == 32:  # pants
        d.rectangle((46, 28, 82, 48), fill=GOLD)
        d.rounded_rectangle((38, 44, 60, 108), radius=8, fill=BRONZE_SOFT)
        d.rounded_rectangle((68, 44, 90, 108), radius=8, fill=BRONZE_SOFT)
    elif tpl_id == 33:  # gloves
        d.rounded_rectangle((28, 40, 56, 96), radius=8, fill=BRONZE_SOFT)
        d.rounded_rectangle((72, 40, 100, 96), radius=8, fill=BRONZE_SOFT)
        d.ellipse((32, 28, 52, 48), fill=GOLD)
        d.ellipse((76, 28, 96, 48), fill=GOLD)
    elif tpl_id == 34:  # boots
        d.rounded_rectangle((30, 36, 56, 90), radius=8, fill=BRONZE_SOFT)
        d.rounded_rectangle((72, 36, 98, 90), radius=8, fill=BRONZE_SOFT)
        d.rectangle((26, 84, 60, 104), fill=GOLD)
        d.rectangle((68, 84, 102, 104), fill=GOLD)
    elif tpl_id == 411:  # fairy wings II
        d.polygon([(cx, 48), (18, 24), (22, 96), (cx, 78)], fill=(70, 160, 90, 180))
        d.polygon([(cx, 48), (110, 24), (106, 96), (cx, 78)], fill=(70, 160, 90, 180))
        d.polygon([(cx, 52), (30, 36), (34, 88), (cx, 72)], fill=(120, 200, 130, 200))
        d.polygon([(cx, 52), (98, 36), (94, 88), (cx, 72)], fill=(120, 200, 130, 200))
        d.ellipse((cx - 8, 68, cx + 8, 96), fill=GOLD)
    elif tpl_id == 412:  # angel wings II
        d.polygon([(cx, 48), (14, 22), (20, 98), (cx, 78)], fill=(230, 230, 235, 190))
        d.polygon([(cx, 48), (114, 22), (108, 98), (cx, 78)], fill=(230, 230, 235, 190))
        d.polygon([(cx, 52), (28, 34), (32, 90), (cx, 72)], fill=(255, 250, 230, 210))
        d.polygon([(cx, 52), (100, 34), (96, 90), (cx, 72)], fill=(255, 250, 230, 210))
        d.ellipse((cx - 8, 68, cx + 8, 96), fill=GOLD)
    elif tpl_id == 413:  # demon wings II
        d.polygon([(cx, 50), (12, 20), (24, 100), (cx, 80)], fill=(160, 40, 40, 190))
        d.polygon([(cx, 50), (116, 20), (104, 100), (cx, 80)], fill=(160, 40, 40, 190))
        d.polygon([(cx, 54), (28, 34), (36, 92), (cx, 74)], fill=(200, 60, 50, 210))
        d.polygon([(cx, 54), (100, 34), (92, 92), (cx, 74)], fill=(200, 60, 50, 210))
        d.polygon([(20, 18), (28, 8), (30, 28)], fill=GOLD)
        d.polygon([(108, 18), (100, 8), (98, 28)], fill=GOLD)
        d.ellipse((cx - 8, 70, cx + 8, 98), fill=GOLD)
    else:
        d.ellipse((24, 24, 104, 104), fill=GOLD_SOFT)
    return im.filter(ImageFilter.SMOOTH)


def pil_skill_dash(size: int = 1024) -> Image.Image:
    im = Image.new("RGB", (size, size), (18, 22, 32))
    d = ImageDraw.Draw(im)
    # wind streaks
    for i, y in enumerate(range(280, 760, 48)):
        x0 = 120 + (i % 3) * 30
        d.line([(x0, y), (x0 + 420, y - 40)], fill=(198, 162, 74), width=10)
        d.line([(x0 + 40, y + 18), (x0 + 380, y - 18)], fill=(120, 160, 200), width=4)
    # warrior silhouette charging right
    cx, cy = 560, 512
    d.ellipse((cx - 50, cy - 140, cx + 50, cy - 40), fill=(198, 162, 74))
    d.rounded_rectangle((cx - 70, cy - 40, cx + 70, cy + 100), radius=20, fill=(180, 150, 70))
    d.polygon([(cx + 70, cy - 10), (cx + 220, cy - 40), (cx + 70, cy + 30)], fill=(210, 180, 90))
    d.rounded_rectangle((cx - 40, cy + 90, cx - 5, cy + 220), radius=12, fill=(160, 130, 60))
    d.rounded_rectangle((cx + 5, cy + 90, cx + 40, cy + 200), radius=12, fill=(160, 130, 60))
    return im.filter(ImageFilter.SMOOTH)


def process_item(tpl_id: int, stem: str, raw: pathlib.Path | None) -> tuple[str, str]:
    dest = ICON_OUT / f"{stem}.png"
    if raw and raw.exists():
        # Prefer flood-fill (bronze/dark subjects survive); fall back to A3 global key.
        im = flood_key_background(Image.open(raw), thr=52)
        im = autocrop_alpha(im, pad=10)
        if not usable_subject(im, min_px=2000):
            im = key_out_background(Image.open(raw), thr=42)
            im = autocrop_alpha(im, pad=10)
        if usable_subject(im):
            im = fit_canvas(im, (128, 128), scale=0.88)
            im.save(dest)
            return "gpt-image-1-mini", str(dest)
    pil_item_icon(tpl_id, 128).save(dest)
    return "pil", str(dest)


def process_skill(raw: pathlib.Path | None) -> tuple[str, str]:
    dest = SKILL_OUT / "skill_1.webp"
    if raw and raw.exists():
        im = Image.open(raw).convert("RGB")
        # Keep square; leave margin for circular skill-pad crop.
        im = im.resize((1600, 1600), Image.Resampling.LANCZOS)
        im.save(dest, "WEBP", quality=90)
        return "gpt-image-1-mini", str(dest)
    pil_skill_dash(1600).save(dest, "WEBP", quality=90)
    return "pil", str(dest)


def main() -> int:
    WORK.mkdir(parents=True, exist_ok=True)
    ICON_OUT.mkdir(parents=True, exist_ok=True)
    SKILL_OUT.mkdir(parents=True, exist_ok=True)
    summary: dict = {}

    for tpl_id, stem, subject, cname in ITEM_JOBS:
        prompt = f"{subject}, {SUFFIX}"
        raw = WORK / f"{stem}_raw.png"
        ok = run_gpt(prompt, raw)
        # If GPT returned but key-out empties the subject, treat as failed and retry once more
        # via process_item's PIL fallback (run_gpt already tried twice).
        src, path = process_item(tpl_id, stem, raw if ok else None)
        # Second chance: if GPT file exists but postprocess fell to PIL because unusable,
        # try one more generation with a stronger subject prompt.
        if src == "pil" and ok:
            raw2 = WORK / f"{stem}_raw_retry.png"
            stronger = (
                f"{subject}, single centered object only, high contrast on plain dark "
                f"background, {SUFFIX}"
            )
            ok2 = run_gpt(stronger, raw2)
            src, path = process_item(tpl_id, stem, raw2 if ok2 else None)
        summary[stem] = {
            "tplId": tpl_id,
            "name": cname,
            "source": src,
            "path": path,
        }
        print(stem, cname, src, path)

    raw_skill = WORK / "skill_1_raw.png"
    ok = run_gpt(SKILL_PROMPT, raw_skill)
    src, path = process_skill(raw_skill if ok else None)
    summary["skill_1"] = {"id": 1, "name": "突进", "source": src, "path": path}
    print("skill_1", "突进", src, path)

    (WORK / "summary.json").write_text(
        json.dumps(summary, ensure_ascii=False, indent=2) + "\n"
    )
    print("done", summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
