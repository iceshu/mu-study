#!/usr/bin/env python3
"""Generate A3 equip paperdoll + slot icons via OpenAI gpt-image-1-mini.

Fallback: PIL self-drawn muted-gold silhouettes (project-owned).
"""
from __future__ import annotations

import pathlib
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = pathlib.Path(__file__).resolve().parents[1]
OUT = ROOT / "client/godot/assets/ui/equip"
WORK = pathlib.Path.home() / "workspace/verification/ui-art/a3/gen"
TOOL = pathlib.Path.home() / "workspace/custom-connectors/custom.openai/bin/openai_image.py"
SUFFIX = (
    "mobile RPG item icon, dark fantasy, muted gold rim, centered subject, "
    "soft rim light, solid transparent background, no text, no watermark, square composition"
)
PAPERDOLL_PROMPT = (
    "flat solid gold armored warrior silhouette, front view, full body, single solid color, "
    "pure black background, high contrast, no shading, no gradient, no border, no frame, "
    "no text, no watermark"
)
SLOT_PROMPTS = {
    "weapon": "ornate fantasy sword icon, " + SUFFIX,
    "helmet": "fantasy knight helmet icon, " + SUFFIX,
    "armor": "fantasy chest plate armor icon, " + SUFFIX,
    "pants": "fantasy armored leggings icon, " + SUFFIX,
    "gloves": "fantasy armored gauntlets icon, " + SUFFIX,
    "boots": "fantasy armored boots icon, " + SUFFIX,
    "wings": "fantasy angelic feather wings icon, " + SUFFIX,
}
GOLD = (198, 162, 74, 255)
GOLD_SOFT = (198, 162, 74, 160)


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
        if p.returncode == 0 and raw_path.exists():
            return True
    return False


def key_out_background(im: Image.Image, thr: int = 38) -> Image.Image:
    """Make near-corner / near-black / near-white pixels transparent."""
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    samples = [px[2, 2], px[w - 3, 2], px[2, h - 3], px[w - 3, h - 3]]
    # Prefer the most common corner as bg.
    bg = samples[0]
    for s in samples[1:]:
        if sum(s[:3]) > sum(bg[:3]):
            # Prefer lighter corners as bg for dark subjects, else darker.
            pass
    # Use median-ish of corners.
    bg = tuple(sorted(samples, key=lambda c: sum(c[:3]))[len(samples) // 2])
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            dist = abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2])
            # Also punch very dark navy / very light canvases often returned by the model.
            dark = r < 28 and g < 32 and b < 48
            light = r > 235 and g > 235 and b > 235
            if dist <= thr or dark or light:
                opx[x, y] = (r, g, b, 0)
            else:
                opx[x, y] = (r, g, b, a)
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
    # Scale subject into target while keeping aspect.
    iw, ih = im.size
    s = min((tw * scale) / max(1, iw), (th * scale) / max(1, ih))
    nw, nh = max(1, int(iw * s)), max(1, int(ih * s))
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    canvas = Image.new("RGBA", size, (0, 0, 0, 0))
    canvas.paste(im, ((tw - nw) // 2, (th - nh) // 2), im)
    return canvas


def to_muted_gold_silhouette(im: Image.Image, alpha_scale: float = 1.0) -> Image.Image:
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    out = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    opx = out.load()
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a < 16:
                continue
            # Luma → soft gold alpha. Floor keeps the figure readable against a
            # busy map seen through the panel's transparent centre (A1).
            lum = (0.3 * r + 0.59 * g + 0.11 * b) / 255.0
            aa = int(max(100, min(235, a * alpha_scale * (0.45 + 0.55 * lum))))
            opx[x, y] = (198, 162, 74, aa)
    return out


def pil_paperdoll(size=(160, 280)) -> Image.Image:
    w, h = size
    im = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    cx = w // 2
    # Head
    d.ellipse((cx - 22, 18, cx + 22, 62), fill=GOLD_SOFT)
    # Helmet crest
    d.polygon([(cx, 8), (cx - 10, 28), (cx + 10, 28)], fill=GOLD)
    # Torso
    d.rounded_rectangle((cx - 36, 60, cx + 36, 150), radius=14, fill=GOLD_SOFT)
    # Arms
    d.rounded_rectangle((cx - 58, 70, cx - 34, 145), radius=10, fill=GOLD_SOFT)
    d.rounded_rectangle((cx + 34, 70, cx + 58, 145), radius=10, fill=GOLD_SOFT)
    # Belt
    d.rectangle((cx - 34, 140, cx + 34, 152), fill=GOLD)
    # Legs
    d.rounded_rectangle((cx - 30, 150, cx - 6, 250), radius=10, fill=GOLD_SOFT)
    d.rounded_rectangle((cx + 6, 150, cx + 30, 250), radius=10, fill=GOLD_SOFT)
    # Feet
    d.rounded_rectangle((cx - 34, 242, cx - 4, 268), radius=6, fill=GOLD)
    d.rounded_rectangle((cx + 4, 242, cx + 34, 268), radius=6, fill=GOLD)
    # Soften
    return im.filter(ImageFilter.SMOOTH)


def pil_slot_icon(kind: str, size=64) -> Image.Image:
    im = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    m = 8
    # subtle rim circle
    d.ellipse((4, 4, size - 5, size - 5), outline=(198, 162, 74, 120), width=2)
    if kind == "weapon":
        d.polygon([(32, 10), (38, 14), (30, 48), (24, 46)], fill=GOLD_SOFT)
        d.rectangle((22, 46, 42, 52), fill=GOLD)
        d.rectangle((30, 52, 34, 58), fill=GOLD)
    elif kind == "helmet":
        d.ellipse((16, 18, 48, 48), fill=GOLD_SOFT)
        d.rectangle((18, 34, 46, 48), fill=GOLD_SOFT)
        d.polygon([(32, 10), (20, 24), (44, 24)], fill=GOLD)
    elif kind == "armor":
        d.rounded_rectangle((18, 14, 46, 52), radius=8, fill=GOLD_SOFT)
        d.polygon([(32, 14), (18, 28), (46, 28)], fill=GOLD)
        d.rectangle((28, 30, 36, 48), fill=GOLD)
    elif kind == "pants":
        d.rectangle((22, 14, 42, 28), fill=GOLD)
        d.rounded_rectangle((18, 26, 30, 54), radius=6, fill=GOLD_SOFT)
        d.rounded_rectangle((34, 26, 46, 54), radius=6, fill=GOLD_SOFT)
    elif kind == "gloves":
        d.rounded_rectangle((14, 20, 30, 48), radius=6, fill=GOLD_SOFT)
        d.rounded_rectangle((34, 20, 50, 48), radius=6, fill=GOLD_SOFT)
        d.ellipse((16, 14, 28, 26), fill=GOLD)
        d.ellipse((36, 14, 48, 26), fill=GOLD)
    elif kind == "boots":
        d.rounded_rectangle((14, 18, 28, 46), radius=6, fill=GOLD_SOFT)
        d.rounded_rectangle((36, 18, 50, 46), radius=6, fill=GOLD_SOFT)
        d.rectangle((12, 42, 30, 52), fill=GOLD)
        d.rectangle((34, 42, 52, 52), fill=GOLD)
    elif kind == "wings":
        d.polygon([(32, 30), (8, 14), (10, 48), (32, 40)], fill=GOLD_SOFT)
        d.polygon([(32, 30), (56, 14), (54, 48), (32, 40)], fill=GOLD_SOFT)
        d.ellipse((28, 34, 36, 48), fill=GOLD)
    else:
        d.ellipse((m, m, size - m, size - m), fill=GOLD_SOFT)
    return im.filter(ImageFilter.SMOOTH)


def process_paperdoll(raw: pathlib.Path | None) -> tuple[str, str]:
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT / "paperdoll.png"
    if raw and raw.exists():
        im = key_out_background(Image.open(raw))
        im = autocrop_alpha(im, pad=12)
        im = to_muted_gold_silhouette(im, alpha_scale=1.0)
        im = fit_canvas(im, (160, 280), scale=0.92)
        im.save(dest)
        return "gpt", str(dest)
    pil_paperdoll((160, 280)).save(dest)
    return "pil", str(dest)


def process_slot(kind: str, raw: pathlib.Path | None) -> tuple[str, str]:
    OUT.mkdir(parents=True, exist_ok=True)
    dest = OUT / f"slot_{kind}.png"
    if raw and raw.exists():
        im = key_out_background(Image.open(raw), thr=42)
        im = autocrop_alpha(im, pad=10)
        im = fit_canvas(im, (64, 64), scale=0.82)
        im.save(dest)
        return "gpt", str(dest)
    pil_slot_icon(kind, 64).save(dest)
    return "pil", str(dest)


def main() -> int:
    WORK.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    summary = {}

    raw_pd = WORK / "paperdoll_raw.png"
    ok = run_gpt(PAPERDOLL_PROMPT, raw_pd)
    src, path = process_paperdoll(raw_pd if ok else None)
    summary["paperdoll"] = {"source": src, "path": path}
    print("paperdoll", src, path)

    for kind, prompt in SLOT_PROMPTS.items():
        raw = WORK / f"slot_{kind}_raw.png"
        ok = run_gpt(prompt, raw)
        src, path = process_slot(kind, raw if ok else None)
        summary[kind] = {"source": src, "path": path}
        print("slot", kind, src, path)

    (WORK / "summary.json").write_text(
        __import__("json").dumps(summary, ensure_ascii=False, indent=2) + "\n"
    )
    print("done", summary)
    return 0


if __name__ == "__main__":
    sys.exit(main())
