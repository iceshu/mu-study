#!/usr/bin/env python3
"""Generate UI_ATTR B5 detail chrome ornaments via GPT image + PIL fallback.

Outputs (under client/godot/assets/ui/chrome/):
  - detail_header.png  512×133
  - attr_divider.png   512×34
  - badge_enhance.png  96×96

Do NOT run the GPT branch without an API key. Default is --pil-only.
Prompts recorded here match the Muse-generated PNGs already in the worktree.
"""
from __future__ import annotations

import argparse
import pathlib
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "client/godot/assets/ui/chrome"
WORK = pathlib.Path.home() / "workspace/verification/ui-attr/B5/gen"
TOOL = pathlib.Path.home() / "workspace/custom-connectors/custom.openai/bin/openai_image.py"

SUFFIX = (
    "mobile RPG UI ornament, dark fantasy, muted gold rim, centered, soft rim light, "
    "solid transparent background, no text, no watermark"
)
# Actual Muse generation used a stronger alpha request:
ALPHA_SUFFIX = (
    "isolated object on a fully transparent background, PNG with alpha channel, "
    "no background color"
)

JOBS = [
    {
        "name": "detail_header",
        "size": (512, 133),
        "prompt": (
            "Wide horizontal ornamental header band for a mobile RPG item detail card, "
            "bright high-saturation polished gold filigree along top and bottom edges with corner flourishes, "
            "empty transparent center corridor for title text, no gem no sapphire no jewel centerpiece"
        ),
    },
    {
        "name": "attr_divider",
        "size": (512, 34),
        "prompt": (
            "Thin elegant horizontal divider line ornament, muted gold, small diamond centerpiece"
        ),
    },
    {
        "name": "badge_enhance",
        "size": (96, 96),
        "prompt": (
            "Small circular enhancement badge emblem, muted gold rim, glowing blue gemstone center"
        ),
    },
]

GOLD = (198, 162, 74, 230)
GOLD_SOFT = (198, 162, 74, 120)
SAPPHIRE = (60, 120, 220, 240)
SAPPHIRE_GLOW = (80, 160, 255, 90)


def run_gpt(prompt: str, raw_path: pathlib.Path) -> bool:
    raw_path.parent.mkdir(parents=True, exist_ok=True)
    full = f"{prompt}, {SUFFIX}, {ALPHA_SUFFIX}"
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
                full,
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


def fit_rgba(im: Image.Image, size: tuple[int, int]) -> Image.Image:
    im = im.convert("RGBA")
    # Keep aspect; pad transparent.
    im.thumbnail(size, Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    x = (size[0] - im.size[0]) // 2
    y = (size[1] - im.size[1]) // 2
    canvas.paste(im, (x, y), im)
    return canvas


def pil_header(size=(512, 133)) -> Image.Image:
    w, h = size
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    y0, y1 = 8, h - 9
    d.line([(12, y0), (w - 12, y0)], fill=GOLD, width=2)
    d.line([(12, y1), (w - 12, y1)], fill=GOLD, width=2)
    # Corner flourishes. Center stays empty so title text does not sit on a gem.
    for x in (16, w - 28):
        d.arc([x, y0 - 4, x + 12, y0 + 8], 0, 180, fill=GOLD_SOFT, width=2)
        d.arc([x, y1 - 8, x + 12, y1 + 4], 180, 360, fill=GOLD_SOFT, width=2)
    return im.filter(ImageFilter.GaussianBlur(radius=0.4))


def pil_divider(size=(512, 34)) -> Image.Image:
    w, h = size
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    mid = h // 2
    d.line([(20, mid), (w // 2 - 16, mid)], fill=GOLD, width=2)
    d.line([(w // 2 + 16, mid), (w - 20, mid)], fill=GOLD, width=2)
    cx = w // 2
    diamond = [(cx, mid - 7), (cx + 7, mid), (cx, mid + 7), (cx - 7, mid)]
    d.polygon(diamond, fill=SAPPHIRE, outline=GOLD)
    return im


def pil_badge(size=(96, 96)) -> Image.Image:
    w, h = size
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    pad = 6
    d.ellipse([pad, pad, w - pad, h - pad], fill=SAPPHIRE_GLOW, outline=GOLD, width=3)
    inner = 22
    d.ellipse([inner, inner, w - inner, h - inner], fill=SAPPHIRE, outline=GOLD, width=2)
    d.ellipse([w // 2 - 8, h // 2 - 10, w // 2 + 4, h // 2], fill=(210, 235, 255, 210))
    return im.filter(ImageFilter.GaussianBlur(radius=0.3))


PIL_BUILDERS = {
    "detail_header": pil_header,
    "attr_divider": pil_divider,
    "badge_enhance": pil_badge,
}


def write_job(job: dict, use_gpt: bool) -> pathlib.Path:
    OUT.mkdir(parents=True, exist_ok=True)
    WORK.mkdir(parents=True, exist_ok=True)
    name = job["name"]
    dest = OUT / f"{name}.png"
    size = tuple(job["size"])
    if use_gpt:
        raw = WORK / f"{name}_raw.png"
        if run_gpt(job["prompt"], raw):
            im = fit_rgba(Image.open(raw), size)
            im.save(dest)
            print(f"GPT → {dest} ({dest.stat().st_size} bytes)")
            return dest
        print(f"GPT failed for {name}; falling back to PIL", file=sys.stderr)
    im = PIL_BUILDERS[name](size)
    im.save(dest)
    print(f"PIL → {dest} ({dest.stat().st_size} bytes)")
    return dest


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__)
    ap.add_argument(
        "--pil-only",
        action="store_true",
        default=True,
        help="Skip GPT and only write PIL ornaments (default).",
    )
    ap.add_argument(
        "--gpt",
        action="store_true",
        help="Attempt GPT generation first (requires API key / openai_image.py).",
    )
    args = ap.parse_args()
    use_gpt = bool(args.gpt)
    if use_gpt and not TOOL.exists():
        print(f"missing GPT tool: {TOOL}", file=sys.stderr)
        return 2
    for job in JOBS:
        write_job(job, use_gpt=use_gpt)
    total = sum((OUT / f"{j['name']}.png").stat().st_size for j in JOBS)
    print(f"total bytes: {total}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
