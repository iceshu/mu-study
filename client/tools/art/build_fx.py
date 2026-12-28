#!/usr/bin/env python3
"""Skill effect strips art/fx/<name>.png, drawn procedurally (CC0, 本项目程序绘制).

    python3 client/tools/art/build_fx.py [fx_dir]

Each file is a horizontal strip of equal frames; sizes and counts are listed
in game/art.ts FX_SPECS and must match the calls below.
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw

OUT = sys.argv[1] if len(sys.argv) > 1 else "client/art/fx"

# ---------- helpers ----------
def newframe(w, h):
    return np.zeros((h, w, 4), np.float32)  # RGBA 0..1

def glow(f, cx, cy, r, color, strength=1.0, sigma_div=2.2):
    h, w, _ = f.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot(xx - cx, yy - cy)
    sigma = max(r / sigma_div, 1.0)
    m = np.exp(-(d * d) / (2 * sigma * sigma)) * strength
    m = np.clip(m, 0.0, 1.0)
    for c in range(3):
        f[..., c] += color[c] / 255.0 * m
    f[..., 3] = np.maximum(f[..., 3], m)
    return f

def disk(f, cx, cy, r, color, alpha, sigma_div=2.2):
    h, w, _ = f.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot(xx - cx, yy - cy)
    sigma = max(r / sigma_div, 1.0)
    m = np.exp(-(d * d) / (2 * sigma * sigma))
    m = np.clip(m, 0.0, 1.0) * alpha
    for c in range(3):
        f[..., c] += color[c] / 255.0 * m
    f[..., 3] = np.maximum(f[..., 3], m)
    return f

def to_pil(f):
    rgb = np.clip(f[..., :3], 0, 1) * 255
    a = np.clip(f[..., 3], 0, 1) * 255
    arr = np.dstack([rgb, a]).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")

def from_pil(img, w, h):
    arr = np.asarray(img.convert("RGBA")).astype(np.float32) / 255.0
    return arr[..., :4].copy()

def draw_ss(fw, fh, fn, SS=4):
    # returns a PIL RGBA image at fw*fh with fn drawing at SS supersample
    return Image.new("RGBA", (fw * SS, fh * SS), (0, 0, 0, 0)), SS

def downsample(img, fw, fh):
    return img.resize((fw, fh), Image.LANCZOS)

def save_strip(name, frames, fw, fh):
    W = fw * len(frames)
    strip = np.zeros((fh, W, 4), np.float32)
    for i, f in enumerate(frames):
        strip[:, i * fw:(i + 1) * fw] = f
    rgb = np.clip(strip[..., :3], 0, 1) * 255
    a = np.clip(strip[..., 3], 0, 1) * 255
    out = np.zeros((fh, W, 4), np.uint8)
    out[..., :3] = rgb.astype(np.uint8)
    out[..., 3] = a.astype(np.uint8)
    Image.fromarray(out, "RGBA").save(os.path.join(OUT, name + ".png"))
    print("saved", name, out.shape[1], "x", out.shape[0])

# =========================================================
# 1) slash  96x96 x6  白蓝剑弧斜向横扫
def arc_band(f, cx, cy, r, thick, ang_c, span, color, alpha):
    h, w, _ = f.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    dx = xx - cx
    dy = yy - cy
    d = np.hypot(dx, dy)
    ang = np.degrees(np.arctan2(dy, dx))
    diff = (ang - ang_c + 180) % 360 - 180
    am = np.clip(1 - np.abs(diff) / (span / 2), 0, 1)
    rm = np.clip(1 - np.abs(d - r) / (thick / 2), 0, 1)
    m = np.clip(am * rm, 0, 1) * alpha
    for c in range(3):
        f[..., c] += color[c] / 255.0 * m
    f[..., 3] = np.maximum(f[..., 3], m)
    return f

def make_slash():
    """A wide white-blue crescent that sweeps from upper left to lower right,
    growing from a sliver to a full arc and fading at the end."""
    fw, fh, n = 96, 96, 6
    cx, cy, r = 48, 50, 34
    frames = []
    for i in range(n):
        t = i / (n - 1)
        ang_c = -110 + t * 150
        span = 60 + 90 * min(t * 2, 1)
        fade = 1.0 if t < 0.75 else 1 - (t - 0.75) * 2.4
        f = newframe(fw, fh)
        arc_band(f, cx, cy, r, 26, ang_c - 20, span, (90, 150, 255), 0.55 * fade)
        arc_band(f, cx, cy, r, 18, ang_c, span, (210, 230, 255), 0.95 * fade)
        arc_band(f, cx, cy, r + 3, 7, ang_c + 6, span * 0.8, (255, 255, 255), 1.0 * fade)
        ax = cx + math.cos(math.radians(ang_c)) * r
        ay = cy + math.sin(math.radians(ang_c)) * r
        glow(f, ax, ay, r * 0.6, (120, 170, 255), strength=0.55 * fade)
        frames.append(f)
    save_strip("slash", frames, fw, fh)

# =========================================================
# 2) fire 96x96 x8 橙红火焰爆
def make_fire():
    fw, fh, n = 96, 96, 8
    cx, cy = 48, 52
    sizes = [0.45, 0.65, 0.85, 1.0, 1.0, 0.85, 0.7, 0.55]
    frames = []
    rng = np.random.default_rng(7)
    for i in range(n):
        f = newframe(fw, fh)
        s = sizes[i]
        R = 44 * s
        glow(f, cx, cy, R, (255, 90, 20), strength=0.9)      # 红外焰
        glow(f, cx, cy, R * 0.7, (255, 160, 40), strength=1.0)  # 橙
        glow(f, cx, cy, R * 0.4, (255, 235, 150), strength=1.0)  # 黄白核
        # 火舌：向上探出的亮点
        for k in range(5):
            ang = rng.uniform(-1.3, 1.3) + 0.0
            rr = rng.uniform(R * 0.3, R * 0.9)
            px = cx + math.cos(ang) * rr
            py = cy + math.sin(ang) * rr - R * 0.15
            glow(f, px, py, rng.uniform(6, 14), (255, 200, 80), strength=0.9)
        frames.append(f)
    save_strip("fire", frames, fw, fh)

# =========================================================
# 3) halfmoon 160x160 x6  360° 新月环扫：亮新月绕身一周，身后拖一圈渐隐的残影
def make_halfmoon():
    fw, fh, n = 160, 160, 6
    cx, cy, r = 80, 80, 56
    frames = []
    for i in range(n):
        f = newframe(fw, fh)
        ang = i / n * 360.0
        for k, back in enumerate(range(180, 0, -30)):
            arc_band(f, cx, cy, r, 24, ang - back, 80, (80, 140, 255), 0.12 + 0.09 * k)
        arc_band(f, cx, cy, r, 32, ang, 150, (170, 210, 255), 0.9)
        arc_band(f, cx, cy, r + 3, 12, ang + 8, 110, (250, 252, 255), 1.0)
        ax = cx + math.cos(math.radians(ang)) * r
        ay = cy + math.sin(math.radians(ang)) * r
        glow(f, ax, ay, r * 0.45, (190, 225, 255), strength=0.7)
        frames.append(f)
    save_strip("halfmoon", frames, fw, fh)

# =========================================================
# 4) lightning 64x192 x6 竖直闪电（底部对准目标脚下）
def make_lightning():
    fw, fh, n = 64, 192, 6
    frames = []
    for i in range(n):
        seed = 100 + i
        rng = np.random.default_rng(seed)
        img, ss = draw_ss(fw, fh, None)
        d = ImageDraw.Draw(img)
        # 主闪电折线
        x = fw / 2
        y = 0
        pts = [(x * ss, y * ss)]
        step = fh / 14
        while y < fh:
            y += step
            x = fw / 2 + rng.uniform(-1, 1) * fw * 0.24
            pts.append((x * ss, min(y, fh) * ss))
        # 分支
        branches = []
        for k in range(3):
            bi = rng.integers(1, len(pts) - 1)
            bx, by = pts[bi]
            ex = bx + rng.uniform(-1, 1) * fw * 0.3 * ss
            ey = by + rng.uniform(10, 40) * ss
            branches.append((pts[bi], (ex, ey)))
        # 先画宽青色光晕
        d.line(pts, fill=(90, 170, 255, 160), width=7 * ss, joint="curve")
        for b in branches:
            d.line(b, fill=(90, 170, 255, 140), width=4 * ss, joint="curve")
        # 再画细白核心
        d.line(pts, fill=(255, 255, 255, 255), width=3 * ss, joint="curve")
        for b in branches:
            d.line(b, fill=(230, 245, 255, 220), width=2 * ss, joint="curve")
        img = downsample(img, fw, fh)
        f = from_pil(img, fw, fh)
        # 底部接地光
        glow(f, fw / 2, fh - 2, 20, (140, 200, 255), strength=0.9)
        frames.append(f)
    save_strip("lightning", frames, fw, fh)

# =========================================================
# 5) ice 128x128 x8 青色冰晶迸发
def make_ice():
    fw, fh, n = 128, 128, 8
    cx, cy = 64, 64
    frames = []
    rng = np.random.default_rng(21)
    dirs = [rng.uniform(0, 2 * math.pi) for _ in range(10)]
    shards = [(a, 16 + rng.random() * 18, 7 + rng.random() * 6) for a in dirs]
    for i in range(n):
        t = i / (n - 1)
        f = newframe(fw, fh)
        dist = 8 + t * 52
        img, ss = draw_ss(fw, fh, None)
        d = ImageDraw.Draw(img)
        alpha = int(255 * (1 - t * 0.5))
        for ang, ln, wid in shards:
            px = cx + math.cos(ang) * dist
            py = cy + math.sin(ang) * dist
            # 冰锥三角形，尖朝外
            tipx = cx + math.cos(ang) * (dist + ln)
            tipy = cy + math.sin(ang) * (dist + ln)
            # 垂直方向
            nx, ny = -math.sin(ang), math.cos(ang)
            b1 = (px + nx * wid, py + ny * wid)
            b2 = (px - nx * wid, py - ny * wid)
            tri = [(tipx * ss, tipy * ss), (b1[0] * ss, b1[1] * ss), (b2[0] * ss, b2[1] * ss)]
            d.polygon(tri, fill=(150, 225, 255, alpha))
            d.line([(tipx * ss, tipy * ss), (px * ss, py * ss)], fill=(235, 250, 255, alpha), width=2 * ss)
        img = downsample(img, fw, fh)
        f = from_pil(img, fw, fh)
        glow(f, cx, cy, 20 + dist * 0.5, (120, 210, 255), strength=0.8)
        frames.append(f)
    save_strip("ice", frames, fw, fh)

# =========================================================
# 6) shield 96x96 x8 半透明蓝泡脉动（循环）
def make_shield():
    fw, fh, n = 96, 96, 8
    cx, cy, r0 = 48, 48, 40
    frames = []
    for i in range(n):
        # 用正弦做循环脉动（首尾相接）
        phase = i / n * 2 * math.pi
        r = r0 + 3 * math.sin(phase)
        f = newframe(fw, fh)
        # 内部淡蓝
        h, w = f.shape[:2]
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        d = np.hypot(xx - cx, yy - cy)
        inner = np.clip((r - d) / r, 0, 1) ** 1.5
        m = inner * 0.35
        for c in range(3):
            f[..., c] += [90, 160, 255][c] / 255.0 * m
        f[..., 3] = np.maximum(f[..., 3], m)
        # 边缘亮环
        band = np.clip(1 - np.abs(d - r) / 6.0, 0, 1)
        band = band ** 1.5
        for c in range(3):
            f[..., c] += [160, 210, 255][c] / 255.0 * band
        f[..., 3] = np.maximum(f[..., 3], band)
        # 顶部高光
        glow(f, cx, cy - r * 0.55, r * 0.4, (220, 240, 255), strength=0.5)
        frames.append(f)
    save_strip("shield", frames, fw, fh)

# =========================================================
# 7) heal 96x96 x8 上升绿色光点
def make_heal():
    fw, fh, n = 96, 96, 8
    cx = 48
    frames = []
    rng = np.random.default_rng(33)
    sparks = [(rng.uniform(20, 76), rng.uniform(0, 1)) for _ in range(12)]
    for i in range(n):
        t = i / (n - 1)
        f = newframe(fw, fh)
        # 十字标记（中心偏下，缓缓上升）
        cy = 66 - t * 22
        img, ss = draw_ss(fw, fh, None)
        d = ImageDraw.Draw(img)
        arm = 10
        w_ = 5
        d.rectangle([(cx - w_) * ss, (cy - arm) * ss, (cx + w_) * ss, (cy + arm) * ss],
                    fill=(150, 255, 170, 230))
        d.rectangle([(cx - arm) * ss, (cy - w_) * ss, (cx + arm) * ss, (cy + w_) * ss],
                    fill=(150, 255, 170, 230))
        img = downsample(img, fw, fh)
        f = from_pil(img, fw, fh)
        # 上升火花
        for sx, sp in sparks:
            sy = (fh + 20) - ((sp + t) % 1.0) * (fh + 40)
            glow(f, sx, sy, 5, (120, 255, 140), strength=0.9)
            glow(f, sx, sy, 2.5, (255, 255, 200), strength=1.0)
        # 底部柔和绿光
        glow(f, cx, cy + arm, 24, (80, 220, 120), strength=0.5)
        frames.append(f)
    save_strip("heal", frames, fw, fh)

# =========================================================
# 8) arrow 32x32 x1 向右箭头
def make_arrow():
    fw, fh, n = 32, 32, 1
    f = newframe(fw, fh)
    img, ss = draw_ss(fw, fh, None)
    d = ImageDraw.Draw(img)
    y = 16
    # 箭杆
    d.rectangle([4 * ss, (y - 2) * ss, 22 * ss, (y + 2) * ss], fill=(230, 205, 150, 255))
    # 箭头（钢灰）
    d.polygon([(30 * ss, y * ss), (20 * ss, (y - 6) * ss), (20 * ss, (y + 6) * ss)],
              fill=(200, 210, 225, 255))
    # 尾羽
    d.polygon([(4 * ss, y * ss), (8 * ss, (y - 6) * ss), (8 * ss, (y + 6) * ss)],
              fill=(120, 220, 150, 255))
    img = downsample(img, fw, fh)
    f = from_pil(img, fw, fh)
    save_strip("arrow", [f], fw, fh)

# =========================================================
# 9) hit 64x64 x5 白黄受击星
def make_hit():
    fw, fh, n = 64, 64, 5
    cx, cy = 32, 32
    sizes = [0.5, 0.8, 1.0, 0.75, 0.5]
    frames = []
    for i in range(n):
        f = newframe(fw, fh)
        s = sizes[i]
        R = 26 * s
        img, ss = draw_ss(fw, fh, None)
        d = ImageDraw.Draw(img)
        nray = 8
        alpha = int(255 * (0.4 + 0.6 * s))
        for k in range(nray):
            ang = k / nray * 2 * math.pi + math.pi / nray
            ex = cx + math.cos(ang) * R
            ey = cy + math.sin(ang) * R
            # 光线由内向外渐细：画一条从中心到外点的线
            d.line([(cx * ss, cy * ss), (ex * ss, ey * ss)],
                   fill=(255, 220, 90, alpha), width=4 * ss)
        img = downsample(img, fw, fh)
        f = from_pil(img, fw, fh)
        # 亮核
        glow(f, cx, cy, 12 * s, (255, 245, 220), strength=1.0)
        glow(f, cx, cy, 22 * s, (255, 210, 90), strength=0.7)
        frames.append(f)
    save_strip("hit", frames, fw, fh)

# =========================================================
# 10) levelup 128x192 x8 金色上升光柱
def make_levelup():
    fw, fh, n = 128, 192, 8
    cx = 64
    frames = []
    for i in range(n):
        t = i / (n - 1)
        f = newframe(fw, fh)
        top = fh - t * (fh - 30)  # 顶部逐渐升高
        hgt = fh - top
        # 光柱（底部宽，顶部窄）
        yy, xx = np.mgrid[0:fh, 0:fw].astype(np.float32)
        # 柱内区域
        halfw = 10 + (yy - top) / max(hgt, 1) * 34
        in_col = np.abs(xx - cx) <= halfw
        # 渐变：底部亮
        vert = np.clip((fh - yy) / fh, 0, 1)
        m = np.where(in_col, vert, 0.0).astype(np.float32)
        # 边缘羽化
        edge = np.clip(1 - (np.abs(xx - cx) - halfw) / 8.0, 0, 1)
        edge = np.clip(edge, 0, 1)
        m = np.maximum(m * 0.6, edge * vert * 0.8)
        for c in range(3):
            f[..., c] += [255, 205, 70][c] / 255.0 * m
        f[..., 3] = np.maximum(f[..., 3], m)
        # 顶部光球
        glow(f, cx, top, 22, (255, 230, 120), strength=0.9)
        glow(f, cx, top, 12, (255, 250, 200), strength=1.0)
        # 底部辉光
        glow(f, cx, fh - 2, 30, (255, 200, 60), strength=0.6)
        # 内部白亮核心线
        core = np.where((np.abs(xx - cx) <= 4) & in_col, vert, 0.0).astype(np.float32)
        for c in range(3):
            f[..., c] += 1.0 * core * 0.9
        f[..., 3] = np.maximum(f[..., 3], core)
        frames.append(f)
    save_strip("levelup", frames, fw, fh)

# =========================================================
# 11) glow 64x64 x6 绿色地面辉光脉动（循环）
def make_glow():
    fw, fh, n = 64, 64, 6
    cx, cy = 32, 32
    frames = []
    for i in range(n):
        phase = i / n * 2 * math.pi
        amp = 0.5 + 0.5 * (0.5 + 0.5 * math.sin(phase))
        f = newframe(fw, fh)
        # 椭圆地面光（横向拉宽）
        yy, xx = np.mgrid[0:fh, 0:fw].astype(np.float32)
        d = np.hypot((xx - cx) / 1.4, yy - cy)
        sigma = 14 * (0.7 + 0.3 * amp)
        m = np.exp(-(d * d) / (2 * sigma * sigma))
        m = np.clip(m, 0, 1) * amp
        for c in range(3):
            f[..., c] += [90, 220, 120][c] / 255.0 * m
        f[..., 3] = np.maximum(f[..., 3], m)
        # 中心亮点
        glow(f, cx, cy, 10, (180, 255, 190), strength=0.9 * amp)
        frames.append(f)
    save_strip("glow", frames, fw, fh)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    make_slash()
    make_fire()
    make_halfmoon()
    make_lightning()
    make_ice()
    make_shield()
    make_heal()
    make_arrow()
    make_hit()
    make_levelup()
    make_glow()
    print("DONE")
