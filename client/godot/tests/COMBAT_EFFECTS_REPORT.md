# Combat VFX model pass

Baseline `main 9b8e284`, branch `wt/combat-vfx`. Client only; no network connection, server/auth/skill values/export presets/U2-dark changes. No push.

## Files
- `assets/models/effects/build_effects.py`: reproducible original Blender 4.2 artwork, no Tripo/external sources/textures.
- Eight GLBs: `cyclone_crescent`, `twisting_scimitar`, `dragon_wave`, `radiant_arrow`, `fireball`, `ice_burst`, `lightning_pillar`, `hit_starburst` (13–55 KB each, ~290 KB total).
- `scripts/game/combat_effect.gd`: GLB factory, instance-local material fading, shared geometry, shadow-free; no collision/input/Props group.
- `player_controller.gd`: four legacy hooks now instantiate GLBs. Mage slot 1 uses lightning, slot 2 ice. Other classes retain crescent/scimitar/dragon/arrow slot presentation. Existing root transforms, tween paths, durations and destruction order unchanged.
- `map_world.gd`: normal-attack slash delegates to reusable model presentation; attack requests unchanged.
- `entity_view.gd`: hit hook adds 0.24s starburst, existing hit animation/idle timing unchanged.
- `tests/combat_effects_verify.{gd,tscn}`: isolated offline render/lifetime test.

## Verification / outputs
Godot 4.2.2:
```
godot --headless --path client/godot --editor --import --quit
xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility res://tests/combat_effects_verify.tscn
```
- A1: final import exit 0, **0 errors**. Existing cursor / Blender-path warnings remain. First cold import emitted global-class cache errors before scanning finished; second and final imports clean.
- A2: render exit 0, **0 script/runtime errors**, `PASS combat effects: real hooks, screenshots, no surviving effects`. PNGs at `/home/hatch/workspace/combat-vfx-verification/`:
  - `00_character_reference.png`
  - `01_warrior_cyclone.png`, `02_warrior_twisting.png`, `03_dragon_wave.png`
  - `04_elf_arrows.png` (arrow hook with warrior size reference, not an elf character)
  - `05_mage_lightning.png`, `06_mage_ice.png` (actual mage model)
  - `07_basic_attack.png`, `07_hit_reaction.png`
  - `08_fireball_asset_only.png`
- Four original skill timelines checked for automatic cleanup after 1s.
- Logs: `/home/hatch/workspace/effects-{blender,import-final,render}.log`.
- `git diff --check` clean. `.import` files excluded from submission.

## Limitations / remaining acceptance
- Screenshots were generated but could not be visually inspected by this execution model. Clarity, overlap, brightness and exact apparent size still require Muse review and user's Mac test. A2 visual approval is **not claimed**.
- No before/after legacy-effect comparison, no real-map interaction/occlusion test. Fixed camera and character-only reference provided.
- Fireball has no baseline server skill ID/hook; asset + preview only. No new spell semantics added.
- Existing slot-based presentation mismatch remains (e.g. mage shield slot still dragon), deliberately outside casting/gameplay scope.
- No bloom dependence: colored emissive PBR geometry works in Compatibility. Mac transparency/sorting and performance not measured.
- Hit starburst is new presentation; no pre-existing burst lifetime to preserve. Existing reaction timing preserved.
