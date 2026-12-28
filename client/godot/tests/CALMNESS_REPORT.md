# Calmness offline scaffold verification

Base: `c292632` (fetched origin/main); local branch `wt/calmness-scaffold`. No push or merge.

## Scope and launch

Same test-scene / GameApp offline map-change mechanism as Raklion, without its portal assertions or map_data registration. Run:

```sh
godot --headless --path client/godot res://tests/calmness_verify.tscn
xvfb-run -a godot --path client/godot --audio-driver Dummy --rendering-method gl_compatibility res://tests/calmness_verify.tscn
```

`CALMNESS_OUTPUT` overrides screenshot/report directory. No UI, camera, combat, server, export preset or map_data changes. No entry spawn, NPC, fee or connections. Test observer at (40,9) is only test setup, not region spawn. One representative per species, like Raklion; count is retained as draft metadata. `frost_giant` retains the draft key for 寒冰巨人 (source file is named ice_giant).

Ground uses Raklion cold-blue StandardMaterial3D on an 80×80 PlaneMesh, the cheapest existing palette. No runtime ArrayMesh or speculative swamp shader.

## Scale and grounding

Rest/bind mesh vertex bounds measured from GLB POSITION buffers with node transforms (Y-up GLB, equivalent to Blender Z-up). `scale = targetHeight / (maxY-minY)`; ordinary target=2.4, boss=3.8. `calmness_bounds.py` reproduces bounds. Blender CLI imports in this environment unexpectedly exposed cube-sized geometry, so those invalid readings were discarded rather than used. Final grounding is measured using actual CPU-skinned idle frame-zero vertices in `calmness_verify.gd`, after the existing EntityView root-motion normalization. `yOffset = -lowestSkinnedY * scale`. Static offsets ground the initial preview, not every frame of all four animations.

|Monster|Bind height|Scale|yOffset|Idle raw minY|
|---|---:|---:|---:|---:|
|树妖 (tree_spirit)|0.9780968|2.4537449|0.1001486|-0.0408146|
|毒树妖 (poison_tree_spirit)|0.9785537|2.4525991|0.1801150|-0.0734384|
|残忍的树妖 (cruel_tree_spirit)|0.9766959|2.4572644|0.1855618|-0.0755156|
|暗影爪牙 (shadow_minion)|0.9785842|2.4525227|0.0757443|-0.0308842|
|暗影骑士 (shadow_knight)|0.9770918|2.4562686|0.0269003|-0.0109517|
|暗影武士 (shadow_warrior)|0.9791324|2.4511495|0.0744078|-0.0303563|
|闪电巨人 (lightning_giant)|0.9759953|2.4590282|0.0750342|-0.0305138|
|幽灵巨人 (ghost_giant)|0.9773052|2.4557324|0.0596073|-0.0242727|
|寒冰巨人 (frost_giant)|0.9759954|2.4590281|0.0774301|-0.0314881|
|美杜莎 (medusa)|0.9774574|3.8876373|0.6839758|-0.1759361|

Medusa animated idle minY ≈ -0.176 (the brief’s approximate -0.18 tail depth); +0.6839758 raises it onto the floor. Bind pose alone is near zero and would incorrectly bury the animated tail. Poison tree spirit is byte-for-byte copied from the required `_named` export; test asserts all picked clips start with `PoisonTreeSpirit `. Server level/HP/atk/defense/respawn are copied, not recomputed.

## Results

- Final editor import: exit 0, **0 errors** (`import-final.log`). Existing GLB-owner/LOD warnings remain. Initial cold imports exceeded short timeouts; a full subsequent import completed successfully.
- Calmness headless: exit 0, PASS; all ten have one 65-bone skeleton, four non-RESET clips and idle/walk/attack/defeat resolved. Godot 4.2 dummy renderer logs `Parameter m is null` on teardown; rendered GL compatibility run does not have these errors.
- Calmness GL compatibility render: PASS, all ten representatives inside wide camera frustum, all idle frame-zero feet/tail within 0.025 of ground, three PNGs saved. Occasional ObjectDB exit-leak warning is not an import error.
- hok_camera_verify: PASS (0 failures), exit 0.
- npc_dialog_verify: PASS (0 failures), exit 0.
- hud_mobile_verify: PASS (0 failures), exit 0.
- git diff --check: clean.

## Evidence

Directory: `/home/hatch/workspace/verification/calmness-scaffold/`

- `staging-wide.png` — all ten at draft grid coordinates (24–70), distinct from the empty observer staging area (34–46 / 4–14).
- `medusa-close.png`
- `tree-spirit-close.png`
- `bounds.json`, `models.json`, `sources.json`, `import-final.log`, `headless.log`, `render.log` and regression logs.

Screenshots were generated and framing checked programmatically; this agent cannot visually inspect attached images. Human visual approval is still required. On the real Mac build verify Metal rendering/materials, animation appearance across full clips, performance and native resolution. No Mac export was attempted and export_presets.cfg was untouched. Entry design remains TBD.
