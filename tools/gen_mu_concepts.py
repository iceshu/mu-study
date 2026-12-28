#!/usr/bin/env python3
"""Original MU-inspired concept sheets (not ripped game art).
Painted-style silhouettes matching docs/refs/MU-VISUAL-BRIEF.md palettes.
"""
from __future__ import annotations
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageFont

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "concepts")
os.makedirs(OUT, exist_ok=True)
W, H = 1024, 1280


def bg(draw, top, bot):
    for y in range(H):
        t = y / (H - 1)
        r = int(top[0] * (1 - t) + bot[0] * t)
        g = int(top[1] * (1 - t) + bot[1] * t)
        b = int(top[2] * (1 - t) + bot[2] * t)
        draw.line([(0, y), (W, y)], fill=(r, g, b))


def glow(img, cx, cy, radius, color, strength=0.55):
    overlay = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(overlay)
    for i in range(8, 0, -1):
        a = int(255 * strength * (i / 8) * 0.35)
        r = int(radius * (1.0 + (8 - i) * 0.18))
        d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(*color, a))
    return Image.alpha_composite(img.convert("RGBA"), overlay)


def poly(draw, pts, fill, outline=None, width=2):
    draw.polygon(pts, fill=fill, outline=outline)
    if outline and width > 1:
        draw.line(pts + [pts[0]], fill=outline, width=width)


def label(draw, text, y=40):
    try:
        font = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial Bold.ttf", 36)
        small = ImageFont.truetype("/System/Library/Fonts/Supplemental/Arial.ttf", 22)
    except Exception:
        font = ImageFont.load_default()
        small = font
    draw.text((40, y), text, fill=(240, 220, 180), font=font)
    draw.text((40, y + 48), "ORIGINAL CONCEPT — MU-inspired dark fantasy", fill=(160, 150, 140), font=small)


def concept_warrior():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    bg(d, (18, 16, 28), (8, 6, 12))
    # torch glow left
    img = glow(img, 180, 900, 220, (255, 120, 40), 0.45)
    img = glow(img, 520, 420, 160, (255, 180, 60), 0.25)
    d = ImageDraw.Draw(img)
    cx = 520
    gold = (200, 150, 32)
    gold_d = (140, 90, 18)
    red = (140, 28, 28)
    iron = (40, 44, 55)
    cape = (90, 10, 18)
    # cape
    poly(d, [(cx - 90, 480), (cx + 90, 480), (cx + 160, 980), (cx - 160, 980)], cape)
    # boots
    poly(d, [(cx - 95, 980), (cx - 25, 980), (cx - 15, 1080), (cx - 110, 1080)], iron)
    poly(d, [(cx + 25, 980), (cx + 95, 980), (cx + 110, 1080), (cx + 15, 1080)], iron)
    # legs
    poly(d, [(cx - 85, 780), (cx - 20, 780), (cx - 25, 980), (cx - 95, 980)], iron)
    poly(d, [(cx + 20, 780), (cx + 85, 780), (cx + 95, 980), (cx + 25, 980)], iron)
    # faulds gold
    poly(d, [(cx - 120, 720), (cx + 120, 720), (cx + 100, 800), (cx - 100, 800)], gold)
    # chest plates
    poly(d, [(cx - 110, 480), (cx + 110, 480), (cx + 95, 720), (cx - 95, 720)], iron)
    # red scale diamond on chest
    poly(d, [(cx, 520), (cx + 55, 600), (cx, 680), (cx - 55, 600)], red)
    # oversized pauldrons
    poly(d, [(cx - 220, 430), (cx - 80, 460), (cx - 90, 560), (cx - 240, 540)], gold)
    poly(d, [(cx + 80, 460), (cx + 220, 430), (cx + 240, 540), (cx + 90, 560)], gold)
    # pauldron spikes
    poly(d, [(cx - 210, 430), (cx - 180, 350), (cx - 150, 440)], gold_d)
    poly(d, [(cx + 150, 440), (cx + 180, 350), (cx + 210, 430)], gold_d)
    # arms + gauntlets
    poly(d, [(cx - 200, 540), (cx - 130, 520), (cx - 140, 700), (cx - 210, 720)], iron)
    poly(d, [(cx + 130, 520), (cx + 200, 540), (cx + 210, 720), (cx + 140, 700)], iron)
    poly(d, [(cx - 220, 700), (cx - 130, 690), (cx - 125, 760), (cx - 230, 770)], gold)
    poly(d, [(cx + 130, 690), (cx + 220, 700), (cx + 230, 770), (cx + 125, 760)], gold)
    # helm + horns
    poly(d, [(cx - 70, 320), (cx + 70, 320), (cx + 80, 460), (cx - 80, 460)], iron)
    poly(d, [(cx - 55, 380), (cx + 55, 380), (cx + 50, 420), (cx - 50, 420)], gold)  # visor
    poly(d, [(cx - 95, 300), (cx - 55, 250), (cx - 40, 330)], gold)  # horn L
    poly(d, [(cx + 40, 330), (cx + 55, 250), (cx + 95, 300)], gold)
    # dragon crest
    poly(d, [(cx - 20, 250), (cx, 180), (cx + 20, 250)], red)
    # greatsword
    blade = (190, 200, 220)
    poly(d, [(cx + 240, 420), (cx + 270, 420), (cx + 255, 1000), (cx + 245, 1000)], blade)
    poly(d, [(cx + 220, 400), (cx + 290, 400), (cx + 290, 430), (cx + 220, 430)], gold)
    img = glow(img, cx, 600, 90, (255, 160, 40), 0.35)
    d = ImageDraw.Draw(img)
    label(d, "Gold Dragon Warrior")
    d.text((40, H - 80), "Palette: gold plates + crimson scales + ember +13 glow", fill=(180, 160, 120))
    path = os.path.join(OUT, "concept_warrior_gold.png")
    img.save(path, "PNG")
    print("wrote", path)
    return path


def concept_mage():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    bg(d, (12, 18, 40), (4, 6, 16))
    img = glow(img, 620, 280, 200, (80, 160, 255), 0.5)
    d = ImageDraw.Draw(img)
    cx = 480
    robe = (20, 30, 90)
    trim = (64, 136, 255)
    skin = (200, 170, 150)
    # robe flare
    poly(d, [(cx - 70, 420), (cx + 70, 420), (cx + 160, 1050), (cx - 160, 1050)], robe)
    poly(d, [(cx - 90, 420), (cx + 90, 420), (cx + 80, 700), (cx - 80, 700)], robe)
    # trim hem + collar
    poly(d, [(cx - 150, 1000), (cx + 150, 1000), (cx + 160, 1050), (cx - 160, 1050)], trim)
    poly(d, [(cx - 60, 400), (cx + 60, 400), (cx + 70, 450), (cx - 70, 450)], trim)
    # sleeves
    poly(d, [(cx - 160, 450), (cx - 70, 430), (cx - 90, 650), (cx - 190, 670)], robe)
    poly(d, [(cx + 70, 430), (cx + 160, 450), (cx + 190, 670), (cx + 90, 650)], robe)
    # head + hood
    d.ellipse([cx - 45, 300, cx + 45, 400], fill=skin)
    poly(d, [(cx - 80, 320), (cx + 80, 320), (cx + 70, 420), (cx - 70, 420), (cx, 250)], (10, 16, 50))
    # staff
    staff = (70, 50, 30)
    d.rectangle([cx + 170, 250, cx + 190, 1050], fill=staff)
    d.ellipse([cx + 145, 180, cx + 215, 250], fill=(100, 180, 255))
    img = glow(img, cx + 180, 215, 70, (100, 200, 255), 0.7)
    d = ImageDraw.Draw(img)
    label(d, "Cobalt Staff Mage")
    d.text((40, H - 80), "Palette: cobalt robe + ice trim + orb emission", fill=(140, 170, 220))
    path = os.path.join(OUT, "concept_mage_staff.png")
    img.save(path, "PNG")
    print("wrote", path)
    return path


def concept_wings():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    bg(d, (20, 12, 18), (6, 4, 8))
    img = glow(img, 512, 520, 280, (255, 60, 40), 0.4)
    d = ImageDraw.Draw(img)
    bone = (200, 180, 140)
    mem = (150, 30, 40)
    # body stub
    d.ellipse([470, 520, 554, 700], fill=(50, 45, 55))
    # left wing
    poly(d, [(490, 560), (120, 280), (80, 420), (200, 520), (140, 680), (300, 620), (490, 620)], mem)
    # right wing
    poly(d, [(534, 560), (904, 280), (944, 420), (824, 520), (884, 680), (724, 620), (534, 620)], mem)
    # bones
    for pts in [
        [(512, 580), (140, 300)],
        [(512, 590), (200, 480)],
        [(512, 600), (160, 650)],
        [(512, 580), (884, 300)],
        [(512, 590), (824, 480)],
        [(512, 600), (864, 650)],
    ]:
        d.line(pts, fill=bone, width=10)
    img = glow(img, 200, 450, 100, (255, 80, 40), 0.35)
    img = glow(img, 824, 450, 100, (255, 80, 40), 0.35)
    d = ImageDraw.Draw(img)
    label(d, "Satan-Style Glowing Wings")
    d.text((40, H - 80), "Bat membrane + bone spars + crimson rim light", fill=(200, 140, 120))
    path = os.path.join(OUT, "concept_wings_glow.png")
    img.save(path, "PNG")
    print("wrote", path)
    return path


def concept_skeleton():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    bg(d, (16, 18, 22), (6, 6, 8))
    img = glow(img, 512, 360, 90, (255, 40, 20), 0.55)
    d = ImageDraw.Draw(img)
    bone = (216, 208, 184)
    dark = (30, 26, 34)
    cx = 512
    # legs
    d.rectangle([cx - 55, 700, cx - 35, 1000], fill=bone)
    d.rectangle([cx + 35, 700, cx + 55, 1000], fill=bone)
    d.ellipse([cx - 70, 990, cx - 20, 1040], fill=bone)
    d.ellipse([cx + 20, 990, cx + 70, 1040], fill=bone)
    # pelvis + spine + ribs
    d.ellipse([cx - 70, 660, cx + 70, 740], fill=bone)
    d.rectangle([cx - 12, 480, cx + 12, 680], fill=bone)
    for y in (520, 560, 600, 640):
        d.arc([cx - 90, y - 20, cx + 90, y + 40], 200, 340, fill=bone, width=8)
    # arms
    d.line([(cx - 20, 500), (cx - 140, 620), (cx - 160, 780)], fill=bone, width=14)
    d.line([(cx + 20, 500), (cx + 140, 620), (cx + 160, 780)], fill=bone, width=14)
    # skull
    d.ellipse([cx - 70, 300, cx + 70, 460], fill=bone)
    d.ellipse([cx - 50, 420, cx + 50, 480], fill=bone)  # jaw
    d.ellipse([cx - 40, 360, cx - 10, 390], fill=(20, 5, 5))
    d.ellipse([cx + 10, 360, cx + 40, 390], fill=(20, 5, 5))
    img = glow(img, cx - 25, 375, 28, (255, 40, 15), 0.8)
    img = glow(img, cx + 25, 375, 28, (255, 40, 15), 0.8)
    d = ImageDraw.Draw(img)
    # scrap pauldrons
    poly(d, [(cx - 130, 470), (cx - 40, 490), (cx - 50, 560), (cx - 140, 540)], dark)
    poly(d, [(cx + 40, 490), (cx + 130, 470), (cx + 140, 540), (cx + 50, 560)], dark)
    # rusty blade
    d.rectangle([cx + 170, 700, cx + 190, 980], fill=(100, 70, 40))
    label(d, "Lorencia Skeleton")
    d.text((40, H - 80), "Exposed ribs, red eye sockets, scrap dark armor", fill=(180, 170, 150))
    path = os.path.join(OUT, "concept_skeleton.png")
    img.save(path, "PNG")
    print("wrote", path)
    return path


def concept_spider():
    img = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(img)
    bg(d, (22, 14, 18), (8, 4, 6))
    img = glow(img, 512, 520, 180, (255, 50, 30), 0.35)
    d = ImageDraw.Draw(img)
    car = (35, 22, 28)
    belly = (70, 22, 28)
    # abdomen + cephalothorax
    d.ellipse([340, 480, 700, 820], fill=car)
    d.ellipse([400, 360, 640, 580], fill=belly)
    # eyes
    for x, y in [(470, 420), (540, 420), (450, 450), (560, 450), (505, 400)]:
        d.ellipse([x - 12, y - 10, x + 12, y + 10], fill=(255, 60, 20))
    img = glow(img, 505, 430, 60, (255, 60, 20), 0.5)
    d = ImageDraw.Draw(img)
    # mandibles
    poly(d, [(460, 520), (430, 580), (470, 560)], (160, 150, 140))
    poly(d, [(560, 520), (590, 580), (550, 560)], (160, 150, 140))
    # legs
    for i, side in enumerate([-1, 1]):
        for j in range(4):
            y0 = 520 + j * 40
            x0 = 512 + side * 80
            x1 = 512 + side * (280 + j * 30)
            y1 = 380 + j * 90
            d.line([(x0, y0), (x1, y1), (x1 + side * 40, y1 + 120)], fill=car, width=16)
    label(d, "Field Spider")
    d.text((40, H - 80), "Bulbous abdomen, eye cluster, blood-red glow", fill=(180, 140, 140))
    path = os.path.join(OUT, "concept_spider.png")
    img.save(path, "PNG")
    print("wrote", path)
    return path


if __name__ == "__main__":
    for fn in (concept_warrior, concept_mage, concept_wings, concept_skeleton, concept_spider):
        fn()
    print("DONE concepts ->", OUT)
