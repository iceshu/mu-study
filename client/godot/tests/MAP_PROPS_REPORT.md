# Per-map props verification

Base: origin/main 2398f10. Client only; no new models, server/ground/collision/portal/spawn/export preset changes. No push/merge.

## Files
- scripts/game/map_world.gd: dispatch four maps to MapProps, including lantern lights; original region and Lorencia paths untouched.
- scripts/game/map_props.gd: explicit spawn-relative model/offset/yaw/scale tables and lantern lights.
- tests/map_props_verify.gd: real scene instances, existing/imported GLB resolution, exclusions, spawn/portal clearance, arena authored scenery clearance, Lorencia full manifest equality; screenshots at both resolutions.
- tests/map_props_lorencia_baseline.json: full pre-change Lorencia model/transform manifest (including pre-existing ground dressing).

## Authored props (count × uniform scale)
| Map | Models |
|---|---|
| Noria | house_a 1×4.727, house_b 1×3.971, landmark_tree 1×12.245, tree_pine 2×6.135, tree_round 2×6.129, tree 2×5.108, tree_blossom 1×6.129, flowerbed 3×1.228, prop_bench 2×1.121, lantern 4×1 |
| Dungeon | pillar 6×0.85, stone_a 1×2.047, stone_b 2×1.627, deadtree 1×5.123, chest 3×1, lantern 12×1 |
| Blood Castle | pillar 6×0.85, stone_a 1×2.047, stone_b 1×1.627, deadtree 1×5.123, chest 2×1, lantern 8×1 |
| Devil Square | pillar 4×0.85, stone_a 2×2.047, stone_b 2×1.627, deadtree 2×5.123, lantern 8×1 |

All model names have prefix `mu_gen/mu_` and suffix `.glb`. Scale measurement convention is documented in map_props.gd, reusing map_world values. Lanterns now have dedicated per-map layouts: fewer for forest village, more for dungeon, medium for castle/arena. Each has a warm OmniLight, energy 3.8/range 8, no shadows. No fountain-blue light or floating campfire light on these maps.

Actual Lorencia baseline has **8**, not 7, buildings: tavern + house2 + house3 + house_a×3 + house_b×2. Preserved all eight, windmill×1, fountain×1, stall×3 and every other model/transform. Existing ground-builder pine/rock scattering is unchanged on all maps, including dungeon/instances; authored arena scenery stays >=10m from (20,20), but the old ground scatter is not covered by that claim.

## Results
- map_props: PASS, 0 failures; every placed GLB resolves; forbidden models absent; Lorencia manifest exact match.
- hok_camera, npc_dialog, hud_mobile, ui_redesign: PASS under Xvfb/GL compatibility.
- shop, quest, bag_equip, walk_cycle, transition, calmness (via .tscn), dash, scene_polish, other_ground, tree_replace: PASS headless.
- game_feel: PASS under Xvfb/GL compatibility. Initial concurrent headless run failed two timing assertions; not used as final result.
- Initial headless rendering-dependent UI/camera tests timed out; rendering reruns passed. Limiting llvmpipe using LP_NUM_THREADS=2 avoids excessive software rendering contention.
- Final editor import: 0 errors. First clean import had transient missing-global-class parse errors; resolved after initial cache generation. Headless runtime tests emit Godot dummy-renderer `Parameter m is null` shutdown errors; rendered final map_props has no errors.
- git diff --check: clean.

## Evidence
`/home/hatch/workspace/verification/map-props/`
- `before_{noria,dungeon,bloodcastle,devilsquare,lorencia}_{1280x720,844x390}.png`
- `after_{noria,dungeon,bloodcastle,devilsquare,lorencia}_{1280x720,844x390}.png`
- Per-map before/after manifest JSON, after.log, import-final.log, individual verification logs (render-dependent final logs use -render.log).

Screenshots are real software-rendered captures with identical overview cameras, but this session could not visually inspect image contents. Real Mac review remains required: Dungeon darkness/readability and warm lantern balance, Noria's forest-town identity with only two houses, default moving camera occlusion, glossy materials and mobile-size readability/performance. No art-direction acceptance claimed from automated checks.
