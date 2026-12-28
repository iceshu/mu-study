# MU HD Swordman Pack

Reference-driven **real 3D** red-armored swordsman + separate greatsword (Miracle-MU collage silhouette target).

> Honest status: this is a **procedural hard-surface sample** (layered plates, bevels, mild smooth).  
> It is **closer than the earlier toy/blockout packs**, but **not** collage-matching hero art. Treat as an editable base for sculpt/retopo — do not ship as final MU look.

## Blender
- Version used: **5.4.0** (macOS `/Applications/Blender.app`)
- Script: `scripts/build_mu_hd_swordman.py`

```bash
/Applications/Blender.app/Contents/MacOS/Blender --background --python \
  tools/blender/mu_hd_swordman/scripts/build_mu_hd_swordman.py
```

## Triangle counts (actual)
| Asset | Tris | Target |
|-------|------|--------|
| `Swordman_HD` | **22172** | 15k–30k |
| `Greatsword` | **2936** | 1k–3k |

## Deliverables
| Path | Notes |
|------|------|
| `blend/mu_hd_swordman.blend` | Editable source |
| `glb/swordman_hd.glb` | Body+armor, glTF Principled metal/rough |
| `glb/greatsword.glb` | Separate; origin at grip |
| `textures/swordman_palette.png` | Doc color chips (not collage projection) |
| `textures/greatsword_palette.png` | Doc color chips |
| `previews/swordman_{front,side,back,three_quarter,topdown}.png` | Same model |
| `previews/greatsword_three_quarter.png` | Sword solo |
| `reference/user_brief*.txt` | Task brief copies |

## Validation (GLB reimport in Blender)
- Body: tris=22172, mats=5, bbox_z≈2.000m
- Sword: tris=2936, mats=7

## Honest gaps vs Miracle collage
- STILL HARD-SURFACE / BLOCKY relative to Miracle collage: beveled plates + Laplacian smooth, NOT a hand sculpt of ornate MU armor.
- Filigree / dragon engravings from the collage are absent — only plate volumes + gold trim strips.
- Helmet multi-horn crest is an approximation; not 1:1 to collage turnaround wireframe.
- Pauldron spikes are thin beveled boxes (+ dome volume); collage spikes are more blade-like and layered.
- No fingers / face under helm; eyes are emission slits only.
- Back and side armor are supplemental designs (collage does not fully define them).
- BBox height ~2.0m includes upward pauldrons/crests; intended figure scale ~1.8m feet-to-crown without extreme spikes.
- Palette PNGs in textures/ are documentation color chips, NOT UV-projected character albedo from the collage sheet.
- Legacy *basecolor.png files from an earlier bake pass may exist; GLB uses Principled metal/rough materials.
- No rig / animation. Not production-ready MU hero mesh.
