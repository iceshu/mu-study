# MU Low-Poly Mobile Asset Pack

Simplified dark-fantasy (MU-inspired) low-poly assets for Godot mobile.
Original geometry — not ripped from Webzen assets.

## Blender version

- Built with: **Blender 5.4.0**
- `bpy.app.version`: `[5, 4, 0]`

## How to regenerate

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background \
  --python tools/blender/mu_lowpoly_pack/scripts/build_mu_lowpoly_pack.py
```

Outputs:

- `blend/mu_lowpoly_pack.blend` — editable master file (all assets)
- `exports/*.glb` — per-asset GLB
- `renders/*.png` — 1024×1024 transparent PNGs
- `tri_report.json` — triangle counts

## Triangle counts (actual)

| Asset | Tris | Limit |
|-------|------|-------|
| swordman | 552 | ≤6000 |
| longsword | 478 | ≤1500 |
| shield | 88 | ≤1500 |
| helmet | 264 | ≤1500 |
| hp_potion | 396 | ≤1500 |

- Swordman height: **1.8 m** (target ~1.8 m)
- Swordman bbox: `{'x': [-1.027, 1.027], 'y': [-0.138, 0.138], 'z': [0.0, 1.8]}`

## Contents

1. **Swordman** — A-pose body (~5-head), dark red / dark grey armor, large shoulders. No fingers/hair/rig.
2. **Longsword** — silver blade, gold guard, red gem. Origin at grip.
3. **Shield** — dark face, metal rim, red geometric emblem. Origin at back grip.
4. **Helmet** — matching armor, eye opening, angular. Origin at wear center.
5. **HP Potion** — bottle + liquid as **separate** meshes; opaque liquid material (no complex glass).

Sword / shield / helmet are **not** merged into the swordman mesh.

## Known limits

- Procedural primitives only (cubes/cylinders/spheres/cones) — stylized low-poly, not sculpted high detail.
- No armature / animation / cloth / finger topology.
- Glass on potion uses simple alpha + opaque liquid fallback for mobile.
- Orthographic front/side/back are rendered from the **same** Swordman object in the blend.
- Materials are Principled BSDF only; no paid plugins or external image textures.

## Import check

Open `blend/mu_lowpoly_pack.blend` in Blender, or File → Import → glTF 2.0 the `exports/*.glb` files.

