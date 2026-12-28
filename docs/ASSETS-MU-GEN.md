# Procedural MU-inspired assets

The `mu_gen/` character and environment GLBs are **original** Blender-procedural dark-fantasy meshes from `tools/blender/build_mu_assets.py`. No Webzen BMD/APK extraction or proprietary MMO art is used.

## Visual targets (concept → Blender)

1. Research notes: [`docs/refs/MU-VISUAL-BRIEF.md`](refs/MU-VISUAL-BRIEF.md) (public guide silhouettes/palettes only).
2. Original concept sheets (not game rips):
   - `assets/concepts/concept_warrior_gold.png` — gold Dragon-Set vibe warrior
   - `assets/concepts/concept_mage_staff.png` — cobalt Legendary-vibe mage
   - `assets/concepts/concept_wings_glow.png` — Satan-style glowing bat wings
   - `assets/concepts/concept_skeleton.png` / `concept_spider.png`
3. Regenerate concepts: `python3 tools/gen_mu_concepts.py`
4. Bake GLBs (paths auto-resolve to this repo):

```sh
/Applications/Blender.app/Contents/MacOS/Blender --background --python tools/blender/build_mu_assets.py
```

Outputs:

- `client/godot/assets/models/characters/mu_gen/*.glb`
- `client/godot/assets/models/env/mu_gen/*.glb`

Then open Godot 4 (or `godot --headless --path client/godot --import`).

## Runtime wiring

- Warriors, mages, skeletons, spiders, giants and merchants prefer `mu_gen` meshes; missing resources fall back to older character paths. Elves/hounds keep prior models.
- Players mount `mu_wings.glb` at scapula (~Y 1.35, scale ~1.22) with class-tinted wing shader (DK crimson-gold, DW ice, Elf green).
- Equipment stream shading keeps generated emission; dark generated armor skips legacy black-material repair.
- Lorencia: cold moonlight, blue-purple fog, bloom/SSAO, lanterns/pillars/chests.

These are static procedural silhouettes — not a full animated MU character library.
