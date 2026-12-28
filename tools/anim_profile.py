#!/usr/bin/env python3
"""Print where the motion actually happens inside each GLB animation clip.

Usage: python3 tools/anim_profile.py client/godot/assets/models/characters/warrior.glb [clip ...]

For every clip it sums arm/hand/spine/shoulder bone rotation change per 0.25 s
bin and reports the peak and the window holding 10%..90% of the motion. Use
the window to choose play_section() start/end times. Standard library only.
"""
import bisect
import json
import math
import struct
import sys

# Prefer upper-body swing bones; fall back to all rotation channels when a
# model (e.g. skeleton.glb) has no arm/hand/spine names — otherwise length
# is falsely reported as 0.00s because no channels match.
BONES = ("arm", "hand", "spine", "shoulder", "forearm", "torso", "hips", "neck", "head", "leg")
FPS = 30
BIN = 0.25


def load(path):
    data = open(path, "rb").read()
    n = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + n]), data, 20 + n + 8


def accessor(gltf, data, base, index):
    acc = gltf["accessors"][index]
    view = gltf["bufferViews"][acc["bufferView"]]
    width = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[acc["type"]]
    offset = base + view.get("byteOffset", 0) + acc.get("byteOffset", 0)
    flat = struct.unpack_from("<%df" % (acc["count"] * width), data, offset)
    return [flat[k * width:(k + 1) * width] for k in range(acc["count"])]


def sample(times, values, t):
    i = bisect.bisect_right(times, t)
    if i <= 0:
        return values[0]
    if i >= len(times):
        return values[-1]
    f = (t - times[i - 1]) / max(times[i] - times[i - 1], 1e-9)
    return [values[i - 1][k] * (1 - f) + values[i][k] * f for k in range(len(values[0]))]


def profile(gltf, data, base, anim):
    length = 0.0
    # True clip length = max key time across every channel (translation included).
    for ch in anim["channels"]:
        s = anim["samplers"][ch["sampler"]]
        times = [x[0] for x in accessor(gltf, data, base, s["input"])]
        if times:
            length = max(length, times[-1])
    matched, all_rot = [], []
    for ch in anim["channels"]:
        if ch["target"]["path"] != "rotation":
            continue
        name = gltf["nodes"][ch["target"]["node"]].get("name", "").lower()
        s = anim["samplers"][ch["sampler"]]
        times = [x[0] for x in accessor(gltf, data, base, s["input"])]
        pair = (times, accessor(gltf, data, base, s["output"]))
        all_rot.append(pair)
        if any(b in name for b in BONES):
            matched.append(pair)
    channels = matched or all_rot
    frames = int(length * FPS)
    motion = [0.0] * frames
    for times, values in channels:
        prev = sample(times, values, 0.0)
        for f in range(1, frames + 1):
            cur = sample(times, values, f / FPS)
            dot = min(abs(sum(prev[k] * cur[k] for k in range(4))), 1.0)
            motion[f - 1] += 2 * math.acos(dot)
            prev = cur
    per = int(BIN * FPS)
    bins = [sum(motion[i:i + per]) for i in range(0, frames, per)]
    total = sum(bins) or 1.0
    acc, start, end = 0.0, None, None
    for i, x in enumerate(bins):
        acc += x
        if start is None and acc >= 0.1 * total:
            start = i * BIN
        if end is None and acc >= 0.9 * total:
            end = (i + 1) * BIN
    peak = max(range(len(bins)), key=lambda i: bins[i]) * BIN if bins else 0.0
    return length, len(channels), peak, start or 0.0, end or length, bins


def main():
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    gltf, data, base = load(sys.argv[1])
    wanted = set(sys.argv[2:])
    for anim in gltf.get("animations", []):
        name = anim.get("name", "")
        if wanted and name not in wanted:
            continue
        length, nch, peak, start, end, bins = profile(gltf, data, base, anim)
        print(f"{name}: length={length:.2f}s bones={nch} peak@{peak:.2f}s active {start:.2f}-{end:.2f}s")
        print("  per-0.25s:", " ".join("%.0f" % x for x in bins))


if __name__ == "__main__":
    main()
